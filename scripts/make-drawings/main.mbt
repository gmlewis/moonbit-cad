///|
/// Generate vector drawing sheets for a gmlewis/cad build package.
///
/// For every fabricated link in a package produced by `--package`, this script:
/// * measures the link's STEP part,
/// * asks SolidCraft to export front, top, right, and isometric DXF views
///   (near-orthographic cameras at a large distance),
/// * composes an A3 drawing sheet as SVG with a title block, part data,
///   print settings, nominal overall dimensions, and top-view hole callouts,
/// * writes the measured extents, hole callouts, and component parameters
///   (such as modeled print-in-place gear clearance) to `dimensions.json`
///   (`gmlewis/cad/dimensions@1`; GD&T remains with the CAD engine), and
/// * converts the sheet to PDF when VectorCraft or Inkscape is available.
///
/// Usage:
///   moon run scripts/make-drawings -- build/03
///   moon run scripts/make-drawings -- build/03 --out build/03/drawings
///   moon run scripts/make-drawings -- build/03 --all --link base_flange

///|
const SHEET_W : Double = 420.0

///|
const SHEET_H : Double = 297.0

///|
const MARGIN : Double = 8.0

///|
const LARGE_DISTANCE : Double = 1000000.0

///|
const FOV : Double = 0.5

///|
fn usage() -> Unit {
  println("Usage: make_drawings [--out DIR] [--all] [--link NAME]... <package>")
}

///|
async fn eprintln(msg : String) -> Unit {
  @stdio.stderr.write(msg + "\n") catch {
    _ => ()
  }
}

///|
fn xml_escape(s : String) -> String {
  let sb = StringBuilder()
  for ch in s {
    match ch {
      '&' => sb.write_string("&amp;")
      '<' => sb.write_string("&lt;")
      '>' => sb.write_string("&gt;")
      '"' => sb.write_string("&quot;")
      _ => sb.write_char(ch)
    }
  }
  sb.to_string()
}

///|
fn json_escape(s : String) -> String {
  let sb = StringBuilder()
  for ch in s {
    match ch {
      '\\' => sb.write_string("\\\\")
      '"' => sb.write_string("\\\"")
      '\n' => sb.write_string("\\n")
      '\r' => sb.write_string("\\r")
      '\t' => sb.write_string("\\t")
      _ => sb.write_char(ch)
    }
  }
  sb.to_string()
}

///|
fn pad2(n : Int32) -> String {
  if n < 10 && n >= 0 {
    "0" + n.to_string()
  } else {
    n.to_string()
  }
}

///|
fn fmt_fixed3(v : Double) -> String {
  let neg = v < 0.0
  let abs_v = if neg { -v } else { v }
  let scaled = (abs_v * 1000.0 + 0.5).to_int64()
  let int_part = scaled / 1000L
  let frac_part = (scaled % 1000L).to_int()
  let prefix = if neg && scaled != 0L { "-" } else { "" }
  let frac_str = frac_part.to_string()
  let sb = StringBuilder()
  sb.write_string(prefix)
  sb.write_string(int_part.to_string())
  sb.write_char('.')
  for _ in 0..<(3 - frac_str.length()) {
    sb.write_char('0')
  }
  sb.write_string(frac_str)
  sb.to_string()
}

///|
fn path_basename(path : String) -> String {
  let mut last_slash = -1
  let mut i = 0
  for ch in path {
    if ch == '/' {
      last_slash = i
    }
    i += 1
  }
  if last_slash >= 0 {
    path.unsafe_substring(start=last_slash + 1, end=path.length())
  } else {
    path
  }
}

///|
fn path_stem(path : String) -> String {
  let base = path_basename(path)
  let mut last_dot = -1
  let mut i = 0
  for ch in base {
    if ch == '.' {
      last_dot = i
    }
    i += 1
  }
  if last_dot > 0 {
    base.unsafe_substring(start=0, end=last_dot)
  } else {
    base
  }
}

///|
fn parse_csv_line(line : String) -> Array[String] {
  let fields : Array[String] = []
  let chars = line.to_array()
  let n = chars.length()
  let mut i = 0
  let mut cur = StringBuilder()
  let mut in_quotes = false
  while i < n {
    let ch = chars[i]
    if in_quotes {
      if ch == '"' {
        if i + 1 < n && chars[i + 1] == '"' {
          cur.write_char('"')
          i += 2
          continue
        } else {
          in_quotes = false
        }
      } else {
        cur.write_char(ch)
      }
    } else if ch == '"' {
      in_quotes = true
    } else if ch == ',' {
      fields.push(cur.to_string())
      cur = StringBuilder()
    } else {
      cur.write_char(ch)
    }
    i += 1
  }
  fields.push(cur.to_string())
  fields
}

///|
fn parse_csv_rows(text : String) -> Array[Map[String, String]] {
  let lines : Array[String] = []
  for raw in text.split("\n") {
    let s = raw.to_owned()
    let cleaned = if s.has_suffix("\r") {
      s.unsafe_substring(start=0, end=s.length() - 1)
    } else {
      s
    }
    if cleaned != "" {
      lines.push(cleaned)
    }
  }
  if lines.length() < 2 {
    return []
  }
  let headers = parse_csv_line(lines[0])
  let rows : Array[Map[String, String]] = []
  for idx in 1..<lines.length() {
    let values = parse_csv_line(lines[idx])
    let row : Map[String, String] = Map([])
    for j in 0..<headers.length() {
      let val = if j < values.length() { values[j] } else { "" }
      row.set(headers[j], val)
    }
    rows.push(row)
  }
  rows
}

///|
async fn read_csv(path : String) -> Array[Map[String, String]] {
  if !is_regular_file(path) {
    return []
  }
  let text = @fs.read_file(path).text() catch { _ => return [] }
  parse_csv_rows(text)
}

///|
/// Component parameters recorded in the package's `provenance.json`, such as
/// the modeled print-in-place gear clearance `tolerance_mm`.
async fn read_parameters(package_dir : String) -> Map[String, String] {
  let params : Map[String, String] = Map([])
  let path = package_dir + "/provenance.json"
  if !is_regular_file(path) {
    return params
  }
  let text = @fs.read_file(path).text() catch { _ => return params }
  let data = @json.parse(text) catch { _ => return params }
  match json_field(Some(data), "parameters") {
    Some(Object(obj)) =>
      obj.each(fn(k, v) {
        match v {
          String(s) => params.set(k, s)
          _ => ()
        }
      })
    _ => ()
  }
  params
}

