///|
/// Computed geometry and kinematics for one stage.
priv struct MotorizedStage {
  spec : MotorizedStageSpec
  bearing : FlangedBearingSpec
  params : PlanetaryGearboxParams
  layout : @step_planetary.HerringbonePlanetaryLayout
  cycloidal_params : @step_cycloidal.CycloidalParams?
  cycloidal_layout : @step_cycloidal.CycloidalLayout?
  harmonic_params : @step_harmonic.HarmonicParams?
  harmonic_layout : @step_harmonic.HarmonicLayout?
  stepped_params : @step_stepped.SteppedPlanetaryParams?
  stepped_layout : @step_stepped.SteppedPlanetaryLayout?
  wolfrom_params : @step_wolfrom.WolfromParams?
  wolfrom_layout : @step_wolfrom.WolfromLayout?
  flat_harmonic_params : @step_harmonic.FlatHarmonicParams?
  flat_harmonic_layout : @step_harmonic.FlatHarmonicLayout?
  smooth : Bool
  z0 : Double
  gear_length : Double
  ring_axial_length : Double
  height : Double
  base_outer : Double
  ring_free_bore : Double
  carrier_plate_radius : Double
  smooth_inner : Double
  carrier_shaft_diam : Double
  carrier_shaft_length : Double
  input_shaft_diam : Double
  sun_joint : String
  carrier_joint : String
  sun_mount : String
  carrier_mount : String
  casing_part : @cad.PartMeta
}

///|
/// Builds a printed planetary carrier with steel pins, a steel output shaft,
/// and an optional output-hub seat.
///
/// Local frame: the carrier plate bottom is `z = 0`; the plate spans
/// `0 .. thickness`; the pins extend down to `-(gear_length + clearance)`.
fn motorized_carrier(
  name : String,
  part_number : String,
  layout : @step_planetary.HerringbonePlanetaryLayout,
  params : PlanetaryGearboxParams,
  plate_radius : Double,
  clearance : Double,
  thickness : Double,
  shaft_diam : Double,
  shaft_length : Double,
  output_hub_seat : Double?,
  detail : @step_common.DetailLevel,
) -> @cad.Component {
  let plate_part = fabricated_part(
    part_number, "Printed planetary carrier plate with full-thickness shaft bore; press the steel dowel pins and bond/press-fit the steel output shaft",
    "carbon fiber nylon", "3D print", 8.0,
  )
  let pin_diam = if params.carrier_pin_diam_mm > 0.0 {
    params.carrier_pin_diam_mm
  } else if params.planet_bore_radius_mm > 0.2 {
    params.planet_bore_radius_mm * 2.0 - 0.2
  } else {
    3.0
  }
  let pin_length = layout.gear_length_mm + clearance + thickness
  let pin_part = purchased_part(
    "DOWEL-\{fmt_mm(pin_diam)}x\{fmt_mm(pin_length)}",
    "Hardened dowel pin \{fmt_mm(pin_diam)} x \{fmt_mm(pin_length)} mm",
    "steel",
    0.80,
  )
  let shaft_total = thickness + shaft_length
  let shaft_part = purchased_part(
    "SHAFT-\{fmt_mm(shaft_diam)}x\{fmt_mm(shaft_total)}",
    "Steel carrier output shaft \{fmt_mm(shaft_diam)} x \{fmt_mm(shaft_total)} mm",
    "steel",
    2.50,
  )
  let bore_diam = shaft_diam - 0.05
  let plate_holes : Array[(Double, Double, Double)] = []
  plate_holes.push((0.0, 0.0, bore_diam))
  for i in 0..<layout.planets.length() {
    let planet = layout.planets[i]
    plate_holes.push((planet.x, -planet.z, pin_diam - 0.1))
  }
  let mut comp = @cad.Component::new(
      name,
      description="Printed planetary carrier with steel pins and output shaft",
    )
    .with_param("plate_diameter_mm", (plate_radius * 2.0).to_string())
    .with_param("shaft_bore_mm", bore_diam.to_string())
    .with_param("carrier_pin_diam_mm", pin_diam.to_string())
    .add_body(
      actuator_plate_body(
        name + "_plate",
        plate_radius * 2.0,
        thickness,
        0.0,
        plate_holes,
        @urdf.Density::carbon_fiber(),
        @step_cad.Rgb::green(),
        detail,
      ).with_part(plate_part),
    )
    .add_mate_mm_deg("bottom")
    .add_mate_mm_deg("output_flange", z=thickness)
    .add_mate_mm_deg("output_shaft", z=shaft_total)
    .with_part(plate_part)
  match output_hub_seat {
    Some(z) => comp = comp.add_mate_mm_deg("output_hub_seat", z~)
    None => ()
  }
  // The purchased output shaft is a child so the BOM counts it once even
  // though the printed carrier owns the component's part metadata.
  let shaft_comp = @cad.Component::new(
      name + "_shaft_component",
      description="Purchased carrier output shaft",
    )
    .with_part(shaft_part)
    .add_body(
      @cad.BodyPart::cylinder_mm(
        name + "_output_shaft",
        shaft_diam,
        shaft_total,
        z_mm=shaft_total / 2.0,
        density=@urdf.Density::steel_mild(),
        color=@step_cad.Rgb::gray(),
      ).with_part(shaft_part),
    )
  comp = comp.attach(
    name + "_shaft_merge",
    parent_mate="origin",
    shaft_comp,
    child_mate="origin",
    spec=@cad.JointSpec::merge_rigid(),
  )
  // The four purchased pins are bodies of one child component so the BOM
  // counts four pins, not one.
  let mut pins_comp = @cad.Component::new(
    name + "_pins_component",
    description="Purchased carrier dowel pins",
  )
  for i in 0..<layout.planets.length() {
    let planet = layout.planets[i]
    pins_comp = pins_comp.add_body(
      @cad.BodyPart::cylinder_mm(
        "\{name}_pin_\{i}",
        pin_diam,
        pin_length,
        x_mm=planet.x,
        y_mm=-planet.z,
        z_mm=(thickness - layout.gear_length_mm - clearance) / 2.0,
        density=@urdf.Density::steel_mild(),
        color=@step_cad.Rgb::gray(),
      ).with_part(pin_part),
    )
    comp = comp.add_mate_mm_deg(
      "pin_\{i}",
      x=planet.x,
      y=-planet.z,
      z=-layout.gear_length_mm - clearance,
      rz_deg=-planet.phi_deg,
    )
  }
  comp = comp.attach(
    name + "_pins_merge",
    parent_mate="origin",
    pins_comp,
    child_mate="origin",
    spec=@cad.JointSpec::merge_rigid(),
  )

  //
  comp
}

