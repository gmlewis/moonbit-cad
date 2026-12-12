///|
/// Audit generated build packages (`build/<n>`) for common assembly, exploded-
/// view, naming, and boolean-evaluation defects:
///
/// 1. Generic/internal `START-HERE.md` package title (e.g. `base_link`,
///    `wall_chassis`, `l_plate`, `rail`, `*_casing`).
/// 2. Duplicate part/fastener names in `explode-offsets.json` that sit at
///    *different* assembled centers (a real name collision between instances).
///    Multiple solids of one multi-body part share a name and a center, which
///    is legitimate, as are the multi-solid purchased bearings and
///    print-in-place cartridges.
/// 3. Un-evaluated boolean cutter solids (`*_cutter`, `*_countersink`,
///    `*_fissure*`, `*_m3_bore`) leaking into `assembly.step` / `exploded.step`.
///
/// Usage:
///   moon run scripts/check-assembly -- --all
///   moon run scripts/check-assembly -- build/13 build/02

///|
fn is_multi_solid_purchased(name : String) -> Bool {
  let lower = name.to_lower()
  lower.contains("bearing") ||
  lower.contains("herringbone-planetary") ||
  lower.contains("planetary-gear") ||
  lower.contains("cartridge")
}

///|
fn is_generic_start_here_title(title : String) -> Bool {
  let lower = title.to_lower()
  lower == "base_link" ||
  lower == "wall_chassis" ||
  lower == "l_plate" ||
  lower == "rail" ||
  lower == "krc_housing" ||
  lower.has_suffix("_casing")
}

///|
fn check_start_here_title(content : String) -> Array[String] {
  let issues : Array[String] = []
  let first_line = match content.find("\n") {
    Some(idx) => content[0:idx].to_owned()
    None => content
  }
  let prefix = "# Start here — "
  if first_line.has_prefix(prefix) {
    let title = first_line[prefix.length():].to_owned().trim().to_owned()
    if is_generic_start_here_title(title) {
      issues.push(
        "START-HERE.md uses internal root link name '\{title}' instead of the example name",
      )
    }
  }
  issues
}

///|
/// Returns the `assembled_center_mm` of one exploded node rounded to
/// micrometres, or `None` when it is absent or malformed. Every solid of a
/// multi-body part shares this center.
fn exploded_center_key(item : @json.Json) -> String? {
  match item {
    Object(obj) =>
      match obj.get("assembled_center_mm") {
        Some(Array(xs)) => {
          let parts : Array[String] = []
          for x in xs {
            match x {
              Number(n, ..) => parts.push((n * 1000.0).round().to_string())
              _ => return None
            }
          }
          if parts.length() == 3 {
            Some(parts.join(","))
          } else {
            None
          }
        }
        _ => None
      }
    _ => None
  }
}

///|
fn check_explode_offsets_json(content : String) -> Array[String] {
  let issues : Array[String] = []
  let parsed = @json.parse(content) catch {
    err => {
      issues.push("invalid explode-offsets.json: \{err}")
      return issues
    }
  }
  let nodes = match parsed {
    Object(map) =>
      match map.get("nodes") {
        Some(Array(arr)) => arr
        _ => return issues
      }
    _ => return issues
  }
  let counts : Map[String, Int32] = Map([])
  let centers : Map[String, Array[String]] = Map([])
  let missing_center : Map[String, Bool] = Map([])
  for item in nodes {
    match item {
      Object(obj) =>
        match obj.get("name") {
          Some(String(name)) => {
            counts.set(name, counts.get(name).unwrap_or(0) + 1)
            match exploded_center_key(item) {
              Some(key) => {
                let keys = centers.get(name).unwrap_or([])
                if !keys.contains(key) {
                  keys.push(key)
                }
                centers.set(name, keys)
              }
              None => missing_center.set(name, true)
            }
          }
          _ => ()
        }
      _ => ()
    }
  }
  for name, count in counts {
    if count <= 1 || is_multi_solid_purchased(name) {
      continue
    }
    // Duplicates at one center are the solids of a single multi-body part.
    // Duplicates at different centers (or with no center to compare) are a
    // name collision that would explode the wrong instance.
    if missing_center.get(name).unwrap_or(false) {
      issues.push(
        "duplicate exploded node name '\{name}' (\{count}x) — use distinct child names",
      )
    } else if centers.get(name).unwrap_or([]).length() > 1 {
      issues.push(
        "duplicate exploded node name '\{name}' (\{count}x at different centers) — use distinct child names",
      )
    }
  }
  issues
}

///|
fn check_step_for_leaked_cutters(
  label : String,
  content : String,
) -> Array[String] {
  let issues : Array[String] = []
  let needles = [
    "_cutter'", "_countersink'", "_m3_bore'", "_fissure_0'", "_fissure_pos'", "_fissure_neg'",
  ]
  for needle in needles {
    if content.contains(needle) {
      issues.push(
        "\{label} contains un-evaluated boolean cutter solid matching '\{needle}'",
      )
    }
  }
  issues
}

///|
async fn audit_build_dir(dir : String) -> Array[String] {
  let issues : Array[String] = []
  let start_here_path = dir + "/START-HERE.md"
  let start_here = @fs.read_file(start_here_path).text() catch { _ => "" }
  if start_here != "" {
    for msg in check_start_here_title(start_here) {
      issues.push(msg)
    }
  }
  let offsets_path = dir + "/explode-offsets.json"
  let offsets = @fs.read_file(offsets_path).text() catch { _ => "" }
  if offsets != "" {
    for msg in check_explode_offsets_json(offsets) {
      issues.push(msg)
    }
  }
  for step_name in ["assembly.step", "exploded.step"] {
    let p = dir + "/" + step_name
    let text = @fs.read_file(p).text() catch { _ => "" }
    if text != "" {
      for msg in check_step_for_leaked_cutters(step_name, text) {
        issues.push(msg)
      }
    }
  }
  issues
}

///|
async fn discover_build_dirs() -> Array[String] {
  let entries = @fs.readdir("build") catch { _ => [] }
  entries.sort()
  let dirs : Array[String] = []
  for name in entries {
    if name.length() == 2 &&
      name[0] >= '0' &&
      name[0] <= '9' &&
      name[1] >= '0' &&
      name[1] <= '9' {
      dirs.push("build/" + name)
    }
  }
  dirs
}

///|
async fn main {
  let args = @env.args()
  let mut all = false
  let targets : Array[String] = []
  for i in 1..<args.length() {
    let arg = args[i]
    if arg == "--all" {
      all = true
    } else if arg == "--help" || arg == "-h" {
      println(
        "usage: moon run scripts/check-assembly -- [--all] [build/<n> ...]",
      )
      return
    } else {
      targets.push(arg)
    }
  }
  let dirs = if all || targets.length() == 0 {
    discover_build_dirs()
  } else {
    targets
  }
  let mut total_issues = 0
  for dir in dirs {
    let issues = audit_build_dir(dir)
    if issues.length() == 0 {
      println("OK: \{dir}")
    } else {
      println("FAIL: \{dir} (\{issues.length()} issue(s)):")
      for msg in issues {
        println("  - \{msg}")
      }
      total_issues = total_issues + issues.length()
    }
  }
  if total_issues > 0 {
    @cli.eprintln("check-assembly found \{total_issues} issue(s)")
    abort("")
  }
}