///|
async fn is_regular_file(path : String) -> Bool {
  if !@fs.exists(path) {
    return false
  }
  let kind = @fs.kind(path) catch { _ => return false }
  kind == @fs.FileKind::Regular
}

///|
async fn is_directory(path : String) -> Bool {
  if !@fs.exists(path) {
    return false
  }
  let kind = @fs.kind(path) catch { _ => return false }
  kind == @fs.FileKind::Directory
}

///|
async fn find_executable(name : String) -> String? {
  let home = @env.get_env_vars().get("HOME").unwrap_or("")
  if home != "" {
    let cand = home + "/tools/bin/" + name
    if is_regular_file(cand) && (@fs.can_execute(cand) catch { _ => false }) {
      return Some(cand)
    }
  }
  let (code, stdout) = @process.collect_stdout("which", [name]) catch {
    _ => return None
  }
  if code == 0 {
    let found = (stdout.text() catch { _ => "" }).trim().to_owned()
    if found != "" {
      return Some(found)
    }
  }
  None
}

///|
async fn run_cmd(exe : String, args : Array[String], what : String) -> Unit {
  let (code, stdout, stderr) = @process.collect_output(exe, args) catch {
    err => fail("\{what} failed:\n\{err}")
  }
  if code != 0 {
    let out_s = stdout.text() catch { _ => "" }
    let err_s = stderr.text() catch { _ => "" }
    let msg = (out_s + err_s).trim().to_owned()
    fail("\{what} failed:\n\{msg}")
  }
}

///|
fn json_num(value : @json.Json?) -> Double? {
  match value {
    Some(Number(n, ..)) => Some(n)
    _ => None
  }
}

///|
fn json_field(value : @json.Json?, key : String) -> @json.Json? {
  match value {
    Some(Object(obj)) => obj.get(key)
    _ => None
  }
}

///|
fn json_point3(value : @json.Json?) -> (Double, Double, Double)? {
  match value {
    Some(Array(arr)) =>
      if arr.length() >= 3 {
        match
          (
            json_num(Some(arr[0])),
            json_num(Some(arr[1])),
            json_num(Some(arr[2])),
          ) {
          (Some(x), Some(y), Some(z)) => Some((x, y, z))
          _ => None
        }
      } else {
        None
      }
    _ => None
  }
}

///|
async fn measure_bbox(
  step : String,
  solidcraft : String,
) -> ((Double, Double, Double), (Double, Double, Double)) {
  let tmpdir = @fs.tmpdir(prefix="make-drawings-eval-") catch {
    err => fail("cannot create temp dir: \{err}")
  }
  let result_path = tmpdir + "/eval.json"
  let run_res : Result[Unit, Error] = try {
    run_cmd(
      solidcraft,
      ["eval", "--in", step, "--json-out", result_path],
      "measuring " + path_basename(step),
    )
    Ok(())
  } catch {
    err => Err(err)
  }
  match run_res {
    Err(err) => {
      @fs.rmdir(tmpdir, recursive=true, allow_missing=true) catch {
        _ => ()
      }
      raise err
    }
    Ok(_) => ()
  }
  let text = @fs.read_file(result_path).text() catch {
    err => {
      @fs.rmdir(tmpdir, recursive=true, allow_missing=true) catch {
        _ => ()
      }
      fail("cannot read eval output: \{err}")
    }
  }
  @fs.rmdir(tmpdir, recursive=true, allow_missing=true) catch {
    _ => ()
  }
  let data = @json.parse(text) catch {
    err => fail("cannot parse eval JSON: \{err}")
  }
  let bodies = match json_field(Some(data), "bodies") {
    Some(Array(arr)) => arr
    _ => []
  }
  let points : Array[(Double, Double, Double)] = []
  for body in bodies {
    let box = json_field(Some(body), "bbox")
    match
      (json_point3(json_field(box, "min")), json_point3(json_field(box, "max"))) {
      (Some(lo), Some(hi)) => {
        points.push(lo)
        points.push(hi)
      }
      _ => ()
    }
  }
  if points.is_empty() {
    fail("no bodies found in \{step}")
  }
  let mut min_x = points[0].0
  let mut min_y = points[0].1
  let mut min_z = points[0].2
  let mut max_x = points[0].0
  let mut max_y = points[0].1
  let mut max_z = points[0].2
  for p in points {
    if p.0 < min_x {
      min_x = p.0
    }
    if p.1 < min_y {
      min_y = p.1
    }
    if p.2 < min_z {
      min_z = p.2
    }
    if p.0 > max_x {
      max_x = p.0
    }
    if p.1 > max_y {
      max_y = p.1
    }
    if p.2 > max_z {
      max_z = p.2
    }
  }
  let center = (
    (min_x + max_x) / 2.0,
    (min_y + max_y) / 2.0,
    (min_z + max_z) / 2.0,
  )
  let dx = max_x - min_x
  let dy = max_y - min_y
  let dz = max_z - min_z
  (center, (dx, dy, dz))
}

///|
fn view_cameras() -> Array[(String, Double, Double)] {
  let pi = @math.PI
  [
    ("front", 0.0, 0.0),
    ("top", 0.0, pi / 2.0),
    ("right", -pi / 2.0, 0.0),
    ("iso", pi / 4.0, @math.atan(1.0 / 2.0.sqrt())),
  ]
}

///|
async fn export_dxf_views(
  step : String,
  out_dir : String,
  center : (Double, Double, Double),
  solidcraft : String,
) -> Array[(String, String)] {
  let cameras = view_cameras()
  let script_entries : Array[String] = []
  let planned : Array[(String, String)] = []
  for cam in cameras {
    let (view, yaw, pitch) = cam
    let path = out_dir + "/" + view + ".dxf"
    planned.push((view, path))
    let entry = "{\"command\":\"file.export_view_dxf\",\"params\":{\"path\":\"\{json_escape(path)}\",\"camera\":{\"target\":[\{center.0},\{center.1},\{center.2}],\"yaw\":\{yaw},\"pitch\":\{pitch},\"distance\":\{LARGE_DISTANCE},\"fov\":\{FOV}}}}"
    script_entries.push(entry)
  }
  let script_path = out_dir + "/views.json"
  let script_json = "[" + script_entries.join(",") + "]"
  @fs.write_file(script_path, script_json, create_mode=CreateOrTruncate) catch {
    err => fail("cannot write views.json: \{err}")
  }
  run_cmd(
    solidcraft,
    ["run", script_path, "--in", step, "--quiet"],
    "exporting DXF views for " + path_basename(step),
  )
  let existing : Array[(String, String)] = []
  for item in planned {
    if is_regular_file(item.1) {
      existing.push(item)
    }
  }
  existing
}

