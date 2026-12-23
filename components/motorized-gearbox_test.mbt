///|
test "flanged bearings are the default planet bearing" {
  let spec = @components.flanged_bearing_fr8_2rs()
  // The flange is wider than the bearing body, so a straight planet bore
  // seats it flush and cannot let it slide through.
  assert_true(spec.flange_outer_mm > spec.outer_mm)
  assert_true(spec.flange_thickness_mm > 0.0)
  assert_true(spec.bore_mm == 12.7)
}

///|
fn check_nema_gearbox(
  preset : String,
  stage : @components.MotorizedStageSpec,
) -> Unit raise {
  let gb = @components.motorized_gearbox(name="nema_test_gearbox", preset~, stages=[
    stage,
  ])
  let robot = gb.to_robot()
  if robot.has_errors() {
    let mut msg = "NEMA gearbox diagnostics for \{preset}:"
    for diagnostic in robot.diagnostics() {
      msg = msg + "\n  " + diagnostic.message()
    }
    fail(msg)
  }
  assert_true(gb.get_mate("nema_mount") is Some(_))
  assert_true(gb.get_mate("motor_mount") is Some(_))
  assert_eq(gb.bom().unassigned, 0)
}

///|
test "all common NEMA presets mount on the default gearbox" {
  if test_short_mode() {
    return
  }

  //
  let stage = @components.MotorizedStageSpec::default()
  for name in @components.nema_preset_names() {
    check_nema_gearbox(name, stage)
  }
}

///|
test "the largest NEMA frame scales every gearbox topology to fit its shaft" {
  if test_short_mode() {
    return
  }

  //
  let stages : Array[@components.MotorizedStageSpec] = [
    @components.MotorizedStageSpec::default(),
    @components.MotorizedStageSpec::stepped_planetary(),
    @components.MotorizedStageSpec::wolfrom(),
    @components.MotorizedStageSpec::cycloidal(),
    @components.MotorizedStageSpec::harmonic(),
    @components.MotorizedStageSpec::flat_harmonic(),
  ]
  for stage in stages {
    check_nema_gearbox("nema42", stage)
  }
}

///|
test "print-in-place stage cartridge handles a large NEMA input shaft" {
  if test_short_mode() {
    return
  }

  //
  let comp = @components.motorized_stage_cartridge(
    name="nema_cartridge",
    preset="nema42",
    stages=[@components.MotorizedStageSpec::default()],
    detail=@step_common.DetailLevel::Simplified,
  )
  assert_true(comp.to_design().nodes.length() > 0)
}

///|
fn has_design_node(comp : @cad.Component, needle : String) -> Bool {
  for node in comp.to_design().nodes {
    if node.name.contains(needle) {
      return true
    }
  }
  false
}

///|
test "studio planetary stage couples input hub and top-down cap screws" {
  let comp = @components.motorized_gearbox(
    name="studio_coupling_test",
    preset="5010_360kv",
    stages=[
      @components.MotorizedStageSpec::new(
        module_mm=2.0,
        sun_teeth=12,
        planet_teeth=20,
        planet_count=4,
        gear_length_mm=10.0,
        num_elbows=4,
      ),
    ],
    output_hub=true,
    output_hub_thickness_mm=10.0,
    output_free_length_mm=0.0,
    tire_mount_flush=true,
    heat_set_inserts=true,
    motor_enclosure=true,
  )
  assert_true(has_design_node(comp, "_stage1_sun_hub"))
  assert_true(has_design_node(comp, "_stage1_sun_set_screw"))
  assert_true(has_design_node(comp, "_motor_cap_insert_0"))
  assert_true(has_design_node(comp, "_motor_cap_screw_0"))
}

///|
test "non-planetary stages have input hubs and connected output rings" {
  let comp = @components.motorized_gearbox(
    name="flat_harmonic_coupling_test",
    preset="5010_360kv",
    stages=[@components.MotorizedStageSpec::flat_harmonic()],
    output_hub=true,
    output_hub_thickness_mm=10.0,
    output_free_length_mm=0.0,
    tire_mount_flush=true,
    heat_set_inserts=true,
    motor_enclosure=true,
  )
  assert_true(has_design_node(comp, "_stage1_input_hub"))
  assert_true(has_design_node(comp, "_stage1_input_set_screw"))
  assert_true(has_design_node(comp, "_stage1_carrier_output_ring_bridge"))
  assert_true(has_design_node(comp, "_stage1_carrier_plate"))
}
