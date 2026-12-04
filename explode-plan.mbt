// explode-plan — canonicalize `explode-plan.json` for the explode tooling.
//
// The explode plan is derived from the declared `explode-offsets.json`; it is
// never reconstructed from the exploded STEP. Stack-authored plans pass their
// declared layers through verbatim; otherwise layers are derived by grouping
// nodes whose offset vectors coincide. Both paths produce the same schema and
// are consumed by `scripts/check_explode.py`, `scripts/explode_strip.mbtx` and
// the `START-HERE.md` "Exploded view" section.

///|
fn snap1(v : Double) -> Double {
  let r = (v * 10.0).round() / 10.0

  //
  if r == 0.0 {
    0.0
  } else {
    r
  }
}

///|
fn snap2(v : Double) -> Double {
  (v * 100.0).round() / 100.0
}

///|
fn fmt_one(v : Double) -> String {
  @step_cad.fmt_double(v, Some(0.1))
}

///|
fn fmt_g(v : Double) -> String {
  let i = v.to_int()

  //
  if i.to_double() == v {
    i.to_string()
  } else {
    v.to_string()
  }
}

///|
fn signed_fmt_one(v : Double) -> String {
  if v < 0.0 {
    "-" + fmt_one(0.0 - v)
  } else {
    "+" + fmt_one(v)
  }
}

///|
fn cmp_double(a : Double, b : Double) -> Int32 {
  if a < b {
    -1
  } else if a > b {
    1
  } else {
    0
  }
}

///|
fn cmp_int(a : Int32, b : Int32) -> Int32 {
  if a < b {
    -1
  } else if a > b {
    1
  } else {
    0
  }
}

///|
fn pad_left(s : String, width : Int32) -> String {
  if s.length() >= width {
    s
  } else {
    " ".repeat(width - s.length()) + s
  }
}

///|
fn pad_right(s : String, width : Int32) -> String {
  if s.length() >= width {
    s
  } else {
    s + " ".repeat(width - s.length())
  }
}

///|
fn span_range(lo : Double, hi : Double) -> String {
  pad_left(fmt_one(lo), 8) + ".." + pad_left(fmt_one(hi), 8)
}

///|
fn j_as_string(v : @json.Json) -> String? {
  match v {
    @json.Json::String(s) => Some(s)
    _ => None
  }
}

///|
fn j_as_number(v : @json.Json) -> Double? {
  match v {
    @json.Json::Number(n, ..) => Some(n)
    _ => None
  }
}

///|
fn j_as_array(v : @json.Json) -> Array[@json.Json]? {
  match v {
    @json.Json::Array(items) => Some(items)
    _ => None
  }
}

///|
fn j_as_object(v : @json.Json) -> Map[String, @json.Json]? {
  match v {
    @json.Json::Object(map) => Some(map)
    _ => None
  }
}

///|
fn j_vec2(values : (Double, Double)) -> @json.Json {
  @json.Json::array([@json.Json::number(values.0), @json.Json::number(values.1)])
}

///|
fn j_strings(values : Array[String]) -> @json.Json {
  @json.Json::array(values.map(fn(s) { @json.Json::string(s) }))
}

///|
fn span_pair(value : @json.Json?) -> (Double, Double) {
  match value {
    Some(json) =>
      match j_as_array(json) {
        Some(items) => {
          let at = fn(i : Int32) -> Double {
            match items.get(i) {
              Some(v) => j_as_number(v).unwrap_or(0.0)
              None => 0.0
            }
          }
          (at(0), at(1))
        }
        None => (0.0, 0.0)
      }
    None => (0.0, 0.0)
  }
}

///|
fn vec3(value : @json.Json?) -> (Double, Double, Double) {
  match value {
    Some(json) =>
      match j_as_array(json) {
        Some(items) => {
          let at = fn(i : Int32) -> Double {
            match items.get(i) {
              Some(v) => j_as_number(v).unwrap_or(0.0)
              None => 0.0
            }
          }
          (at(0), at(1), at(2))
        }
        None => (0.0, 0.0, 0.0)
      }
    None => (0.0, 0.0, 0.0)
  }
}

