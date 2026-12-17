///|
/// Output flange hub (`MG-OUTPUT-HUB`): the printable flange bolted to the
/// output shaft that carries the 40 mm bolt circle for wheels, hips, and
/// other driven links, an optional three-hole tire-mount interface with
/// heat-set inserts, radial M4 set-screw shaft clamps when the hub is large
/// enough, and an optional clamp collar on the output face.
///
/// The returned component carries the hub body plus the collar (when
/// `tire_mount_flush` is false). It is positioned by the caller: merge it
/// onto the last carrier's `output_hub_seat` mate (see `motorized_gearbox`).
/// Coordinates are hub-local: `z = 0` is the shaft-side face.
pub fn output_flange_hub(
  name~ : String,
  output_shaft_diam_mm~ : Double,
  hub_diam_mm~ : Double = 60.0,
  hub_thickness_mm~ : Double = 8.0,
  bolt_circle_mm~ : Double = 40.0,
  collar_width_mm~ : Double = 11.1,
  collar_outer_diam_mm~ : Double = 25.4,
  collar_between_mm~ : Double = 11.1,
  tire_mount_bolt_circle_mm~ : Double = 0.0,
  tire_mount_bolt_count~ : Int32 = 3,
  tire_mount_bolt_phase_deg~ : Double = 30.0,
  tire_mount_bolt_hole_mm~ : Double = 6.0,
  tire_mount_flush~ : Bool = false,
  dual_output_bearing~ : Bool = false,
  detail~ : @step_common.DetailLevel = @step_common.DetailLevel::Simplified,
) -> @cad.Component {
  let has_radial_lock = tire_mount_flush ||
    (dual_output_bearing && hub_diam_mm >= 50.0 && hub_thickness_mm >= 9.0)
  let hub_part = fabricated_part(
    "MG-OUTPUT-HUB",
    if tire_mount_flush {
      "Printed output flange hub with a 40 mm bolt circle, flush three-hole tire-mount interface with M4 heat-set inserts, and dual radial M4 set-screw shaft clamps"
    } else if has_radial_lock {
      "Printed output flange hub with a 40 mm bolt circle for hips, knees, and driven links, plus dual radial M4 set-screw shaft clamps; retained by the shaft collar"
    } else {
      "Printed output flange hub with a 40 mm bolt circle for wheels, knees, hips, and other driven links, plus an optional three-hole tire-mount interface with heat-set inserts; retained by the shaft collar"
    },
    "carbon fiber nylon",
    "3D print",
    8.0,
  )
  let hub_bore = output_shaft_diam_mm - 0.03
  let hub_holes : Array[(Double, Double, Double)] = [(0.0, 0.0, hub_bore)]
  for i in 0..<4 {
    let theta = 2.0 * @math.PI * (i.to_double() + 0.5) / 4.0
    hub_holes.push(
      (
        bolt_circle_mm / 2.0 * @math.cos(theta),
        bolt_circle_mm / 2.0 * @math.sin(theta),
        4.5,
      ),
    )
  }
  if tire_mount_bolt_circle_mm > 0.0 && tire_mount_bolt_count > 0 {
    for i in 0..<tire_mount_bolt_count {
      let theta = (
          tire_mount_bolt_phase_deg +
          360.0 * i.to_double() / tire_mount_bolt_count.to_double()
        ) *
        @math.PI /
        180.0
      hub_holes.push(
        (
          tire_mount_bolt_circle_mm / 2.0 * @math.cos(theta),
          tire_mount_bolt_circle_mm / 2.0 * @math.sin(theta),
          tire_mount_bolt_hole_mm,
        ),
      )
    }
  }
  let hub_body = if has_radial_lock {
    let blank = @step_cad.Cylinder::new(hub_diam_mm, hub_thickness_mm).with_name(
      name + "_output_hub_blank",
    )
    let hub_cutters : Array[@step_cad.SceneNode] = []
    for i, hole in hub_holes {
      let (hx, hy, hd) = hole
      hub_cutters.push(
        @step_cad.Cylinder::new(hd, hub_thickness_mm + 2.0)
        .with_name(name + "_output_hub_hole_\{i}")
        .translate(x=hx, y=hy, z=-1.0),
      )
    }
    let hub_r = hub_diam_mm / 2.0
    let mid_z = hub_thickness_mm / 2.0
    // Radial M4 tap clearance, brass INSERT-4 pockets (r = 10..16), and outer
    // hex-key access bores at 0 deg and 180 deg, clearing both 40 mm (45 deg)
    // and 55.85 mm (30/150/270 deg) bolt circles.
    hub_cutters.push(
      @step_cad.Cylinder::new(4.2, 22.0)
      .with_name(name + "_output_hub_radial_tap")
      .rotate_y(90.0)
      .translate(x=-11.0, z=mid_z),
    )
    for idx, sign in [1.0, -1.0] {
      let rot = if sign > 0.0 { 90.0 } else { -90.0 }
      hub_cutters.push(
        @step_cad.Cylinder::new(5.8, 6.2)
        .with_name(name + "_output_hub_radial_insert_cut_\{idx}")
        .rotate_y(rot)
        .translate(x=sign * 9.9, z=mid_z),
      )
      let access_len = if hub_r > 15.8 { hub_r - 14.5 } else { 4.0 }
      hub_cutters.push(
        @step_cad.Cylinder::new(6.6, access_len)
        .with_name(name + "_output_hub_radial_wrench_\{idx}")
        .rotate_y(rot)
        .translate(x=sign * 15.8, z=mid_z),
      )
    }
    @cad.BodyPart::from_scene_node(
      @step_cad.difference(blank, hub_cutters, name=name + "_output_hub_body").with_color(
        @step_cad.Rgb::orange(),
      ),
      density=@urdf.Density::carbon_fiber(),
      part=Some(hub_part),
    )
  } else {
    actuator_plate_body(
      name + "_output_hub_body",
      hub_diam_mm,
      hub_thickness_mm,
      0.0,
      hub_holes,
      @urdf.Density::carbon_fiber(),
      @step_cad.Rgb::orange(),
      detail,
    ).with_part(hub_part)
  }
  let mut hub = @cad.Component::new(
      name + "_output_hub",
      description="Output flange hub",
    )
    .with_param("bolt_circle_mm", bolt_circle_mm.to_string())
    .with_param(
      "tire_mount_bolt_circle_mm",
      tire_mount_bolt_circle_mm.to_string(),
    )
    .with_param("shaft_bore_mm", hub_bore.to_string())
    .add_body(hub_body)
    .add_mate_mm_deg("back")
    .add_mate_mm_deg("output_face", z=hub_thickness_mm)
    .add_mate_mm_deg(
      "tire_mount",
      z=hub_thickness_mm + collar_between_mm,
      ry_deg=90.0,
      axis=(1.0, 0.0, 0.0),
    )
    .with_part(hub_part)
  for i in 0..<4 {
    let theta = 2.0 * @math.PI * (i.to_double() + 0.5) / 4.0
    hub = hub.add_mate_mm_deg(
      "bolt_\{i}",
      x=bolt_circle_mm / 2.0 * @math.cos(theta),
      y=bolt_circle_mm / 2.0 * @math.sin(theta),
      z=hub_thickness_mm,
    )
  }
  if tire_mount_bolt_circle_mm > 0.0 && tire_mount_bolt_count > 0 {
    for i in 0..<tire_mount_bolt_count {
      let theta = (
          tire_mount_bolt_phase_deg +
          360.0 * i.to_double() / tire_mount_bolt_count.to_double()
        ) *
        @math.PI /
        180.0
      let bx = tire_mount_bolt_circle_mm / 2.0 * @math.cos(theta)
      let by = tire_mount_bolt_circle_mm / 2.0 * @math.sin(theta)
      hub = hub
        .add_mate_mm_deg("tire_mount_bolt_\{i}", x=bx, y=by, z=hub_thickness_mm)
        .attach(
          "output_hub_insert_merge_\{i}",
          parent_mate="tire_mount_bolt_\{i}",
          heat_set_insert(
            name=name + "_output_hub_insert_\{i}",
            outer_diam_mm=tire_mount_bolt_hole_mm,
            inner_diam_mm=4.0,
            length_mm=6.0,
          ),
          child_mate="top",
          spec=@cad.JointSpec::merge_rigid(),
        )
    }
  }
  if has_radial_lock {
    let mid_z = hub_thickness_mm / 2.0
    let set_screw_part = purchased_part(
      "SET-M4x10.0", "M4 x 10.0 mm socket set screw", "steel", 0.10,
    )
    for idx, sign in [1.0, -1.0] {
      let rot = if sign > 0.0 { 90.0 } else { -90.0 }
      hub = hub
        .add_mate_mm_deg(
          "radial_insert_\{idx}",
          x=sign * 16.0,
          z=mid_z,
          ry_deg=rot,
        )
        .attach(
          "output_hub_radial_insert_merge_\{idx}",
          parent_mate="radial_insert_\{idx}",
          mg_tag_bodies(
            name + "_output_hub_radial_insert_\{idx}",
            heat_set_insert(
              name=name + "_output_hub_radial_insert_\{idx}",
              outer_diam_mm=6.0,
              inner_diam_mm=4.0,
              length_mm=6.0,
            ),
          ),
          child_mate="top",
          spec=@cad.JointSpec::merge_rigid(),
        )
        .add_body(
          @cad.BodyPart::cylinder_mm(
            name + "_output_hub_set_screw_\{idx}",
            4.0,
            10.0,
            x_mm=sign * 11.0,
            z_mm=mid_z,
            ry_deg=rot,
            density=@urdf.Density::steel_mild(),
            color=@step_cad.Rgb::gray(),
          ).with_part(set_screw_part),
        )
    }
    hub = hub.add_fastener(
      @cad.Fastener::new(
        "output_hub_radial_set_screws",
        @cad.FastenerKind::Screw,
        thread="M4",
        length_mm=10.0,
        engagement_mm=6.0,
        quantity=2,
        torque_nm=1.5,
        references=[name + "_output_hub_body"],
        part=Some(set_screw_part),
      ),
    )
  }
  if !tire_mount_flush {
    let collar = shaft_collar(
      name=name + "_output_hub_collar",
      bore_diam_mm=output_shaft_diam_mm,
      outer_diam_mm=collar_outer_diam_mm,
      width_mm=collar_width_mm,
      style="set_screw",
      thread_size=@step_standards.M4,
    )
    hub = hub.attach(
      name + "_output_hub_collar_joint",
      parent_mate="output_face",
      collar,
      child_mate="bore",
      spec=@cad.JointSpec::merge_rigid(offset_mm=collar_width_mm / 2.0),
    )
  }

  //
  hub
}

