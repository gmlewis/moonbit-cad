///|
async test "01-motorized-wheel no 3D-printed part has sharp Z=0 first-layer corners" {
  let (comp, _, _, _) = build_wheel(detail=@step_common.DetailLevel::Simplified)
  let violations = @common.check_component_first_layers(comp)
  if violations.length() > 0 {
    fail("Sharp Z=0 first-layer corners:\n  " + violations.join("\n  "))
  }
}