///|
fn parse_number(text : String?) -> Double? {
  match text {
    None => None
    Some(s) => {
      let trimmed = s.trim().to_owned()
      if trimmed == "" {
        None
      } else {
        Some(@string.parse_double(trimmed)) catch {
          _ => None
        }
      }
    }
  }
}

///|
fn dxf_code_value(data : Array[(String, String)], code : String) -> String? {
  for pair in data {
    if pair.0 == code {
      return Some(pair.1)
    }
  }
  None
}

///|
fn lwpolyline_points(data : Array[(String, String)]) -> Array[(Double, Double)] {
  let points : Array[(Double, Double)] = []
  let mut pending_x : Double? = None
  for pair in data {
    let (c, v) = pair
    if c == "10" {
      pending_x = parse_number(Some(v))
    } else if c == "20" {
      match (pending_x, parse_number(Some(v))) {
        (Some(x), Some(y)) => {
          points.push((x, y))
          pending_x = None
        }
        (Some(_), None) => pending_x = None
        _ => ()
      }
    }
  }
  let flags = parse_number(dxf_code_value(data, "70")).unwrap_or(0.0).to_int()
  if !points.is_empty() && (flags & 1) != 0 {
    points.push(points[0])
  }
  points
}

///|
fn parse_dxf_text(text : String) -> Array[Array[(Double, Double)]] {
  let lines : Array[String] = []
  for raw in text.split("\n") {
    let s = raw.to_owned()
    let cleaned = if s.has_suffix("\r") {
      s.unsafe_substring(start=0, end=s.length() - 1)
    } else {
      s
    }
    lines.push(cleaned)
  }
  let pairs : Array[(String, String)] = []
  let mut i = 0
  while i + 1 < lines.length() {
    pairs.push((lines[i].trim().to_owned(), lines[i + 1].trim().to_owned()))
    i += 2
  }
  let entities : Array[(String, Array[(String, String)])] = []
  let mut idx = 0
  while idx < pairs.length() {
    let (code, value) = pairs[idx]
    if code == "0" {
      let entity_type = value
      idx += 1
      let data : Array[(String, String)] = []
      while idx < pairs.length() && pairs[idx].0 != "0" {
        data.push(pairs[idx])
        idx += 1
      }
      entities.push((entity_type, data))
    } else {
      idx += 1
    }
  }

  let polylines : Array[Array[(Double, Double)]] = []
  let mut pending_polyline : Array[(Double, Double)]? = None
  let pi = @math.PI
  for ent in entities {
    let (entity_type, data) = ent
    if entity_type == "LINE" {
      match
        (
          parse_number(dxf_code_value(data, "10")),
          parse_number(dxf_code_value(data, "20")),
          parse_number(dxf_code_value(data, "11")),
          parse_number(dxf_code_value(data, "21")),
        ) {
        (Some(x1), Some(y1), Some(x2), Some(y2)) =>
          polylines.push([(x1, y1), (x2, y2)])
        _ => ()
      }
    } else if entity_type == "LWPOLYLINE" {
      let pts = lwpolyline_points(data)
      if pts.length() >= 2 {
        polylines.push(pts)
      }
    } else if entity_type == "POLYLINE" {
      pending_polyline = Some([])
    } else if entity_type == "VERTEX" {
      match pending_polyline {
        Some(pts) =>
          match
            (
              parse_number(dxf_code_value(data, "10")),
              parse_number(dxf_code_value(data, "20")),
            ) {
            (Some(x), Some(y)) => pts.push((x, y))
            _ => ()
          }
        None => ()
      }
    } else if entity_type == "SEQEND" || entity_type == "ENDSEC" {
      match pending_polyline {
        Some(pts) => if pts.length() >= 2 { polylines.push(pts) }
        None => ()
      }
      pending_polyline = None
    } else if entity_type == "CIRCLE" {
      match
        (
          parse_number(dxf_code_value(data, "10")),
          parse_number(dxf_code_value(data, "20")),
          parse_number(dxf_code_value(data, "40")),
        ) {
        (Some(cx), Some(cy), Some(radius)) =>
          if radius > 0.0 {
            let steps = 72
            let pts : Array[(Double, Double)] = []
            for k in 0..<=steps {
              let angle = 2.0 * pi * k.to_double() / steps.to_double()
              pts.push(
                (cx + radius * @math.cos(angle), cy + radius * @math.sin(angle)),
              )
            }
            polylines.push(pts)
          }
        _ => ()
      }
    } else if entity_type == "ARC" {
      match
        (
          parse_number(dxf_code_value(data, "10")),
          parse_number(dxf_code_value(data, "20")),
          parse_number(dxf_code_value(data, "40")),
          parse_number(dxf_code_value(data, "50")),
          parse_number(dxf_code_value(data, "51")),
        ) {
        (Some(cx), Some(cy), Some(radius), Some(start), Some(end)) => {
          let mut sweep = (end - start) % 360.0
          if sweep < 0.0 {
            sweep = sweep + 360.0
          }
          let raw_steps = (sweep / 5.0).to_int()
          let steps = if raw_steps > 8 { raw_steps } else { 8 }
          let pts : Array[(Double, Double)] = []
          for k in 0..<=steps {
            let deg = start + sweep * k.to_double() / steps.to_double()
            let rad = deg * pi / 180.0
            pts.push(
              (cx + radius * @math.cos(rad), cy + radius * @math.sin(rad)),
            )
          }
          polylines.push(pts)
        }
        _ => ()
      }
    }
  }
  polylines
}

///|
fn fit_text(text : String, max_chars : Int32) -> String {
  if text.length() <= max_chars {
    return text
  }
  let cut = if max_chars > 3 { max_chars - 3 } else { 0 }
  let prefix = text.unsafe_substring(start=0, end=cut)
  let trimmed = prefix.trim_end(chars=", ;").to_owned()
  trimmed + "..."
}

