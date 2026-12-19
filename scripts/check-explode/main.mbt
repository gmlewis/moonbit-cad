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
const EXPLODE_JSON_NAME : String = "explode.json"

///|
/// Minimum difference in millimeters between two offsets before they are
/// treated as distinct (guards against floating-point rounding noise).
const OFFSET_DIFF_TOL_MM : Double = 0.05

///|
/// Floor for the assembled bounding-box extent when computing compactness ratio.
const MIN_EXTENT_MM : Double = 50.0

///|
/// The floor for the largest empty band an explosion may open between two
/// adjacent layers. A band larger than the assembled model's own extent (and
/// at least this floor) means tiers were placed at absolute Z values that do
/// not describe the assembly actually being exploded, producing the runaway
/// exploded views this rule guards against.
const MIN_OPEN_GAP_MM : Double = 40.0

///|
/// One part's exploded offset and optional assembled center, in millimeters.
priv struct PartOffset {
  name : String
  offset_mm : (Double, Double, Double)
  center_mm : (Double, Double, Double)?
}

///|
fn find_substr(hay : String, needle : String) -> Int32? {
  let h = hay.length()
  let n = needle.length()
  if n == 0 {
    return Some(0)
  }
  for i = 0; i + n <= h; {
    if String::unsafe_substring(hay, start=i, end=i + n) == needle {
      break Some(i)
    }
    continue i + 1
  } nobreak {
    None
  }
}

///|
fn vec3_from_json(
  arr : Array[Json],
  scale : Double,
) -> (Double, Double, Double)? {
  if arr.length() < 3 {
    return None
  }
  match (arr[0], arr[1], arr[2]) {
    (Json::Number(x, ..), Json::Number(y, ..), Json::Number(z, ..)) =>
      Some((x * scale, y * scale, z * scale))
    _ => None
  }
}

///|
fn offsets_differ(
  a : (Double, Double, Double),
  b : (Double, Double, Double),
) -> Bool {
  (a.0 - b.0).abs() > OFFSET_DIFF_TOL_MM ||
  (a.1 - b.1).abs() > OFFSET_DIFF_TOL_MM ||
  (a.2 - b.2).abs() > OFFSET_DIFF_TOL_MM
}

///|
fn fmt_offset(off : (Double, Double, Double)) -> String {
  "(\{fmt_2(off.0)}, \{fmt_2(off.1)}, \{fmt_2(off.2)}) mm"
}

///|
fn offset_norm(off : (Double, Double, Double)) -> Double {
  (off.0 * off.0 + off.1 * off.1 + off.2 * off.2).sqrt()
}

///|
fn push_unique(arr : Array[String], msg : String) -> Unit {
  for existing in arr {
    if existing == msg {
      return
    }
  }
  arr.push(msg)
}

///|
/// Extracts the indivisible brushless motor group key for `name`, if `name` is
/// a core part of a purchased brushless motor (stator, coils, rotor bell,
/// magnets, shaft). Attached external parts (moteus controller, printed rotor
/// adapter, separate encoder magnet, mounting screws, housing) return `None`.
fn motor_group_key(name : String) -> String? {
  let lower = name.to_lower()
  let infix_markers = [
    ("_motor_stator_", "_motor"),
    ("_motor_rotor_", "_motor"),
    ("_a12_stator_", "_a12"),
    ("_a12_rotor_", "_a12"),
    ("_bldc_stator_", "_bldc"),
    ("_bldc_rotor_", "_bldc"),
  ]
  let mut matched_prefix : String? = None
  let mut matched_suffix = ""
  for pair in infix_markers {
    let (marker, tag) = pair
    match find_substr(lower, marker) {
      Some(idx) => {
        let base = String::unsafe_substring(name, start=0, end=idx)
        matched_prefix = Some(base + tag)
        matched_suffix = String::unsafe_substring(
          lower,
          start=idx + marker.length(),
          end=lower.length(),
        )
        break
      }
      None => ()
    }
  }
  if matched_prefix is None {
    let leading_markers = [
      ("motor_stator_", "motor"),
      ("motor_rotor_", "motor"),
      ("a12_stator_", "a12"),
      ("a12_rotor_", "a12"),
      ("bldc_stator_", "bldc"),
      ("bldc_rotor_", "bldc"),
    ]
    for pair in leading_markers {
      let (marker, tag) = pair
      if lower.has_prefix(marker) {
        matched_prefix = Some(tag)
        matched_suffix = String::unsafe_substring(
          lower,
          start=marker.length(),
          end=lower.length(),
        )
        break
      }
    }
  }
  let prefix = match matched_prefix {
    Some(p) => p
    None => return None
  }
  let external_tokens = [
    "moteus", "rotor_adapter", "rotor_magnet", "encoder", "sensor", "housing", "shroud",
    "standoff", "insert", "heatset", "iso4762", "iso10642", "_screw_", "sun_", "_gear",
    "_cap", "plate_mount",
  ]
  for tok in external_tokens {
    if matched_suffix.contains(tok) {
      return None
    }
  }
  Some(prefix)
}

