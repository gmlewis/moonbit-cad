///|
/// Point `solidcraft-cli snapshot` at one body (or a group of bodies) of a STEP
/// file, computing the camera from the body's bounding box.
///
/// Usage:
///   moon run scripts/snap -- <file.step> <name fragment> [--yaw D] [--pitch D]
///                          [--zoom F] [--section x|y|z] [--flip] [--out DIR]
///
/// Every body whose name contains the fragment is framed. Because interior
/// parts sit behind walls, the model is cut open from above through the center
/// of the framed bodies unless `--no-section` is given. `--section x|y|z` cuts
/// through the center on another axis instead; `--flip` keeps the other side.
/// The PNG is written to <out>/<step name>-<fragment>.png (default out:
/// target/) and its path is printed.

///|
fn snap_usage() -> Unit {
  println(
    "usage: moon run scripts/snap -- <file.step> <name fragment> [--yaw D] [--pitch D] [--zoom F] [--section x|y|z] [--flip] [--out DIR]",
  )
  println("")
  println("Frames every body whose name contains the fragment.")
}

///|
/// snap_num reads a JSON number, or zero.
fn snap_num(value : @json.Json?) -> Double {
  match value {
    Some(j) => if j is Number(n, ..) { n } else { 0.0 }
    None => 0.0
  }
}

///|
/// snap_field reads `key` from an optional JSON object.
fn snap_field(value : @json.Json?, key : String) -> @json.Json? {
  match value {
    Some(j) => if j is Object(obj) { obj.get(key) } else { None }
    None => None
  }
}

///|
/// snap_array reads a JSON array, or an empty one.
fn snap_array(value : @json.Json?) -> Array[@json.Json] {
  match value {
    Some(j) => if j is Array(a) { a } else { [] }
    None => []
  }
}

///|
/// snap_text reads a JSON string, or an empty one.
fn snap_text(value : @json.Json?) -> String {
  match value {
    Some(j) => if j is String(s) { s } else { "" }
    None => ""
  }
}

///|
/// snap_axis reads `[x, y, z]` from a JSON array.
fn snap_axis(value : @json.Json?) -> (Double, Double, Double) {
  let a = snap_array(value)

  //
  if a.length() >= 3 {
    (snap_num(Some(a[0])), snap_num(Some(a[1])), snap_num(Some(a[2])))
  } else {
    (0.0, 0.0, 0.0)
  }
}

///|
/// snap_round formats a coordinate with one decimal.
fn snap_round(value : Double) -> String {
  ((value * 10.0).round() / 10.0).to_string()
}

///|
/// snap_camera builds the `--camera` JSON for a bounding box: the camera
/// targets the box center from `yaw`/`pitch` (radians) at a distance that
/// frames the whole box, scaled by `zoom`.
pub fn snap_camera(
  min : (Double, Double, Double),
  max : (Double, Double, Double),
  yaw : Double,
  pitch : Double,
  zoom : Double,
) -> String {
  let (x0, y0, z0) = min
  let (x1, y1, z1) = max
  let diag = ((x1 - x0) * (x1 - x0) +
  (y1 - y0) * (y1 - y0) +
  (z1 - z0) * (z1 - z0)).sqrt()
  let cx = (x0 + x1) / 2.0
  let cy = (y0 + y1) / 2.0
  let cz = (z0 + z1) / 2.0
  let safe_zoom = if zoom > 0.05 { zoom } else { 1.0 }

  //
  let framed = if diag > 1.0 { diag * 1.4 } else { 60.0 }
  // Stay far enough back that small parts are seen with some context.
  let distance = (if framed < 45.0 { 45.0 } else { framed }) / safe_zoom

  //
  "{\"target\":[" +
  snap_round(cx) +
  "," +
  snap_round(cy) +
  "," +
  snap_round(cz) +
  "],\"yaw\":" +
  yaw.to_string() +
  ",\"pitch\":" +
  pitch.to_string() +
  ",\"distance\":" +
  snap_round(distance) +
  "}"
}

///|
/// snap_grow expands a box to include another box; returns the new bounds.
pub fn snap_grow(
  lo : (Double, Double, Double),
  hi : (Double, Double, Double),
  a : (Double, Double, Double),
  b : (Double, Double, Double),
) -> ((Double, Double, Double), (Double, Double, Double)) {
  let (ax, ay, az) = a
  let (bx, by, bz) = b
  let lo2 = (
    if ax < lo.0 {
      ax
    } else {
      lo.0
    },
    if ay < lo.1 {
      ay
    } else {
      lo.1
    },
    if az < lo.2 {
      az
    } else {
      lo.2
    },
  )

  //
  let hi2 = (
    if bx > hi.0 {
      bx
    } else {
      hi.0
    },
    if by > hi.1 {
      by
    } else {
      hi.1
    },
    if bz > hi.2 {
      bz
    } else {
      hi.2
    },
  )
  (lo2, hi2)
}

///|
/// snap_base is the file name of a path without directories or extension.
fn snap_base(path : String) -> String {
  let chars = path.to_array()
  let mut start = 0
  let mut dot = chars.length()
  let mut i = 0
  while i < chars.length() {
    if chars[i] == '/' {
      start = i + 1
      dot = chars.length()
    } else if chars[i] == '.' {
      dot = i
    }
    i += 1
  }
  let mut out = ""
  let mut j = start
  while j < dot && j < chars.length() {
    out = out + chars[j].to_string()
    j += 1
  }

  //
  out
}