///|
fn fit_polylines(
  polylines : Array[Array[(Double, Double)]],
  box : (Double, Double, Double, Double),
  padding : Double,
) -> Array[Array[(Double, Double)]] {
  let mut has_any = false
  let mut min_x = 0.0
  let mut max_x = 0.0
  let mut min_y = 0.0
  let mut max_y = 0.0
  for line in polylines {
    for pt in line {
      let (x, y) = pt
      if !has_any {
        min_x = x
        max_x = x
        min_y = y
        max_y = y
        has_any = true
      } else {
        if x < min_x {
          min_x = x
        }
        if x > max_x {
          max_x = x
        }
        if y < min_y {
          min_y = y
        }
        if y > max_y {
          max_y = y
        }
      }
    }
  }
  if !has_any {
    return []
  }
  let width = max_x - min_x
  let height = max_y - min_y
  let (x0, y0, w, h) = box
  let usable_w = if w - 2.0 * padding > 1.0 { w - 2.0 * padding } else { 1.0 }
  let usable_h = if h - 2.0 * padding > 1.0 { h - 2.0 * padding } else { 1.0 }
  let safe_w = if width > 1.0e-6 { width } else { 1.0e-6 }
  let safe_h = if height > 1.0e-6 { height } else { 1.0e-6 }
  let sx = usable_w / safe_w
  let sy = usable_h / safe_h
  let scale = if sx < sy { sx } else { sy }
  let off_x = x0 + (w - width * scale) / 2.0
  let off_y = y0 + (h - height * scale) / 2.0
  polylines.map(fn(line) {
    line.map(fn(pt) {
      let (x, y) = pt
      (off_x + (x - min_x) * scale, off_y + (max_y - y) * scale)
    })
  })
}