///|
/// Flags any brushless motor whose core sub-parts (stator, rotor, bell, shaft,
/// coils, magnets) are assigned different explode offsets.
fn check_indivisible_motors(
  parts : Array[PartOffset],
  problems : Array[String],
) -> Unit {
  let groups : Map[String, Array[PartOffset]] = Map([])
  let order : Array[String] = []
  for part in parts {
    match motor_group_key(part.name) {
      Some(key) =>
        match groups.get(key) {
          Some(list) => list.push(part)
          None => {
            groups.set(key, [part])
            order.push(key)
          }
        }
      None => ()
    }
  }
  for key in order {
    match groups.get(key) {
      Some(list) if list.length() > 1 => {
        let distinct : Array[PartOffset] = [list[0]]
        for item in list {
          let mut seen = false
          for rep in distinct {
            if !offsets_differ(item.offset_mm, rep.offset_mm) {
              seen = true
              break
            }
          }
          if !seen {
            distinct.push(item)
          }
        }
        if distinct.length() > 1 {
          let summary = distinct
            .map(fn(p) { "\{p.name} @ \{fmt_offset(p.offset_mm)}" })
            .join(" vs ")
          push_unique(
            problems,
            "indivisible brushless motor '\{key}' split across multiple explode offsets: \{summary}",
          )
        }
      }
      _ => ()
    }
  }
}

///|
/// Collapses duplicated parent/child prefixes such as
/// `bldc_actuator_bldc_actuator` or `wheel_gearbox_casing_wheel_gearbox` so
/// ring, sun, and planet parts of the same stage share one canonical prefix.
fn normalize_stage_prefix(raw : String) -> String {
  let n = raw.length()
  for i = 0; i < n; {
    if String::unsafe_substring(raw, start=i, end=i + 1) == "_" {
      let tail = String::unsafe_substring(raw, start=i + 1, end=n)
      if tail.length() > 0 && raw.has_prefix(tail + "_") {
        return tail
      }
    }
    continue i + 1
  }
  raw
}

///|
/// Extracts `(stage_key, suffix_lower)` for planetary / print-in-place parts.
fn extract_stage_key(name : String) -> (String, String)? {
  let lower = name.to_lower()
  let stage_tags = ["stage1", "stage2", "stage3", "stage4"]
  for tag in stage_tags {
    let infix = "_" + tag + "_"
    match find_substr(lower, infix) {
      Some(idx) => {
        let raw_prefix = String::unsafe_substring(name, start=0, end=idx)
        let norm = normalize_stage_prefix(raw_prefix)
        let suffix = String::unsafe_substring(
          lower,
          start=idx + infix.length(),
          end=lower.length(),
        )
        return Some((norm + ":" + tag, suffix))
      }
      None => ()
    }
    let leading = tag + "_"
    if lower.has_prefix(leading) {
      let suffix = String::unsafe_substring(
        lower,
        start=leading.length(),
        end=lower.length(),
      )
      return Some((tag, suffix))
    }
  }
  let pip_markers = ["_pip_", "_print_in_place_", "_print-in-place-"]
  for marker in pip_markers {
    match find_substr(lower, marker) {
      Some(idx) => {
        let raw_prefix = String::unsafe_substring(name, start=0, end=idx)
        let norm = normalize_stage_prefix(raw_prefix)
        let suffix = String::unsafe_substring(
          lower,
          start=idx + marker.length(),
          end=lower.length(),
        )
        return Some((norm + ":pip", suffix))
      }
      None => ()
    }
  }
  let pip_prefixes = ["pip_", "print_in_place_", "print-in-place-"]
  for prefix in pip_prefixes {
    if lower.has_prefix(prefix) {
      let suffix = String::unsafe_substring(
        lower,
        start=prefix.length(),
        end=lower.length(),
      )
      return Some(("pip", suffix))
    }
  }
  None
}

