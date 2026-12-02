///|
test "13-home-blinds default micro3ph builds a valid, lightweight robot" {
  let p = BlindsParams::new()
  assert_eq(motor_kind_name(p.motor), "micro3ph")
  assert_true(p.uses_gearbox())
  assert_eq(p.gear_ratio(), 4.0)
  assert_true(p.pod_width_mm() <= 53.0)
  assert_true(p.peak_cord_force_n() >= 10.0)
  let comp = build_home_blinds(params=p)
  let robot = comp.to_robot()
  assert_true(!robot.has_errors())
  assert_true(comp.total_mass_kg() > 0.05 && comp.total_mass_kg() < 0.5)
  assert_eq(comp.wiring_checks().length(), 0)
  assert_eq(comp.control_checks().length(), 0)
}

///|
test "13-home-blinds supports all three on-hand brushless motors" {
  for
    kind in [
      BlindMotorKind::Micro3Ph,
      BlindMotorKind::A2212,
      BlindMotorKind::Bldc5010,
    ] {
    let p = BlindsParams::new(motor=kind)
    let comp = build_home_blinds(params=p)
    let robot = comp.to_robot()
    for d in robot.diagnostics() {
      if d.severity().is_error() {
        fail(
          "URDF diagnostic error for \{motor_kind_name(kind)}: \{d.message()}",
        )
      }
    }
    assert_true(p.peak_cord_force_n() >= 10.0)
    assert_eq(comp.wiring_checks().length(), 0)
    assert_eq(comp.control_checks().length(), 0)
  }
}

///|
test "13-home-blinds 5010 uses 1:1 direct drive with zero gears" {
  let p = BlindsParams::new(motor=BlindMotorKind::Bldc5010)
  assert_true(!p.uses_gearbox())
  assert_eq(p.gear_ratio(), 1.0)
  assert_true(p.peak_cord_force_n() >= 18.0)
}

///|
test "13-home-blinds geared variants carry the print-in-place cartridge" {
  for kind in [BlindMotorKind::Micro3Ph, BlindMotorKind::A2212] {
    let p = BlindsParams::new(motor=kind)
    let comp = build_home_blinds(params=p)
    let found = comp.attachments.any(fn(a) { a.joint_name == "cartridge_merge" })
    assert_true(found)
    // The carrier output link carries the revolute capstan joint
    let joint = comp.attachments.filter(fn(a) {
      a.joint_name == "capstan_joint"
    })
    assert_eq(joint.length(), 1)
  }
}

///|
test "13-home-blinds show_blinds context does not pollute BOM" {
  let base = build_home_blinds(params=BlindsParams::new(show_blinds=false))
  let with_ctx = build_home_blinds(params=BlindsParams::new(show_blinds=true))
  assert_eq(base.bom().lines.length(), with_ctx.bom().lines.length())
}
