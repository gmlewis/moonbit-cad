///|
test "box tube strut and leg segment and wheel" {
  let strut = @components.box_tube_strut(
    "strut",
    width_mm=40.0,
    height_mm=40.0,
    length_mm=300.0,
  )
  assert_true(strut.total_mass_kg() > 0.0)
  assert_true(strut.get_mate("start") is Some(_))
  assert_true(strut.get_mate("end") is Some(_))
  let leg = @components.robot_leg_segment("thigh", length_mm=200.0)
  assert_true(leg.total_mass_kg() > 0.0)
  assert_true(leg.get_mate("proximal_joint") is Some(_))
  assert_true(leg.get_mate("distal_joint") is Some(_))
  let wheel = @components.treaded_wheel("wheel")
  assert_true(wheel.total_mass_kg() > 0.0)
  assert_true(wheel.get_mate("axle") is Some(_))
  assert_false(wheel.to_robot().has_errors())
}

///|
test "wheel hub and tread are individually printable" {
  let wheel = @components.treaded_wheel("wheel")
  let parts = wheel.printable_parts()
  assert_eq(parts.length(), 2)
  let names : Array[String] = []
  for part in parts {
    names.push(part.part_number)
  }
  assert_true(names.contains("WHEEL-HUB-70"))
  assert_true(names.contains("WHEEL-TREAD-70"))
}

///|
test "suspension fork module has a driven wheel" {
  let fork = @components.suspension_fork_module()
  let robot = fork.to_robot()
  assert_true(!robot.has_errors())
  assert_true(robot.get_joint("front_fork_wheel_joint") is Some(_))
  assert_true(fork.total_mass_kg() > 0.0)
  let parts = fork.printable_parts()
  assert_true(parts.length() >= 2)
}

///|
test "detailed treaded wheel has lug tread and a separate rim" {
  let wheel = @components.treaded_wheel(
    "wheel",
    detail=@step_common.DetailLevel::Detailed,
  )
  let parts = wheel.printable_parts()
  assert_eq(parts.length(), 2)
  let mut lugs = 0
  let mut rim = false
  for node in wheel.to_design().nodes {
    if node.name.contains("_lug_") {
      lugs = lugs + 1
    }
    if node.name.contains("_rim") {
      rim = true
    }
  }
  assert_true(lugs >= 8)
  assert_true(rim)
}

///|
test "joystick pod has stick, E-stop, power button, and ports" {
  let pod = @components.joystick_pod()
  let robot = pod.to_robot()
  assert_true(!robot.has_errors())
  assert_eq(robot.joints.length(), 0)
  assert_true(pod.get_mate("stick") is Some(_))
  assert_true(pod.get_mate("estop") is Some(_))
  assert_true(pod.get_mate("power_button") is Some(_))
  let ports : Array[String] = []
  for port in pod.ports {
    ports.push(port.name)
  }
  assert_true(ports.contains("signal"))
  assert_true(ports.contains("estop"))
  let parts = pod.printable_parts()
  let names : Array[String] = []
  for part in parts {
    names.push(part.part_number)
  }
  assert_true(names.contains("JOYSTICK-HOUSING-90x70"))
  assert_eq(pod.bom().unassigned, 0)
}
