///|
test "06-assistive-scooter no 3D-printed part has sharp Z=0 first-layer corners" {
  let base = add_scooter_printable_bodies(
    @cad.Component::new("scooter_chassis"),
    680.0,
    480.0,
    180.0,
    460.0,
  )
  let violations : Array[String] = []
  for
    comp in [
      base,
      @components.joystick_pod(),
      @components.caster_fork_assembly(),
    ] {
    for v in @common.check_component_first_layers(comp) {
      violations.push(v)
    }
  }
  if violations.length() > 0 {
    fail("Sharp Z=0 first-layer corners:\n  " + violations.join("\n  "))
  }
}
