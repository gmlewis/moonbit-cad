///|
/// Slices exported `.3mf` printable meshes with OrcaSlicer CLI and flags any
/// layer with significant `;TYPE:Overhang wall` (or optionally `;TYPE:Bridge`)
/// extrusion length, catching mid-air starts and unsupported overhangs before
/// sending parts to a 3D printer.
///
/// Usage:
///   moon run scripts/check-printability -- [--layer-height 0.20] [--min-overhang-mm 5.0] [--check-bridges] <file.3mf>...

///|
struct LayerFlag {
  layer : Int32
  z_mm : Double
  kind : String
  length_mm : Double
  count : Int32
}

///|
fn round2(v : Double) -> Double {
  (v * 100.0).round() / 100.0
}

///|
async fn find_orcaslicer() -> String? {
  let mac_path = "/Applications/OrcaSlicer.app/Contents/MacOS/OrcaSlicer"
  if @fs.exists(mac_path) {
    return Some(mac_path)
  }
  let (code, stdout, _) = @process.collect_output("which", ["orca-slicer"]) catch {
    _ => return None
  }
  if code == 0 {
    let p = stdout.text().trim().to_owned()
    if !p.is_empty() {
      return Some(p)
    }
  }
  None
}

///|
fn parse_gcode_coord(line : String, prefix : String) -> Double? {
  for tok_v in line.split(" ") {
    let tok = tok_v.to_owned()
    if tok.has_prefix(prefix) {
      let rest = tok.clamped_view(start=prefix.length()).to_owned()
      return Some(@string.parse_double(rest)) catch { _ => None }
    }
  }
  None
}

///|
fn parse_gcode_flags(
  gcode : String,
  min_overhang_mm : Double,
  check_bridges : Bool,
) -> (Int32, Array[LayerFlag]) {
  let mut layer = 0
  let mut cur_z = 0.0
  let mut cur_x = 0.0
  let mut cur_y = 0.0
  let mut cur_kind = ""
  let counts : Map[String, LayerFlag] = Map([])
  let order : Array[String] = []
  for raw_line in gcode.split("\n") {
    let line = raw_line.trim().to_owned()
    if line == ";LAYER_CHANGE" {
      layer = layer + 1
      cur_kind = ""
    } else if line.has_prefix(";Z:") {
      let z_str = line.clamped_view(start=3).to_owned()
      cur_z = @string.parse_double(z_str) catch { _ => cur_z }
    } else if line.has_prefix(";TYPE:") {
      let t = line.clamped_view(start=6).to_owned()
      if t == "Overhang wall" || (check_bridges && t == "Bridge") {
        cur_kind = t
        let key = "\{layer}:\{cur_kind}"
        match counts.get(key) {
          None => {
            order.push(key)
            counts[key] = {
              layer,
              z_mm: cur_z,
              kind: cur_kind,
              length_mm: 0.0,
              count: 1,
            }
          }
          Some(prev) => counts[key] = { ..prev, count: prev.count + 1, }
        }
      } else {
        cur_kind = ""
      }
    } else if line.has_prefix("G1 ") || line.has_prefix("G0 ") {
      let nx = parse_gcode_coord(line, "X").unwrap_or(cur_x)
      let ny = parse_gcode_coord(line, "Y").unwrap_or(cur_y)
      if !cur_kind.is_empty() && line.contains(" E") {
        let dx = nx - cur_x
        let dy = ny - cur_y
        let dist = (dx * dx + dy * dy).sqrt()
        let key = "\{layer}:\{cur_kind}"
        match counts.get(key) {
          Some(prev) =>
            counts[key] = { ..prev, length_mm: prev.length_mm + dist, }
          None => ()
        }
      }
      cur_x = nx
      cur_y = ny
    }
  }
  let out : Array[LayerFlag] = []
  for k in order {
    match counts.get(k) {
      Some(f) => if f.length_mm >= min_overhang_mm { out.push(f) }
      None => ()
    }
  }
  (layer, out)
}

///|
async fn main {
  let args = @env.args()
  let mut layer_height = 0.20
  let mut min_overhang_mm = 5.0
  let mut check_bridges = false
  let files : Array[String] = []
  let mut i = 1
  while i < args.length() {
    if args[i] == "--layer-height" && i + 1 < args.length() {
      layer_height = @string.parse_double(args[i + 1]) catch { _ => 0.20 }
      i = i + 2
    } else if args[i] == "--min-overhang-mm" && i + 1 < args.length() {
      min_overhang_mm = @string.parse_double(args[i + 1]) catch { _ => 5.0 }
      i = i + 2
    } else if args[i] == "--check-bridges" {
      check_bridges = true
      i = i + 1
    } else {
      files.push(args[i])
      i = i + 1
    }
  }
  if files.is_empty() {
    println(
      "Usage: moon run scripts/check-printability -- [--layer-height 0.20] [--min-overhang-mm 5.0] [--check-bridges] <file.3mf>...",
    )
    return
  }
  let orca = match find_orcaslicer() {
    Some(p) => p
    None => {
      println("SKIP: OrcaSlicer not found; skipping overhang check.")
      return
    }
  }
  let tmp = @fs.tmpdir(prefix="orca-printability-")
  defer (@fs.rmdir(tmp, recursive=true) catch { _ => () })
  let machine_json = tmp + "/machine.json"
  let process_json = tmp + "/process.json"
  @fs.write_file(
    machine_json,
    "{\"type\":\"machine\",\"name\":\"check\",\"from\":\"system\",\"use_relative_e_distances\":\"0\",\"gcode_flavor\":\"marlin2\",\"nozzle_diameter\":[\"0.4\"]}\n",
    permission=0o644,
  )
  @fs.write_file(
    process_json,
    "{\"type\":\"process\",\"name\":\"check\",\"from\":\"system\",\"layer_height\":\"\{layer_height}\",\"initial_layer_print_height\":\"\{layer_height}\",\"wall_loops\":\"3\",\"sparse_infill_density\":\"20%\"}\n",
    permission=0o644,
  )
  let settings = "\{machine_json};\{process_json}"
  let mut flagged = 0
  for idx, path in files {
    let out_dir = "\{tmp}/part_\{idx}"
    @fs.mkdir(out_dir, permission=0o755)
    let (code, _, stderr) = @process.collect_output(orca, [
      "--load-settings", settings, "--slice", "0", "--outputdir", out_dir, path,
    ])
    let gcode_path = out_dir + "/plate_1.gcode"
    if code != 0 || !@fs.exists(gcode_path) {
      println(
        "ERROR: \{path}: OrcaSlicer failed (exit \{code}): \{stderr.text()}",
      )
      flagged = flagged + 1
      continue
    }
    let gcode = @fs.read_file(gcode_path).text()
    let (layers, flags) = parse_gcode_flags(
      gcode, min_overhang_mm, check_bridges,
    )
    if flags.is_empty() {
      println(
        "OK: \{path} (\{layers} layers, 0 overhang walls >= \{min_overhang_mm} mm)",
      )
    } else {
      println(
        "WARN: \{path} (\{layers} layers, \{flags.length()} flagged layer(s)):",
      )
      for f in flags {
        println(
          "  layer \{f.layer} (z=\{round2(f.z_mm)} mm): \{f.kind} (\{round2(f.length_mm)} mm across \{f.count} segment(s))",
        )
      }
      flagged = flagged + 1
    }
  }
  if flagged > 0 {
    abort("check_printability flagged \{flagged} file(s)")
  }
}