///|
fn sheet_svg(
  link : String,
  sheet_index : Int32,
  parts : Array[Map[String, String]],
  settings : Map[String, String]?,
  views : Map[String, Array[Array[(Double, Double)]]],
  dimensions~ : SheetDimensions? = None,
  parameters~ : Map[String, String] = Map([]),
) -> String {
  let view_defs : Array[(String, String, (Double, Double, Double, Double))] = [
    ("front", "FRONT (XZ)", (16.0, 16.0, 188.0, 104.0)),
    ("top", "TOP (XY)", (216.0, 16.0, 188.0, 104.0)),
    ("right", "RIGHT (YZ)", (16.0, 130.0, 188.0, 104.0)),
    ("iso", "ISOMETRIC", (216.0, 130.0, 188.0, 104.0)),
  ]
  let out : Array[String] = [
    "<?xml version=\"1.0\" encoding=\"UTF-8\"?>",
    "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"\{SHEET_W}mm\" height=\"\{SHEET_H}mm\" viewBox=\"0 0 \{SHEET_W} \{SHEET_H}\">",
    "<rect x=\"0\" y=\"0\" width=\"100%\" height=\"100%\" fill=\"white\"/>",
    "<rect x=\"\{MARGIN}\" y=\"\{MARGIN}\" width=\"\{SHEET_W - 2.0 * MARGIN}\" height=\"\{SHEET_H - 2.0 * MARGIN}\" fill=\"none\" stroke=\"black\" stroke-width=\"0.5\"/>",
  ]
  for vdef in view_defs {
    let (view, label, box) = vdef
    let (x0, y0, w, h) = box
    out.push(
      "<rect x=\"\{x0}\" y=\"\{y0}\" width=\"\{w}\" height=\"\{h}\" fill=\"none\" stroke=\"#999999\" stroke-width=\"0.2\"/>",
    )
    out.push(
      "<text x=\"\{x0 + 2.0}\" y=\"\{y0 + 5.0}\" font-family=\"Helvetica, Arial, sans-serif\" font-size=\"3.6\" font-weight=\"bold\">\{label}</text>",
    )
    let raw_lines = views.get(view).unwrap_or([])
    let fitted = fit_polylines(raw_lines, box, 9.0)
    for line in fitted {
      let pts = line.map(fn(p) { fmt_fixed3(p.0) + "," + fmt_fixed3(p.1) })
      out.push(
        "<polyline points=\"\{pts.join(" ")}\" fill=\"none\" stroke=\"black\" stroke-width=\"0.25\" stroke-linejoin=\"round\"/>",
      )
    }
    if fitted.is_empty() {
      out.push(
        "<text x=\"\{x0 + w / 2.0}\" y=\"\{y0 + h / 2.0}\" text-anchor=\"middle\" font-family=\"Helvetica, Arial, sans-serif\" font-size=\"4\" fill=\"#777777\">NO GEOMETRY</text>",
      )
    }
    match dimensions {
      Some(dim) => {
        let dim_label = match view {
          "front" =>
            "W \{fmt_fixed3(dim.width_mm)}   H \{fmt_fixed3(dim.height_mm)}"
          "top" =>
            "L \{fmt_fixed3(dim.width_mm)}   D \{fmt_fixed3(dim.depth_mm)}"
          "right" =>
            "D \{fmt_fixed3(dim.depth_mm)}   H \{fmt_fixed3(dim.height_mm)}"
          _ =>
            "\{fmt_fixed3(dim.width_mm)} x \{fmt_fixed3(dim.depth_mm)} x \{fmt_fixed3(dim.height_mm)}"
        }
        out.push(
          "<text x=\"\{x0 + w - 2.0}\" y=\"\{y0 + 5.0}\" text-anchor=\"end\" font-family=\"Helvetica, Arial, sans-serif\" font-size=\"3.0\" fill=\"#333333\">\{xml_escape(dim_label)}</text>",
        )
        if view == "top" && !dim.holes.is_empty() {
          match polylines_bounds(raw_lines) {
            Some(bounds) =>
              for hole in dim.holes {
                let (px, py) = fit_view_point(
                  hole.x_mm,
                  hole.y_mm,
                  bounds,
                  box,
                  9.0,
                )
                out.push(
                  "<text x=\"\{fmt_fixed3(px + 1.2)}\" y=\"\{fmt_fixed3(py - 1.2)}\" font-family=\"Helvetica, Arial, sans-serif\" font-size=\"2.6\" fill=\"#444444\">Ø\{fmt_fixed3(hole.diameter_mm)}</text>",
                )
              }
            None => ()
          }
        }
      }
      None => ()
    }
  }

  // Title block.
  let tx = 216.0
  let ty = 244.0
  let tw = 188.0
  let th = 44.0
  out.push(
    "<rect x=\"\{tx}\" y=\"\{ty}\" width=\"\{tw}\" height=\"\{th}\" fill=\"none\" stroke=\"black\" stroke-width=\"0.5\"/>",
  )
  for offset in [10.0, 20.0, 30.0] {
    out.push(
      "<line x1=\"\{tx}\" y1=\"\{ty + offset}\" x2=\"\{tx + tw}\" y2=\"\{ty + offset}\" stroke=\"#999999\" stroke-width=\"0.2\"/>",
    )
  }

  let descriptions : Array[String] = []
  let materials : Array[String] = []
  let processes : Array[String] = []
  let part_nums : Array[String] = []
  let mut quantities = 0
  for part in parts {
    let desc = part.get("description").unwrap_or("").trim().to_owned()
    if desc != "" && !descriptions.contains(desc) {
      descriptions.push(desc)
    }
    let mat = part.get("material").unwrap_or("").trim().to_owned()
    if mat != "" && !materials.contains(mat) {
      materials.push(mat)
    }
    let proc = part.get("process").unwrap_or("").trim().to_owned()
    if proc != "" && !processes.contains(proc) {
      processes.push(proc)
    }
    let pn = part.get("part_number").unwrap_or("").trim().to_owned()
    if pn != "" {
      part_nums.push(pn)
    }
    let qty_str = part.get("quantity").unwrap_or("0").trim().to_owned()
    if qty_str != "" {
      let q = @string.parse_double(qty_str) catch { _ => 0.0 }
      quantities += q.to_int()
    }
  }
  let pn_line = if part_nums.is_empty() {
    "(no part number)"
  } else {
    part_nums.join(", ")
  }
  let desc_line = if descriptions.is_empty() {
    "(no description)"
  } else {
    descriptions.join("; ")
  }
  let mat_str = if materials.is_empty() { "-" } else { materials.join(", ") }
  let proc_str = if processes.is_empty() { "-" } else { processes.join(", ") }
  let title_lines = [
    link,
    pn_line,
    desc_line,
    "\{mat_str} / \{proc_str}",
    "QTY \{quantities}   SHEET \{pad2(sheet_index)}   SCALE NTS",
  ]
  for idx in 0..<title_lines.length() {
    let line = title_lines[idx]
    let weight = if idx == 0 { "bold" } else { "normal" }
    let size = if idx == 0 { "4.6" } else { "3.2" }
    let max_chars = if idx == 0 { 64 } else { 92 }
    let y = ty + 7.0 + idx.to_double() * 8.5
    out.push(
      "<text x=\"\{tx + 2.5}\" y=\"\{y}\" font-family=\"Helvetica, Arial, sans-serif\" font-size=\"\{size}\" font-weight=\"\{weight}\">\{xml_escape(fit_text(line, max_chars))}</text>",
    )
  }

  // Notes.
  let nx = 16.0
  let ny = 244.0
  let notes : Array[String] = [
    "NOTES:", "Orthographic views exported from the STEP model.", "Model and sheet units: mm.  Sheet: A3.  Not to scale.",
  ]
  match settings {
    Some(st) => {
      let orient = st.get("orientation").unwrap_or("")
      if orient != "" {
        notes.push("Print orientation: \{orient}.")
      }
      let layer = st.get("layer_height_mm").unwrap_or("")
      let infill = st.get("infill_percent").unwrap_or("")
      if layer != "" || infill != "" {
        let l_s = if layer != "" { layer } else { "-" }
        let i_s = if infill != "" { infill } else { "-" }
        notes.push("Layer height: \{l_s} mm.  Infill: \{i_s}%.")
      }
      let extra_notes = st.get("notes").unwrap_or("")
      if extra_notes != "" {
        notes.push(extra_notes)
      }
    }
    None => ()
  }
  match parameters.get("tolerance_mm") {
    Some(v) =>
      notes.push(
        "Modeled print-in-place gear clearance (tolerance_mm): \{v} mm; baked into nominal geometry, not GD&T.",
      )
    None => ()
  }
  match dimensions {
    Some(dim) => {
      notes.push(
        "Nominal dimensions: \{fmt_fixed3(dim.width_mm)} x \{fmt_fixed3(dim.depth_mm)} x \{fmt_fixed3(dim.height_mm)} mm.",
      )
      if !dim.holes.is_empty() {
        let diams = dim.holes.map(fn(h) { "Ø" + fmt_fixed3(h.diameter_mm) })
        notes.push("Hole diameters (top view): \{diams.join(", ")}.")
      }
      notes.push(
        "Dimensions are nominal; GD&T tolerances remain with the CAD engine.",
      )
    }
    None => ()
  }
  for idx in 0..<notes.length() {
    let weight = if idx == 0 { "bold" } else { "normal" }
    let y = ny + 5.0 + idx.to_double() * 5.0
    out.push(
      "<text x=\"\{nx}\" y=\"\{y}\" font-family=\"Helvetica, Arial, sans-serif\" font-size=\"3.2\" font-weight=\"\{weight}\">\{xml_escape(notes[idx])}</text>",
    )
  }
  out.push(
    "<text x=\"\{SHEET_W - MARGIN - 2.0}\" y=\"\{SHEET_H - MARGIN - 2.0}\" text-anchor=\"end\" font-family=\"Helvetica, Arial, sans-serif\" font-size=\"2.6\" fill=\"#555555\">gmlewis/cad</text>",
  )
  out.push("</svg>")
  out.join("\n") + "\n"
}

///|
async fn write_pdf(svg_path : String, pdf_path : String) -> Bool {
  match find_executable("vectorcraft-cli") {
    Some(vc) => {
      let (code, _out, _err) = @process.collect_output(vc, [
        "run", "--in", svg_path, "--export", pdf_path,
      ]) catch {
        _ => (1, "", "")
      }
      if code == 0 && is_regular_file(pdf_path) {
        return true
      }
    }
    None => ()
  }
  match find_executable("inkscape") {
    Some(inc) => {
      let (code, _out, _err) = @process.collect_output(inc, [
        "--export-filename=" + pdf_path,
        svg_path,
      ]) catch {
        _ => return false
      }
      code == 0 && is_regular_file(pdf_path)
    }
    None => false
  }
}

