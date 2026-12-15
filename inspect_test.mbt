///|
fn jfield(json : @json.Json, key : String) -> @json.Json {
  match json {
    @json.Json::Object(map) =>
      match map.get(key) {
        Some(value) => value
        None => abort("missing JSON field '" + key + "'")
      }
    _ => abort("expected a JSON object")
  }
}

///|
fn jnum(json : @json.Json) -> Double {
  match json {
    @json.Json::Number(value, ..) => value
    _ => abort("expected a JSON number")
  }
}

///|
fn jstr(json : @json.Json) -> String {
  match json {
    @json.Json::String(value) => value
    _ => abort("expected a JSON string")
  }
}

///|
fn jbool(json : @json.Json) -> Bool {
  match json {
    @json.Json::True => true
    @json.Json::False => false
    _ => abort("expected a JSON boolean")
  }
}

///|
fn jarr(json : @json.Json) -> Array[@json.Json] {
  match json {
    @json.Json::Array(values) => values
    _ => abort("expected a JSON array")
  }
}

///|
/// Canonical, human-readable form of an inspect document, so the checked-in
/// fixture can be pretty-printed while the comparison stays exact.
fn inspect_canonical(text : String) -> String {
  let json = @json.parse(text) catch {
    err => abort("invalid inspect JSON: \{err}")
  }

  //
  json.stringify(indent=2)
}

///|
async test "inspect example fixture matches a freshly generated document" {
  let path = "schemas/inspect.example.json"
  let expected = @fs.read_file(path).text() catch {
    err => abort("cannot read \{path}: \{err}")
  }
  assert_eq(
    inspect_canonical(build_test_component().inspect_json()),
    inspect_canonical(expected),
  )
}

///|
test "inspect json declares its schema first" {
  let doc = analysis_arm(10.0).inspect_json()
  let json = @json.parse(doc)
  let keys : Array[String] = []
  match json {
    @json.Json::Object(map) => map.each(fn(key, _) { keys.push(key) })
    _ => abort("expected a JSON object")
  }
  assert_eq(keys[0], "schema")
  assert_eq(jstr(jfield(json, "schema")), "gmlewis/cad/inspect@1")
  for
    key in [
      "name", "total_mass_kg", "com_m", "inertia_kgm2", "world_bbox_mm", "links",
      "joints", "torque_margins", "printable_parts", "interference_summary", "bom",
      "views", "view_files",
    ] {
    assert_true(keys.contains(key))
  }
}

///|
test "inspect json exposes the statics summary" {
  let json = @json.parse(analysis_arm(10.0).inspect_json())
  assert_eq(jstr(jfield(json, "name")), "base")
  assert_true((jnum(jfield(json, "total_mass_kg")) - 2.0).abs() < 1.0e-9)
  let com = jarr(jfield(json, "com_m"))
  assert_eq(com.length(), 3)
  assert_true((jnum(com[0]) - 0.5).abs() < 1.0e-9)
  assert_eq(jarr(jfield(json, "world_bbox_mm")).length(), 6)
  assert_true(jarr(jfield(json, "links")).length() > 0)
  let joints = jarr(jfield(json, "joints"))
  assert_eq(joints.length(), 1)
  assert_eq(jstr(jfield(joints[0], "name")), "arm_joint")
  assert_eq(jstr(jfield(joints[0], "type")), "revolute")
  let margins = jarr(jfield(json, "torque_margins"))
  assert_eq(margins.length(), 1)
  let tau = jnum(jfield(margins[0], "tau_static_nm"))
  assert_true((tau - 9.80665).abs() < 1.0e-4)
  assert_false(jbool(jfield(margins[0], "ok")))
  let interference = jfield(json, "interference_summary")
  assert_eq(jnum(jfield(interference, "collisions")), 0.0)
  let pairs = jarr(jfield(interference, "pairs"))
  assert_eq(pairs.length(), 0)
  assert_true(jfield(interference, "min_clearance_mm") is @json.Json::Null)
  let views = jarr(jfield(json, "views"))
  let has_iso = views.fold(init=false, fn(acc, view) {
    acc || view is @json.Json::String("iso")
  })
  assert_true(has_iso)
  let view_files = jarr(jfield(json, "view_files"))
  assert_eq(view_files.length(), 5)
  assert_true(view_files[0] is @json.Json::String("views/iso.png"))
  assert_true(view_files[4] is @json.Json::String("views/exploded.png"))
}

///|
test "inspect json lists printable parts with bed fit and mass" {
  let json = @json.parse(build_test_component().inspect_json())
  let parts = jarr(jfield(json, "printable_parts"))
  assert_eq(parts.length(), 1)
  let plate = parts[0]
  assert_eq(jstr(jfield(plate, "part_number")), "PLATE-1")
  assert_eq(jarr(jfield(plate, "bbox_mm")).length(), 3)
  assert_true(jbool(jfield(plate, "fits_bed")))
  assert_true(jnum(jfield(plate, "est_mass_g")) > 0.0)
  assert_true(jnum(jfield(jfield(json, "bom"), "lines")) > 0.0)
}

///|
test "inspect json reports overlapping pairs with volumes" {
  let a = @cad.Component::new("part_a").add_body(
    @cad.BodyPart::box_mm("a", 20.0, 20.0, 20.0),
  )
  let b = @cad.Component::new("part_b").add_body(
    @cad.BodyPart::box_mm("b", 20.0, 20.0, 20.0, x_mm=5.0),
  )
  let comp = @cad.Component::new("overlap")
    .attach(
      "a",
      parent_mate="origin",
      a,
      child_mate="origin",
      spec=@cad.JointSpec::fixed(),
    )
    .attach(
      "b",
      parent_mate="origin",
      b,
      child_mate="origin",
      spec=@cad.JointSpec::fixed(),
    )
  let json = @json.parse(comp.inspect_json(joint_positions=Map([])))
  let interference = jfield(json, "interference_summary")
  assert_eq(jnum(jfield(interference, "collisions")), 1.0)
  let pairs = jarr(jfield(interference, "pairs"))
  assert_eq(pairs.length(), 1)
  let pair = pairs[0]
  let names = [jstr(jfield(pair, "a")), jstr(jfield(pair, "b"))]
  names.sort()
  assert_eq(names, ["part_a", "part_b"])
  assert_true((jnum(jfield(pair, "volume_mm3")) - 6000.0).abs() < 1.0e-9)
}
