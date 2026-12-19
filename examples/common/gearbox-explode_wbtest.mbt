///|
/// Guards the hand-tuned radial explode used by the wheel/gearbox family
/// (examples 01, 03, 04). This is a deliberately different display layout from
/// the collision-free `@cad.ExplodeStack` — fixed Z tiers, radial fan-out and
/// dashed trace sticks — so it keeps its own classification. These golden tests
/// pin the order-dependent name matching so a future cleanup cannot silently
/// drop a part to the zero offset or the default gray.
fn gear_node(name : String) -> @step_cad.SceneNode {
  @step_cad.Cylinder::new(2.0, 2.0).with_name(name).translate(z=0.0)
}

///|
fn z_offset(name : String) -> Double {
  let (_, _, dz) = gearbox_explode_offset(gear_node(name))

  //
  dz
}

///|
fn rgb(name : String) -> (Double, Double, Double) {
  gearbox_explode_color(name).channels()
}

///|
fn near(a : Double, b : Double) -> Bool {
  (a - b).abs() < 1.0e-6
}

///|
fn color_is(
  c : (Double, Double, Double),
  r : Double,
  g : Double,
  b : Double,
) -> Bool {
  near(c.0, r) && near(c.1, g) && near(c.2, b)
}

///|
test "gearbox explode offset pins the fixed Z tiers" {
  // Above the assembled position, top to bottom.
  assert_true(near(z_offset("tire_bolt_a"), 655.0))
  assert_true(near(z_offset("tire_a"), 595.0))
  assert_true(near(z_offset("tire_mount_a"), 545.0))
  assert_true(near(z_offset("collar_a"), 515.0))
  assert_true(near(z_offset("output_hub_insert_a"), 497.0))
  assert_true(near(z_offset("output_hub_a"), 475.0))
  assert_true(near(z_offset("output_bearing_a"), 442.0))
  assert_true(near(z_offset("output_cap_screw_a"), 415.0))
  assert_true(near(z_offset("output_cap_a"), 385.0))
  assert_true(near(z_offset("output_bearing_inner_a"), 360.0))
  // Below the assembled position.
  assert_true(near(z_offset("motor_cap_screw_a"), -28.0))
  assert_true(near(z_offset("rotor_adapter_a"), -78.0))
  assert_true(near(z_offset("motor_cap_a"), -28.0))
  assert_true(near(z_offset("motor_housing_a"), -260.0))
  assert_true(near(z_offset("moteus_board"), -320.0))
  assert_true(near(z_offset("moteus_shroud_a"), -375.0))
  assert_true(near(z_offset("shroud_screw_a"), -405.0))
  // The assembled casing is the stationary anchor.
  assert_true(near(z_offset("casing_body"), 0.0))
}

///|
test "gearbox explode offset resolves prefix collisions specific-first" {
  // A longer name must win over the shorter pattern it contains.
  assert_true(near(z_offset("tire_bolt_a"), 655.0))
  assert_true(near(z_offset("output_hub_insert_a"), 497.0))
  assert_true(near(z_offset("output_cap_screw_a"), 415.0))
  assert_true(near(z_offset("output_hub_set_screw_a"), 475.0))
  assert_true(near(z_offset("moteus_shroud_a"), -375.0))
  assert_true(near(z_offset("stage2_joint_screw_a"), 165.0))
  assert_true(near(z_offset("stage2_gear_a"), 195.0))
}

///|
test "gearbox explode color assigns every role a non-default color" {
  assert_true(color_is(rgb("tire_bolt_a"), 0.40, 0.75, 0.95))
  assert_true(color_is(rgb("moteus_shroud_a"), 0.26, 0.30, 0.42))
  assert_true(color_is(rgb("moteus_board"), 0.10, 0.60, 0.25))
  assert_true(color_is(rgb("tire_mount_a"), 0.68, 0.42, 0.12))
  assert_true(color_is(rgb("tire_a"), 0.08, 0.08, 0.08))
  assert_true(color_is(rgb("casing_body"), 0.12, 0.12, 0.14))
  assert_true(color_is(rgb("output_hub_a"), 0.95, 0.55, 0.15))
  assert_true(color_is(rgb("carrier_a"), 0.20, 0.80, 0.40))
}

///|
/// A one-stage fixture that reproduces the empty stage-2 band: the output
/// group sits at the absolute two-stage tier even though the present gearbox
/// has only one stage.
fn one_stage_fixture() -> @step_cad.Design {
  let nodes = [
    @step_cad.Cylinder::new(90.0, 10.0)
    .with_name("casing_body")
    .translate(z=0.0),
    @step_cad.Cylinder::new(60.0, 20.0)
    .with_name("stage1_carrier_a")
    .translate(z=20.0),
    @step_cad.Cylinder::new(50.0, 5.0)
    .with_name("output_bearing_inner_a")
    .translate(z=20.0),
    @step_cad.Cylinder::new(40.0, 10.0)
    .with_name("output_hub_a")
    .translate(z=20.0),
    @step_cad.Cylinder::new(20.0, 10.0)
    .with_name("output_hub_set_screw_a")
    .translate(x=20.0, z=20.0),
    @step_cad.Cylinder::new(70.0, 10.0).with_name("tire_a").translate(z=40.0),
    @step_cad.Cylinder::new(80.0, 20.0)
    .with_name("motor_housing_a")
    .translate(z=-20.0),
    @step_cad.Cylinder::new(70.0, 10.0)
    .with_name("moteus_shroud_a")
    .translate(z=-30.0),
  ]
  let mut design = @step_cad.Design::new(name="one-stage-fixture")
  for node in nodes {
    design = design.add(node)
  }

  //
  design
}

