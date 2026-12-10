///|
test "05-galileo-quadruped no 3D-printed part has sharp Z=0 first-layer corners" {
  let comp = build_galileo_chassis(
    540.0,
    220.0,
    140.0,
    @step_common.DetailLevel::Simplified,
  )
  let violations = @common.check_component_first_layers(comp)
  if violations.length() > 0 {
    fail("Sharp Z=0 first-layer corners:\n  " + violations.join("\n  "))
  }
}
