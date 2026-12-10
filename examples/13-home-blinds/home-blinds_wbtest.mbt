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
  }
}

///|
test "13-home-blinds show_blinds context does not pollute BOM" {
  let base = build_home_blinds(params=BlindsParams::new(show_blinds=false))
  let with_ctx = build_home_blinds(params=BlindsParams::new(show_blinds=true))
  assert_eq(base.bom().lines.length(), with_ctx.bom().lines.length())
}

///|
fn seg_start_end_tangents_and_len(
  seg : @step_cad.ProfileSegment,
) -> ((Double, Double), (Double, Double), Double) {
  match seg {
    SegmentLine((x0, y0), (x1, y1)) => {
      let dx = x1 - x0
      let dy = y1 - y0
      let len = (dx * dx + dy * dy).sqrt()
      if len < 1.0e-9 {
        ((1.0, 0.0), (1.0, 0.0), 0.0)
      } else {
        let t = (dx / len, dy / len)
        (t, t, len)
      }
    }
    SegmentArc((x0, y0), (x1, y1), (cx, cy)) => {
      let r0x = x0 - cx
      let r0y = y0 - cy
      let r1x = x1 - cx
      let r1y = y1 - cy
      let r0 = (r0x * r0x + r0y * r0y).sqrt()
      let r1 = (r1x * r1x + r1y * r1y).sqrt()
      if r0 < 1.0e-9 || r1 < 1.0e-9 {
        ((1.0, 0.0), (1.0, 0.0), 0.0)
      } else {
        let a0 = @math.atan2(r0y, r0x)
        let a1 = @math.atan2(r1y, r1x)
        let mut da = a1 - a0
        if da <= 1.0e-9 {
          da = da + 2.0 * @math.PI
        }
        // CCW arc tangents: (-sin, cos) = (-ry/r, rx/r)
        let t_start = (-r0y / r0, r0x / r0)
        let t_end = (-r1y / r1, r1x / r1)
        (t_start, t_end, r0 * da)
      }
    }
  }
}

///|
fn is_involute_gear_tooth_profile(name : String) -> Bool {
  name.contains("herringbone-planetary") &&
  (name.has_suffix("/sun") || name.contains("/planet-"))
}