///|
/// Builds a printed sun gear with an integral input hub and set screw.
fn motorized_sun(
  name : String,
  part_number : String,
  sun_body : @cad.BodyPart,
  bore_diam : Double,
  hub_diam : Double,
  hub_length : Double,
  gear_length : Double,
  set_screw_size : String,
) -> @cad.Component {
  let part = fabricated_part(
    part_number, "Printed planetary sun gear with integral input hub; drill/tap the radial set-screw hole",
    "carbon fiber nylon", "3D print", 4.0,
  )
  let set_screw_len = standard_set_screw_len(
    hub_diam / 2.0 - bore_diam / 2.0 + 0.5,
  )
  let set_screw_center = bore_diam / 2.0 +
    set_screw_len / 2.0 -
    SET_SCREW_SHAFT_BITE_MM
  let set_screw_part = purchased_part(
    "SET-\{set_screw_size}x\{fmt_mm(set_screw_len)}",
    "\{set_screw_size} x \{fmt_mm(set_screw_len)} socket set screw",
    "steel",
    0.15,
  )
  let sun_body = {
    ..sun_body,
    name: name + "_gear",
    node: sun_body.node
    .with_name(name + "_gear")
    .with_color(@step_cad.Rgb::orange()),
    part: Some(part),
  }
  let mut comp = @cad.Component::new(
      name,
      description="Printed sun gear and input hub",
    )
    .with_param("bore_diam_mm", bore_diam.to_string())
    .with_param("hub_diam_mm", hub_diam.to_string())
    .with_param("hub_length_mm", hub_length.to_string())
    .add_body(sun_body)
    .add_mate_mm_deg("bottom")
    .add_mate_mm_deg("top", z=gear_length)
    .with_part(part)
  if hub_length > 0.0 {
    comp = comp
      .add_body(
        @cad.BodyPart::tube_mm(
          name + "_hub",
          hub_diam,
          bore_diam,
          hub_length,
          z_mm=-hub_length / 2.0,
          density=@urdf.Density::carbon_fiber(),
          color=@step_cad.Rgb::orange(),
        ).with_part(part),
      )
      .add_body(
        @cad.BodyPart::cylinder_mm(
          name + "_set_screw",
          3.0,
          set_screw_len,
          x_mm=set_screw_center,
          z_mm=-hub_length / 2.0,
          ry_deg=90.0,
          density=@urdf.Density::steel_mild(),
          color=@step_cad.Rgb::gray(),
        ).with_part(set_screw_part),
      )
      .add_fastener(
        @cad.Fastener::new(
          "sun_set_screw",
          @cad.FastenerKind::Screw,
          thread=set_screw_size,
          length_mm=set_screw_len,
          engagement_mm=3.0,
          quantity=1,
          torque_nm=0.6,
          references=[name + "_hub"],
          part=Some(set_screw_part),
        ),
      )
  }

  //
  comp
}

///|
/// Outer diameter of the generic stage-1 input clamp hub that fits around the
/// motor shaft while leaving a printable wall for an M3 radial set screw.
fn input_clamp_hub_diam(shaft_diam : Double) -> Double {
  (shaft_diam + 6.0).max(12.0)
}

