///|
/// Validate a generated `explode-plan.json` against the physical layout rules:
/// schema, classification, ordering, coaxial clearance, and runaway exploded
/// distances (an explosion may not open an empty band larger than the
/// assembled model itself).
///
/// Usage:
///   moon run scripts/check-explode -- build/14
///   moon run scripts/check-explode -- build/14 --json
///   moon run scripts/check-explode -- --all
///   moon run scripts/check-explode -- --example 14

///|
const SCHEMA : String = "gmlewis/cad/explode-plan@1"

///|
const TOLERANCE_MM : Double = 1.0e-6

///|
const PLAN_NAME : String = "explode-plan.json"

///|
/// The floor for the largest empty band an explosion may open between two
/// adjacent layers. A band larger than the assembled model's own extent (and
/// at least this floor) means tiers were placed at absolute Z values that do
/// not describe the assembly actually being exploded, producing the runaway
/// exploded views this rule guards against.
const MIN_OPEN_GAP_MM : Double = 40.0

///|
fn fmt_2(v : Double) -> String {
  let neg = v < 0.0
  let abs_v = if neg { -v } else { v }
  let cents = (abs_v * 100.0 + 0.5).to_int64()
  let int_part = cents / 100L
  let frac = (cents % 100L).to_int()
  let prefix = if neg && cents != 0L { "-" } else { "" }
  if frac < 10 {
    "\{prefix}\{int_part}.0\{frac}"
  } else {
    "\{prefix}\{int_part}.\{frac}"
  }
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
fn obj_string(
  obj : Map[String, Json],
  key : String,
  default : String,
) -> String {
  match obj.get(key) {
    Some(Json::String(s)) => s
    _ => default
  }
}

///|
fn obj_double(
  obj : Map[String, Json],
  key : String,
  default : Double,
) -> Double {
  match obj.get(key) {
    Some(Json::Number(n, ..)) => n
    _ => default
  }
}

///|
fn obj_array(obj : Map[String, Json], key : String) -> Array[Json] {
  match obj.get(key) {
    Some(Json::Array(arr)) => arr
    _ => []
  }
}

///|
fn json_to_label(j : Json) -> String {
  match j {
    Json::String(s) => s
    Json::Number(n, ..) => n.to_string()
    _ => j.stringify()
  }
}

///|
fn get_span(layer : Map[String, Json], key : String) -> (Double, Double)? {
  match layer.get(key) {
    Some(Json::Array(arr)) if arr.length() >= 2 =>
      match (arr[0], arr[1]) {
        (Json::Number(lo, ..), Json::Number(hi, ..)) => Some((lo, hi))
        _ => None
      }
    _ => None
  }
}

///|
fn final_span(layer : Map[String, Json]) -> (Double, Double)? {
  get_span(layer, "final_span_mm")
}

///|
fn assembled_span(layer : Map[String, Json]) -> (Double, Double)? {
  get_span(layer, "assembled_span_mm")
}

///|
/// Largest empty band that this plan may open between adjacent layers: the
/// assembled model's own extent, with a floor for very small assemblies.
fn max_open_gap(active_layers : Array[Map[String, Json]]) -> Double {
  let mut lo = 0.0
  let mut hi = 0.0
  let mut have = false
  for layer in active_layers {
    match assembled_span(layer) {
      Some((layer_lo, layer_hi)) =>
        if !have {
          lo = layer_lo
          hi = layer_hi
          have = true
        } else {
          if layer_lo < lo {
            lo = layer_lo
          }
          if layer_hi > hi {
            hi = layer_hi
          }
        }
      None => ()
    }
  }
  let extent = if have { hi - lo } else { 0.0 }
  if extent > MIN_OPEN_GAP_MM {
    extent
  } else {
    MIN_OPEN_GAP_MM
  }
}

///|
fn check_plan(plan : Json) -> (Array[String], Int32, String) {
  let problems : Array[String] = []
  let obj = match plan {
    Json::Object(m) => m
    _ => return (["plan root is not a JSON object"], 0, "coaxial")
  }
  let schema = obj_string(obj, "schema", "")
  if schema != SCHEMA {
    problems.push("unexpected schema '\{schema}'; expected '\{SCHEMA}'")
  }
  let raw_layers = match obj.get("layers") {
    Some(Json::Array(arr)) => arr
    _ => {
      problems.push("missing 'layers' array")
      return (problems, 0, "coaxial")
    }
  }
  let unmatched = obj_array(obj, "unmatched")
  if unmatched.length() > 0 {
    let names = unmatched.map(json_to_label).join(", ")
    problems.push("unclassified nodes: \{names}")
  }
  for entry in obj_array(obj, "empty_layers") {
    let label = match entry {
      Json::Object(e) =>
        match e.get("label") {
          Some(v) => json_to_label(v)
          None =>
            match e.get("index") {
              Some(v) => json_to_label(v)
              None => "?"
            }
        }
      _ => "?"
    }
    problems.push("empty layer: \{label}")
  }
  for entry in obj_array(obj, "host_violations") {
    match entry {
      Json::Object(e) => {
        let label = obj_string(e, "label", "?")
        let msg = obj_string(e, "message", "host assertion failed")
        problems.push("host violation in \{label}: \{msg}")
      }
      _ => problems.push("host violation in ?: host assertion failed")
    }
  }
  for pair in obj_array(obj, "overlapped_layers") {
    match pair {
      Json::Array(p) if p.length() >= 2 =>
        problems.push(
          "overlapping layers \{json_to_label(p[0])}/\{json_to_label(p[1])}",
        )
      _ => ()
    }
  }
  for pair in obj_array(obj, "out_of_order") {
    match pair {
      Json::Array(p) if p.length() >= 2 =>
        problems.push(
          "out-of-order layers \{json_to_label(p[0])}/\{json_to_label(p[1])}",
        )
      _ => ()
    }
  }
  for label in obj_array(obj, "slide_undeclared") {
    problems.push("slide without a group label: \{json_to_label(label)}")
  }

  let mut layout = obj_string(obj, "layout", "coaxial")
  if layout != "coaxial" && layout != "freeform" {
    problems.push("unexpected layout '\{layout}'")
    layout = "freeform"
  }
  let coaxial = layout == "coaxial"
  let default_gap = obj_double(obj, "gap_mm", 0.0)

  let active_layers : Array[Map[String, Json]] = []
  for item in raw_layers {
    match item {
      Json::Object(l) =>
        if obj_array(l, "matched_names").length() > 0 {
          active_layers.push(l)
        }
      _ => ()
    }
  }

  let open_gap_limit = max_open_gap(active_layers)
  let mut prev : Map[String, Json]? = None
  for current in active_layers {
    let cur_label = obj_string(current, "label", "?")
    match final_span(current) {
      Some((lo, hi)) => {
        if hi + TOLERANCE_MM < lo {
          problems.push("inverted final span in \{cur_label}")
        }
        match prev {
          Some(previous) =>
            match final_span(previous) {
              Some((prev_lo, prev_hi)) => {
                let prev_label = obj_string(previous, "label", "?")
                let declared = obj_double(
                  current, "declared_gap_mm", default_gap,
                )
                let gap = lo - prev_hi
                if coaxial && gap < -TOLERANCE_MM {
                  problems.push(
                    "overlap: \{prev_label} ends at \{fmt_2(prev_hi)} but \{cur_label} starts at \{fmt_2(lo)} mm",
                  )
                } else if lo + TOLERANCE_MM < prev_lo {
                  problems.push(
                    "out of order: \{cur_label} starts below \{prev_label}",
                  )
                } else if coaxial && gap + TOLERANCE_MM < declared {
                  problems.push(
                    "gap too small: \{fmt_2(gap)} mm between \{prev_label} and \{cur_label} (declared \{fmt_2(declared)} mm)",
                  )
                }
                // The explosion may add clearance between layers, but it must
                // not open an empty band larger than the assembled model
                // itself. That is the runaway-distance regression guard.
                let assembled_gap = match
                  (assembled_span(previous), assembled_span(current)) {
                  (Some((_, prev_a_hi)), Some((cur_a_lo, _))) =>
                    cur_a_lo - prev_a_hi
                  _ => 0.0
                }
                let introduced = gap -
                  (if assembled_gap > 0.0 { assembled_gap } else { 0.0 })
                if introduced > open_gap_limit + TOLERANCE_MM {
                  problems.push(
                    "exploded gap too large: \{fmt_2(gap)} mm between \{prev_label} and \{cur_label} (assembled gap \{fmt_2(assembled_gap)} mm) opens more than the \{fmt_2(open_gap_limit)} mm allowed",
                  )
                }
              }
              None => ()
            }
          None => ()
        }
      }
      None => ()
    }
    prev = Some(current)
  }

  (problems, raw_layers.length(), layout)
}

///|
priv struct CheckResult {
  pkg : String
  ok : Bool
  layers : Int32
  problems : Array[String]
  skipped : Bool
  layout : String
}

///|
async fn check_package(pkg : String, allow_missing : Bool) -> CheckResult {
  let plan_path = pkg + "/" + PLAN_NAME
  if !@fs.exists(plan_path) {
    if allow_missing {
      return {
        pkg,
        ok: true,
        layers: 0,
        problems: [],
        skipped: true,
        layout: "coaxial",
      }
    }
    return {
      pkg,
      ok: false,
      layers: 0,
      problems: ["missing \{plan_path}"],
      skipped: false,
      layout: "coaxial",
    }
  }
  let text = (@fs.read_file(plan_path) catch {
    err =>
      return {
        pkg,
        ok: false,
        layers: 0,
        problems: ["cannot read \{plan_path}: \{err}"],
        skipped: false,
        layout: "coaxial",
      }
  }).text() catch {
    err =>
      return {
        pkg,
        ok: false,
        layers: 0,
        problems: ["cannot decode \{plan_path}: \{err}"],
        skipped: false,
        layout: "coaxial",
      }
  }
  let plan = @json.parse(text) catch {
    err =>
      return {
        pkg,
        ok: false,
        layers: 0,
        problems: ["cannot read \{plan_path}: \{err}"],
        skipped: false,
        layout: "coaxial",
      }
  }
  let (problems, layers, layout) = check_plan(plan)
  { pkg, ok: problems.length() == 0, layers, problems, skipped: false, layout, }
}

///|
fn result_to_json(r : CheckResult) -> String {
  let probs = r.problems.map(fn(p) { "\"\{json_escape(p)}\"" }).join(", ")
  "    {\n" +
  "      \"package\": \"\{json_escape(r.pkg)}\",\n" +
  "      \"ok\": \{r.ok},\n" +
  "      \"layers\": \{r.layers},\n" +
  "      \"problems\": [\{probs}],\n" +
  "      \"skipped\": \{r.skipped},\n" +
  "      \"layout\": \"\{json_escape(r.layout)}\"\n" +
  "    }"
}

///|
async fn main {
  let args = @env.args()
  let mut all = false
  let mut example = ""
  let mut build_root = "build"
  let mut json_mode = false
  let mut pkg_dir = ""

  let mut i = 1
  while i < args.length() {
    let arg = args[i]
    i = i + 1
    if arg == "-h" || arg == "--help" {
      println(
        "Usage: moon run scripts/check-explode -- [package_dir] [--all] [--example N] [--build-root DIR] [--json]",
      )
      return
    } else if arg == "--all" {
      all = true
    } else if arg == "--json" {
      json_mode = true
    } else if arg == "--example" && i < args.length() {
      example = args[i]
      i = i + 1
    } else if arg == "--build-root" && i < args.length() {
      build_root = args[i]
      i = i + 1
    } else if !arg.has_prefix("-") {
      pkg_dir = arg
    }
  }

  let targets : Array[String] = []
  if all {
    let entries = @fs.readdir(build_root) catch { _ => [] }
    entries.sort()
    for name in entries {
      let p = build_root + "/" + name
      let kind = @fs.kind(p) catch { _ => continue }
      if kind == @fs.FileKind::Directory {
        targets.push(p)
      }
    }
  } else if example != "" {
    targets.push(build_root + "/" + example)
  } else if pkg_dir != "" {
    targets.push(pkg_dir)
  } else {
    targets.push("build/14")
  }

  let results : Array[CheckResult] = []
  let mut failures = 0
  for pkg in targets {
    let res = check_package(pkg, all)
    if !res.ok {
      failures = failures + res.problems.length()
    }
    results.push(res)
  }

  if json_mode {
    let items = results.map(result_to_json).join(",\n")
    println(
      "{\n  \"ok\": \{failures == 0},\n  \"results\": [\n\{items}\n  ]\n}",
    )
  } else {
    for r in results {
      println("=== \{r.pkg} ===")
      if r.skipped {
        println("  SKIP: no explode-plan.json declared")
        continue
      }
      println("  layers: \{r.layers}")
      for p in r.problems {
        println("  ERROR: \{p}")
      }
      if r.ok {
        let rule = if r.layout == "coaxial" {
          "collision-free separation verified"
        } else {
          "runaway-gap checks verified"
        }
        println("  OK: \{r.layout} plan is classified, ordered and \{rule}")
      }
    }
    if failures > 0 {
      println("FAILED: \{failures} explode-plan problem(s)")
    } else {
      println("OK: all explode plans passed")
    }
  }

  if failures > 0 {
    @env.exit(1)
  }
}