///|
fn collect_z0_sharp_corners_in_node(
  part_number : String,
  node : @step_cad.SceneNode,
  parent_xform : @step_cad.Transform,
  z_tol_mm : Double,
  violations : Array[String],
) -> Unit {
  if is_involute_gear_tooth_profile(node.name) {
    return
  }
  let xform = parent_xform.compose(@step_cad.Transform::from_node(node))
  match node.shape {
    Union(u) =>
      for child in u.nodes {
        collect_z0_sharp_corners_in_node(
          part_number, child, xform, z_tol_mm, violations,
        )
      }
    Difference(d) =>
      collect_z0_sharp_corners_in_node(
        part_number,
        d.base,
        xform,
        z_tol_mm,
        violations,
      )
    Cuboid(c) => {
      let mut min_z = 1.0e9
      for ix in [0.0, c.sx] {
        for iy in [0.0, c.sy] {
          for iz in [0.0, c.sz] {
            let (_, _, wz) = xform.apply((ix, iy, iz))
            if wz < min_z {
              min_z = wz
            }
          }
        }
      }
      if min_z <= z_tol_mm {
        violations.push(
          "\{part_number}: cuboid '\{node.name}' sits on Z=0 (min_z=\{min_z}) with sharp 90 deg first-layer corners",
        )
      }
    }
    ExtrudedArcProfile(prof) => {
      let (_, _, az) = xform.apply_dir((0.0, 0.0, 1.0))
      if az.abs() > 0.99 && prof.segments.length() >= 2 {
        let mut min_z = 1.0e9
        for seg in prof.segments {
          let (x0, y0) = match seg {
            SegmentLine(p0, _) => p0
            SegmentArc(p0, _, _) => p0
          }
          let (_, _, wz0) = xform.apply((x0, y0, 0.0))
          let (_, _, wz1) = xform.apply((x0, y0, prof.height_mm))
          if wz0 < min_z {
            min_z = wz0
          }
          if wz1 < min_z {
            min_z = wz1
          }
        }
        if min_z <= z_tol_mm {
          let n = prof.segments.length()
          for i in 0..<n {
            let (_, t_end, len_a) = seg_start_end_tangents_and_len(
              prof.segments[i],
            )
            let (t_start, _, len_b) = seg_start_end_tangents_and_len(
              prof.segments[(i + 1) % n],
            )
            if len_a >= 0.4 && len_b >= 0.4 {
              let dot = t_end.0 * t_start.0 + t_end.1 * t_start.1
              // Turn angle >= ~70 deg (interior angle <= ~110 deg)
              if dot <= 0.35 {
                violations.push(
                  "\{part_number}: extruded arc profile '\{node.name}' has sharp Z=0 corner at seg \{i} (dot=\{dot})",
                )
              }
            }
          }
        }
      }
    }
    ExtrudedProfile(prof) => {
      let (_, _, az) = xform.apply_dir((0.0, 0.0, 1.0))
      let pts = prof.profile.outer
      if az.abs() > 0.99 && pts.length() >= 3 {
        let mut min_z = 1.0e9
        for pt in pts {
          let (_, _, wz0) = xform.apply((pt.0, pt.1, 0.0))
          let (_, _, wz1) = xform.apply((pt.0, pt.1, prof.height_mm))
          if wz0 < min_z {
            min_z = wz0
          }
          if wz1 < min_z {
            min_z = wz1
          }
        }
        if min_z <= z_tol_mm {
          let n = pts.length()
          for i in 0..<n {
            let p0 = pts[i]
            let p1 = pts[(i + 1) % n]
            let p2 = pts[(i + 2) % n]
            let d1x = p1.0 - p0.0
            let d1y = p1.1 - p0.1
            let d2x = p2.0 - p1.0
            let d2y = p2.1 - p1.1
            let l1 = (d1x * d1x + d1y * d1y).sqrt()
            let l2 = (d2x * d2x + d2y * d2y).sqrt()
            if l1 >= 1.0 && l2 >= 1.0 {
              let dot = (d1x * d2x + d1y * d2y) / (l1 * l2)
              if dot <= 0.35 {
                violations.push(
                  "\{part_number}: extruded polygon '\{node.name}' has sharp Z=0 corner at vertex \{(i + 1) % n} (dot=\{dot})",
                )
              }
            }
          }
        }
      }
    }
    _ => ()
  }
}

///|
fn find_z0_sharp_corners(
  part_number : String,
  design : @step_cad.Design,
) -> Array[String] {
  let violations : Array[String] = []
  let id = @step_cad.Transform::identity()
  for node in design.nodes {
    collect_z0_sharp_corners_in_node(part_number, node, id, 0.15, violations)
  }
  violations
}

///|
test "13-home-blinds no printable part has sharp Z=0 first-layer corners" {
  // Negative self-tests: confirm the detector catches sharp Z=0 cuboids and rect plates.
  let sharp_box = @step_cad.Design::new(name="sharp-box").add(
    @step_cad.Cuboid::new(10.0, 10.0, 4.0).with_name("bad_box"),
  )
  assert_true(find_z0_sharp_corners("TEST-BOX", sharp_box).length() > 0)
  let sharp_plate = @step_cad.Design::new(name="sharp-plate").add(
    @step_cad.ExtrudedArcProfile::new(rect_segments(-5.0, -5.0, 5.0, 5.0), 4.0)
    .as_shape()
    .with_name("bad_plate"),
  )
  assert_true(find_z0_sharp_corners("TEST-PLATE", sharp_plate).length() > 0)

  // Every printable part across all three motor variants must have 0 sharp Z=0 corners.
  for
    kind in [
      BlindMotorKind::Micro3Ph,
      BlindMotorKind::A2212,
      BlindMotorKind::Bldc5010,
    ] {
    let comp = build_home_blinds(params=BlindsParams::new(motor=kind))
    for part in comp.printable_parts() {
      let violations = find_z0_sharp_corners(part.part_number, part.design)
      if violations.length() > 0 {
        let joined = violations.join("\n  ")
        fail(
          "Sharp Z=0 first-layer corners detected for motor \{motor_kind_name(kind)}:\n  \{joined}",
        )
      }
    }
  }
}
