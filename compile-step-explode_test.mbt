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

///|
test "merge_rigid respects explode specs and gives merged fasteners unique names" {
  let screw_a = @cad.Component::new("screw_a")
    .add_body(
      @cad.BodyPart::cylinder_mm("ISO4762-M3-8/body", 3.0, 8.0).with_part_group(
        "ISO4762-M3-8",
      ),
    )
    .add_mate_mm_deg("head")
  let screw_b = @cad.Component::new("screw_b")
    .add_body(
      @cad.BodyPart::cylinder_mm("ISO4762-M3-8/body", 3.0, 8.0).with_part_group(
        "ISO4762-M3-8",
      ),
    )
    .add_mate_mm_deg("head")
  let plate = @cad.Component::new("plate")
    .add_body(@cad.BodyPart::box_mm("plate_body", 30.0, 30.0, 5.0))
    .add_mate_mm_deg("hole_a", x=-8.0, z=2.5)
    .add_mate_mm_deg("hole_b", x=8.0, z=2.5)
    .attach(
      "screw_a_merge",
      parent_mate="hole_a",
      screw_a,
      child_mate="head",
      spec=@cad.JointSpec::merge_rigid(),
      explode=Some(@cad.ExplodeSpec::offset_mm(dx=0.0, dy=0.0, dz=12.0)),
    )
    .attach(
      "screw_b_merge",
      parent_mate="hole_b",
      screw_b,
      child_mate="head",
      spec=@cad.JointSpec::merge_rigid(),
      explode=Some(@cad.ExplodeSpec::offset_mm(dx=0.0, dy=0.0, dz=18.0)),
    )
  // URDF stays compact: both screws are merged into the single `plate` link.
  let (links, joints, _) = plate.compile_links()
  assert_eq(links.length(), 1)
  assert_eq(joints.length(), 0)
  // Exploded view gives each merged screw a unique node name AND its own offset.
  let offsets = plate.explode_offsets()
  assert_eq(offsets.length(), 3)
  assert_eq(offset_z_of(offsets, "plate_plate_body"), 0.0)
  assert_eq(offset_z_of(offsets, "plate_screw_a_ISO4762-M3-8"), 12.0)
  assert_eq(offset_z_of(offsets, "plate_screw_b_ISO4762-M3-8"), 18.0)
}

///|
test "direct body whose name shares a prefix with a kinematic child keeps its own link offset" {
  let web = @cad.Component::new("gear_web")
    .add_body(@cad.BodyPart::box_mm("gear_web_plate", 10.0, 10.0, 2.0))
    .add_mate_mm_deg("mount")
  let chassis = @cad.Component::new("wall_chassis")
    .add_body(@cad.BodyPart::box_mm("gear_web_boss_r", 4.0, 4.0, 4.0))
    .add_mate_mm_deg("web_mount", z=10.0)
    .attach(
      "web_joint",
      parent_mate="web_mount",
      web,
      child_mate="mount",
      spec=@cad.JointSpec::fixed(),
      explode=Some(@cad.ExplodeSpec::offset_mm(dx=0.0, dy=0.0, dz=50.0)),
    )
  let offsets = chassis.explode_offsets()
  assert_eq(offset_z_of(offsets, "wall_chassis_gear_web_boss_r"), 0.0)
  assert_eq(offset_z_of(offsets, "gear_web_gear_web_plate"), 50.0)
}
