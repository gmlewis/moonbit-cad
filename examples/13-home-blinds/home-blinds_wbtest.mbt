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
    assert_true(bom_pns.contains("HB-DRIVE-WHEEL"))
    assert_true(bom_pns.contains("HB-IDLER-ARM-L"))
    assert_true(bom_pns.contains("HB-IDLER-ARM-R"))
    assert_true(bom_pns.contains("ORING-22x2.5"))
    assert_true(bom_pns.contains("SPRING-5x8"))
    assert_true(bom_pns.contains("HB-CELL-RETAINER"))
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
    // Verify `carrier_hub_bolt` points +X from `carrier_x0` into `HB-CARRIER-HUB`
    // (its assembled X center must be > `carrier_x0`, NOT < `carrier_x0`).
    let lay = blinds_layout(p)
    let design = comp.to_design()
    let mut bolt_found = false
    for node in design.nodes {
      if node.name.contains("carrier_hub_bolt") {
        let (x0, x1, _, _, _, _) = node.bounding_box()
        let cx = (x0 + x1) / 2.0
        assert_true(cx > lay.carrier_x0 + 2.0)
        bolt_found = true
      }
    }
    assert_true(bolt_found)
  }
}

///|
test "13-home-blinds show_blinds context does not pollute BOM" {
  let base = build_home_blinds(params=BlindsParams::new(show_blinds=false))
  let with_ctx = build_home_blinds(params=BlindsParams::new(show_blinds=true))
  assert_eq(base.bom().lines.length(), with_ctx.bom().lines.length())
}

///|
test "13-home-blinds no printable part has sharp Z=0 first-layer corners" {
  // Negative self-tests: confirm the detector catches sharp Z=0 cuboids and rect plates.
  let sharp_box = @step_cad.Design::new(name="sharp-box").add(
    @step_cad.Cuboid::new(10.0, 10.0, 4.0).with_name("bad_box"),
  )
  assert_true(@common.find_z0_sharp_corners("TEST-BOX", sharp_box).length() > 0)
  let sharp_plate = @step_cad.Design::new(name="sharp-plate").add(
    @step_cad.ExtrudedArcProfile::new(rect_segments(-5.0, -5.0, 5.0, 5.0), 4.0)
    .as_shape()
    .with_name("bad_plate"),
  )
  assert_true(
    @common.find_z0_sharp_corners("TEST-PLATE", sharp_plate).length() > 0,
  )

  // Every printable part across all three motor variants must have 0 sharp Z=0 corners.
  for
    kind in [
      BlindMotorKind::Micro3Ph,
      BlindMotorKind::A2212,
      BlindMotorKind::Bldc5010,
    ] {
    let comp = build_home_blinds(params=BlindsParams::new(motor=kind))
    let violations = @common.check_component_first_layers(comp)
    if violations.length() > 0 {
      let joined = violations.join("\n  ")
      fail(
        "Sharp Z=0 first-layer corners detected for motor \{motor_kind_name(kind)}:\n  \{joined}",
      )
    }
  }
}