///|
fn is_excluded_non_gear(lower : String) -> Bool {
  let excluded = [
    "bearing", "bolt", "screw", "iso4762", "iso10642", "heatset", "insert", "_nut_",
    "washer", "_pin_", "coupler", "casing_shell", "top_insert",
  ]
  for tok in excluded {
    if lower.contains(tok) {
      return true
    }
  }
  false
}

///|
/// Flags any print-in-place planetary gear stage whose meshed gear parts
/// (sun, planets, ring, ring keys) are assigned different explode offsets.
fn check_indivisible_pip_stages(
  parts : Array[PartOffset],
  pip_hint : Bool,
  problems : Array[String],
) -> Unit {
  let herringbone_stages : Map[String, Bool] = Map([])
  for part in parts {
    let lower = part.name.to_lower()
    if lower.contains("herringbone-planetary") {
      match extract_stage_key(part.name) {
        Some((key, _)) => herringbone_stages.set(key, true)
        None => ()
      }
    }
  }
  let groups : Map[String, Array[PartOffset]] = Map([])
  let order : Array[String] = []
  for part in parts {
    let lower = part.name.to_lower()
    if is_excluded_non_gear(lower) {
      continue
    }
    match extract_stage_key(part.name) {
      Some((key, suffix)) => {
        let explicit_pip = lower.contains("herringbone-planetary") ||
          lower.contains("print_in_place") ||
          lower.contains("print-in-place") ||
          lower.contains("_pip_") ||
          lower.has_prefix("pip_")
        let stage_is_pip = explicit_pip ||
          herringbone_stages.get(key).unwrap_or(false) ||
          pip_hint
        if !stage_is_pip {
          continue
        }
        let is_gear_part = if explicit_pip {
          lower.contains("/sun") ||
          lower.contains("/planet") ||
          lower.contains("/ring") ||
          lower.contains("_sun") ||
          lower.contains("_planet") ||
          lower.contains("_ring") ||
          lower.contains("_carrier") ||
          lower.contains("_gear") ||
          suffix == "sun" ||
          suffix == "ring" ||
          suffix == "carrier" ||
          suffix.has_prefix("planet")
        } else {
          lower.contains("/sun") ||
          lower.contains("_sun_gear") ||
          lower.contains("/planet-") ||
          lower.contains("/ring") ||
          lower.contains("_ring_key") ||
          lower.has_suffix("_ring") ||
          lower.has_suffix("_sun") ||
          suffix.has_prefix("planet_")
        }
        if is_gear_part {
          match groups.get(key) {
            Some(list) => list.push(part)
            None => {
              groups.set(key, [part])
              order.push(key)
            }
          }
        }
      }
      None => ()
    }
  }
  for key in order {
    match groups.get(key) {
      Some(list) if list.length() > 1 => {
        let distinct : Array[PartOffset] = [list[0]]
        for item in list {
          let mut seen = false
          for rep in distinct {
            if !offsets_differ(item.offset_mm, rep.offset_mm) {
              seen = true
              break
            }
          }
          if !seen {
            distinct.push(item)
          }
        }
        if distinct.length() > 1 {
          let summary = distinct
            .map(fn(p) { "\{p.name} @ \{fmt_offset(p.offset_mm)}" })
            .join(" vs ")
          push_unique(
            problems,
            "indivisible print-in-place stage '\{key}' split across multiple explode offsets: \{summary}",
          )
        }
      }
      _ => ()
    }
  }
}

