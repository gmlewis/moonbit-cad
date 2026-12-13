///|
/// Pure native MoonBit CLI tool for generating two-piece support-free
/// print-in-place snap-together gearbox cartridges (`Stepped` and `Wolfrom`).
///
/// Usage:
///   moon run scripts/snap-cartridge -- --kind all --out-dir /tmp/snap-out
///   moon run scripts/snap-cartridge -- --kind stepped --elbows 4 --out-dir out
///   moon run scripts/snap-cartridge -- --kind wolfrom --elbows 4 --out-dir out

///|
fn parse_int_arg(s : String, fallback : Int32) -> Int32 {
  let parsed = @json.parse(s) catch { _ => @json.Json::null() }
  match parsed {
    @json.Json::Number(v, ..) => v.to_int()
    _ => fallback
  }
}

///|
fn parse_double_arg(s : String, fallback : Double) -> Double {
  let parsed = @json.parse(s) catch { _ => @json.Json::null() }
  match parsed {
    @json.Json::Number(v, ..) => v
    _ => fallback
  }
}

///|
async fn write_pair(
  pair : @components.SnapCartridgePair,
  out_dir : String,
) -> Unit {
  if !@fs.exists(out_dir) {
    @fs.mkdir(out_dir, permission=0o755)
  }
  let outputs : Array[(String, @step_cad.Design)] = [
    ("\{out_dir}/\{pair.name}-bottom-print.step", pair.bottom_print),
    ("\{out_dir}/\{pair.name}-top-print.step", pair.top_print),
    ("\{out_dir}/\{pair.name}-assembled.step", pair.assembled),
    ("\{out_dir}/\{pair.name}-exploded.step", pair.exploded),
  ]
  for entry in outputs {
    let (path, design) = entry
    @fs.write_file(
      path,
      design.to_csg_step(),
      create_mode=@fs.CreateMode::CreateOrTruncate,
    )
    println("Wrote \{path}")
  }
  println(
    "Summary: \{pair.name} (split z=\{pair.z_split_mm} mm, total=\{pair.total_length_mm} mm, snaps=\{pair.snap_count})",
  )
}

///|
async fn main {
  let args = @env.args()
  let mut kind = "all"
  let mut out_dir = "snap-cartridges"
  let mut elbows : Int32 = 4
  let mut module_mm = 1.5
  let mut sun_teeth : Int32 = 12
  let mut planet_teeth : Int32 = 18
  let mut stepped_p1 : Int32 = 24
  let mut stepped_p2 : Int32 = 10
  let mut ring_diff : Int32 = 3
  let mut planets : Int32 = 3
  for i in 1..<args.length() {
    let a = args[i]
    if a == "--help" || a == "-h" {
      println(
        "Usage: moon run scripts/snap-cartridge -- [--kind stepped|wolfrom|all] [--out-dir DIR] [--elbows N] [--module MM] [--sun N] [--planet N] [--planet2 N] [--ring-diff N] [--planets N]",
      )
      return
    } else if a == "--kind" && i + 1 < args.length() {
      kind = args[i + 1]
    } else if a == "--out-dir" && i + 1 < args.length() {
      out_dir = args[i + 1]
    } else if a == "--elbows" && i + 1 < args.length() {
      elbows = parse_int_arg(args[i + 1], elbows)
    } else if a == "--module" && i + 1 < args.length() {
      module_mm = parse_double_arg(args[i + 1], module_mm)
    } else if a == "--sun" && i + 1 < args.length() {
      sun_teeth = parse_int_arg(args[i + 1], sun_teeth)
    } else if a == "--planet" && i + 1 < args.length() {
      planet_teeth = parse_int_arg(args[i + 1], planet_teeth)
      stepped_p1 = planet_teeth
    } else if a == "--planet2" && i + 1 < args.length() {
      stepped_p2 = parse_int_arg(args[i + 1], stepped_p2)
    } else if a == "--ring-diff" && i + 1 < args.length() {
      ring_diff = parse_int_arg(args[i + 1], ring_diff)
    } else if a == "--planets" && i + 1 < args.length() {
      planets = parse_int_arg(args[i + 1], planets)
    }
  }
  if kind == "stepped" || kind == "all" {
    let params = match
      @step_stepped.SteppedPlanetaryParams::new(
        module_mm~,
        sun_teeth~,
        planet_sun_teeth=stepped_p1,
        planet_ring_teeth=stepped_p2,
        planet_count=planets,
        num_elbows=elbows,
      ) {
      Ok(p) => p
      Err(e) => abort("invalid stepped params: " + e.message())
    }
    let pair = match @components.stepped_snap_cartridge(params) {
      Ok(p) => p
      Err(e) => abort("stepped_snap_cartridge failed: " + e.message())
    }
    write_pair(pair, out_dir)
  }
  if kind == "wolfrom" || kind == "all" {
    let params = match
      @step_wolfrom.WolfromParams::new(
        module_mm~,
        sun_teeth~,
        planet_teeth~,
        ring_tooth_diff=ring_diff,
        planet_count=planets,
        num_elbows=elbows,
      ) {
      Ok(p) => p
      Err(e) => abort("invalid wolfrom params: " + e.message())
    }
    let pair = match @components.wolfrom_snap_cartridge(params) {
      Ok(p) => p
      Err(e) => abort("wolfrom_snap_cartridge failed: " + e.message())
    }
    write_pair(pair, out_dir)
  }
}
