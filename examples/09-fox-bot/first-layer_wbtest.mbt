///|
test "09-fox-bot no 3D-printed part has sharp Z=0 first-layer corners" {
  let comp = fox_bot()
  let violations = @common.check_component_first_layers(comp)
  if violations.length() > 0 {
    fail("Sharp Z=0 first-layer corners:\n  " + violations.join("\n  "))
  }
}