///|
/// Parse an `explode-offsets.json` document. Raises `ExplodeError` when the
/// text is not valid JSON; schema violations are reported by
/// `validate_explode_offsets` / `build_explode_plan`.
pub fn parse_explode_offsets(text : String) -> @json.Json raise ExplodeError {
  @json.parse(text) catch {
    err => raise ExplodeError("explode-offsets.json is not valid JSON: \{err}")
  }
}

///|
/// Validate a decoded explode-offsets document. Returns the list of problems;
/// an empty array means the document is valid. Duplicate node names are
/// allowed: instanced STEP solids share a product name, so the contract is a
/// list of entries rather than a map.
pub fn validate_explode_offsets(doc : @json.Json) -> Array[String] {
  let problems : Array[String] = []
  match j_as_object(doc) {
    None => {
      problems.push("offsets document must be an object")
      return problems
    }
    Some(map) => {
      match map.get("schema") {
        Some(@json.Json::String(s)) =>
          if s != "gmlewis/cad/explode-offsets@1" {
            problems.push(
              "unexpected schema '\{s}'; expected 'gmlewis/cad/explode-offsets@1'",
            )
          }
        Some(_) => problems.push("schema must be a string")
        None =>
          problems.push(
            "missing schema; expected 'gmlewis/cad/explode-offsets@1'",
          )
      }
      match map.get("layout") {
        None => ()
        Some(value) =>
          match j_as_string(value) {
            Some("coaxial") | Some("freeform") => ()
            Some(s) => problems.push("unexpected layout '\{s}'")
            None => problems.push("layout must be a string")
          }
      }
      match map.get("nodes") {
        None => problems.push("missing 'nodes' array")
        Some(value) =>
          match j_as_array(value) {
            None => problems.push("'nodes' must be an array")
            Some(nodes) =>
              for i, node in nodes {
                match j_as_object(node) {
                  None => problems.push("node \{i} is not an object")
                  Some(node_map) => {
                    match node_map.get("name") {
                      Some(@json.Json::String(s)) =>
                        if s == "" {
                          problems.push("node \{i} has an empty name")
                        }
                      Some(_) =>
                        problems.push("node \{i} has a non-string name")
                      None => problems.push("node \{i} has no name")
                    }
                    match node_map.get("offset_mm") {
                      Some(value) =>
                        match j_as_array(value) {
                          Some(values) => {
                            let mut ok = values.length() == 3
                            if ok {
                              for v in values {
                                match j_as_number(v) {
                                  Some(n) =>
                                    if !offset_is_finite(n) {
                                      ok = false
                                    }
                                  None => ok = false
                                }
                              }
                            }
                            if !ok {
                              problems.push(
                                "node \{i} has an invalid offset_mm",
                              )
                            }
                          }
                          None =>
                            problems.push("node \{i} has an invalid offset_mm")
                        }
                      None =>
                        problems.push("node \{i} has an invalid offset_mm")
                    }
                    match node_map.get("assembled_center_mm") {
                      None => ()
                      Some(@json.Json::Null) => ()
                      Some(value) =>
                        match j_as_array(value) {
                          Some(values) =>
                            if values.length() != 3 {
                              problems.push(
                                "node \{i} has an invalid assembled_center_mm",
                              )
                            }
                          None =>
                            problems.push(
                              "node \{i} has an invalid assembled_center_mm",
                            )
                        }
                    }
                  }
                }
              }
          }
      }
    }
  }

  //
  problems
}

///|
fn nodes_array(doc : @json.Json) -> Array[@json.Json] {
  match j_as_object(doc) {
    Some(map) =>
      match map.get("nodes") {
        Some(@json.Json::Array(arr)) => arr
        _ => []
      }
    None => []
  }
}

///|
fn declared_layers(doc : @json.Json) -> Array[@json.Json] {
  match j_as_object(doc) {
    Some(map) =>
      match map.get("layers") {
        Some(@json.Json::Array(arr)) => arr
        _ => []
      }
    None => []
  }
}

///|
fn offset_of_node(node : @json.Json) -> (Double, Double, Double) {
  match j_as_object(node) {
    Some(map) => vec3(map.get("offset_mm"))
    None => (0.0, 0.0, 0.0)
  }
}

