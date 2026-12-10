///|
test "08-wbr-biped no 3D-printed part has sharp Z=0 first-layer corners" {
  let comp = build_wbr()
  let violations = @common.check_component_first_layers(comp)
  if violations.length() > 0 {
    fail("Sharp Z=0 first-layer corners:\n  " + violations.join("\n  "))
  }
}