///|
/// Proper bolted output flange (`MG-OUTPUT-FLANGE` + `MG-OUTPUT-ADAPTER`): a
/// 66 mm diameter load flange modeled on the high-torque actuator flange,
/// with six M4 load through-holes on a 52 mm bolt circle and four
/// counterbored M4x10 drive bolts on a 28 mm bolt circle. The flange bolts to
/// a printed shaft-clamp adapter with four heat-set inserts and two radial M4
/// set screws, so it replaces the notched radial-clamp output hub.
///
/// The returned component's local frame has `z = 0` at the adapter's
/// shaft-side face (the `back` mate) and `output_face` at
/// `adapter_thickness_mm + flange_thickness_mm`. All dimensions are in
/// millimeters. Pass `output_shaft_diam_mm` equal to the gearbox output shaft
/// diameter; the adapter bore is `output_shaft_diam_mm - 0.03` for a press fit.
pub fn proper_output_flange(
  name~ : String,
  output_shaft_diam_mm~ : Double,
  adapter_thickness_mm~ : Double = 9.0,
  flange_thickness_mm~ : Double = 8.0,
  drive_bolt_bcd_mm~ : Double = 28.0,
  drive_bolt_length_mm~ : Double = 10.0,
  drive_insert_length_mm~ : Double = 6.0,
  detail~ : @step_common.DetailLevel = @step_common.DetailLevel::Simplified,
) -> @cad.Component {
  let flange_part = fabricated_part(
    "MG-OUTPUT-FLANGE", "Printed 66 mm output flange with 6x M4 load holes on 52 mm BCD and 4x M4x10 counterbored drive bolts on 28 mm BCD",
    "carbon fiber nylon", "3D print", 6.0,
  )
  let adapter_part = fabricated_part(
    "MG-OUTPUT-ADAPTER", "Printed output flange shaft-clamp adapter with 4x M4 heat-set insert drive pattern and dual radial M4 set screws",
    "carbon fiber nylon", "3D print", 4.0,
  )
  let adapter_bore = output_shaft_diam_mm - 0.03
  let adapter_diam = 40.0
  let adapter_r = adapter_diam / 2.0
  let mid_z = adapter_thickness_mm / 2.0
  let blank = @step_cad.Cylinder::new(adapter_diam, adapter_thickness_mm).with_name(
    name + "_output_flange_adapter_blank",
  )
  let adapter_cutters : Array[@step_cad.SceneNode] = [
    @step_cad.Cylinder::new(adapter_bore, adapter_thickness_mm + 2.0)
    .with_name(name + "_output_flange_adapter_bore")
    .translate(z=-1.0),
  ]
  // Radial M4 set-screw shaft clamp: central tap clearance plus brass heat-set
  // insert pockets and outer hex-key access bores on opposite sides.
  adapter_cutters.push(
    @step_cad.Cylinder::new(4.2, 22.0)
    .with_name(name + "_output_flange_adapter_radial_tap")
    .rotate_y(90.0)
    .translate(x=-11.0, z=mid_z),
  )
  for idx, sign in [1.0, -1.0] {
    let rot = if sign > 0.0 { 90.0 } else { -90.0 }
    adapter_cutters.push(
      @step_cad.Cylinder::new(5.8, 6.2)
      .with_name(name + "_output_flange_adapter_radial_insert_cut_\{idx}")
      .rotate_y(rot)
      .translate(x=sign * 9.9, z=mid_z),
    )
    let access_len = if adapter_r > 15.8 { adapter_r - 14.5 } else { 4.0 }
    adapter_cutters.push(
      @step_cad.Cylinder::new(6.6, access_len)
      .with_name(name + "_output_flange_adapter_radial_wrench_\{idx}")
      .rotate_y(rot)
      .translate(x=sign * 15.8, z=mid_z),
    )
  }
  // Four M4 heat-set insert pockets on the adapter's top face for the flange
  // drive bolts (28 mm bolt circle).
  let drive_r = drive_bolt_bcd_mm / 2.0
  let insert_depth = drive_insert_length_mm + 0.5
  for i in 0..<4 {
    let ang = (45.0 + 90.0 * i.to_double()) * @math.PI / 180.0
    let bx = drive_r * @math.cos(ang)
    let by = drive_r * @math.sin(ang)
    adapter_cutters.push(
      @step_cad.Cylinder::new(6.0, insert_depth)
      .with_name(name + "_output_flange_adapter_insert_pocket_\{i}")
      .translate(x=bx, y=by, z=adapter_thickness_mm - insert_depth),
    )
  }
  let adapter_node = @step_cad.difference(
    blank,
    adapter_cutters,
    name=name + "_output_flange_adapter_body",
  ).with_color(@step_cad.Rgb::new(0.25, 0.27, 0.32))
  let adapter_body = @cad.BodyPart::from_scene_node(
    adapter_node,
    density=@urdf.Density::carbon_fiber(),
    part=Some(adapter_part),
  )
  // Stacked ExtrudedArcProfile layers (zero boolean Difference) for the load
  // flange: 6x M4 load through-holes on a 52 mm BCD, 4x M4x10 drive bolts on a
  // 28 mm BCD with counterbores, and a 16 mm central clearance bore.
  let flange_through_t = flange_thickness_mm - 4.0
  let lower_holes : Array[Array[@step_cad.ProfileSegment]] = [
    translate_arc_circle(16.0, 0.0, 0.0),
  ]
  let upper_holes : Array[Array[@step_cad.ProfileSegment]] = [
    translate_arc_circle(16.0, 0.0, 0.0),
  ]
  for i in 0..<6 {
    let theta = 2.0 * @math.PI * i.to_double() / 6.0
    let hx = 26.0 * @math.cos(theta)
    let hy = 26.0 * @math.sin(theta)
    let load_hole = translate_arc_circle(4.5, hx, hy)
    lower_holes.push(load_hole)
    upper_holes.push(load_hole)
  }
  for i in 0..<4 {
    let ang = (45.0 + 90.0 * i.to_double()) * @math.PI / 180.0
    let bx = drive_r * @math.cos(ang)
    let by = drive_r * @math.sin(ang)
    lower_holes.push(translate_arc_circle(4.3, bx, by))
    upper_holes.push(translate_arc_circle(7.8, bx, by))
  }
  let flange_outer = @step_gears.arc_circle_segments(66.0)
  let lower_node = @step_cad.ExtrudedArcProfile::new(
      flange_outer,
      flange_through_t,
      holes=lower_holes,
    )
    .as_shape()
    .with_name(name + "_output_flange_lower")
    .translate(z=adapter_thickness_mm)
  let upper_node = @step_cad.ExtrudedArcProfile::new(
      flange_outer,
      flange_thickness_mm - flange_through_t,
      holes=upper_holes,
    )
    .as_shape()
    .with_name(name + "_output_flange_upper")
    .translate(z=adapter_thickness_mm + flange_through_t)
  let flange_color = @step_cad.Rgb::new(0.10, 0.72, 0.85)
  let flange_node = @step_cad.union_all(
    [lower_node, upper_node],
    name=name + "_output_flange_body",
  ).with_color(flange_color)
  let flange_body = @cad.BodyPart::from_scene_node(
    flange_node,
    density=@urdf.Density::carbon_fiber(),
    part=Some(flange_part),
  )
  let stack_height = adapter_thickness_mm + flange_thickness_mm
  let drive_seat_z = stack_height - 4.0
  let mut flange = @cad.Component::new(
      name + "_output_flange",
      description="Proper bolted output flange (66 mm OD, 6xM4 load holes on 52 mm BCD, 4xM4x10 drive bolts on 28 mm BCD)",
    )
    .with_param("load_bolt_circle_mm", "52.0")
    .with_param("drive_bolt_circle_mm", drive_bolt_bcd_mm.to_string())
    .with_param("shaft_bore_mm", adapter_bore.to_string())
    .add_body(adapter_body)
    .add_body(flange_body)
    .add_mate_mm_deg("back")
    .add_mate_mm_deg("adapter_top", z=adapter_thickness_mm)
    .add_mate_mm_deg("output_face", z=stack_height)
    .with_part(flange_part)
  for i in 0..<6 {
    let theta = 2.0 * @math.PI * i.to_double() / 6.0
    flange = flange.add_mate_mm_deg(
      "bolt_\{i}",
      x=26.0 * @math.cos(theta),
      y=26.0 * @math.sin(theta),
      z=stack_height,
    )
  }
  // Heat-set inserts in the adapter and the four M4x10 counterbored drive bolts
  // that clamp the flange to the adapter.
  for i in 0..<4 {
    let ang = (45.0 + 90.0 * i.to_double()) * @math.PI / 180.0
    let bx = drive_r * @math.cos(ang)
    let by = drive_r * @math.sin(ang)
    flange = flange
      .add_mate_mm_deg("drive_insert_\{i}", x=bx, y=by, z=adapter_thickness_mm)
      .attach(
        "output_flange_drive_insert_merge_\{i}",
        parent_mate="drive_insert_\{i}",
        mg_tag_bodies(
          name + "_output_flange_adapter_insert_\{i}",
          heat_set_insert(
            name=name + "_output_flange_adapter_insert_\{i}",
            outer_diam_mm=6.0,
            inner_diam_mm=4.0,
            length_mm=drive_insert_length_mm,
          ),
        ),
        child_mate="top",
        spec=@cad.JointSpec::merge_rigid(),
      )
      .add_mate_mm_deg("drive_bolt_\{i}", x=bx, y=by, z=drive_seat_z)
      .attach(
        "output_flange_drive_bolt_merge_\{i}",
        parent_mate="drive_bolt_\{i}",
        iso_shcs_screw(
          name=name + "_output_flange_drive_screw_\{i}",
          size=@step_standards.M4,
          length_mm=drive_bolt_length_mm,
          detail~,
        ),
        child_mate="head_seat",
        spec=@cad.JointSpec::merge_rigid(),
      )
  }
  // Dual radial M4 set screws in the adapter (same proven clamp as the generic
  // output hub) lock the adapter onto the 12.7 mm gearbox output shaft.
  let set_screw_part = purchased_part(
    "SET-M4x10.0", "M4 x 10.0 mm socket set screw", "steel", 0.10,
  )
  for idx, sign in [1.0, -1.0] {
    let rot = if sign > 0.0 { 90.0 } else { -90.0 }
    flange = flange
      .add_mate_mm_deg(
        "radial_insert_\{idx}",
        x=sign * 16.0,
        z=mid_z,
        ry_deg=rot,
      )
      .attach(
        "output_flange_adapter_radial_insert_merge_\{idx}",
        parent_mate="radial_insert_\{idx}",
        mg_tag_bodies(
          name + "_output_flange_adapter_radial_insert_\{idx}",
          heat_set_insert(
            name=name + "_output_flange_adapter_radial_insert_\{idx}",
            outer_diam_mm=6.0,
            inner_diam_mm=4.0,
            length_mm=6.0,
          ),
        ),
        child_mate="top",
        spec=@cad.JointSpec::merge_rigid(),
      )
      .add_body(
        @cad.BodyPart::cylinder_mm(
          name + "_output_flange_adapter_set_screw_\{idx}",
          4.0,
          10.0,
          x_mm=sign * 11.0,
          z_mm=mid_z,
          ry_deg=rot,
          density=@urdf.Density::steel_mild(),
          color=@step_cad.Rgb::gray(),
        ).with_part(set_screw_part),
      )
  }
  flange.add_fastener(
    @cad.Fastener::new(
      "output_flange_adapter_set_screws",
      @cad.FastenerKind::Screw,
      thread="M4",
      length_mm=10.0,
      engagement_mm=6.0,
      quantity=2,
      torque_nm=1.5,
      references=[name + "_output_flange_adapter_body"],
      part=Some(set_screw_part),
    ),
  )
}