///|
struct SheetRow {
  sheet : Int32
  link : String
  numbers : Array[String]
  settings : Map[String, String]?
  dimensions : SheetDimensions
  svg_name : String
  svg_stem : String
  has_pdf : Bool
  dxf_names : Array[(String, String)]
}

///|
async fn main {
  let args = @env.args()
  let mut package_dir = ""
  let mut out_opt = ""
  let mut draw_all = false
  let link_filter : Array[String] = []
  let mut i = 1
  while i < args.length() {
    let arg = args[i]
    i += 1
    if arg == "-h" || arg == "--help" {
      usage()
      return
    } else if arg == "--out" && i < args.length() {
      out_opt = args[i]
      i += 1
    } else if arg == "--all" {
      draw_all = true
    } else if arg == "--link" && i < args.length() {
      link_filter.push(args[i])
      i += 1
    } else if arg.has_prefix("-") {
      eprintln("Error: unknown option: \{arg}")
      @env.exit(2)
      return
    } else if package_dir == "" {
      package_dir = arg
    } else {
      eprintln("Error: unexpected argument: \{arg}")
      @env.exit(2)
      return
    }
  }
  if package_dir == "" {
    usage()
    @env.exit(2)
    return
  }

  let parts_dir = package_dir + "/bundle/parts"
  if !is_directory(parts_dir) {
    eprintln("Error: no bundle/parts directory in \{package_dir}")
    @env.exit(1)
    return
  }

  let solidcraft = match find_executable("solidcraft-cli") {
    Some(bin) => bin
    None => {
      eprintln(
        "Error: solidcraft-cli is not on PATH. It is required for DXF export.",
      )
      @env.exit(1)
      return
    }
  }

  let out_dir = if out_opt != "" { out_opt } else { package_dir + "/drawings" }
  @fs.mkdir(out_dir, recursive=true, allow_exist=true) catch {
    err => {
      eprintln("Error: cannot create output directory \{out_dir}: \{err}")
      @env.exit(1)
      return
    }
  }

  let parameters = read_parameters(package_dir)
  let bom : Map[String, Map[String, String]] = Map([])
  for row in read_csv(package_dir + "/bom.csv") {
    match row.get("part_number") {
      Some(pn) => bom.set(pn, row)
      None => ()
    }
  }
  let print_list : Map[String, Map[String, String]] = Map([])
  for row in read_csv(package_dir + "/print-list.csv") {
    match row.get("part_number") {
      Some(pn) => print_list.set(pn, row)
      None => ()
    }
  }
  let links : Map[String, Map[String, String]] = Map([])
  for row in read_csv(package_dir + "/link-parts.csv") {
    match row.get("link") {
      Some(l) => links.set(l, row)
      None => ()
    }
  }

  let entries = @fs.readdir(parts_dir, sort=true) catch { _ => [] }
  let step_files : Array[String] = []
  for name in entries {
    if name.has_suffix(".step") {
      step_files.push(parts_dir + "/" + name)
    }
  }

  let rows : Array[SheetRow] = []
  let mut sheet_index = 0
  for step in step_files {
    let link = path_stem(step)
    if !link_filter.is_empty() && !link_filter.contains(link) {
      continue
    }
    let link_row = links.get(link)
    let fabricated = match link_row {
      Some(r) => r.get("fabricated") == Some("true")
      None => false
    }
    if !fabricated && !draw_all {
      continue
    }
    let part_numbers : Array[String] = []
    match link_row {
      Some(r) =>
        match r.get("part_numbers") {
          Some(raw) =>
            for piece in raw.split(";") {
              let v = piece.trim().to_owned()
              if v != "" {
                part_numbers.push(v)
              }
            }
          None => ()
        }
      None => ()
    }
    if part_numbers.is_empty() && bom.contains(link) {
      part_numbers.push(link)
    }
    let part_rows : Array[Map[String, String]] = []
    for pn in part_numbers {
      match bom.get(pn) {
        Some(r) => part_rows.push(r)
        None => ()
      }
    }
    let mut settings : Map[String, String]? = None
    for pn in part_numbers {
      match print_list.get(pn) {
        Some(st) => {
          settings = Some(st)
          break
        }
        None => ()
      }
    }

    let views : Map[String, Array[Array[(Double, Double)]]] = Map([])
    let circles : Map[String, Array[(Double, Double, Double)]] = Map([])
    let mut bbox_extents = (0.0, 0.0, 0.0)
    let dxf_names : Array[(String, String)] = []
    let mut failed_msg = ""
    let tmpdir = @fs.tmpdir(prefix="make-drawings-dxf-") catch {
      err => {
        eprintln("  skip \{link}: \{err}")
        continue
      }
    }
    let work_res : Result[Unit, Error] = try {
      let (center, extents) = measure_bbox(step, solidcraft)
      bbox_extents = extents
      let dxf_paths = export_dxf_views(step, tmpdir, center, solidcraft)
      let dxf_dir = out_dir + "/dxf"
      @fs.mkdir(dxf_dir, recursive=true, allow_exist=true) catch {
        err => fail("cannot create dxf dir: \{err}")
      }
      for item in dxf_paths {
        let (view, path) = item
        let name = "\{link}-\{view}.dxf"
        let raw_bytes = @fs.read_file(path) catch {
          err => fail("cannot read dxf \{path}: \{err}")
        }
        let dxf_text = raw_bytes.text() catch {
          err => fail("cannot decode dxf \{path}: \{err}")
        }
        views.set(view, parse_dxf_text(dxf_text))
        circles.set(view, parse_dxf_circles(dxf_text))
        @fs.write_file(
          dxf_dir + "/" + name,
          raw_bytes.binary(),
          create_mode=CreateOrTruncate,
        ) catch {
          err => fail("cannot copy dxf \{name}: \{err}")
        }
        dxf_names.push((view, name))
      }
      Ok(())
    } catch {
      err => Err(err)
    }
    @fs.rmdir(tmpdir, recursive=true, allow_missing=true) catch {
      _ => ()
    }
    match work_res {
      Err(err) => failed_msg = err.to_string()
      Ok(_) => ()
    }
    if failed_msg != "" {
      eprintln("  skip \{link}: \{failed_msg}")
      continue
    }

    let mut has_any_edges = false
    views.each(fn(_k, v) { if !v.is_empty() { has_any_edges = true } })
    if !has_any_edges {
      eprintln("  skip \{link}: no drawable edges")
      continue
    }

    let sheet_dimensions : SheetDimensions = {
      width_mm: bbox_extents.0,
      depth_mm: bbox_extents.1,
      height_mm: bbox_extents.2,
      holes: holes_from_circles(
        circles.get("top").unwrap_or([]),
        views.get("top").unwrap_or([]),
      ),
    }

    sheet_index += 1
    let svg_text = sheet_svg(
      link,
      sheet_index,
      part_rows,
      settings,
      views,
      dimensions=Some(sheet_dimensions),
      parameters~,
    )
    let svg_name = link + ".svg"
    let svg_path = out_dir + "/" + svg_name
    @fs.write_file(svg_path, svg_text, create_mode=CreateOrTruncate) catch {
      err => {
        eprintln("  skip \{link}: cannot write \{svg_path}: \{err}")
        continue
      }
    }
    let pdf_path = out_dir + "/" + link + ".pdf"
    let has_pdf = write_pdf(svg_path, pdf_path)
    rows.push({
      sheet: sheet_index,
      link,
      numbers: part_numbers,
      settings,
      dimensions: sheet_dimensions,
      svg_name,
      svg_stem: link,
      has_pdf,
      dxf_names,
    })
    println("  [\{pad2(sheet_index)}] \{link}")
  }

  let index : Array[String] = [
    "# Drawings",
    "",
    "Generated from `\{package_dir}`.",
    "",
    "| Sheet | Link | Parts | Process | SVG | PDF | DXF |",
    "| --- | --- | --- | --- | --- | --- | --- |",
  ]
  for row in rows {
    let pdf_link = if row.has_pdf { "[PDF](\{row.svg_stem}.pdf)" } else { "-" }
    let dxf_links_arr = row.dxf_names.map(fn(item) {
      "[\{item.0}](dxf/\{item.1})"
    })
    let dxf_links = if dxf_links_arr.is_empty() {
      "-"
    } else {
      dxf_links_arr.join(" ")
    }
    let process = match row.settings {
      Some(st) => st.get("process").unwrap_or("")
      None => ""
    }
    let proc_col = if process != "" { process } else { "-" }
    let parts_col = if row.numbers.is_empty() {
      "-"
    } else {
      row.numbers.join(", ")
    }
    index.push(
      "| \{pad2(row.sheet)} | `\{row.link}` | \{parts_col} | \{proc_col} | [SVG](\{row.svg_name}) | \{pdf_link} | \{dxf_links} |",
    )
  }
  if rows.is_empty() {
    index.push("| - | - | - | - | - | - | no fabricated links |")
  }
  index.push("")
  index.push(
    "Orthographic views are exported from the STEP model; sheets are A3, units mm, not to scale.  Nominal overall dimensions, top-view hole callouts, and component parameters such as modeled print-in-place clearances are in `dimensions.json`; GD&T tolerances remain with the CAD engine.  The four DXF views for each sheet are in `dxf/`.",
  )
  @fs.write_file(
    out_dir + "/index.md",
    index.join("\n") + "\n",
    create_mode=CreateOrTruncate,
  ) catch {
    err => {
      eprintln("Error: cannot write index.md: \{err}")
      @env.exit(1)
      return
    }
  }
  @fs.write_file(
    out_dir + "/dimensions.json",
    dimensions_json(rows, parameters~),
    create_mode=CreateOrTruncate,
  ) catch {
    err => {
      eprintln("Error: cannot write dimensions.json: \{err}")
      @env.exit(1)
      return
    }
  }
  println("Wrote \{rows.length()} drawing sheet(s) to \{out_dir}")
  let has_vc = find_executable("vectorcraft-cli") is Some(_)
  let has_inc = find_executable("inkscape") is Some(_)
  if !has_vc && !has_inc {
    println(
      "Note: neither vectorcraft-cli nor Inkscape was found; SVG sheets were kept, PDFs skipped.",
    )
  }
}