///|
fn center_z_of_node(node : @json.Json) -> Double {
  match j_as_object(node) {
    Some(map) => vec3(map.get("assembled_center_mm")).2
    None => 0.0
  }
}

///|
fn name_of_node(node : @json.Json) -> String {
  match j_as_object(node) {
    Some(map) =>
      match map.get("name") {
        Some(@json.Json::String(s)) => s
        _ => ""
      }
    None => ""
  }
}

///|
fn color_of_node(node : @json.Json) -> @json.Json? {
  match j_as_object(node) {
    Some(map) =>
      match map.get("color") {
        None | Some(@json.Json::Null) => None
        Some(c) => Some(c)
      }
    None => None
  }
}

///|
/// Group nodes into layers by identical (rounded) offset vector, preserving
/// first-seen order — mirrors the canonical bucket pass.
fn bucket_layers(nodes : Array[@json.Json]) -> Array[@json.Json] {
  let order : Array[String] = []
  let buckets : Map[String, Array[@json.Json]] = Map([])
  let deltas : Map[String, (Double, Double, Double)] = Map([])
  for node in nodes {
    let (dx0, dy0, dz0) = offset_of_node(node)
    let dx = snap1(dx0)
    let dy = snap1(dy0)
    let dz = snap1(dz0)
    let key = "\{dx},\{dy},\{dz}"
    match buckets.get(key) {
      Some(list) => list.push(node)
      None => {
        buckets[key] = [node]
        deltas[key] = (dx, dy, dz)
        order.push(key)
      }
    }
  }
  let layers : Array[@json.Json] = []
  let mut index = 0
  for key in order {
    let members = match buckets.get(key) {
      Some(list) => list
      None => []
    }
    let (dx, dy, dz) = deltas.get(key).unwrap()
    let centers = members.map(center_z_of_node)
    let mut lo = centers[0]
    let mut hi = centers[0]
    for c in centers {
      if c < lo {
        lo = c
      }
      if c > hi {
        hi = c
      }
    }
    let names : Array[String] = members.map(name_of_node)
    let mut color : @json.Json? = None
    for m in members {
      match color {
        Some(_) => break
        None =>
          match color_of_node(m) {
            Some(c) => color = Some(c)
            None => ()
          }
      }
    }
    let sign = if dz >= 0.0 { "+" } else { "-" }
    let label = "layer Δz=" + sign + fmt_one(dz.abs()) + " mm"
    let reason = "parts displaced by (\{signed_fmt_one(dx)}, \{signed_fmt_one(dy)}, \{signed_fmt_one(dz)}) mm from the assembled pose."
    let color_json = match color {
      Some(c) => c
      None => @json.Json::null()
    }
    layers.push(
      offsets_json_object([
        ("index", @json.Json::number(index.to_double())),
        ("side", @json.Json::number(if dz >= 0.0 { 1.0 } else { -1.0 })),
        ("label", @json.Json::string(label)),
        ("reason", @json.Json::string(reason)),
        ("matched_names", j_strings(names)),
        ("assembled_span_mm", j_vec2((snap2(lo), snap2(hi)))),
        ("final_span_mm", j_vec2((snap2(lo + dz), snap2(hi + dz)))),
        ("offset_mm", offsets_json_vec3((dx, dy, dz))),
        ("declared_gap_mm", @json.Json::number(0.0)),
        ("host", @json.Json::null()),
        ("slide_mm", offsets_json_vec3((dx, dy, 0.0))),
        ("color", color_json),
      ]),
    )
    index = index + 1
  }

  //
  layers
}

///|
fn plan_layer_span_lo(layer : @json.Json) -> Double {
  match j_as_object(layer) {
    Some(map) => span_pair(map.get("final_span_mm")).0
    None => 0.0
  }
}

///|
/// Sort layers by `final_span_mm[0]`, preserving declaration order on ties.
fn sorted_layers(layers : Array[@json.Json]) -> Array[@json.Json] {
  let decorated = layers.mapi(fn(i, layer) {
    (i, plan_layer_span_lo(layer), layer)
  })
  decorated.sort_by(fn(a, b) {
    let primary = cmp_double(a.1, b.1)
    if primary != 0 {
      primary
    } else {
      cmp_int(a.0, b.0)
    }
  })

  //
  decorated.map(fn(entry) { entry.2 })
}