///|
/// snap_fails exits with a message, for use after a failed subprocess.
fn snap_fail(message : String) -> Unit {
  println(message)
  @env.exit(2)
}

///|
async fn main {
  let args = @env.args()
  let mut step = ""
  let mut fragment = ""
  let mut yaw = -0.6
  // A steep default view looks down into the box that the default section
  // opens; low angles only see the outside of the nearest wall.
  let mut pitch = 1.2
  let mut zoom = 1.0
  let mut section = ""
  let mut flip = false
  let mut no_section = false
  let mut out_dir = "target"
  let mut i = 1

  //
  // 1. Options.
  while i < args.length() {
    let arg = args[i]
    let takes = arg == "--yaw" ||
      arg == "--pitch" ||
      arg == "--zoom" ||
      arg == "--section" ||
      arg == "--out"
    if arg == "-h" || arg == "--help" {
      snap_usage()
      return
    } else if takes && i + 1 < args.length() {
      let value = args[i + 1]
      if arg == "--yaw" {
        yaw = @string.parse_double(value) catch { _ => yaw }
      } else if arg == "--pitch" {
        pitch = @string.parse_double(value) catch { _ => pitch }
      } else if arg == "--zoom" {
        zoom = @string.parse_double(value) catch { _ => zoom }
      } else if arg == "--section" {
        section = value
      } else {
        out_dir = value
      }
      i += 2
      continue
    } else if arg == "--flip" {
      flip = true
    } else if arg == "--no-section" {
      no_section = true
    } else if step == "" {
      step = arg
    } else if fragment == "" {
      fragment = arg
    } else {
      snap_fail("error: unexpected argument \{arg}")
      return
    }
    i += 1
  }
  if step == "" || fragment == "" {
    snap_usage()
    @env.exit(2)
    return
  }

  //
  // 2. Measure the model with solidcraft-cli.
  let eval_path = "/tmp/cad-snap-eval.json"
  let evaluated = @process.collect_output_merged("solidcraft-cli", [
    "eval", "--in", step, "--json-out", eval_path,
  ]) catch {
    err => {
      println("error: cannot run solidcraft-cli: \{err}")
      @env.exit(2)
      return
    }
  }
  if evaluated.0 != 0 {
    snap_fail("error: solidcraft-cli eval failed:\{evaluated.1.text()}")
    return
  }
  let text = @fs.read_file(eval_path).text() catch {
    _ => {
      snap_fail("error: cannot read \{eval_path}")
      return
    }
  }
  let doc = @json.parse(text) catch {
    err => {
      snap_fail("error: cannot parse \{eval_path}: \{err}")
      return
    }
  }
  let bodies = snap_array(snap_field(Some(doc), "bodies"))

  //
  // 3. Union of the bounding boxes of the matching bodies.
  let mut found = 0
  let mut lo = (1.0e9, 1.0e9, 1.0e9)
  let mut hi = (-1.0e9, -1.0e9, -1.0e9)
  for body in bodies {
    let name = snap_text(snap_field(Some(body), "name"))
    if !name.contains(fragment) {
      continue
    }

    //
    found += 1
    let a = snap_axis(snap_field(snap_field(Some(body), "bbox"), "min"))
    let b = snap_axis(snap_field(snap_field(Some(body), "bbox"), "max"))
    let grown = snap_grow(lo, hi, a, b)
    lo = grown.0
    hi = grown.1
  }
  if found == 0 {
    snap_fail("error: no body name contains '\{fragment}'")
    return
  }
  @fs.mkdir(out_dir, recursive=true, allow_exist=true)

  //
  // 4. Camera and cut.
  let png = out_dir +
    "/" +
    snap_base(step) +
    "-" +
    fragment.replace(old="/", new="_") +
    ".png"
  let mut command = [
    "snapshot",
    "--in",
    step,
    "--out",
    png,
    "--camera",
    snap_camera(lo, hi, yaw, pitch, zoom),
    "--no-grid",
    "--no-axes",
    "--width",
    "1200",
    "--height",
    "900",
  ]

  //
  if section != "" {
    let center = match section {
      "x" => (lo.0 + hi.0) / 2.0
      "y" => (lo.1 + hi.1) / 2.0
      "z" => (lo.2 + hi.2) / 2.0
      _ => {
        snap_fail("error: --section must be x, y, or z")
        return
      }
    }
    let suffix = if flip { ",flip" } else { "" }
    let cut = section + "=" + snap_round(center) + suffix
    command = [..command, "--section", cut]
  } else if !no_section {
    // Interior parts sit behind walls, so by default the model is cut open
    // from above through the center of the framed bodies: everything higher
    // than the target is removed and the camera looks down into it. Without
    // `flip` the cut keeps the lower side, which is what a camera above
    // needs; pass `--section z --flip` to look up from below instead.
    let cut = "z=" + snap_round((lo.2 + hi.2) / 2.0)
    command = [..command, "--section", cut]
  }

  //
  // 5. Render.
  let shot = @process.collect_output_merged("solidcraft-cli", command) catch {
    err => {
      println("error: cannot run solidcraft-cli: \{err}")
      @env.exit(2)
      return
    }
  }
  if shot.0 != 0 {
    snap_fail("error: solidcraft-cli snapshot failed:\{shot.1.text()}")
    return
  }
  println(
    "\{found} body(ies) framed in \{png}; bounds [\{snap_round(lo.0)}, \{snap_round(hi.0)}] [\{snap_round(lo.1)}, \{snap_round(hi.1)}] [\{snap_round(lo.2)}, \{snap_round(hi.2)}]",
  )
}
