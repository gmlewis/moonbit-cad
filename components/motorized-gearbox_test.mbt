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
  let stage = @components.MotorizedStageSpec::default()
  for name in @components.nema_preset_names() {
    check_nema_gearbox(name, stage)
  }
}

///|
test "the largest NEMA frame scales every gearbox topology to fit its shaft" {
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
  let comp = @components.motorized_stage_cartridge(
    name="nema_cartridge",
    preset="nema42",
    stages=[@components.MotorizedStageSpec::default()],
    detail=@step_common.DetailLevel::Simplified,
  )
  assert_true(comp.to_design().nodes.length() > 0)
}