///|
/// Adds an integral printed clamp hub and radial M3 set screw below an input
/// member (whose local bottom face is `z = 0`). The hub spans
/// `-hub_length .. 0`, so it sits in the motor-cap recess for flush stages or
/// in the bottom-flange centre opening for non-flush stages.
fn attach_input_clamp_hub(
  comp : @cad.Component,
  name : String,
  bore_diam : Double,
  hub_diam : Double,
  hub_length : Double,
) -> @cad.Component {
  let part = match comp.part {
    Some(p) => p
    None =>
      fabricated_part(
        name + "-HUB",
        "Printed input clamp hub",
        "carbon fiber nylon",
        "3D print",
        4.0,
      )
  }
  let set_screw_len = standard_set_screw_len(hub_diam / 2.0 - bore_diam / 2.0)
  let set_screw_center = bore_diam / 2.0 +
    set_screw_len / 2.0 -
    SET_SCREW_SHAFT_BITE_MM
  let set_screw_part = purchased_part(
    "SET-M3x\{fmt_mm(set_screw_len)}",
    "M3 x \{fmt_mm(set_screw_len)} socket set screw",
    "steel",
    0.15,
  )

  //
  comp
  .add_body(
    @cad.BodyPart::tube_mm(
      name + "_hub",
      hub_diam,
      bore_diam,
      hub_length,
      z_mm=-hub_length / 2.0,
      density=@urdf.Density::carbon_fiber(),
      color=@step_cad.Rgb::orange(),
    ).with_part(part),
  )
  .add_body(
    @cad.BodyPart::cylinder_mm(
      name + "_set_screw",
      3.0,
      set_screw_len,
      x_mm=set_screw_center,
      z_mm=-hub_length / 2.0,
      ry_deg=90.0,
      density=@urdf.Density::steel_mild(),
      color=@step_cad.Rgb::gray(),
    ).with_part(set_screw_part),
  )
  .add_fastener(
    @cad.Fastener::new(
      "stage_input_set_screw",
      @cad.FastenerKind::Screw,
      thread="M3",
      length_mm=set_screw_len,
      engagement_mm=3.0,
      quantity=1,
      torque_nm=0.6,
      references=[name + "_hub"],
      part=Some(set_screw_part),
    ),
  )
}

///|
/// The component name of the last stage's carrier.
fn motorized_last_carrier_name(name : String, stage_count : Int32) -> String {
  "\{name}_stage\{stage_count}_carrier"
}

///|
/// Subtracts axial pin drive pockets (and optional SHCS head counterbore) from
/// a flush gear body without touching its swept gear teeth.
fn cut_sun_drive_features(
  body : @cad.BodyPart,
  name : String,
  pin_radius_mm : Double,
  pin_diam_mm : Double,
  pin_depth_mm : Double,
  counterbore_diam_mm : Double,
  counterbore_z0_mm : Double,
  gear_length_mm : Double,
  color : @step_cad.Rgb,
) -> @cad.BodyPart {
  let cutters : Array[@step_cad.SceneNode] = [
    @step_cad.Cylinder::new(pin_diam_mm, pin_depth_mm + 0.5)
    .with_name(name + "_pin_cut_pos")
    .translate(y=pin_radius_mm, z=-0.5),
    @step_cad.Cylinder::new(pin_diam_mm, pin_depth_mm + 0.5)
    .with_name(name + "_pin_cut_neg")
    .translate(y=-pin_radius_mm, z=-0.5),
  ]
  if counterbore_diam_mm > 0.0 && counterbore_z0_mm < gear_length_mm {
    let cb_h = gear_length_mm - counterbore_z0_mm + 0.5
    cutters.push(
      @step_cad.Cylinder::new(counterbore_diam_mm, cb_h)
      .with_name(name + "_cbore_cut")
      .translate(z=counterbore_z0_mm),
    )
  }

  //
  {
    ..body,
    node: @step_cad.difference(body.node, cutters, name=body.name).with_color(
      color,
    ),
  }
}

///|
/// Subtracts an axial SHCS counterbore from a single input body (used for the
/// A12 cycloidal stack's upper cam, where the M4 bolt seat is at the cam top).
fn cut_input_bolt_counterbore(
  body : @cad.BodyPart,
  name : String,
  counterbore_diam_mm : Double,
  counterbore_z0_mm : Double,
  top_z_mm : Double,
  color : @step_cad.Rgb,
) -> @cad.BodyPart {
  if counterbore_diam_mm <= 0.0 || counterbore_z0_mm >= top_z_mm {
    return { ..body, node: body.node.with_color(color), }
  }
  let cutter = @step_cad.Cylinder::new(
      counterbore_diam_mm,
      top_z_mm - counterbore_z0_mm + 0.5,
    )
    .with_name(name + "_cbore_cut")
    .translate(z=counterbore_z0_mm)

  //
  {
    ..body,
    node: @step_cad.difference(body.node, [cutter], name=body.name).with_color(
      color,
    ),
  }
}

