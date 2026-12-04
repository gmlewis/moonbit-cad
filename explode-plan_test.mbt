///|
/// Tests for the declared-offsets plan builder (`explode-plan.mbt`).
fn offsets_doc(
  nodes_json : String,
  layout~ : String = "freeform",
) -> @json.Json {
  let doc = try! @json.parse(
    "{\"schema\":\"gmlewis/cad/explode-offsets@1\",\"layout\":\"\{layout}\",\"source\":\"declared\",\"nodes\":[\{nodes_json}]}",
  )

  //
  doc
}

///|
test "validate accepts a declared offsets document" {
  let doc = offsets_doc(
    "{\"name\":\"base\",\"offset_mm\":[0.0,0.0,0.0]}," +
    "{\"name\":\"wheel\",\"offset_mm\":[0.0,0.0,120.0],\"assembled_center_mm\":[0.0,0.0,30.0],\"color\":[0.1,0.2,0.3]}",
  )
  assert_eq(@cad.validate_explode_offsets(doc), [])
}

///|
test "validate rejects malformed documents" {
  let cases = [
    "{\"schema\":\"wrong\",\"nodes\":[]}", "{\"schema\":\"gmlewis/cad/explode-offsets@1\",\"nodes\":[{\"name\":\"\",\"offset_mm\":[0,0,0]}]}",
    "{\"schema\":\"gmlewis/cad/explode-offsets@1\",\"nodes\":[{\"name\":\"a\",\"offset_mm\":[0,0]}]}",
    "{\"schema\":\"gmlewis/cad/explode-offsets@1\",\"nodes\":\"not a list\"}", "{\"schema\":\"gmlewis/cad/explode-offsets@1\",\"nodes\":[{\"name\":\"a\",\"offset_mm\":[0,0,\"x\"]}]}",
    "{\"schema\":\"gmlewis/cad/explode-offsets@1\",\"layout\":\"sideways\",\"nodes\":[]}",
  ]
  for text in cases {
    let doc = try! @json.parse(text)
    assert_true(@cad.validate_explode_offsets(doc).length() > 0)
  }
}

///|
test "validate allows duplicate names (instanced solids)" {
  let doc = offsets_doc(
    "{\"name\":\"standoff/body\",\"offset_mm\":[0,0,0]}," +
    "{\"name\":\"standoff/body\",\"offset_mm\":[0,0,20.0]}",
  )
  assert_eq(@cad.validate_explode_offsets(doc), [])
}

///|
test "build plan emits the canonical schema and layout" {
  let doc = offsets_doc(
    "{\"name\":\"a\",\"offset_mm\":[0,0,0],\"assembled_center_mm\":[0,0,10]}," +
    "{\"name\":\"b\",\"offset_mm\":[0,0,50],\"assembled_center_mm\":[0,0,20],\"color\":[0.5,0.5,0.5]}",
    layout="coaxial",
  )
  let plan = @cad.build_explode_plan(doc, example="demo")
  let obj = match plan {
    @json.Json::Object(map) => map
    _ => abort("expected object")
  }
  assert_eq(json_string(obj.get("schema")), "gmlewis/cad/explode-plan@1")
  assert_eq(json_string(obj.get("layout")), "coaxial")
  assert_eq(json_string(obj.get("source")), "declared")
  assert_eq(json_string(obj.get("example")), "demo")
  let layers = match obj.get("layers") {
    Some(@json.Json::Array(items)) => items
    _ => abort("missing layers")
  }
  assert_eq(layers.length(), 2)
}

///|
test "bucket path groups identical offsets and sorts by final span" {
  let doc = offsets_doc(
    "{\"name\":\"base\",\"offset_mm\":[0,0,0],\"assembled_center_mm\":[0,0,10]}," +
    "{\"name\":\"screw1\",\"offset_mm\":[0,0,80],\"assembled_center_mm\":[0,0,30]}," +
    "{\"name\":\"screw2\",\"offset_mm\":[0,0,80],\"assembled_center_mm\":[1,0,30]}," +
    "{\"name\":\"motor\",\"offset_mm\":[0,0,-100],\"assembled_center_mm\":[0,0,20]}",
  )
  let plan = @cad.build_explode_plan(doc, example="demo")
  let layers = plan_layers(plan)
  assert_eq(layers.length(), 3)
  // sorted by final_span_mm[0] ascending
  assert_eq(layer_span(layers[0], "final_span_mm").0, -80.0)
  assert_eq(layer_names(layers[1]).length(), 1)
  assert_eq(layer_names(layers[2]).length(), 2)
}

