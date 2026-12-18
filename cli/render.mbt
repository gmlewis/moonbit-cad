///|
/// Four-view PNG preview rendering for the `gmlewis/cad/cli` runtime.
///
/// Prefers SolidCraft's headless `snapshot` + VectorCraft/Inkscape compositor
/// and falls back to OCCT (`DRAWEXE`) + `sips`/ImageMagick.

///|
const RENDER_CELL_W : Int32 = 512

///|
const RENDER_CELL_H : Int32 = 512

///|
const SNAPSHOT_TIMEOUT_MS : Int32 = 600000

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
  match run_capture_opt(exe, args) {
    Some((code, _out, _err)) => code == 0 && is_regular_file(out_path)
    None => false
  }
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
    _ => return false
  }
  match res {
    Some((code, _out, _err)) => code == 0 && is_regular_file(png_path)
    None => false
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
    _ => return false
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
async fn ppm_to_png(ppm_path : String, png_path : String) -> Bool {
  match find_executable(["sips"]) {
    Some(sips) => {
      let ok = match
        run_capture_opt(sips, [
          "-s", "format", "png", ppm_path, "--out", png_path,
        ]) {
        Some((code, _, _)) => code == 0 && is_regular_file(png_path)
        None => false
      }
      if ok {
        return true
      }
    }
    None => ()
  }
  match find_executable(["magick", "convert"]) {
    Some(conv) =>
      match run_capture_opt(conv, [ppm_path, png_path]) {
        Some((code, _, _)) => code == 0 && is_regular_file(png_path)
        None => false
      }
    None => false
  }
}

///|
async fn render_occt_view(
  occt_bin : String,
  step_path : String,
  ppm_path : String,
  view_cmd : String,
  cell_w : Int32,
  cell_h : Int32,
) -> Bool {
  let abs_step = absolute_path(step_path)
  let abs_ppm = absolute_path(ppm_path)
  let draw_commands = "\npload ALL\nvinit V -width " +
    cell_w.to_string() +
    " -height " +
    cell_h.to_string() +
    "\nvbackground -color WHITE\nReadStep D {\{abs_step}}\nXDisplay D\nvsetdispmode 1\n" +
    view_cmd +
    "\nvfit\nvlight clear\nvlight add directional -dir -1 -1 -1 -color WHITE\nvlight add ambient -color WHITE\nvfit\nvdump {\{abs_ppm}}\nvclose ALL\nexit\n"
  let (r_in, w_in) = @process.write_to_process() catch { _ => return false }
  w_in.write(draw_commands) catch {
    _ => ()
  }
  w_in.close()
  let _code = @process.run(
    occt_bin,
    [],
    extra_env=Map([("TK_SILENCE_DEPRECATION", "1")]),
    stdin=r_in,
  ) catch {
    _ => return false
  }
  is_regular_file(abs_ppm)
}

///|
fn render_labels() -> Map[String, String] {
  Map([
    ("iso", "ISOMETRIC"),
    ("top", "TOP (XY)"),
    ("front", "FRONT (XZ)"),
    ("right", "RIGHT (YZ)"),
  ])
}

///|
async fn solidcraft_step_to_png(
  sc : String,
  step_path : String,
  png_path : String,
  width : Int32,
  height : Int32,
) -> Bool {
  let tmpdir = @fs.tmpdir(prefix="cad-render-") catch { _ => return false }
  let labels = render_labels()
  let view_names = ["iso", "top", "front", "right"]
  let views : Map[String, String] = Map([])
  let mut ok = true
  for view in view_names {
    let png = tmpdir + "/" + view + ".png"
    if !render_solidcraft_view(sc, step_path, png, view, width, height) {
      ok = false
      break
    }
    views.set(view, png)
  }
  let mut done = false
  if ok {
    if composite_views(views, png_path, labels, width, height, tmpdir) {
      done = true
    } else {
      copy_iso_fallback(views, png_path)
      if is_regular_file(png_path) {
        eprintln(
          "Note: compositing failed; wrote the isometric view only (install VectorCraft or Inkscape for the four-view sheet).",
        )
        done = true
      }
    }
  }
  @fs.rmdir(tmpdir, recursive=true, allow_missing=true) catch {
    _ => ()
  }
  done
}

///|
async fn occt_step_to_png(
  occt : String,
  step_path : String,
  png_path : String,
  width : Int32,
  height : Int32,
) -> Unit {
  let tmpdir = @fs.tmpdir(prefix="cad-render-occt-") catch {
    err => cli_fail("cannot create temporary directory: \{err}")
  }
  let labels = render_labels()
  let specs : Array[(String, String)] = [
    ("iso", "vviewparams -proj 1 -1 1 -up 0 0 1"),
    ("top", "vtop"),
    ("front", "vfront"),
    ("right", "vleft"),
  ]
  let views : Map[String, String] = Map([])
  for spec in specs {
    let (suffix, cmd) = spec
    let ppm = tmpdir + "/" + suffix + ".ppm"
    let png = tmpdir + "/" + suffix + ".png"
    if !render_occt_view(occt, step_path, ppm, cmd, width, height) {
      @fs.rmdir(tmpdir, recursive=true, allow_missing=true) catch {
        _ => ()
      }
      cli_fail("failed to render the \{suffix} view.")
    }
    if !ppm_to_png(ppm, png) {
      @fs.rmdir(tmpdir, recursive=true, allow_missing=true) catch {
        _ => ()
      }
      cli_fail(
        "could not convert the OCCT PPM preview to PNG (install sips or ImageMagick).",
      )
    }
    @fs.remove(ppm, allow_missing=true) catch {
      _ => ()
    }
    views.set(suffix, png)
  }
  if composite_views(views, png_path, labels, width, height, tmpdir) {
    @fs.rmdir(tmpdir, recursive=true, allow_missing=true) catch {
      _ => ()
    }
    return
  }
  copy_iso_fallback(views, png_path)
  @fs.rmdir(tmpdir, recursive=true, allow_missing=true) catch {
    _ => ()
  }
  if !is_regular_file(png_path) {
    cli_fail("failed to render \{png_path}")
  }
  eprintln(
    "Note: compositing failed; wrote the isometric view only (install VectorCraft or Inkscape for the four-view sheet).",
  )
}

///|
/// Renders a four-view shaded PNG preview of `step_path` at `png_path`.
async fn step_to_png(
  step_path : String,
  png_path : String,
  width~ : Int32 = RENDER_CELL_W,
  height~ : Int32 = RENDER_CELL_H,
) -> Unit {
  if !is_regular_file(step_path) {
    cli_fail("no STEP file at \{step_path}; cannot render a PNG preview")
  }
  ensure_parent_dir(png_path)
  match find_executable(["solidcraft-cli", "SolidCraft"]) {
    Some(sc) =>
      if solidcraft_step_to_png(sc, step_path, png_path, width, height) {
        return
      }
    None => ()
  }
  match find_executable(["occt-draw", "DRAWEXE", "draw"]) {
    Some(occt) => occt_step_to_png(occt, step_path, png_path, width, height)
    None =>
      cli_fail(
        "neither solidcraft-cli nor occt-draw/DRAWEXE found (checked ~/tools/bin and PATH)",
      )
  }
}