///|
/// Checks whether `max_offset_mm` is bloated relative to the assembled
/// bounding-box extent. Extreme bloat (>6x) is an error; moderate bloat (such
/// as freeform offsets >600 mm exceeding 1.3x assembled extent) is reported as
/// a warning with a suggested tightening target.
fn check_compactness(
  parts : Array[PartOffset],
  layout : String,
  max_offset_override : Double?,
  fallback_extent_mm : Double,
  problems : Array[String],
  warnings : Array[String],
) -> (Double, Double) {
  let mut max_off = match max_offset_override {
    Some(v) if v > 0.0 => v
    _ => 0.0
  }
  if max_off <= 0.0 {
    for part in parts {
      let n = offset_norm(part.offset_mm)
      if n > max_off {
        max_off = n
      }
    }
  }
  let mut have_centers = false
  let mut min_x = 0.0
  let mut max_x = 0.0
  let mut min_y = 0.0
  let mut max_y = 0.0
  let mut min_z = 0.0
  let mut max_z = 0.0
  for part in parts {
    match part.center_mm {
      Some((cx, cy, cz)) =>
        if !have_centers {
          min_x = cx
          max_x = cx
          min_y = cy
          max_y = cy
          min_z = cz
          max_z = cz
          have_centers = true
        } else {
          if cx < min_x {
            min_x = cx
          }
          if cx > max_x {
            max_x = cx
          }
          if cy < min_y {
            min_y = cy
          }
          if cy > max_y {
            max_y = cy
          }
          if cz < min_z {
            min_z = cz
          }
          if cz > max_z {
            max_z = cz
          }
        }
      None => ()
    }
  }
  let raw_extent = if have_centers {
    let dx = max_x - min_x
    let dy = max_y - min_y
    let dz = max_z - min_z
    let mxy = if dx > dy { dx } else { dy }
    if mxy > dz {
      mxy
    } else {
      dz
    }
  } else {
    fallback_extent_mm
  }
  let extent = if raw_extent > MIN_EXTENT_MM {
    raw_extent
  } else {
    MIN_EXTENT_MM
  }
  if max_off > 0.0 {
    let ratio = max_off / extent
    let error_ratio = if layout == "coaxial" { 10.0 } else { 6.0 }
    let warn_ratio = if layout == "coaxial" { 6.0 } else { 4.0 }
    let suggested = if layout == "freeform" {
      extent * 0.8
    } else {
      extent * 4.0
    }
    if max_off > 200.0 && ratio > error_ratio {
      push_unique(
        problems,
        "bloated exploded view: max_offset=\{fmt_2(max_off)} mm is \{fmt_2(ratio)}x assembled extent (\{fmt_2(extent)} mm); tighten offsets to <= \{fmt_2(suggested)} mm",
      )
    } else if (layout == "freeform" && max_off > 600.0 && ratio > 1.2) ||
      (max_off > 200.0 && ratio > warn_ratio) {
      push_unique(
        warnings,
        "bloated exploded view: max_offset=\{fmt_2(max_off)} mm is \{fmt_2(ratio)}x assembled extent (\{fmt_2(extent)} mm); consider tightening offsets to <= \{fmt_2(suggested)} mm",
      )
    }
  }
  (max_off, extent)
}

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
priv struct PlanCheckDetails {
  problems : Array[String]
  warnings : Array[String]
  layers : Int32
  layout : String
  pip_hint : Bool
  max_offset_mm : Double
  assembled_extent_mm : Double
}

