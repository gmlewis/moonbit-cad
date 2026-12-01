///|
/// One node in the canonical `explode-offsets.json` contract. All three
/// explode mechanisms emit this value, so no plan is ever reconstructed from
/// comparing an assembled STEP against an exploded STEP.
pub(all) struct ExplodeOffsetNode {
  name : String
  offset_mm : (Double, Double, Double)
  assembled_center_mm : (Double, Double, Double)?
  color : @step_cad.Rgb?
}

///|
pub fn ExplodeOffsetNode::new(
  name~ : String,
  offset_mm~ : (Double, Double, Double),
  assembled_center_mm~ : (Double, Double, Double)? = None,
  color~ : @step_cad.Rgb? = None,
) -> ExplodeOffsetNode {
  { name, offset_mm, assembled_center_mm, color, }
}

///|
/// The single declared output of an explode: explicit per-node offsets plus
/// the layout class that tells `check_explode.py` which geometric rules apply.
pub(all) struct ExplodeOffsets {
  layout : String
  source : String
  nodes : Array[ExplodeOffsetNode]
}

///|
/// A collision-free coaxial stack (mechanism 1).
pub fn ExplodeOffsets::coaxial(
  nodes : Array[ExplodeOffsetNode],
) -> ExplodeOffsets {
  { layout: "coaxial", source: "declared", nodes, }
}

///|
/// A hand-tuned radial or mate-axis explosion (mechanisms 2 and 3).
pub fn ExplodeOffsets::freeform(
  nodes : Array[ExplodeOffsetNode],
) -> ExplodeOffsets {
  { layout: "freeform", source: "declared", nodes, }
}

///|
fn offsets_json_object(entries : Array[(String, @json.Json)]) -> @json.Json {
  let map : Map[String, @json.Json] = Map([])
  for entry in entries {
    map.set(entry.0, entry.1)
  }
  @json.Json::object(map)
}

///|
fn offsets_json_vec3(v : (Double, Double, Double)) -> @json.Json {
  @json.Json::array([
    @json.Json::number(v.0),
    @json.Json::number(v.1),
    @json.Json::number(v.2),
  ])
}

///|
fn offset_node_json(n : ExplodeOffsetNode) -> @json.Json {
  let center = match n.assembled_center_mm {
    Some(c) => offsets_json_vec3(c)
    None => @json.Json::null()
  }
  let color = match n.color {
    Some(c) => offsets_json_vec3(c.channels())
    None => @json.Json::null()
  }
  offsets_json_object([
    ("name", @json.Json::string(n.name)),
    ("offset_mm", offsets_json_vec3(n.offset_mm)),
    ("assembled_center_mm", center),
    ("color", color),
  ])
}

///|
/// Serializes the canonical offsets document consumed by
/// `scripts/explode_offsets.py`.
pub fn ExplodeOffsets::to_json(self : ExplodeOffsets) -> String {
  offsets_json_object([
    ("schema", @json.Json::string("gmlewis/cad/explode-offsets@1")),
    ("layout", @json.Json::string(self.layout)),
    ("source", @json.Json::string(self.source)),
    ("nodes", @json.Json::array(self.nodes.map(offset_node_json))),
  ]).stringify()
}
