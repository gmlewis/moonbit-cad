///|
/// The moteus C1 rear-mount hardware for the A12 stator housing: the cutouts
/// for the controller mounting hardware, the heat-set inserts and M3x6 screws
/// that clamp the PCB, and the optional ventilated rear shroud with its own
/// inserts, bolts, and dual 45-degree cable-exit arches.
///
/// The insert pockets and shroud cutouts are subtracted from the housing
/// shell, so `moteus_rear_mount_cutters` must be applied to the shell before
/// [`moteus_rear_mount`] is called to attach the hardware.

///|
/// Insert pocket centers for the moteus C1 PCB (±16 mm square).
fn moteus_xy() -> Array[(Double, Double)] {
  [(-16.0, -16.0), (16.0, -16.0), (16.0, 16.0), (-16.0, 16.0)]
}

///|
/// Bolt circle radius for the shroud mount (cartesian NSEW pattern).
fn moteus_shroud_xy() -> Array[(Double, Double)] {
  let shroud_bolt_radius = 35.0

  //
  [
    (shroud_bolt_radius, 0.0),
    (0.0, shroud_bolt_radius),
    (-shroud_bolt_radius, 0.0),
    (0.0, -shroud_bolt_radius),
  ]
}

///|
/// Builds the cutter solids the A12 housing subtracts for the moteus mount:
/// four M3 heat-set insert pockets at (±16, ±16) and, when `shroud` is set,
/// four shroud insert pockets on the 35 mm bolt circle. Positions are in the
/// housing frame (`z = -47.3`).
pub fn moteus_rear_mount_cutters(shroud : Bool) -> Array[@step_cad.SceneNode] {
  let cutters : Array[@step_cad.SceneNode] = []
  for i in 0..<moteus_xy().length() {
    let (mx, my) = moteus_xy()[i]
    cutters.push(
      @step_cad.Cylinder::new(4.0, 5.0)
      .with_name("moteus_insert_cut_\{i}")
      .translate(x=mx, y=my, z=-47.3),
    )
  }
  if shroud {
    let shroud_xy = moteus_shroud_xy()
    for i in 0..<shroud_xy.length() {
      let (sx, sy) = shroud_xy[i]
      cutters.push(
        @step_cad.Cylinder::new(4.0, 5.0)
        .with_name("shroud_insert_cut_\{i}")
        .translate(x=sx, y=sy, z=-47.3),
      )
    }
  }

  //
  cutters
}