///|
fn check_plan_detailed(plan : Json) -> PlanCheckDetails {
  let problems : Array[String] = []
  let warnings : Array[String] = []
  let obj = match plan {
    Json::Object(m) => m
    _ =>
      return {
        problems: ["plan root is not a JSON object"],
        warnings,
        layers: 0,
        layout: "coaxial",
        pip_hint: false,
        max_offset_mm: 0.0,
        assembled_extent_mm: 0.0,
      }
  }
  let schema = obj_string(obj, "schema", "")
  if schema != SCHEMA {
    problems.push("unexpected schema '\{schema}'; expected '\{SCHEMA}'")
  }
  let raw_layers = match obj.get("layers") {
    Some(Json::Array(arr)) => arr
    _ => {
      problems.push("missing 'layers' array")
      return {
        problems,
        warnings,
        layers: 0,
        layout: "coaxial",
        pip_hint: false,
        max_offset_mm: 0.0,
        assembled_extent_mm: 0.0,
      }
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
  let plan_parts : Array[PartOffset] = []
  let mut pip_hint = false
  for anchor_item in obj_array(obj, "anchor_names") {
    let name = json_to_label(anchor_item)
    plan_parts.push({ name, offset_mm: (0.0, 0.0, 0.0), center_mm: None, })
  }
  for item in raw_layers {
    match item {
      Json::Object(l) => {
        let matched = obj_array(l, "matched_names")
        if matched.length() > 0 {
          active_layers.push(l)
          let label_lower = obj_string(l, "label", "").to_lower()
          let reason_lower = obj_string(l, "reason", "").to_lower()
          if label_lower.contains("print-in-place") ||
            label_lower.contains("print_in_place") ||
            reason_lower.contains("print-in-place") ||
            reason_lower.contains("print_in_place") {
            pip_hint = true
          }
          let off = match l.get("offset_mm") {
            Some(Json::Array(arr)) =>
              vec3_from_json(arr, 1.0).unwrap_or((0.0, 0.0, 0.0))
            _ => (0.0, 0.0, 0.0)
          }
          for n in matched {
            plan_parts.push({
              name: json_to_label(n),
              offset_mm: off,
              center_mm: None,
            })
          }
        }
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
  check_indivisible_motors(plan_parts, problems)
  check_indivisible_pip_stages(plan_parts, pip_hint, problems)
  let (max_offset_mm, assembled_extent_mm) = check_compactness(
    plan_parts,
    layout,
    None,
    open_gap_limit,
    problems,
    warnings,
  )
  {
    problems,
    warnings,
    layers: raw_layers.length(),
    layout,
    pip_hint,
    max_offset_mm,
    assembled_extent_mm,
  }
}

///|
/// Validates a build package's `explode.json` (which contains every leaf part
/// including anchor parts and full 3D assembled centers) for indivisible
/// brushless motors, indivisible print-in-place stages, and explode bloat.
fn check_explode_json(
  explode_json : Json,
  layout : String,
  pip_hint : Bool,
) -> (Array[String], Array[String], Double, Double) {
  let problems : Array[String] = []
  let warnings : Array[String] = []
  let obj = match explode_json {
    Json::Object(m) => m
    _ => return (problems, warnings, 0.0, 0.0)
  }
  let max_offset_override = match obj.get("max_offset_mm") {
    Some(Json::Number(n, ..)) => Some(n)
    _ => None
  }
  let parts : Array[PartOffset] = []
  match obj.get("parts") {
    Some(Json::Object(parts_map)) =>
      for name, val in parts_map {
        match val {
          Json::Array(entries) =>
            for entry in entries {
              match entry {
                Json::Object(e) => {
                  let off = match e.get("offset") {
                    Some(Json::Array(arr)) =>
                      vec3_from_json(arr, 1000.0).unwrap_or((0.0, 0.0, 0.0))
                    _ => (0.0, 0.0, 0.0)
                  }
                  let ctr = match e.get("center") {
                    Some(Json::Array(arr)) => vec3_from_json(arr, 1000.0)
                    _ => None
                  }
                  parts.push({ name, offset_mm: off, center_mm: ctr, })
                }
                _ => ()
              }
            }
          _ => ()
        }
      }
    _ => ()
  }
  check_indivisible_motors(parts, problems)
  check_indivisible_pip_stages(parts, pip_hint, problems)
  let (max_offset_mm, assembled_extent_mm) = check_compactness(
    parts, layout, max_offset_override, 0.0, problems, warnings,
  )
  (problems, warnings, max_offset_mm, assembled_extent_mm)
}

///|
priv struct CheckResult {
  pkg : String
  ok : Bool
  layers : Int32
  problems : Array[String]
  warnings : Array[String]
  skipped : Bool
  layout : String
  max_offset_mm : Double
  assembled_extent_mm : Double
}

///|
async fn package_has_pip_cartridge(pkg : String) -> Bool {
  let printable_dir = pkg + "/printable"
  let entries = @fs.readdir(printable_dir) catch { _ => [] }
  for name in entries {
    let lower = name.to_lower()
    if lower.contains("cartridge") {
      return true
    }
  }
  false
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
        warnings: [],
        skipped: true,
        layout: "coaxial",
        max_offset_mm: 0.0,
        assembled_extent_mm: 0.0,
      }
    }
    return {
      pkg,
      ok: false,
      layers: 0,
      problems: ["missing \{plan_path}"],
      warnings: [],
      skipped: false,
      layout: "coaxial",
      max_offset_mm: 0.0,
      assembled_extent_mm: 0.0,
    }
  }
  let text = (@fs.read_file(plan_path) catch {
    err =>
      return {
        pkg,
        ok: false,
        layers: 0,
        problems: ["cannot read \{plan_path}: \{err}"],
        warnings: [],
        skipped: false,
        layout: "coaxial",
        max_offset_mm: 0.0,
        assembled_extent_mm: 0.0,
      }
  }).text() catch {
    err =>
      return {
        pkg,
        ok: false,
        layers: 0,
        problems: ["cannot decode \{plan_path}: \{err}"],
        warnings: [],
        skipped: false,
        layout: "coaxial",
        max_offset_mm: 0.0,
        assembled_extent_mm: 0.0,
      }
  }
  let plan = @json.parse(text) catch {
    err =>
      return {
        pkg,
        ok: false,
        layers: 0,
        problems: ["cannot read \{plan_path}: \{err}"],
        warnings: [],
        skipped: false,
        layout: "coaxial",
        max_offset_mm: 0.0,
        assembled_extent_mm: 0.0,
      }
  }
  let details = check_plan_detailed(plan)
  let problems = details.problems
  let mut warnings = details.warnings
  let mut max_offset_mm = details.max_offset_mm
  let mut assembled_extent_mm = details.assembled_extent_mm
  let pip_hint = details.pip_hint || package_has_pip_cartridge(pkg)
  let explode_path = pkg + "/" + EXPLODE_JSON_NAME
  // Skip explode.json when it is older than explode-plan.json (e.g. during
  // --generate-only before --post-only regenerates explode.json from GLB).
  let explode_fresh = if @fs.exists(explode_path) {
    let plan_mt = @fs.mtime(plan_path) catch { _ => (0L, 0) }
    let exp_mt = @fs.mtime(explode_path) catch { _ => (0L, 0) }
    exp_mt.0 > plan_mt.0 || (exp_mt.0 == plan_mt.0 && exp_mt.1 >= plan_mt.1)
  } else {
    false
  }
  if explode_fresh {
    let raw_explode = (@fs.read_file(explode_path) catch {
      _ =>
        return {
          pkg,
          ok: problems.length() == 0,
          layers: details.layers,
          problems,
          warnings,
          skipped: false,
          layout: details.layout,
          max_offset_mm,
          assembled_extent_mm,
        }
    }).text() catch {
      _ => ""
    }
    if raw_explode != "" {
      let parsed = @json.parse(raw_explode) catch { _ => Json::null() }
      let (ej_probs, ej_warns, ej_max, ej_ext) = check_explode_json(
        parsed,
        details.layout,
        pip_hint,
      )
      for p in ej_probs {
        push_unique(problems, p)
      }
      // Prefer full 3D compactness warnings from explode.json over 1D plan warnings.
      warnings = ej_warns
      if ej_max > 0.0 {
        max_offset_mm = ej_max
      }
      if ej_ext > 0.0 {
        assembled_extent_mm = ej_ext
      }
    }
  }
  {
    pkg,
    ok: problems.length() == 0,
    layers: details.layers,
    problems,
    warnings,
    skipped: false,
    layout: details.layout,
    max_offset_mm,
    assembled_extent_mm,
  }
}

///|
fn result_to_json(r : CheckResult) -> String {
  let probs = r.problems.map(fn(p) { "\"\{json_escape(p)}\"" }).join(", ")
  let warns = r.warnings.map(fn(w) { "\"\{json_escape(w)}\"" }).join(", ")
  "    {\n" +
  "      \"package\": \"\{json_escape(r.pkg)}\",\n" +
  "      \"ok\": \{r.ok},\n" +
  "      \"layers\": \{r.layers},\n" +
  "      \"problems\": [\{probs}],\n" +
  "      \"warnings\": [\{warns}],\n" +
  "      \"skipped\": \{r.skipped},\n" +
  "      \"layout\": \"\{json_escape(r.layout)}\",\n" +
  "      \"max_offset_mm\": \{fmt_2(r.max_offset_mm)},\n" +
  "      \"assembled_extent_mm\": \{fmt_2(r.assembled_extent_mm)}\n" +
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
      if r.max_offset_mm > 0.0 && r.assembled_extent_mm > 0.0 {
        let ratio = r.max_offset_mm / r.assembled_extent_mm
        println(
          "  compactness: max_offset=\{fmt_2(r.max_offset_mm)} mm, extent=\{fmt_2(r.assembled_extent_mm)} mm (\{fmt_2(ratio)}x)",
        )
      }
      for w in r.warnings {
        println("  WARNING: \{w}")
      }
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