///|
fn exploded_offset(
  offsets : @cad.ExplodeOffsets,
  name : String,
) -> (Double, Double, Double) {
  for node in offsets.nodes {
    if node.name == name {
      return node.offset_mm
    }
  }
  (-1.0e9, -1.0e9, -1.0e9)
}

///|
/// Final Z span of a fixture node after its exploded offset is applied.
fn final_span(
  offsets : @cad.ExplodeOffsets,
  name : String,
  z0 : Double,
  z1 : Double,
) -> (Double, Double) {
  let (_, _, dz) = exploded_offset(offsets, name)
  (z0 + dz, z1 + dz)
}

///|
fn gap_is(lower_top : Double, upper_bottom : Double) -> Bool {
  near(upper_bottom - lower_top, GEARBOX_EXPLODE_GAP_MM)
}

///|
test "one-stage exploded view compacts the empty stage-2 band" {
  let offsets = gearbox_explode_offsets(one_stage_fixture())
  let (_, _, casing_dz) = exploded_offset(offsets, "casing_body")
  assert_true(near(casing_dz, 0.0))
  let (casing_bottom, casing_top) = final_span(
    offsets, "casing_body", 0.0, 10.0,
  )
  let (carrier_bottom, carrier_top) = final_span(
    offsets, "stage1_carrier_a", 20.0, 40.0,
  )
  let (bearing_bottom, bearing_top) = final_span(
    offsets, "output_bearing_inner_a", 20.0, 25.0,
  )
  let (hub_bottom, hub_top) = final_span(offsets, "output_hub_a", 20.0, 30.0)
  let (tire_bottom, _) = final_span(offsets, "tire_a", 40.0, 50.0)
  let (housing_bottom, housing_top) = final_span(
    offsets, "motor_housing_a", -20.0, 0.0,
  )
  let (shroud_bottom, shroud_top) = final_span(
    offsets, "moteus_shroud_a", -30.0, -20.0,
  )
  // Every consecutive tier keeps the declared clearance instead of the raw
  // 300+ mm empty band that the two-stage tier values leave behind.
  assert_true(gap_is(casing_top, carrier_bottom))
  assert_true(gap_is(carrier_top, bearing_bottom))
  assert_true(gap_is(bearing_top, hub_bottom))
  assert_true(gap_is(hub_top, tire_bottom))
  assert_true(gap_is(housing_top, casing_bottom))
  assert_true(gap_is(shroud_top, housing_bottom))
  assert_true(housing_bottom < housing_top)
  assert_true(shroud_bottom < shroud_top)
  assert_true(casing_bottom < casing_top)
  // The compacted view stays small compared with the raw ±650 mm tiers.
  for node in offsets.nodes {
    assert_true(node.offset_mm.2.abs() <= 80.0)
  }
}

///|
test "one-stage exploded view preserves radial set-screw fan-out" {
  let offsets = gearbox_explode_offsets(one_stage_fixture())
  let (dx, dy, _) = exploded_offset(offsets, "output_hub_set_screw_a")
  assert_true(dx > 30.0)
  assert_true(near(dy, 0.0))
}

///|
test "brushless motor stator and rotor stay together as one indivisible unit" {
  let stator_parts = [
    "wheel_gearbox_motor_stator_stator-lamination", "wheel_gearbox_motor_stator_stator-plate",
    "wheel_gearbox_motor_stator_stator-coil-1", "wheel_gearbox_motor_stator_bearing-tube",
  ]
  let rotor_parts = [
    "wheel_gearbox_motor_rotor_bell-face", "wheel_gearbox_motor_rotor_bell-skirt",
    "wheel_gearbox_motor_rotor_shaft", "wheel_gearbox_motor_rotor_rotor-magnet-1",
    "wheel_gearbox_motor_rotor_prop-adapter",
  ]
  let expected_raw = z_offset(stator_parts[0])
  assert_true(near(expected_raw, -140.0))
  for name in stator_parts {
    assert_true(near(z_offset(name), expected_raw))
  }
  for name in rotor_parts {
    assert_true(near(z_offset(name), expected_raw))
  }
  // Verify after compaction as well.
  let mut design = @step_cad.Design::new(name="motor-unit-fixture").add(
    @step_cad.Cylinder::new(90.0, 10.0)
    .with_name("wheel_gearbox_casing_body")
    .translate(z=0.0),
  )
  for name in stator_parts {
    design = design.add(
      @step_cad.Cylinder::new(40.0, 15.0).with_name(name).translate(z=-25.0),
    )
  }
  for name in rotor_parts {
    design = design.add(
      @step_cad.Cylinder::new(45.0, 15.0).with_name(name).translate(z=-15.0),
    )
  }
  let offsets = gearbox_explode_offsets(design)
  let base_off = exploded_offset(offsets, stator_parts[0])
  assert_true(base_off.2 < 0.0)
  for name in stator_parts {
    let off = exploded_offset(offsets, name)
    assert_true(near(off.0, base_off.0))
    assert_true(near(off.1, base_off.1))
    assert_true(near(off.2, base_off.2))
  }
  for name in rotor_parts {
    let off = exploded_offset(offsets, name)
    assert_true(near(off.0, base_off.0))
    assert_true(near(off.1, base_off.1))
    assert_true(near(off.2, base_off.2))
  }
}
