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
test "inspect json states its analysis assumptions" {
  let boxes = @cad.Component::new("boxes")
    .add_body(@cad.BodyPart::box_mm("block", 40.0, 30.0, 20.0))
    .add_body(@cad.BodyPart::cylinder_mm("pin", 8.0, 40.0))
  let analysis = jfield(@json.parse(boxes.inspect_json()), "analysis")
  // Analytic boxes and cylinders carry closed-form inertials, and both are
  // glTF-safe, so neither assumption flag is set.
  assert_false(jbool(jfield(analysis, "inertia_from_bounding_box")))
  assert_eq(jstr(jfield(analysis, "statics")), "gravity_only")
  assert_false(jbool(jfield(analysis, "gltf_proxies")))
  // BodyPart::tube_mm uses Inertial::from_tube_density (exact hollow-cylinder
  // inertia), so it must not be flagged as inertia_from_bounding_box.
  let tubed = boxes.add_body(@cad.BodyPart::tube_mm("sleeve", 20.0, 12.0, 30.0))
  let tube_analysis = jfield(@json.parse(tubed.inspect_json()), "analysis")
  assert_false(jbool(jfield(tube_analysis, "inertia_from_bounding_box")))
  let profiled = boxes.add_body(
    @cad.BodyPart::extruded_profile_mm(
      "plate",
      [(0.0, 0.0), (40.0, 0.0), (40.0, 20.0), (0.0, 20.0)],
      5.0,
    ),
  )
  let profile_analysis = jfield(
    @json.parse(profiled.inspect_json()),
    "analysis",
  )
  assert_true(jbool(jfield(profile_analysis, "inertia_from_bounding_box")))
  // A linear profile extrusion tessellates directly, so no proxy is needed.
  assert_false(jbool(jfield(profile_analysis, "gltf_proxies")))
  let revolved = boxes.add_body(
    @cad.BodyPart::from_scene_node(
      @step_cad.RevolvedProfile::sphere(20.0).as_shape().with_name("ball"),
    ),
  )
  let revolved_analysis = jfield(
    @json.parse(revolved.inspect_json()),
    "analysis",
  )
  // A revolved solid tessellates natively in glTF, so no proxy is needed.
  assert_false(jbool(jfield(revolved_analysis, "gltf_proxies")))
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
fn jhas(json : @json.Json, key : String) -> Bool {
  match json {
    @json.Json::Object(map) =>
      match map.get(key) {
        Some(_) => true
        None => false
      }
    _ => abort("expected a JSON object")
  }
}

///|
test "inspect json reports a declared tolerance stack-up" {
  let plain = @cad.Component::new("plain")
    .add_body(@cad.BodyPart::box_mm("block", 40.0, 30.0, 20.0))
    .add_fit(
      @cad.Fit::new(
        "bore",
        @cad.FitClass::Clearance,
        nominal_mm=10.0,
        min_mm=9.9,
        max_mm=10.1,
      ),
    )
  // No chain declared: the key is absent, so the document says nothing about a
  // stack-up instead of reporting an empty one.
  assert_false(jhas(@json.parse(plain.inspect_json()), "stack_up"))
  let doc = @json.parse(
    plain.with_stack_chain(names=["bore"], limit_mm=0.2).inspect_json(),
  )
  assert_true(jhas(doc, "stack_up"))
  let stack = jfield(doc, "stack_up")
  let gaps = jarr(jfield(stack, "gaps"))
  assert_eq(gaps.length(), 1)
  assert_eq(jstr(jfield(gaps[0], "name")), "bore")
  assert_true((jnum(jfield(gaps[0], "nominal")) - 10.0).abs() < 1.0e-12)
  // [9.9, 10.1] is a 0.2 mm band, so the half-range is 0.1 mm, and one gap
  // makes the worst case and the RSS both 0.1 mm.
  assert_true((jnum(jfield(gaps[0], "half_range")) - 0.1).abs() < 1.0e-12)
  assert_true((jnum(jfield(stack, "worst_case_mm")) - 0.1).abs() < 1.0e-12)
  assert_true((jnum(jfield(stack, "rss_mm")) - 0.1).abs() < 1.0e-12)
  assert_true((jnum(jfield(stack, "limit_mm")) - 0.2).abs() < 1.0e-12)
  assert_true(jbool(jfield(stack, "ok")))
  // A limit the worst case exceeds flips only the verdict.
  let tight = @json.parse(
    plain.with_stack_chain(names=["bore"], limit_mm=0.05).inspect_json(),
  )
  assert_false(jbool(jfield(jfield(tight, "stack_up"), "ok")))
  // Without a limit the JSON says null and the stack is still reported.
  let unlimited = @json.parse(
    plain.with_stack_chain(names=["bore"]).inspect_json(),
  )
  assert_true(
    jfield(jfield(unlimited, "stack_up"), "limit_mm") is @json.Json::Null,
  )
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