///|
/// Attaches the complete moteus rear mount to `comp`:
///
/// - four M3 heat-set inserts at (±16, ±16) on the PCB standoff face,
/// - four ISO 4762 M3x6 screws through the PCB into those inserts,
/// - optionally, the rear shroud: a printed ventilated cap with dual
///   45/225-degree cable-exit arches (CAN and XT30), its own four M3 inserts
///   and M3x8 bolts.
///
/// `pcb_standoff_z` is the z of the PCB standoff face (where the inserts
/// seat); `housing_color` paints the shroud to match the housing. Returns the
/// updated component.
pub fn moteus_rear_mount(
  comp : @cad.Component,
  name~ : String,
  pcb_standoff_z~ : Double,
  heat_set_inserts~ : Bool = true,
  shroud~ : Bool = false,
  detail~ : @step_common.DetailLevel = @step_common.DetailLevel::Simplified,
  housing_color~ : @step_cad.Rgb,
) -> @cad.Component {
  let moteus_xy = moteus_xy()
  let shroud_xy = moteus_shroud_xy()
  let housing_name = name + "_motor_housing"
  let mut comp = comp
  // 4x M3 inserts on the moteus corners.
  if heat_set_inserts {
    for i in 0..<moteus_xy.length() {
      let (mx, my) = moteus_xy[i]
      comp = comp
        .add_mate_mm_deg("moteus_insert_\{i}", x=mx, y=my, z=pcb_standoff_z)
        .attach(
          "\{housing_name}_moteus_insert_merge_\{i}",
          parent_mate="moteus_insert_\{i}",
          mg_tag_bodies(
            "\{name}_motor_housing_moteus_insert_\{i}",
            heat_set_insert(
              name="\{housing_name}_moteus_insert_\{i}",
              outer_diam_mm=4.0,
              inner_diam_mm=3.0,
              length_mm=4.0,
            ),
          ),
          child_mate="seat",
          spec=@cad.JointSpec::merge_rigid(),
        )
    }
  }
  // 4x ISO 4762 M3x6 screws securing moteus C1 at (±16, ±16) from below PCB.
  let moteus_pcb_bottom_z = pcb_standoff_z - 1.6
  for i in 0..<moteus_xy.length() {
    let (mx, my) = moteus_xy[i]
    comp = comp
      .add_mate_mm_deg(
        "moteus_bolt_\{i}",
        x=mx,
        y=my,
        z=moteus_pcb_bottom_z,
        rx_deg=180.0,
      )
      .attach(
        "\{housing_name}_moteus_screw_merge_\{i}",
        parent_mate="moteus_bolt_\{i}",
        mg_tag_bodies(
          "\{name}_moteus_screw_\{i}",
          iso_shcs_screw(
            name="\{name}_moteus_screw_\{i}",
            size=@step_standards.M3,
            length_mm=6.0,
            detail~,
          ),
        ),
        child_mate="head_seat",
        spec=@cad.JointSpec::merge_rigid(),
      )
  }
  if shroud {
    if heat_set_inserts {
      for i in 0..<shroud_xy.length() {
        let (sx, sy) = shroud_xy[i]
        comp = comp
          .add_mate_mm_deg("shroud_insert_\{i}", x=sx, y=sy, z=pcb_standoff_z)
          .attach(
            "\{housing_name}_shroud_insert_merge_\{i}",
            parent_mate="shroud_insert_\{i}",
            mg_tag_bodies(
              "\{housing_name}_shroud_insert_\{i}",
              heat_set_insert(
                name="\{housing_name}_shroud_insert_\{i}",
                outer_diam_mm=4.0,
                inner_diam_mm=3.0,
                length_mm=4.0,
              ),
            ),
            child_mate="seat",
            spec=@cad.JointSpec::merge_rigid(),
          )
      }
    }
    let shroud_part = fabricated_part(
      "MG-MOTEUS-SHROUD", "Printed protective cap shrouding the rear moteus C1 board with dual 45-deg cable-exit arches (4 x M3x8 mount)",
      "carbon fiber nylon", "3D print", 6.0,
    )
    let shroud_height = 14.5
    let shroud_flange_h = 4.0
    let shroud_blank = @step_cad.RevolvedProfile::polyline(
        [
          (0.0, -shroud_height),
          (33.0, -shroud_height),
          (33.0, -shroud_flange_h),
          (39.5, -shroud_flange_h),
          (39.5, 0.0),
          (29.0, 0.0),
          (29.0, -11.0),
          (0.0, -11.0),
        ],
        closed=false,
      )
      .as_shape()
      .with_name(name + "_moteus_shroud_blank")
    let shroud_cutters : Array[@step_cad.SceneNode] = []
    for i in 0..<shroud_xy.length() {
      let (sx, sy) = shroud_xy[i]
      shroud_cutters.push(
        @step_cad.Cylinder::new(3.4, shroud_flange_h + 2.0)
        .with_name("shroud_bolt_hole_\{i}")
        .translate(x=sx, y=sy, z=-shroud_flange_h - 1.0),
      )
    }
    // Dual cable-exit arches at 45 deg and 225 deg for CAN and XT30 power leads.
    let arch_hw = 8.0
    let arch_h = 8.5
    for idx, angle_deg in [45.0, 225.0] {
      let angle_rad = angle_deg * @math.PI / 180.0
      let arch = @step_cad.ExtrudedProfile::new(
          [
            (-arch_hw, -arch_h),
            (arch_hw, -arch_h),
            (arch_hw, 0.5),
            (-arch_hw, 0.5),
          ],
          16.0,
        )
        .with_name("shroud_cable_arch_\{idx}")
        .rotate_x(90.0)
        .rotate_z(90.0 + angle_deg)
        .translate(x=25.0 * @math.cos(angle_rad), y=25.0 * @math.sin(angle_rad))
      shroud_cutters.push(arch)
    }
    let shroud_body = @step_cad.difference(
      shroud_blank,
      shroud_cutters,
      name=name + "_moteus_shroud_body",
    ).with_color(housing_color)
    let mut shroud_comp = @cad.Component::new(
        name + "_moteus_shroud",
        description="Protective rear shroud covering the moteus C1 controller",
      )
      .with_part(shroud_part)
      .add_body(
        @cad.BodyPart::from_scene_node(
          shroud_body,
          density=@urdf.Density::carbon_fiber(),
          part=Some(shroud_part),
        ),
      )
      .add_mate_mm_deg("mount")
    for i in 0..<shroud_xy.length() {
      let (sx, sy) = shroud_xy[i]
      shroud_comp = shroud_comp
        .add_mate_mm_deg(
          "shroud_bolt_\{i}",
          x=sx,
          y=sy,
          z=-shroud_flange_h,
          rx_deg=180.0,
        )
        .attach(
          "\{name}_shroud_screw_merge_\{i}",
          parent_mate="shroud_bolt_\{i}",
          mg_tag_bodies(
            "\{name}_shroud_screw_\{i}",
            iso_shcs_screw(
              name="\{name}_shroud_screw_\{i}",
              size=@step_standards.M3,
              length_mm=8.0,
              detail~,
            ),
          ),
          child_mate="head_seat",
          spec=@cad.JointSpec::merge_rigid(),
        )
    }
    comp = comp
      .add_mate_mm_deg("shroud_mount", z=pcb_standoff_z)
      .attach(
        name + "_moteus_shroud_merge",
        parent_mate="shroud_mount",
        shroud_comp,
        child_mate="mount",
        spec=@cad.JointSpec::merge_rigid(),
      )
  }

  //
  comp
}