///|
/// Builds one printed stage casing module (`MG-CASING-{idx}`).
///
/// When `stage_flush` is true, the bottom mounting flange sits flush on `z = 0`
/// (with top-down screw access at `bottom_phase_deg`) and the top flange carries
/// 6 bolt lugs with 45-deg support slopes staggered at `top_phase_deg`, so a
/// 4-elbow print-in-place cartridge rests dead flat on the print bed with zero
/// overhangs and unobstructed top-down hex-key access to every screw.
fn build_stage_casing_comp(
  name : String,
  idx : Int32,
  part : @cad.PartMeta,
  ring_body : @cad.BodyPart,
  gear_length : Double,
  stage_height : Double,
  ring_free_bore : Double,
  smooth_inner : Double,
  casing_outer : Double,
  flange_outer_radius : Double,
  flange_thickness_mm : Double,
  casing_bolt_radius : Double,
  stage_flush : Bool,
  bottom_phase_deg : Double,
  top_phase_deg : Double,
  detail : @step_common.DetailLevel,
  color : @step_cad.Rgb,
) -> @cad.Component {
  let mut module_comp = @cad.Component::new(
      "\{name}_stage\{idx}_casing_module",
      description="Printed stage casing module with integrated ring gear, carrier bore, and joint flanges",
    )
    .with_part(part)
    .add_body(ring_body)
  let smooth_height = stage_height - gear_length
  if !stage_flush {
    module_comp = module_comp.add_body(
      @cad.BodyPart::tube_mm(
        "\{name}_stage\{idx}_casing_sleeve",
        casing_outer * 2.0,
        smooth_inner * 2.0,
        smooth_height,
        z_mm=gear_length + smooth_height / 2.0,
        density=@urdf.Density::carbon_fiber(),
        color~,
      ).with_part(part),
    )
    let bottom_holes : Array[(Double, Double, Double)] = [
      (0.0, 0.0, ring_free_bore * 2.0 + 0.4),
    ]
    for i in 0..<6 {
      let theta = 2.0 * @math.PI * i.to_double() / 6.0
      bottom_holes.push(
        (
          casing_bolt_radius * @math.cos(theta),
          casing_bolt_radius * @math.sin(theta),
          3.4,
        ),
      )
    }
    module_comp = module_comp.add_body(
      actuator_plate_body(
        "\{name}_stage\{idx}_bottom_flange",
        flange_outer_radius * 2.0,
        flange_thickness_mm,
        -flange_thickness_mm,
        bottom_holes,
        @urdf.Density::carbon_fiber(),
        color,
        detail,
      ).with_part(part),
    )
    let top_holes : Array[(Double, Double, Double)] = [
      (0.0, 0.0, smooth_inner * 2.0),
    ]
    for i in 0..<6 {
      let theta = 2.0 * @math.PI * i.to_double() / 6.0
      top_holes.push(
        (
          casing_bolt_radius * @math.cos(theta),
          casing_bolt_radius * @math.sin(theta),
          4.3,
        ),
      )
    }
    module_comp = module_comp.add_body(
      actuator_plate_body(
        "\{name}_stage\{idx}_top_flange",
        flange_outer_radius * 2.0,
        flange_thickness_mm,
        stage_height,
        top_holes,
        @urdf.Density::carbon_fiber(),
        color,
        detail,
      ).with_part(part),
    )
    return module_comp
  }
  // Flush print-in-place housing shell: a single connected analytical barrel
  // wrapping `ring_body` (whose outer radius is inset by 1.5 mm to
  // `casing_outer - 1.5`), so the entire exterior barrel from z = 0 to top_z
  // is one smooth analytical cylinder with zero Z-fighting and zero facet
  // artifacts (even around herringbone swept rings).
  let top_z = stage_height + flange_thickness_mm
  let sleeve_inner = casing_outer - 1.5
  let profile = @step_cad.RevolvedProfile::polyline(
      [
        (sleeve_inner, 0.0),
        (flange_outer_radius, 0.0),
        (flange_outer_radius, flange_thickness_mm),
        (casing_outer, flange_thickness_mm),
        (casing_outer, top_z),
        (smooth_inner, top_z),
        (smooth_inner, gear_length),
        (sleeve_inner, gear_length),
      ],
      closed=true,
    )
    .as_shape()
    .with_name("\{name}_stage\{idx}_casing_shell_base")
  let parts : Array[@step_cad.SceneNode] = [profile]
  let overhang = flange_outer_radius - casing_outer
  let z_slope = if stage_height - overhang > gear_length {
    stage_height - overhang
  } else {
    gear_length
  }
  let r_in = casing_outer - 2.0
  let lug_width = 16.0
  for i in 0..<6 {
    let angle_deg = top_phase_deg + 60.0 * i.to_double()
    let angle_rad = angle_deg * @math.PI / 180.0
    // Rx(90) Rz(a) maps extruded d in [0, lug_width] centered at u=w/2 along
    // (+w/2*sin(a), -w/2*cos(a)); negate to center each lug radially on a.
    let lug_prism = @step_cad.ExtrudedProfile::new(
        [
          (r_in, z_slope),
          (flange_outer_radius, stage_height),
          (flange_outer_radius, top_z),
          (r_in, top_z),
        ],
        lug_width,
      )
      .with_name("\{name}_stage\{idx}_top_lug_\{i}")
      .rotate_x(90.0)
      .rotate_z(angle_deg)
      .translate(
        x=-lug_width / 2.0 * @math.sin(angle_rad),
        y=lug_width / 2.0 * @math.cos(angle_rad),
      )
    parts.push(lug_prism)
  }
  let raw_shell = @step_cad.union_all(
    parts,
    name="\{name}_stage\{idx}_casing_shell_raw",
  )
  let cutters : Array[@step_cad.SceneNode] = []
  for i in 0..<6 {
    let b_rad = (bottom_phase_deg + 60.0 * i.to_double()) * @math.PI / 180.0
    cutters.push(
      @step_cad.Cylinder::new(3.4, flange_thickness_mm + 2.0)
      .with_name("bottom_hole_\{i}")
      .translate(
        x=casing_bolt_radius * @math.cos(b_rad),
        y=casing_bolt_radius * @math.sin(b_rad),
        z=-1.0,
      ),
    )
    let t_rad = (top_phase_deg + 60.0 * i.to_double()) * @math.PI / 180.0
    cutters.push(
      @step_cad.Cylinder::new(4.3, flange_thickness_mm + 2.0)
      .with_name("top_insert_hole_\{i}")
      .translate(
        x=casing_bolt_radius * @math.cos(t_rad),
        y=casing_bolt_radius * @math.sin(t_rad),
        z=stage_height - 1.0,
      ),
    )
  }
  let shell_name = "\{name}_stage\{idx}_casing_shell"
  let shell_node = @step_cad.difference(raw_shell, cutters, name=shell_name).with_color(
    color,
  )

  //
  module_comp.add_body(
    @cad.BodyPart::from_scene_node(
      shell_node,
      density=@urdf.Density::carbon_fiber(),
      part=Some(part),
    ),
  )
}