///|
/// One circular hole feature measured from a top-view DXF export.
struct HoleCallout {
  diameter_mm : Double
  x_mm : Double
  y_mm : Double
}

///|
/// Nominal overall extents and hole callouts for one drawing sheet.
struct SheetDimensions {
  width_mm : Double
  depth_mm : Double
  height_mm : Double
  holes : Array[HoleCallout]
}

///|
/// Bounding box of a set of DXF polylines, or `None` when there are none.
fn polylines_bounds(
  polylines : Array[Array[(Double, Double)]],
) -> (Double, Double, Double, Double)? {
  let mut has_any = false
  let mut min_x = 0.0
  let mut max_x = 0.0
  let mut min_y = 0.0
  let mut max_y = 0.0
  for line in polylines {
    for pt in line {
      let (x, y) = pt
      if !has_any {
        min_x = x
        max_x = x
        min_y = y
        max_y = y
        has_any = true
      } else {
        if x < min_x {
          min_x = x
        }
        if x > max_x {
          max_x = x
        }
        if y < min_y {
          min_y = y
        }
        if y > max_y {
          max_y = y
        }
      }
    }
  }
  if has_any {
    Some((min_x, min_y, max_x, max_y))
  } else {
    None
  }
}

///|
/// Map one model point into the same fitted box `fit_polylines` uses.
fn fit_view_point(
  x : Double,
  y : Double,
  bounds : (Double, Double, Double, Double),
  box : (Double, Double, Double, Double),
  padding : Double,
) -> (Double, Double) {
  let (min_x, min_y, max_x, max_y) = bounds
  let width = max_x - min_x
  let height = max_y - min_y
  let (x0, y0, w, h) = box
  let usable_w = if w - 2.0 * padding > 1.0 { w - 2.0 * padding } else { 1.0 }
  let usable_h = if h - 2.0 * padding > 1.0 { h - 2.0 * padding } else { 1.0 }
  let safe_w = if width > 1.0e-6 { width } else { 1.0e-6 }
  let safe_h = if height > 1.0e-6 { height } else { 1.0e-6 }
  let sx = usable_w / safe_w
  let sy = usable_h / safe_h
  let scale = if sx < sy { sx } else { sy }
  let off_x = x0 + (w - width * scale) / 2.0
  let off_y = y0 + (h - height * scale) / 2.0
  (off_x + (x - min_x) * scale, off_y + (max_y - y) * scale)
}

