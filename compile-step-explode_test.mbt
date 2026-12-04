///|
/// A three-level tree: base -> bracket -> wheel, each attachment with a spec.
fn two_spec_assembly(
  parent : @cad.ExplodeSpec,
  child : @cad.ExplodeSpec,
) -> @cad.Component {
  let base = @cad.Component::new("base")
    .add_body(@cad.BodyPart::box_mm("base_body", 10.0, 10.0, 10.0))
    .add_mate_mm_deg("top", z=10.0, axis=(0.0, 0.0, 1.0))
  let bracket = @cad.Component::new("bracket")
    .add_body(@cad.BodyPart::box_mm("bracket_body", 10.0, 10.0, 10.0))
    .add_mate_mm_deg("hub", z=10.0, axis=(0.0, 0.0, 1.0))
  let wheel = @cad.Component::new("wheel").add_body(
    @cad.BodyPart::box_mm("wheel_body", 6.0, 6.0, 6.0),
  )

  //
  base
  .attach(
    "bracket_joint",
    parent_mate="top",
    bracket,
    child_mate="origin",
    spec=@cad.JointSpec::fixed(),
    explode=Some(parent),
  )
  .attach_to(
    "bracket",
    "wheel_joint",
    parent_mate="hub",
    wheel,
    child_mate="origin",
    spec=@cad.JointSpec::fixed(),
    explode=Some(child),
  )
}

///|
fn offset_z_of(
  offsets : Array[(String, (Double, Double, Double))],
  name : String,
) -> Double {
  for entry in offsets {
    if entry.0 == name {
      return entry.1.2
    }
  }
  -1.0
}

///|
test "explode_offsets emits one explicit entry per node" {
  let comp = two_spec_assembly(
    @cad.ExplodeSpec::along_mate(distance_mm=10.0),
    @cad.ExplodeSpec::along_mate(distance_mm=20.0),
  )
  let offsets = comp.explode_offsets()
  assert_eq(offsets.length(), 3)
  assert_true(offset_z_of(offsets, "base_base_body") == 0.0)
  assert_true(offset_z_of(offsets, "bracket_bracket_body") == 10.0)
  assert_true(offset_z_of(offsets, "wheel_wheel_body") == 30.0)
}

///|
test "explode_offsets honours scale" {
  let comp = two_spec_assembly(
    @cad.ExplodeSpec::along_mate(distance_mm=10.0),
    @cad.ExplodeSpec::along_mate(distance_mm=20.0),
  )
  let offsets = comp.explode_offsets(scale=2.0)
  assert_true(offset_z_of(offsets, "bracket_bracket_body") == 20.0)
  assert_true(offset_z_of(offsets, "wheel_wheel_body") == 60.0)
}

///|
test "explode_diagnostics is clean for a well-formed tree" {
  let comp = two_spec_assembly(
    @cad.ExplodeSpec::along_mate(distance_mm=10.0),
    @cad.ExplodeSpec::along_mate(distance_mm=20.0),
  )
  assert_true(comp.explode_diagnostics().is_ok())
}

///|
test "explode_diagnostics flags a spec with no effect" {
  let comp = two_spec_assembly(
    @cad.ExplodeSpec::along_mate(distance_mm=0.0),
    @cad.ExplodeSpec::along_mate(distance_mm=20.0),
  )
  let diag = comp.explode_diagnostics()
  assert_true(diag.ineffective_specs.length() > 0)
  assert_true(diag.message().contains("no effect"))
  // Advisory only: a dead spec is worth reporting but must not fail a build.
  assert_true(diag.is_ok())
}

///|
test "explode_diagnostics flags a decreasing assembly order" {
  let comp = two_spec_assembly(
    @cad.ExplodeSpec::along_mate(distance_mm=10.0, order=3),
    @cad.ExplodeSpec::along_mate(distance_mm=10.0, order=1),
  )
  let diag = comp.explode_diagnostics()
  assert_true(diag.order_regressions.length() > 0)
  // Advisory only: a lower child order is a legitimate separation scale.
  assert_true(diag.is_ok())
}

///|
test "explode tree diagnostics serialize advisories for build artifacts" {
  let comp = two_spec_assembly(
    @cad.ExplodeSpec::along_mate(distance_mm=0.0),
    @cad.ExplodeSpec::along_mate(distance_mm=20.0),
  )
  let json = comp.explode_diagnostics().to_json()
  assert_true(json.contains("ineffective_specs"))
  assert_true(json.contains("no effect"))
  assert_true(json.contains("is_ok"))
}