///|
/// Builds the single print-in-place STEP assembly (`MG-STAGE{k}-CARTRIDGE`) for
/// stage `stage_index` (1-based) of a multi-stage `motorized_gearbox` with
/// casing ring, bottom flange, carrier sleeve, 45-deg top bolt lugs, captive
/// sun gear, and captive planet gears all resting flat on `z = 0`.
pub fn motorized_stage_cartridge(
  name~ : String = "motorized_gearbox",
  preset~ : String = "5010_360kv",
  stages~ : Array[MotorizedStageSpec],
  stage_index~ : Int32 = 1,
  casing_wall_mm~ : Double = 6.0,
  flange_thickness_mm~ : Double = 6.0,
  flange_extra_mm~ : Double = 8.0,
  carrier_thickness_mm~ : Double = 8.0,
  carrier_margin_mm~ : Double = 2.0,
  casing_radial_clearance_mm~ : Double = 1.0,
  min_smooth_wall_mm~ : Double = 6.0,
  top_gap_mm~ : Double = 1.0,
  coupling_shaft_mm~ : Double = 8.0,
  tolerance_mm~ : Double = @step_common.DEFAULT_GEAR_TOLERANCE_MM,
  motor_source~ : String = "preset",
  detail~ : @step_common.DetailLevel = @step_common.DetailLevel::Detailed,
) -> @cad.Component {
  if stage_index < 1 || stage_index > stages.length() {
    abort("invalid motorized_stage_cartridge stage_index \{stage_index}")
  }
  let nema_opt = nema_preset_for_selection(preset, motor_source)
  let is_nema = nema_opt is Some(_)
  let nema = match nema_opt {
    Some(np) => np
    None => resolve_nema_preset("nema17")
  }
  let p = if is_nema {
    nema_preset_as_bldc(nema)
  } else if motor_source == "a12" {
    resolve_bldc_preset("a12_8318_100kv")
  } else {
    resolve_bldc_preset(preset)
  }
  let effective_stages : Array[MotorizedStageSpec] = []
  for k in 0..<stages.length() {
    let spec = stages[k]
    if is_nema && k == 0 {
      effective_stages.push(
        nema_fit_stage_spec(spec, p.shaft_diameter_mm / 2.0 + 0.1, tolerance_mm),
      )
    } else {
      effective_stages.push(spec)
    }
  }
  let clearance = pgb_carrier_clearance_mm
  let is_a12 = !is_nema && motor_source == "a12"
  let mut casing_outer = 0.0
  let stage_entries : Array[
    (
      MotorizedStageSpec,
      FlangedBearingSpec,
      PlanetaryGearboxParams,
      @step_planetary.HerringbonePlanetaryLayout,
      Double,
      Double,
      Double,
      Double,
    ),
  ] = []
  for k in 0..<effective_stages.length() {
    let spec = effective_stages[k]
    let bearing = resolve_flanged_bearing(spec.planet_bearing)
    let input_shaft_diam = if k == 0 {
      if is_a12 {
        4.3
      } else {
        p.shaft_diameter_mm
      }
    } else {
      coupling_shaft_mm
    }
    let trial_outer = 1.0
    let params : PlanetaryGearboxParams = {
      gear_module: spec.module_mm,
      gear_length_mm: spec.gear_length_mm,
      helix_angle_deg: 30.0,
      sun_teeth: spec.sun_teeth,
      planet_teeth: spec.planet_teeth,
      num_planets: spec.planet_count,
      pressure_angle_deg: 20.0,
      num_elbows: spec.num_elbows,
      resolution: 5,
      bore_radius_mm: input_shaft_diam / 2.0 + 0.1,
      planet_bore_radius_mm: bearing.outer_mm / 2.0 - 0.03,
      carrier_pin_diam_mm: bearing.bore_mm,
      carrier_bearing_designation: "",
      output_shaft_diam_mm: coupling_shaft_mm,
      carrier_thickness_mm,
      output_shaft_length_mm: 12.0,
      tolerance_mm,
      outer_thickness_mm: trial_outer,
      include_carrier: true,
    }
    let step_params = pgb_step_params(params, spec.num_elbows == 0, detail)
    let layout = @step_planetary.herringbone_planetary_layout(step_params)
    let (base_outer, carrier_plate_radius) = match spec.kind {
      Planetary =>
        (
          layout.ring_outer_radius_mm - trial_outer,
          layout.center_distance_mm +
          layout.planet.outer_radius_mm +
          carrier_margin_mm,
        )
      Cycloidal => {
        let cs = spec.cycloidal.unwrap()
        (
          cs.pin_circle_radius_mm + cs.ring_pin_radius_mm,
          cs.output_pin_circle_radius_mm +
          cs.output_pin_radius_mm +
          carrier_margin_mm,
        )
      }
      Harmonic => {
        let hs = spec.harmonic.unwrap()
        let circ_pitch = hs.module_mm *
          (hs.flexspline_teeth + hs.tooth_diff).to_double() /
          2.0
        let flex_root = hs.module_mm *
          (hs.flexspline_teeth.to_double() / 2.0 - 1.0)
        (circ_pitch + hs.module_mm, flex_root + carrier_margin_mm)
      }
      SteppedPlanetary => {
        let ss = spec.stepped.unwrap()
        let a = ss.module_mm *
          (ss.sun_teeth + ss.planet_sun_teeth).to_double() /
          2.0
        let p1_out = ss.module_mm *
          (ss.planet_sun_teeth.to_double() / 2.0 + 1.0)
        (a + p1_out + 1.0, a + p1_out + carrier_margin_mm)
      }
      Wolfrom => {
        let ws = spec.wolfrom.unwrap()
        let zr1 = (ws.sun_teeth + 2 * ws.planet_teeth).to_double()
        let r_root = ws.module_mm * (zr1 / 2.0 + 1.25)
        (r_root + 5.0, r_root + 4.0 + carrier_margin_mm)
      }
      FlatHarmonic => {
        let fs = spec.flat_harmonic.unwrap()
        let circ_pitch = fs.module_mm *
          (fs.flexspline_teeth + fs.tooth_diff).to_double() /
          2.0
        (
          circ_pitch + fs.module_mm + 4.0,
          circ_pitch + fs.module_mm + 3.5 + carrier_margin_mm,
        )
      }
    }
    let smooth_inner = carrier_plate_radius + casing_radial_clearance_mm
    let height = spec.gear_length_mm +
      clearance +
      carrier_thickness_mm +
      top_gap_mm
    let candidate = if base_outer + casing_wall_mm >
      smooth_inner + min_smooth_wall_mm {
      base_outer + casing_wall_mm
    } else {
      smooth_inner + min_smooth_wall_mm
    }
    if candidate > casing_outer {
      casing_outer = candidate
    }
    stage_entries.push(
      (
        spec, bearing, params, layout, base_outer, carrier_plate_radius, smooth_inner,
        height,
      ),
    )
  }
  let k = stage_index - 1
  let (spec, bearing, base_params, _, base_outer, _, smooth_inner, stage_height) = stage_entries[k]
  if spec.kind != GearboxStageKind::Planetary {
    abort(
      "motorized_stage_cartridge only applies to print-in-place planetary stages (stage \{stage_index} is not planetary)",
    )
  }
  let outer_thickness = casing_outer - 1.5 - base_outer
  let params = { ..base_params, outer_thickness_mm: outer_thickness, }
  let smooth = spec.num_elbows == 0
  let step_params = pgb_step_params(params, smooth, detail)
  let layout = @step_planetary.herringbone_planetary_layout(step_params)
  let stage_step = expect_step(
    "cartridge stage \{stage_index}",
    @step_planetary.herringbone_planetary_gearbox(step_params),
  )
  let flange_outer_radius = casing_outer + flange_extra_mm
  let casing_bolt_radius = casing_outer + flange_extra_mm / 2.0
  let part = fabricated_part(
    "MG-STAGE\{stage_index}-CARTRIDGE",
    "Print-in-place stage \{stage_index} herringbone gear cartridge (casing ring, sun, and \{spec.planet_count} planets); print flat on z = 0",
    "carbon fiber nylon",
    "3D print",
    24.0,
  )
  let raw_ring = pgb_gear_part(
      "\{name}_stage\{stage_index}_ring",
      stage_step,
      "ring",
      "Integrated ring",
      part.part_number,
      0.0,
      spec.gear_length_mm,
      smooth,
    ).bodies[0]
  let ring_body = {
    ..raw_ring,
    name: "\{name}_stage\{stage_index}_ring",
    node: raw_ring.node.with_color(@step_cad.Rgb::black()),
    part: Some(part),
  }
  let bottom_phase = if k % 2 == 0 { 0.0 } else { 30.0 }
  let top_phase = if k % 2 == 0 { 30.0 } else { 0.0 }
  let mut comp = build_stage_casing_comp(
    name,
    stage_index,
    part,
    ring_body,
    spec.gear_length_mm,
    stage_height,
    layout.ring.outer_radius_mm,
    smooth_inner,
    casing_outer,
    flange_outer_radius,
    flange_thickness_mm,
    casing_bolt_radius,
    true,
    bottom_phase,
    top_phase,
    detail,
    @step_cad.Rgb::black(),
  )
  let raw_sun = pgb_gear_part(
      "\{name}_stage\{stage_index}_sun",
      stage_step,
      "sun",
      "Planetary sun gear",
      part.part_number,
      0.0,
      spec.gear_length_mm,
      smooth,
    ).bodies[0]
  let pin_depth_mm = if k == 0 { 4.5 } else { spec.gear_length_mm + 1.0 }
  let sun_body = cut_sun_drive_features(
    {
      ..raw_sun,
      name: "\{name}_stage\{stage_index}_sun_gear",
      node: raw_sun.node
      .with_name("\{name}_stage\{stage_index}_sun_gear")
      .with_color(@step_cad.Rgb::orange()),
      part: Some(part),
    },
    "\{name}_stage\{stage_index}_sun",
    if k == 0 {
      5.0
    } else {
      6.2
    },
    3.2,
    pin_depth_mm,
    if k == 0 && is_a12 {
      8.4
    } else {
      0.0
    },
    5.5,
    spec.gear_length_mm,
    @step_cad.Rgb::orange(),
  )
  comp = comp.add_body(sun_body)
  for i in 0..<layout.planets.length() {
    let planet = layout.planets[i]
    let raw_p = pgb_gear_part(
        "\{name}_stage\{stage_index}_planet_\{i}",
        stage_step,
        "planet-\{i + 1}",
        "Planet gear",
        part.part_number,
        0.0,
        spec.gear_length_mm,
        smooth,
      ).bodies[0]
    let p_node = if bearing.flange_thickness_mm > 0.0 {
      let pocket_r = bearing.flange_outer_mm / 2.0 + PLANET_POCKET_CLEARANCE_MM
      let cutter = @step_cad.Cylinder::new(
          pocket_r * 2.0,
          bearing.flange_thickness_mm + 0.5,
        )
        .with_name("\{name}_stage\{stage_index}_planet_\{i}_pocket")
        .translate(z=spec.gear_length_mm - bearing.flange_thickness_mm)
      @step_cad.difference(
        raw_p.node,
        [cutter],
        name="\{name}_stage\{stage_index}_planet_\{i}",
      )
    } else {
      raw_p.node
    }
    let placed_p = p_node
      .with_color(@step_cad.Rgb::blue())
      .rotate_z(-planet.phi_deg)
      .translate(x=planet.x, y=-planet.z)
    comp = comp.add_body({
      ..raw_p,
      name: "\{name}_stage\{stage_index}_planet_\{i}",
      node: placed_p,
      part: Some(part),
    })
  }

  //

  comp.with_param("tolerance_mm", tolerance_mm.to_string())
}