///|
/// Parse CIRCLE entities from a DXF document as `(cx, cy, radius)`.
fn parse_dxf_circles(text : String) -> Array[(Double, Double, Double)] {
  let lines : Array[String] = []
  for raw in text.split("\n") {
    let s = raw.to_owned()
    let cleaned = if s.has_suffix("\r") {
      s.unsafe_substring(start=0, end=s.length() - 1)
    } else {
      s
    }
    lines.push(cleaned)
  }
  let pairs : Array[(String, String)] = []
  let mut i = 0
  while i + 1 < lines.length() {
    pairs.push((lines[i].trim().to_owned(), lines[i + 1].trim().to_owned()))
    i += 2
  }
  let circles : Array[(Double, Double, Double)] = []
  let mut idx = 0
  while idx < pairs.length() {
    let (code, value) = pairs[idx]
    if code == "0" {
      let entity_type = value
      idx += 1
      let data : Array[(String, String)] = []
      while idx < pairs.length() && pairs[idx].0 != "0" {
        data.push(pairs[idx])
        idx += 1
      }
      if entity_type == "CIRCLE" {
        match
          (
            parse_number(dxf_code_value(data, "10")),
            parse_number(dxf_code_value(data, "20")),
            parse_number(dxf_code_value(data, "40")),
          ) {
          (Some(cx), Some(cy), Some(radius)) =>
            if radius > 0.0 {
              circles.push((cx, cy, radius))
            }
          _ => ()
        }
      }
    } else {
      idx += 1
    }
  }
  circles
}

///|
/// Top-view circular features that are holes: circles strictly inside the view
/// bounds, so the part's outer circular silhouette is not reported as a bore.
fn holes_from_circles(
  circles : Array[(Double, Double, Double)],
  polylines : Array[Array[(Double, Double)]],
) -> Array[HoleCallout] {
  let bounds = match polylines_bounds(polylines) {
    Some(b) => b
    None => return []
  }
  let (min_x, min_y, max_x, max_y) = bounds
  let view_w = max_x - min_x
  let view_h = max_y - min_y
  let min_extent = if view_w < view_h { view_w } else { view_h }
  let holes : Array[HoleCallout] = []
  for c in circles {
    let (cx, cy, radius) = c
    if radius <= 0.0 {
      continue
    }
    let diameter = 2.0 * radius
    if min_extent > 0.0 && diameter >= 0.98 * min_extent {
      continue
    }
    let mut duplicate = false
    for h in holes {
      if (h.x_mm - cx).abs() < 0.5 &&
        (h.y_mm - cy).abs() < 0.5 &&
        (h.diameter_mm - diameter).abs() < 0.2 {
        duplicate = true
        break
      }
    }
    if !duplicate {
      holes.push({ diameter_mm: diameter, x_mm: cx, y_mm: cy, })
    }
  }
  holes.sort_by(fn(a, b) {
    if a.diameter_mm > b.diameter_mm {
      -1
    } else if a.diameter_mm < b.diameter_mm {
      1
    } else if a.x_mm < b.x_mm {
      -1
    } else if a.x_mm > b.x_mm {
      1
    } else if a.y_mm < b.y_mm {
      -1
    } else if a.y_mm > b.y_mm {
      1
    } else {
      0
    }
  })
  holes
}

///|
/// The package-level `dimensions.json` document, schema-tagged first.
fn dimensions_json(
  rows : Array[SheetRow],
  parameters~ : Map[String, String] = Map([]),
) -> String {
  let sb = StringBuilder()
  sb.write_string("{\n")
  sb.write_string("  \"schema\": \"gmlewis/cad/dimensions@1\",\n")
  sb.write_string("  \"units\": \"mm\",\n")
  sb.write_string(
    "  \"note\": \"Nominal overall extents and top-view circular hole callouts measured from the STEP model, including modeled print-in-place clearances baked into nominal geometry; GD&T tolerances remain with the CAD engine.\",\n",
  )
  if !parameters.is_empty() {
    let keys : Array[String] = []
    parameters.each(fn(k, _) { keys.push(k) })
    keys.sort()
    sb.write_string("  \"parameters\": {\n")
    for idx in 0..<keys.length() {
      let k = keys[idx]
      let v = parameters.get(k).unwrap_or("")
      sb.write_string("    \"\{json_escape(k)}\": \"\{json_escape(v)}\"")
      if idx + 1 < keys.length() {
        sb.write_string(",")
      }
      sb.write_string("\n")
    }
    sb.write_string("  },\n")
  }
  sb.write_string("  \"sheets\": [")
  if rows.is_empty() {
    sb.write_string("]\n}\n")
    return sb.to_string()
  }
  sb.write_string("\n")
  for i in 0..<rows.length() {
    let row = rows[i]
    let d = row.dimensions
    sb.write_string("    {\n")
    sb.write_string("      \"link\": \"\{json_escape(row.link)}\",\n")
    sb.write_string("      \"sheet\": \{row.sheet},\n")
    sb.write_string(
      "      \"overall_mm\": {\"x\": \{fmt_fixed3(d.width_mm)}, \"y\": \{fmt_fixed3(d.depth_mm)}, \"z\": \{fmt_fixed3(d.height_mm)}},\n",
    )
    sb.write_string("      \"holes\": [")
    if !d.holes.is_empty() {
      sb.write_string("\n")
      for j in 0..<d.holes.length() {
        let h = d.holes[j]
        sb.write_string(
          "        {\"diameter_mm\": \{fmt_fixed3(h.diameter_mm)}, \"center_mm\": [\{fmt_fixed3(h.x_mm)}, \{fmt_fixed3(h.y_mm)}]}",
        )
        if j + 1 < d.holes.length() {
          sb.write_string(",")
        }
        sb.write_string("\n")
      }
      sb.write_string("      ")
    }
    sb.write_string("]\n")
    sb.write_string("    }")
    if i + 1 < rows.length() {
      sb.write_string(",")
    }
    sb.write_string("\n")
  }
  sb.write_string("  ]\n}\n")
  sb.to_string()
}
