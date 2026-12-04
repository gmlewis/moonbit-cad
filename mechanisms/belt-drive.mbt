///|
/// Complete timing-belt drive stage: two GT2 pulleys, a closed-loop GT2 belt,
/// four flanged deep-groove bearings (two per shaft), and the frame plate.
/// The returned component carries mates for the two shaft axes, continuous
/// joints with an exact tooth-ratio mimic coupling, and a BOM whose belt line
/// carries the standard belt length derived from the geometry (plus a
/// `+`-approximate tooth count/width callout), so the part can be ordered
/// directly from the BOM.
///
/// The frame is a printable plate; the pulleys, belt and bearings are
/// purchased parts. Example:
///
/// ```
/// let drive = belt_drive(
///   name="y_drive",
///   driver_teeth=16,
///   driven_teeth=48,
///   belt_width_mm=9.0,
///   center_distance_mm=90.0,
///   bore_mm=5.0,
/// )
/// ```
pub fn belt_drive(
  name~ : String = "belt_drive",
  driver_teeth~ : Int32 = 16,
  driven_teeth~ : Int32 = 48,
  belt_width_mm~ : Double = 9.0,
  center_distance_mm~ : Double = 90.0,
  bore_mm~ : Double = 5.0,
  bearing~ : String = "625",
) -> Result[@cad.Component, String] {
  if driver_teeth < 10 || driven_teeth < 10 {
    return Err("GT2 pulleys need at least 10 teeth")
  }
  if belt_width_mm <= 0.0 || belt_width_mm > 20.0 {
    return Err("belt width must be in (0, 20] mm")
  }
  if center_distance_mm <= 0.0 {
    return Err("center distance must be positive")
  }
  if bore_mm <= 0.0 {
    return Err("bore must be positive")
  }
  let driver_geom = match @step_motion.gt2_geometry(driver_teeth) {
    Ok(g) => g
    Err(e) => return Err(e.message())
  }
  let driven_geom = match @step_motion.gt2_geometry(driven_teeth) {
    Ok(g) => g
    Err(e) => return Err(e.message())
  }
  let r1 = driver_geom.pitch_diameter_mm / 2.0
  let r2 = driven_geom.pitch_diameter_mm / 2.0
  if center_distance_mm <= (r2 - r1).abs() {
    return Err("center distance smaller than the pulley radius difference")
  }
  let bsize = match @step_motion.bearing_size(bearing) {
    Ok(b) => b
    Err(e) => return Err(e.message())
  }
  let pitch_length = @step_mechanisms.belt_pitch_length_mm_unequal(
    driver_geom.pitch_diameter_mm,
    driven_geom.pitch_diameter_mm,
    center_distance_mm,
  )
  // Standard closed GT2 loops come in even millimetre lengths.
  let belt_len = (pitch_length / 2.0).round() * 2.0
  let belt_pn = "GT2-" +
    belt_len.to_int().to_string() +
    "-" +
    belt_width_mm.to_string()

  let frame_part = @cad.PartMeta::new(
    name + "-FRAME",
    description="Timing belt drive frame plate",
    supplier="in-house",
    material="PETG",
    process="FDM print",
    unit_cost_usd=1.5,
    notes="print flat, no supports",
  )
  let driver_part = @cad.PartMeta::new(
    "GT2-PULLEY-" +
    driver_teeth.to_string() +
    "T-" +
    belt_width_mm.to_string() +
    "MM",
    description="GT2 \{driver_teeth}-tooth pulley, \{belt_width_mm} mm belt, \{bore_mm} mm bore",
    supplier="MISUMI / generic",
    supplier_url="https://www.misumi-ec.com/",
    material="aluminum 6061-T6 (or printed)",
    process="purchased",
    unit_cost_usd=3.5,
  )
  let driven_part = @cad.PartMeta::new(
    "GT2-PULLEY-" +
    driven_teeth.to_string() +
    "T-" +
    belt_width_mm.to_string() +
    "MM",
    description="GT2 \{driven_teeth}-tooth pulley, \{belt_width_mm} mm belt, \{bore_mm} mm bore",
    supplier="MISUMI / generic",
    supplier_url="https://www.misumi-ec.com/",
    material="aluminum 6061-T6 (or printed)",
    process="purchased",
    unit_cost_usd=3.5,
  )
  let belt_part = @cad.PartMeta::new(
    belt_pn,
    description="GT2 closed-loop timing belt, \{belt_width_mm} mm wide; pitch length \{(pitch_length * 10.0).round() / 10.0} mm (stock length \{belt_len} mm)",
    supplier="MISUMI / generic",
    supplier_url="https://www.misumi-ec.com/",
    material="neoprene / fiberglass",
    process="purchased",
    unit_cost_usd=4.0,
  )
  let bearing_part = @cad.PartMeta::new(
    bearing,
    description="Flanged deep-groove ball bearing \{bearing} (bore \{bsize.bore_mm} mm)",
    supplier="vxb.com / generic",
    supplier_url="https://www.vxb.com/",
    material="chrome steel",
    process="purchased",
    unit_cost_usd=1.2,
  )
  let frame_width = center_distance_mm + r2 + r2 + 16.0
  let frame_depth = 2.0 * r2 + 12.0

  let mut frame = @cad.Component::new(
      name + "_frame",
      description="Timing belt drive stage: \{driver_teeth}T to \{driven_teeth}T, \{belt_width_mm} mm GT2 belt",
    )
    .add_body(
      @cad.BodyPart::box_mm(
        name + "_frame_plate",
        frame_width,
        frame_depth,
        6.0,
        x_mm=center_distance_mm / 2.0,
        z_mm=-3.0,
        density=@urdf.Density::petg(),
        color=@step_cad.Rgb::black(),
      ).with_part(frame_part),
    )
    .add_mate_mm_deg("origin")
    .add_mate_mm_deg("driver_mount", x=0.0)
    .add_mate_mm_deg("driven_mount", x=center_distance_mm)
    .add_fastener(
      @cad.Fastener::new(
        "frame_screws",
        @cad.FastenerKind::Screw,
        thread="M3",
        length_mm=10.0,
        engagement_mm=6.0,
        quantity=4,
        torque_nm=0.6,
        references=["frame_plate", "driver_mount", "driven_mount"],
        part=Some(
          @cad.PartMeta::new(
            "ISO4762-M3x10",
            description="Socket head cap screw M3 x 10",
            supplier="MISUMI / McMaster-Carr",
            supplier_url="https://www.mcmaster.com/",
            material="alloy steel, black oxide",
            process="purchased",
            unit_cost_usd=0.12,
          ),
        ),
      ),
    )

  let driver = match
    @step_motion.gt2_pulley(driver_teeth, belt_width_mm, bore_mm) {
    Ok(step) =>
      @cad.Component::from_step_component(
        name + "_driver_pulley",
        step,
        density=@urdf.Density::aluminum_6061(),
      )
    Err(e) => return Err(e.message())
  }
  let driver = driver.add_mate_mm_deg("origin").with_part(driver_part)

  let driven = match
    @step_motion.gt2_pulley(driven_teeth, belt_width_mm, bore_mm) {
    Ok(step) =>
      @cad.Component::from_step_component(
        name + "_driven_pulley",
        step,
        density=@urdf.Density::aluminum_6061(),
      )
    Err(e) => return Err(e.message())
  }
  let driven = driven.add_mate_mm_deg("origin").with_part(driven_part)

  let belt = match
    @step_mechanisms.belt_loop_unequal(
      driver_geom.pitch_diameter_mm,
      driven_geom.pitch_diameter_mm,
      center_distance_mm,
      1.5,
      belt_width_mm,
    ) {
    Ok(step) =>
      @cad.Component::from_step_component(
        name + "_belt",
        step,
        density=@urdf.Density::rubber(),
        include_connectors=false,
      )
    Err(e) => return Err(e.message())
  }
  let belt = belt.with_part(belt_part)

  let bearing_driver = match @step_motion.deep_groove_bearing(bsize) {
    Ok(step) =>
      @cad.Component::from_step_component(
        name + "_driver_bearing",
        step,
        density=@urdf.Density::steel_mild(),
      )
    Err(e) => return Err(e.message())
  }
  let bearing_driver = bearing_driver
    .add_mate_mm_deg("origin")
    .with_part(bearing_part)

  let bearing_driven = match @step_motion.deep_groove_bearing(bsize) {
    Ok(step) =>
      @cad.Component::from_step_component(
        name + "_driven_bearing",
        step,
        density=@urdf.Density::steel_mild(),
      )
    Err(e) => return Err(e.message())
  }
  let bearing_driven = bearing_driven
    .add_mate_mm_deg("origin")
    .with_part(bearing_part)

  let in_joint = name + "_driver_joint"
  let out_joint = name + "_driven_joint"
  let ratio = driver_teeth.to_double() / driven_teeth.to_double()
  frame = frame
    .attach(
      name + "_belt_merge",
      parent_mate="origin",
      belt,
      child_mate="origin",
      spec=@cad.JointSpec::merge_rigid(),
    )
    .attach(
      name + "_driver_bearing_merge",
      parent_mate="driver_mount",
      bearing_driver,
      child_mate="origin",
      spec=@cad.JointSpec::merge_rigid(),
    )
    .attach(
      name + "_driven_bearing_merge",
      parent_mate="driven_mount",
      bearing_driven,
      child_mate="origin",
      spec=@cad.JointSpec::merge_rigid(),
    )
    .attach(
      in_joint,
      parent_mate="driver_mount",
      driver,
      child_mate="origin",
      spec=@cad.JointSpec::continuous(
        limit=Some(@urdf.JointLimit::new(effort=15.0, velocity=80.0)),
      ),
    )
    .attach(
      out_joint,
      parent_mate="driven_mount",
      driven,
      child_mate="origin",
      spec=@cad.JointSpec::continuous(
        limit=Some(@urdf.JointLimit::new(effort=45.0, velocity=30.0)),
        mimic=Some(@urdf.JointMimic::new(in_joint, multiplier=ratio)),
      ),
    )
    .with_param("drive_type", "timing_belt")
    .with_param("belt_pitch_length_mm", pitch_length.to_string())
    .with_param("belt_stock_length_mm", belt_len.to_string())
    .with_param("reduction", (1.0 / ratio).to_string())
    .with_param("efficiency", "0.95 (toothed belt, negligible slip)")
    .with_param("command_joint", in_joint)
    .with_param("output_joint", out_joint)
    .with_param(
      "dof", "1 (driver rotation; driven is coupled by the belt ratio)",
    )
    .with_part(frame_part)

  //
  Ok(frame)
}