///|
test "declared layers pass through verbatim and keep their order key" {
  let doc = try! @json.parse(
    "{\"schema\":\"gmlewis/cad/explode-offsets@1\",\"layout\":\"coaxial\",\"source\":\"stack\",\"nodes\":[{\"name\":\"a\",\"offset_mm\":[0,0,10]}],\"layers\":[{\"index\":0,\"side\":1,\"label\":\"bearing\",\"reason\":\"lift\",\"matched_names\":[\"a\"],\"assembled_span_mm\":[7,11],\"final_span_mm\":[15,19],\"offset_mm\":[0,0,8],\"declared_gap_mm\":10.0,\"host\":\"base\",\"slide_mm\":[0,0,0],\"color\":null}]}",
  )
  let plan = @cad.build_explode_plan(doc, example="demo")
  let layers = plan_layers(plan)
  assert_eq(layers.length(), 1)
  let layer = layers[0]
  assert_eq(layer_string(layer, "label", ""), "bearing")
  assert_eq(layer_string(layer, "host", ""), "base")
  assert_eq(layer_number(layer, "declared_gap_mm", 0.0), 10.0)
  match j_object(plan).get("source") {
    Some(@json.Json::String(s)) => assert_eq(s, "stack")
    _ => fail("missing source")
  }
}

///|
test "markdown renders the offset vector and header" {
  let doc = offsets_doc("{\"name\":\"a\",\"offset_mm\":[24.0,3.0,475.0]}")
  let plan = @cad.build_explode_plan(doc, example="demo")
  let md = @cad.explode_plan_markdown(plan)
  assert_true(md.contains("| # | Layer | Parts |"))
  assert_true(md.contains("24.0, 3.0, 475.0"))
}

///|
test "strip renders sorted layers with part counts and slide marker" {
  let doc = try! @json.parse(
    "{\"schema\":\"gmlewis/cad/explode-plan@1\",\"example\":\"demo\",\"axis\":\"z\",\"layout\":\"freeform\",\"source\":\"declared\",\"gap_mm\":0.0,\"layers\":[" +
    "{\"index\":0,\"side\":1,\"label\":\"bottom plate\",\"reason\":\"base\",\"matched_names\":[\"p0\"],\"assembled_span_mm\":[-20,-15],\"final_span_mm\":[-30,-25],\"offset_mm\":[0,0,-10],\"declared_gap_mm\":10.0,\"host\":null,\"slide_mm\":[0,0,0],\"color\":null}," +
    "{\"index\":1,\"side\":1,\"label\":\"bearing\",\"reason\":\"lift\",\"matched_names\":[\"p1\",\"p2\"],\"assembled_span_mm\":[7,11],\"final_span_mm\":[25,29],\"offset_mm\":[0,0,18],\"declared_gap_mm\":10.0,\"host\":\"base\",\"slide_mm\":[0,-135,0],\"color\":null}" +
    "],\"unmatched\":[],\"empty_layers\":[],\"host_violations\":[],\"overlapped_layers\":[],\"out_of_order\":[],\"slide_undeclared\":[]}",
  )
  let strip = @cad.explode_plan_strip(doc)
  assert_true(strip.contains("explode strip: demo"))
  assert_true(strip.contains("bottom plate"))
  assert_true(strip.contains("bearing"))
  assert_true(strip.contains("host=base"))
  assert_true(strip.contains("slide("))
  let bottom = strip.find("bottom plate").unwrap()
  let bearing = strip.find("bearing").unwrap()
  assert_true(bottom < bearing)
}

///|
test "embed inserts the section once and is idempotent" {
  let guide = "# Start\n\nBody text.\n"
  let once = @cad.embed_explode_plan_section(guide, "| a |\n")
  let twice = @cad.embed_explode_plan_section(once, "| a |\n")
  assert_eq(once, twice)
  assert_true(once.contains("## Exploded view"))
  assert_true(once.contains("Body text."))
}

///|
fn json_string(value : @json.Json?) -> String {
  match value {
    Some(@json.Json::String(s)) => s
    _ => abort("expected a JSON string")
  }
}

///|
fn j_object(value : @json.Json) -> Map[String, @json.Json] {
  match value {
    @json.Json::Object(map) => map
    _ => abort("expected a JSON object")
  }
}

///|
fn plan_layers(plan : @json.Json) -> Array[@json.Json] {
  match j_object(plan).get("layers") {
    Some(@json.Json::Array(items)) => items
    _ => abort("missing layers")
  }
}

///|
fn layer_string(layer : @json.Json, key : String, default : String) -> String {
  match j_object(layer).get(key) {
    Some(@json.Json::String(s)) => s
    _ => default
  }
}

///|
fn layer_number(layer : @json.Json, key : String, default : Double) -> Double {
  match j_object(layer).get(key) {
    Some(@json.Json::Number(n, ..)) => n
    _ => default
  }
}

///|
fn layer_span(layer : @json.Json, key : String) -> (Double, Double) {
  match j_object(layer).get(key) {
    Some(@json.Json::Array(items)) => {
      let a = match items.get(0) {
        Some(@json.Json::Number(n, ..)) => n
        _ => 0.0
      }
      let b = match items.get(1) {
        Some(@json.Json::Number(n, ..)) => n
        _ => 0.0
      }
      (a, b)
    }
    _ => (0.0, 0.0)
  }
}

///|
fn layer_names(layer : @json.Json) -> Array[String] {
  match j_object(layer).get("matched_names") {
    Some(@json.Json::Array(items)) => {
      let out : Array[String] = []
      for item in items {
        match item {
          @json.Json::String(s) => out.push(s)
          _ => ()
        }
      }
      out
    }
    _ => []
  }
}