///|
/// DOC: Canonical plan build.
pub fn build_explode_plan(
  doc : @json.Json,
  example~ : String = "",
) -> @json.Json raise ExplodeError {
  let problems = validate_explode_offsets(doc)
  if problems.length() > 0 {
    raise ExplodeError("invalid explode offsets:\n  " + problems.join("\n  "))
  }
  let map = match j_as_object(doc) {
    Some(m) => m
    None => abort("unreachable: validated document")
  }
  let layout = match map.get("layout") {
    Some(@json.Json::String(s)) => s
    _ => "freeform"
  }
  let source = match map.get("source") {
    Some(@json.Json::String(s)) => s
    _ => "declared"
  }
  let declared = declared_layers(doc)
  let layers = if declared.length() > 0 {
    declared
  } else {
    bucket_layers(nodes_array(doc))
  }
  let sorted = sorted_layers(layers)

  //
  offsets_json_object([
    ("schema", @json.Json::string("gmlewis/cad/explode-plan@1")),
    ("example", @json.Json::string(example)),
    ("axis", @json.Json::string("z")),
    ("layout", @json.Json::string(layout)),
    ("source", @json.Json::string(source)),
    ("gap_mm", @json.Json::number(0.0)),
    ("anchor_names", j_strings([])),
    ("anchor_assembled_span_mm", j_vec2((0.0, 0.0))),
    ("layers", @json.Json::array(sorted)),
    ("unmatched", j_strings([])),
    ("empty_layers", @json.Json::array([])),
    ("host_violations", @json.Json::array([])),
    ("overlapped_layers", @json.Json::array([])),
    ("out_of_order", @json.Json::array([])),
    ("slide_undeclared", @json.Json::array([])),
  ])
}

///|
fn plan_layers(plan : @json.Json) -> Array[@json.Json] {
  match j_as_object(plan) {
    Some(map) =>
      match map.get("layers") {
        Some(@json.Json::Array(layers)) => layers
        _ => []
      }
    None => []
  }
}

///|
fn layer_string(layer : @json.Json, key : String, default : String) -> String {
  match j_as_object(layer) {
    Some(map) =>
      match map.get(key) {
        Some(@json.Json::String(s)) => s
        _ => default
      }
    None => default
  }
}

///|
fn layer_number(layer : @json.Json, key : String, default : Double) -> Double {
  match j_as_object(layer) {
    Some(map) =>
      match map.get(key) {
        Some(v) => j_as_number(v).unwrap_or(default)
        None => default
      }
    None => default
  }
}

///|
fn layer_int(layer : @json.Json, key : String, default : Int32) -> Int32 {
  match j_as_object(layer) {
    Some(map) =>
      match map.get(key) {
        Some(@json.Json::Number(n, ..)) => n.to_int()
        _ => default
      }
    None => default
  }
}

///|
fn layer_span(layer : @json.Json, key : String) -> (Double, Double) {
  match j_as_object(layer) {
    Some(map) => span_pair(map.get(key))
    None => (0.0, 0.0)
  }
}

///|
fn layer_vec3(layer : @json.Json, key : String) -> (Double, Double, Double) {
  match j_as_object(layer) {
    Some(map) => vec3(map.get(key))
    None => (0.0, 0.0, 0.0)
  }
}

///|
fn layer_names(layer : @json.Json) -> Array[String] {
  match j_as_object(layer) {
    Some(map) =>
      match map.get("matched_names") {
        Some(@json.Json::Array(items)) => {
          let out : Array[String] = []
          for item in items {
            match j_as_string(item) {
              Some(v) => out.push(v)
              None => ()
            }
          }
          out
        }
        _ => []
      }
    None => []
  }
}

///|
fn layer_host(layer : @json.Json) -> String? {
  match j_as_object(layer) {
    Some(map) =>
      match map.get("host") {
        Some(@json.Json::String(s)) => Some(s)
        _ => None
      }
    None => None
  }
}