///|
/// A flanged ball bearing component.
///
/// Local frame: the flange shoulder (`flange_top`) is `z = 0`; the outer-race
/// flange rim occupies `-flange_thickness_mm .. 0` and the bearing body occupies
/// `0 .. width_mm`. Attach `flange_top_reversed` at the planet counterbore
/// floor (inserted from above) or at the output cap top face.
fn flanged_bearing_component(
  name : String,
  spec : FlangedBearingSpec,
  detail : @step_common.DetailLevel,
) -> @cad.Component {
  let part = purchased_part(
    "BEARING-\{spec.designation}",
    "Flanged sealed ball bearing \{spec.designation} (\{spec.bore_mm} x \{spec.outer_mm} x \{spec.width_mm} mm, flange \{spec.flange_outer_mm} mm); friction-press into the gear from above, flange flush with the top face",
    "steel",
    3.50,
    supplier_url="https://www.mcmaster.com/ball-bearings/",
  )
  let size : @step_motion.BearingSize = {
    designation: spec.designation,
    bore_mm: spec.bore_mm,
    outer_mm: spec.outer_mm,
    width_mm: spec.width_mm,
  }
  let step_comp = if detail_is_rich(detail) {
    expect_step(
      "flanged bearing",
      @step_motion.deep_groove_bearing(size, detail~),
    )
  } else {
    expect_step("flanged bearing", @step_motion.bearing(size, detail~))
  }
  let mut comp = @cad.Component::from_step_component(
    name,
    step_comp,
    density=@urdf.Density::steel_mild(),
    part=Some(part),
  )
  comp = mg_tag_bodies(name, comp)
  if spec.flange_thickness_mm > 0.0 {
    // Rim the outer race only so the flange does not render as a full-face washer.
    let flange_inner = spec.outer_mm - 0.8
    comp = comp.add_body(
      @cad.BodyPart::tube_mm(
        name + "_flange",
        spec.flange_outer_mm,
        flange_inner,
        spec.flange_thickness_mm,
        z_mm=-spec.flange_thickness_mm / 2.0,
        density=@urdf.Density::steel_mild(),
        color=@step_cad.Rgb::gray(),
      ).with_part(part),
    )
  }

  //
  comp
  .add_mate_mm_deg("flange_top")
  .add_mate_mm_deg("flange_top_reversed", rx_deg=180.0)
  .add_mate_mm_deg("flange_bottom", z=-spec.flange_thickness_mm)
  .add_mate_mm_deg(
    "flange_bottom_reversed",
    z=-spec.flange_thickness_mm,
    rx_deg=180.0,
  )
  .add_mate_mm_deg("bottom", z=-spec.flange_thickness_mm)
  .with_param("bore_mm", spec.bore_mm.to_string())
  .with_param("outer_mm", spec.outer_mm.to_string())
  .with_param("width_mm", spec.width_mm.to_string())
  .with_param("flange_outer_mm", spec.flange_outer_mm.to_string())
}

