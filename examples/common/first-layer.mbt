///|
/// First-layer (`Z = 0`) print-bed corner checker for FDM 3D-printed parts.
///
/// Sharp exterior corners (interior angle <= ~110 deg) sitting directly on the
/// heated build plate concentrate thermal contraction stress and cause warping
/// and bed detachment. Every `"3D print"` part should fillet its `Z = 0`
/// perimeter corners rather than resting raw rectangular blocks or sharp
/// polygon corners on the bed.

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
        // Determine arc winding from the signed cross product of start and end
        // radii: concave fillet arcs sweep CW (< 0), convex/semicircle arcs
        // sweep CCW (>= 0).
        let cross = r0x * r1y - r0y * r1x
        let a0 = @math.atan2(r0y, r0x)
        let a1 = @math.atan2(r1y, r1x)
        if cross >= -1.0e-9 {
          let mut da = a1 - a0
          if da <= 1.0e-9 {
            da = da + 2.0 * @math.PI
          }
          let t_start = (-r0y / r0, r0x / r0)
          let t_end = (-r1y / r1, r1x / r1)
          (t_start, t_end, r0 * da)
        } else {
          let mut da = a0 - a1
          if da <= 1.0e-9 {
            da = da + 2.0 * @math.PI
          }
          let t_start = (r0y / r0, -r0x / r0)
          let t_end = (r1y / r1, -r1x / r1)
          (t_start, t_end, r0 * da)
        }
      }
    }
  }
}

///|
fn is_involute_gear_tooth_profile(name : String) -> Bool {
  (name.contains("planetary") || name.contains("spur") || name.contains("gear")) &&
  (
    name.has_suffix("/sun") ||
    name.contains("/planet-") ||
    name.has_suffix("/gear")
  )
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
/// Returns diagnostic messages for every sharp exterior corner (interior angle
/// <= ~110 deg) sitting on the `Z = 0` print bed (`z <= 0.15 mm`) in `design`.
///
/// `design` is expected to be in print-bed orientation (e.g.
/// `PrintablePart.design`, which is already oriented and lifted to `min_z = 0`).
/// Involute gear tooth flanks on sun and planet gears are excluded because
/// tooth tips are functional gear geometry.
pub fn find_z0_sharp_corners(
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
/// Checks every `"3D print"` part in `comp.printable_parts()` for sharp
/// first-layer (`Z = 0`) corners and returns all violations found.
pub fn check_component_first_layers(comp : @cad.Component) -> Array[String] {
  let violations : Array[String] = []
  for part in comp.printable_parts() {
    if part.meta.process.contains("3D print") {
      for v in find_z0_sharp_corners(part.part_number, part.design) {
        violations.push(v)
      }
    }
  }
  violations
}
