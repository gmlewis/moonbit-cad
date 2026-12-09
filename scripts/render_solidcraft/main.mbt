///|
/// Render a STEP file to a four-view *shaded* PNG preview with SolidCraft.
///
/// Uses `solidcraft-cli snapshot` for each view (headless, no GUI needed) and
/// VectorCraft or Inkscape to composite the four shaded images into one 2x2
/// sheet. If neither SVG exporter is available, the isometric view alone is
/// written.
///
/// Usage:
///   moon run scripts/render_solidcraft -- model.step preview.png [--width 512] [--height 512]

///|
const DEFAULT_CELL_W : Int32 = 512

///|
const DEFAULT_CELL_H : Int32 = 512

///|
const SNAPSHOT_TIMEOUT_MS : Int32 = 600000

///|
fn usage() -> Unit {
  println(
    "Usage: render_solidcraft [--width N] [--height N] <model.step> <preview.png>",
  )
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
fn parent_dir(path : String) -> String {
  let mut last_slash = -1
  let mut i = 0
  for ch in path {
    if ch == '/' {
      last_slash = i
    }
    i += 1
  }
  if last_slash < 0 {
    "."
  } else if last_slash == 0 {
    "/"
  } else {
    path.unsafe_substring(start=0, end=last_slash)
  }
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
async fn find_executable(names : Array[String]) -> String? {
  let home = @env.get_env_vars().get("HOME").unwrap_or("")
  for name in names {
    if home != "" {
      let cand = home + "/tools/bin/" + name
      if is_regular_file(cand) && (@fs.can_execute(cand) catch { _ => false }) {
        return Some(cand)
      }
    }
    let (code, stdout) = @process.collect_stdout("which", [name]) catch {
      _ => continue
    }
    if code == 0 {
      let found = (stdout.text() catch { _ => "" }).trim().to_owned()
      if found != "" {
        return Some(found)
      }
    }
  }
  None
}

///|
async fn find_solidcraft() -> String? {
  find_executable(["solidcraft-cli", "SolidCraft"])
}

///|
async fn find_svg_exporter() -> (String, String)? {
  match find_executable(["vectorcraft-cli"]) {
    Some(vc) => Some(("vectorcraft", vc))
    None =>
      match find_executable(["inkscape"]) {
        Some(inc) => Some(("inkscape", inc))
        None => None
      }
  }
}

///|
async fn export_svg(svg_path : String, out_path : String) -> Bool {
  let exporter = match find_svg_exporter() {
    Some(e) => e
    None => return false
  }
  let (kind, exe) = exporter
  let args = if kind == "vectorcraft" {
    ["run", "--in", svg_path, "--export", out_path]
  } else {
    ["--export-filename=" + out_path, svg_path]
  }
  let (code, _out, _err) = @process.collect_output(exe, args) catch {
    _ => return false
  }
  code == 0 && is_regular_file(out_path)
}

///|
async fn render_solidcraft_view(
  solidcraft_bin : String,
  step_path : String,
  png_path : String,
  view : String,
  cell_w : Int32,
  cell_h : Int32,
) -> Bool {
  let args = [
    "snapshot",
    "--in",
    step_path,
    "--out",
    png_path,
    "--view",
    view,
    "--no-grid",
    "--no-axes",
    "--width",
    cell_w.to_string(),
    "--height",
    cell_h.to_string(),
  ]
  let res = @async.with_timeout_opt(SNAPSHOT_TIMEOUT_MS, async fn() {
    @process.collect_output(solidcraft_bin, args)
  }) catch {
    err => {
      println("      SolidCraft view failed: \{err}")
      return false
    }
  }
  match res {
    Some((code, _out, _err)) => code == 0 && is_regular_file(png_path)
    None => {
      println("      SolidCraft view failed: timed out")
      false
    }
  }
}

///|
fn svg_composite(
  views : Map[String, String],
  labels : Map[String, String],
  cell_w : Int32,
  cell_h : Int32,
) -> String {
  let canvas_w = 2 * cell_w
  let canvas_h = 2 * cell_h
  let cells : Array[(String, Int32, Int32)] = [
    ("iso", 0, 0),
    ("top", cell_w, 0),
    ("front", 0, cell_h),
    ("right", cell_w, cell_h),
  ]
  let parts : Array[String] = [
    "<svg width=\"\{canvas_w}\" height=\"\{canvas_h}\" viewBox=\"0 0 \{canvas_w} \{canvas_h}\" xmlns=\"http://www.w3.org/2000/svg\" xmlns:xlink=\"http://www.w3.org/1999/xlink\">",
    "<rect width=\"\{canvas_w}\" height=\"\{canvas_h}\" fill=\"#ffffff\"/>",
  ]
  for cell in cells {
    let (key, x, y) = cell
    match views.get(key) {
      Some(path) =>
        parts.push(
          "<image x=\"\{x}\" y=\"\{y}\" width=\"\{cell_w}\" height=\"\{cell_h}\" xlink:href=\"\{xml_escape(path)}\"/>",
        )
      None => ()
    }
  }
  parts.push(
    "<line x1=\"\{cell_w}\" y1=\"0\" x2=\"\{cell_w}\" y2=\"\{canvas_h}\" stroke=\"#eeeeee\" stroke-width=\"2\"/>",
  )
  parts.push(
    "<line x1=\"0\" y1=\"\{cell_h}\" x2=\"\{canvas_w}\" y2=\"\{cell_h}\" stroke=\"#eeeeee\" stroke-width=\"2\"/>",
  )
  parts.push(
    "<rect x=\"0\" y=\"0\" width=\"\{canvas_w}\" height=\"\{canvas_h}\" fill=\"none\" stroke=\"#cccccc\" stroke-width=\"4\"/>",
  )
  for cell in cells {
    let (key, x, y) = cell
    match labels.get(key) {
      Some(label) => {
        parts.push("<g transform=\"translate(\{x + 10}, \{y + 10})\">")
        parts.push(
          "<rect width=\"130\" height=\"30\" rx=\"4\" fill=\"white\" fill-opacity=\"0.8\"/>",
        )
        parts.push(
          "<text x=\"65\" y=\"21\" font-family=\"sans-serif\" font-size=\"16\" font-weight=\"bold\" fill=\"#333333\" text-anchor=\"middle\">\{xml_escape(label)}</text>",
        )
        parts.push("</g>")
      }
      None => ()
    }
  }
  parts.push(
    "<text x=\"\{canvas_w - 10}\" y=\"\{canvas_h - 10}\" font-family=\"sans-serif\" font-size=\"12\" fill=\"#bbbbbb\" text-anchor=\"end\">gmlewis/cad</text>",
  )
  parts.push("</svg>")
  parts.join("\n")
}

///|
async fn composite_views(
  views : Map[String, String],
  output_png : String,
  labels : Map[String, String],
  cell_w : Int32,
  cell_h : Int32,
  tmpdir : String,
) -> Bool {
  match find_svg_exporter() {
    None => return false
    Some(_) => ()
  }
  let svg_text = svg_composite(views, labels, cell_w, cell_h)
  let tmp_svg_path = tmpdir + "/composite.svg"
  @fs.write_file(tmp_svg_path, svg_text, create_mode=CreateOrTruncate) catch {
    err => {
      println("      Compositing failed: \{err}")
      return false
    }
  }
  let ok = export_svg(tmp_svg_path, output_png)
  @fs.remove(tmp_svg_path, allow_missing=true) catch {
    _ => ()
  }
  ok
}

///|
async fn copy_iso_fallback(
  views : Map[String, String],
  output_png : String,
) -> Unit {
  match views.get("iso") {
    Some(iso) => {
      let data = @fs.read_file(iso) catch { _ => return }
      @fs.write_file(output_png, data.binary(), create_mode=CreateOrTruncate) catch {
        _ => ()
      }
    }
    None => ()
  }
}

///|
async fn main {
  let args = @env.args()
  let mut width = DEFAULT_CELL_W
  let mut height = DEFAULT_CELL_H
  let positional : Array[String] = []
  let mut i = 1
  while i < args.length() {
    let arg = args[i]
    i += 1
    if arg == "-h" || arg == "--help" {
      usage()
      return
    } else if arg == "--width" && i < args.length() {
      let parsed = @string.parse_int(args[i]) catch {
        _ => {
          eprintln("Error: invalid --width value: \{args[i]}")
          @env.exit(2)
          return
        }
      }
      width = parsed
      i += 1
    } else if arg == "--height" && i < args.length() {
      let parsed = @string.parse_int(args[i]) catch {
        _ => {
          eprintln("Error: invalid --height value: \{args[i]}")
          @env.exit(2)
          return
        }
      }
      height = parsed
      i += 1
    } else if arg.has_prefix("-") {
      eprintln("Error: unknown option: \{arg}")
      @env.exit(2)
      return
    } else {
      positional.push(arg)
    }
  }
  if positional.length() != 2 {
    usage()
    @env.exit(2)
    return
  }

  let step_path = positional[0]
  let out_path = positional[1]

  if !is_regular_file(step_path) {
    eprintln("Error: STEP file not found: \{step_path}")
    @env.exit(1)
    return
  }

  let out_parent = parent_dir(out_path)
  if !is_directory(out_parent) {
    eprintln("Error: output directory does not exist: \{out_parent}")
    @env.exit(1)
    return
  }

  let solidcraft = match find_solidcraft() {
    Some(bin) => bin
    None => {
      eprintln(
        "Error: solidcraft-cli is not on PATH. Install SolidCraft to render shaded previews.",
      )
      @env.exit(1)
      return
    }
  }

  let tmpdir = @fs.tmpdir(prefix="render-solidcraft-") catch {
    err => {
      eprintln("Error: could not create temp directory: \{err}")
      @env.exit(1)
      return
    }
  }

  let view_names = ["iso", "top", "front", "right"]
  let labels : Map[String, String] = Map([
    ("iso", "ISOMETRIC"),
    ("top", "TOP (XY)"),
    ("front", "FRONT (XZ)"),
    ("right", "RIGHT (YZ)"),
  ])

  let views : Map[String, String] = Map([])
  for view in view_names {
    let png_path = tmpdir + "/" + view + ".png"
    if !render_solidcraft_view(
        solidcraft, step_path, png_path, view, width, height,
      ) {
      eprintln("Error: failed to render the \{view} view.")
      @fs.rmdir(tmpdir, recursive=true, allow_missing=true) catch {
        _ => ()
      }
      @env.exit(1)
      return
    }
    views.set(view, png_path)
  }

  if composite_views(views, out_path, labels, width, height, tmpdir) {
    @fs.rmdir(tmpdir, recursive=true, allow_missing=true) catch {
      _ => ()
    }
    return
  }

  copy_iso_fallback(views, out_path)
  eprintln(
    "Note: compositing failed; wrote the isometric view only (install Inkscape for the four-view sheet).",
  )
  @fs.rmdir(tmpdir, recursive=true, allow_missing=true) catch {
    _ => ()
  }
}
