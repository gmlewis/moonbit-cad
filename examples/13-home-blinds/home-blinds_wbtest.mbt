///|
test "13-home-blinds default micro3ph builds a valid, wall-mounted pod" {
  let p = BlindsParams::new()
  assert_eq(motor_kind_name(p.motor), "micro3ph")
  assert_true(p.uses_gearbox())
  assert_eq(p.gear_ratio(), 4.0)
  assert_eq(p.pod_width_mm(), 68.0)
  assert_eq(p.capstan_pitch_diam_mm, 26.0)
  assert_eq(p.capstan_width_mm, 10.0)
  assert_true(p.capstan_center_x_mm() >= 38.0)
  assert_true(p.peak_cord_force_n() >= 10.0)
  let comp = build_home_blinds(params=p)
  let robot = comp.to_robot()
  assert_true(!robot.has_errors())
  assert_true(comp.total_mass_kg() > 0.05 && comp.total_mass_kg() < 0.6)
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
    assert_eq(p.pod_width_mm(), 68.0)
    // Cords stay well in front of rear-bay battery & electronics (X <= 22 mm)
    assert_true(p.capstan_center_x_mm() >= 29.0)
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
    // Verify pinch idler arms & springs are attached on every motor variant
    assert_true(
      comp.attachments.any(fn(a) { a.joint_name == "idler_arm_l_joint" }),
    )
    assert_true(
      comp.attachments.any(fn(a) { a.joint_name == "idler_arm_r_joint" }),
    )
    assert_true(
      comp.attachments.any(fn(a) { a.joint_name == "idler_spring_l_joint" }),
    )
    assert_true(
      comp.attachments.any(fn(a) { a.joint_name == "idler_spring_r_joint" }),
    )
    // Verify no bell clamp and no hardened steel dowels appear in the BOM
    let bom_pns = comp.bom().lines.map(fn(line) { line.part_number })
    assert_true(!bom_pns.contains("HB-MOTOR-CLAMP-01"))
    assert_true(!bom_pns.contains("HB-EYELET-01"))
    assert_true(!bom_pns.contains("DOWEL-8x20"))
    assert_true(!bom_pns.contains("DOWEL-3x16"))
    assert_true(bom_pns.contains("HB-DRIVE-WHEEL-01"))
    assert_true(bom_pns.contains("HB-IDLER-ARM-L"))
    assert_true(bom_pns.contains("HB-IDLER-ARM-R"))
    assert_true(bom_pns.contains("ORING-22x2.5"))
    assert_true(bom_pns.contains("SPRING-5x8"))
    assert_true(bom_pns.contains("HB-CELL-RETAINER-01"))
    assert_true(bom_pns.contains("ISO7049-M2x4"))
    assert_true(!bom_pns.contains("TAPE-VHB-20"))
  }
}

///|
test "13-home-blinds 5010 uses 1:1 direct drive with zero gears" {
  let p = BlindsParams::new(motor=BlindMotorKind::Bldc5010)
  assert_true(!p.uses_gearbox())
  assert_eq(p.gear_ratio(), 1.0)
  assert_true(p.capstan_center_x_mm() >= 29.0)
  assert_true(p.peak_cord_force_n() >= 18.0)
}

///|
test "13-home-blinds geared variants carry the print-in-place cartridge" {
  for kind in [BlindMotorKind::Micro3Ph, BlindMotorKind::A2212] {
    let p = BlindsParams::new(motor=kind)
    assert_true(p.capstan_center_x_mm() >= 38.0)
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