///|
/// Builds the clamped torque coupler (`MG-STAGE2-COUPLER`) linking a flush
/// print-in-place stage's sun gear down to the previous stage's steel shaft.
fn build_stage_sun_coupler(
  name : String,
  shaft_diam : Double,
  coupler_height : Double,
) -> @cad.Component {
  let part = fabricated_part(
    "MG-STAGE2-COUPLER", "Printed stage-to-stage sun coupler (8 mm shaft bore, M3 set screw, 2x3x12 mm steel drive pins)",
    "carbon fiber nylon", "3D print", 4.0,
  )
  let bore_diam = shaft_diam + 0.1
  let set_screw_part = purchased_part(
    "SET-M3x6.0", "M3 x 6.0 mm socket set screw", "steel", 0.15,
  )
  let pin_part = purchased_part(
    "DOWEL-3.0x12.0", "Hardened steel dowel pin 3.0 x 12.0 mm (inter-stage sun drive)",
    "steel", 0.35,
  )
  let coupler_shell = @step_cad.difference(
    @step_cad.Cylinder::new(18.0, coupler_height).with_name(name + "_blank"),
    [
      @step_cad.Cylinder::new(bore_diam, coupler_height + 1.0)
      .with_name(name + "_center_bore")
      .translate(z=-0.5),
      @step_cad.Cylinder::new(3.1, coupler_height + 1.0)
      .with_name(name + "_pin_bore_pos")
      .translate(x=6.2, z=-0.5),
      @step_cad.Cylinder::new(3.1, coupler_height + 1.0)
      .with_name(name + "_pin_bore_neg")
      .translate(x=-6.2, z=-0.5),
      @step_cad.Cylinder::new(2.7, 9.0)
      .with_name(name + "_set_screw_bore")
      .rotate_x(-90.0)
      .translate(y=bore_diam / 2.0 - 1.0, z=coupler_height / 2.0),
    ],
    name=name + "_body",
  ).with_color(@step_cad.Rgb::orange())
  let mut comp = @cad.Component::new(
      name,
      description="Inter-stage sun drive coupler",
    )
    .with_part(part)
    .add_body(
      @cad.BodyPart::from_scene_node(
        coupler_shell,
        density=@urdf.Density::carbon_fiber(),
        part=Some(part),
      ),
    )
    .add_body(
      @cad.BodyPart::cylinder_mm(
        name + "_set_screw",
        3.0,
        6.0,
        y_mm=bore_diam / 2.0 + 3.0,
        z_mm=coupler_height / 2.0,
        rx_deg=90.0,
        density=@urdf.Density::steel_mild(),
        color=@step_cad.Rgb::gray(),
      ).with_part(set_screw_part),
    )
    .add_fastener(
      @cad.Fastener::new(
        "stage2_coupler_set_screw",
        @cad.FastenerKind::Screw,
        thread="M3",
        length_mm=6.0,
        engagement_mm=4.5,
        quantity=1,
        torque_nm=0.6,
        references=[name + "_body"],
        part=Some(set_screw_part),
      ),
    )
    .add_mate_mm_deg("bottom")
    .add_mate_mm_deg("top", z=coupler_height)
  for sign_idx, sx in [6.2, -6.2] {
    let pin_comp = @cad.Component::new(
        "\{name}_pin_\{sign_idx}",
        description="Stage coupler drive dowel pin",
      )
      .with_part(pin_part)
      .add_body(
        @cad.BodyPart::cylinder_mm(
          "\{name}_drive_pin_\{sign_idx}",
          3.0,
          12.0,
          z_mm=6.0,
          density=@urdf.Density::steel_mild(),
          color=@step_cad.Rgb::gray(),
        ).with_part(pin_part),
      )
      .add_mate_mm_deg("base")
    comp = comp
      .add_mate_mm_deg("drive_pin_\{sign_idx}", x=sx)
      .attach(
        "\{name}_pin_merge_\{sign_idx}",
        parent_mate="drive_pin_\{sign_idx}",
        pin_comp,
        child_mate="base",
        spec=@cad.JointSpec::merge_rigid(),
      )
  }

  //
  comp
}