///|
/// Render the plan as the Markdown table embedded in `START-HERE.md`.
pub fn explode_plan_markdown(plan : @json.Json) -> String {
  let lines = [
    "| # | Layer | Parts | Offset (x,y,z) mm | Assembled Z (mm) | Final Z (mm) | Gap (mm) |",
    "| --- | --- | --- | --- | --- | --- | --- |",
  ]
  let mut i = 0
  for layer in plan_layers(plan) {
    let (dx, dy, dz) = layer_vec3(layer, "offset_mm")
    let (alo, ahi) = layer_span(layer, "assembled_span_mm")
    let (flo, fhi) = layer_span(layer, "final_span_mm")
    let offset = "\{fmt_one(dx)}, \{fmt_one(dy)}, \{fmt_one(dz)}"
    lines.push(
      "| \{i} | \{layer_string(layer, "label", "")} | \{layer_names(layer).length()} | \{offset} | \{fmt_one(alo)} .. \{fmt_one(ahi)} | \{fmt_one(flo)} .. \{fmt_one(fhi)} | 0.0 |",
    )
    i = i + 1
  }

  //
  lines.join("\n") + "\n"
}

///|
/// Render the ASCII layer strip used for quick terminal/CI review.
pub fn explode_plan_strip(plan : @json.Json) -> String {
  let (example, axis, gap) = match j_as_object(plan) {
    Some(map) => {
      let example = match map.get("example") {
        Some(@json.Json::String(s)) => s
        _ => ""
      }
      let axis = match map.get("axis") {
        Some(@json.Json::String(s)) => s
        _ => "z"
      }
      let gap = match map.get("gap_mm") {
        Some(v) => j_as_number(v).unwrap_or(0.0)
        None => 0.0
      }
      (example, axis, gap)
    }
    None => ("", "z", 0.0)
  }
  let header = pad_left("idx", 4) +
    "  " +
    pad_right("label", 28) +
    " " +
    pad_left("parts", 5) +
    "  " +
    pad_left("assembled Z", 18) +
    "  " +
    pad_left("final Z", 18) +
    "  " +
    pad_left("gap", 6)
  let lines = [
    "explode strip: \{example}  axis=\{axis}  gap=\{fmt_g(gap)} mm",
    header,
    "-".repeat(header.length()),
  ]
  let with_parts : Array[@json.Json] = []
  for layer in plan_layers(plan) {
    if layer_names(layer).length() > 0 {
      with_parts.push(layer)
    }
  }
  let sorted = sorted_layers(with_parts)
  let mut total = 0
  let mut index = 0
  for layer in sorted {
    let names = layer_names(layer)
    total = total + names.length()
    let (alo, ahi) = layer_span(layer, "assembled_span_mm")
    let (flo, fhi) = layer_span(layer, "final_span_mm")
    let gap_decl = layer_number(layer, "declared_gap_mm", gap)
    let label = layer_string(
      layer,
      "label",
      "layer \{layer_int(layer, "index", index)}",
    )
    let (sx, sy, sz) = layer_vec3(layer, "slide_mm")
    let mut note = ""
    if sx != 0.0 || sy != 0.0 || sz != 0.0 {
      note = note + "  slide(\{fmt_one(sx)},\{fmt_one(sy)},\{fmt_one(sz)})"
    }
    match layer_host(layer) {
      Some(host) => note = note + "  host=\{host}"
      None => ()
    }
    lines.push(
      pad_left(index.to_string(), 4) +
      "  " +
      pad_right(label, 28) +
      " " +
      pad_left(names.length().to_string(), 5) +
      "  " +
      pad_left(span_range(alo, ahi), 18) +
      "  " +
      pad_left(span_range(flo, fhi), 18) +
      "  " +
      pad_left(fmt_one(gap_decl), 6) +
      note,
    )
    index = index + 1
  }
  lines.push("")
  lines.push("\{sorted.length()} layers, \{total} parts")

  //
  lines.join("\n") + "\n"
}

///|
/// Insert the "Exploded view" section into a `START-HERE.md` text. Idempotent:
/// text that already contains the section is returned unchanged.
pub fn embed_explode_plan_section(
  guide : String,
  plan_markdown : String,
) -> String {
  if guide.contains("## Exploded view") {
    return guide
  }
  let trimmed = guide.trim().to_owned()

  //
  trimmed +
  "\n\n## Exploded view\n\nGenerated from the declared `explode-offsets.json`; do not edit by hand.\n\n" +
  plan_markdown
}
