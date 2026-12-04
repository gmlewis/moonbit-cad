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
