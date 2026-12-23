///|
test "10-makerstore-joint assembly builds a valid robot" {
  let comp = build_example()
  let robot = comp.to_robot()
  if robot.has_errors() {
    let mut msg = "makerstore-joint diagnostics:"
    for diagnostic in robot.diagnostics() {
      msg = msg + "\n  " + diagnostic.message()
    }
    fail(msg)
  }
  // The L plate plus the two stacked spacers are three linked parts.
  assert_eq(robot.links.length(), 3)
  assert_true(comp.total_mass_kg() > 0.0)
}
