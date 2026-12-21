///|
/// 04-knee-joint — reusable 2-stage (28.44:1) A12 knee actuator library for
/// Galileo X.
///
/// Preserves the high-torque two-stage 4-elbow print-in-place planetary gearbox
/// (m = 2.0, 12/20/52 -> 5.33:1 per stage, 28.44:1 total) with an A12 8318
/// 100KV motor, twin spaced output bearings, a proper 66 mm bolted output
/// flange (6x M4 load holes on 52 mm BCD, 4x M4x10 drive bolts on 28 mm BCD), and
/// a protective `MG-MOTEUS-SHROUD` rear cover.

///|
/// Default knee-joint actuator configuration for `04-knee-joint`.
pub fn default_config() -> @common.GearboxConfig {
  @common.GearboxConfig::new(
    prog="04-knee-joint",
    description="High-torque 2-stage (28.44:1) A12 planetary knee-joint actuator with twin output bearings and moteus C1 shroud.",
    gearbox_name="knee_gearbox",
    links_path="examples/04-knee-joint/supplier-links.txt",
    num_stages=2,
    motor_source="a12",
    no_tire=true,
    proper_output_flange=true,
    output_free_length_mm=0.0,
    dual_output_bearing=true,
    tire_mount_flush=false,
    moteus_shroud=true,
  )
}

///|
/// Builds the assembled `04-knee-joint` component for use in full-robot
/// assemblies, with cascaded 2-stage planetary motion clips attached.
pub async fn build_knee_joint(
  config~ : @common.GearboxConfig = default_config(),
  detail~ : @step_common.DetailLevel = @step_common.DetailLevel::Simplified,
) -> (@cad.Component, Array[@components.MotorizedStageSpec], String, String) {
  let (comp, stages, motor_source, preset) = @common.build_gearbox_component(
    config,
    detail~,
  )

  //
  (
    { ..comp, motions: Map([]), }.with_motions(
      knee_joint_motions(config, stages),
    ),
    stages,
    motor_source,
    preset,
  )
}

///|
/// Runs the `04-knee-joint` CLI.
pub async fn run_cli() -> Unit {
  let defaults = default_config()
  let base_spec = {
    "numStages": @cli.opt_int(
      defaults.num_stages,
      help="Number of planetary stages (default \{defaults.num_stages})",
      min=1,
    ),
    "stageTypes": @cli.opt_string(
      help="Comma-separated per-stage types: planetary, cycloidal, harmonic, stepped, wolfrom, flat-harmonic (default \{defaults.stage_types})",
    ),
    "cycloidLobes": @cli.opt_string(
      help="Comma-separated cycloidal lobe counts per stage (default \{defaults.cycloid_lobes})",
    ),
    "cycloidDisks": @cli.opt_string(
      help="Comma-separated cycloidal disk counts per stage (default \{defaults.cycloid_disks})",
    ),
    "cycloidRadius": @cli.opt_string(
      help="Comma-separated cycloidal ring pin-circle radii in mm (default \{defaults.cycloid_radius})",
    ),
    "cycloidEccentricity": @cli.opt_string(
      help="Comma-separated cycloidal eccentricities in mm (default \{defaults.cycloid_eccentricity})",
    ),
    "harmonicTeeth": @cli.opt_string(
      help="Comma-separated harmonic flexspline tooth counts (default \{defaults.harmonic_teeth})",
    ),
    "harmonicModule": @cli.opt_string(
      help="Comma-separated harmonic gear modules in mm (default \{defaults.harmonic_module})",
    ),
    "harmonicCupLength": @cli.opt_string(
      help="Comma-separated harmonic flexspline cup lengths in mm (default \{defaults.harmonic_cup_length})",
    ),
    "preset": @cli.opt_string(
      help="Motor preset: 5010_360kv, 5008_335kv, 5208_180kv, 5065_270kv, 6354_190kv, or nema8, nema11, nema14, nema17, nema23, nema24, nema34, nema42",
    ),
    "module": @cli.opt_string(
      help="Comma-separated gear modules per stage (default \{defaults.modules})",
    ),
    "sunTeeth": @cli.opt_string(
      help="Comma-separated sun tooth counts per stage (default \{defaults.sun_teeth})",
    ),
    "planetTeeth": @cli.opt_string(
      help="Comma-separated planet tooth counts per stage (default \{defaults.planet_teeth})",
    ),
    "numPlanets": @cli.opt_string(
      help="Comma-separated planet counts per stage (default \{defaults.num_planets})",
    ),
    "gearLength": @cli.opt_string(
      help="Comma-separated gear face widths in mm per stage (default \{defaults.gear_lengths})",
    ),
    "numElbows": @cli.opt_string(
      help="Comma-separated herringbone elbow counts per stage (default \{defaults.num_elbows}; 0 = straight gears)",
    ),
    "tolerance": @cli.opt_double(
      defaults.tolerance_mm,
      help="Radial/flank printing clearance in mm",
    ),
    "planetBearing": @cli.opt_string(
      help="Comma-separated planet bearings per stage (default \{defaults.planet_bearings})",
    ),
    "casingWall": @cli.opt_double(
      defaults.casing_wall_mm,
      help="Minimum radial wall at the integrated ring gear in mm",
    ),
    "flangeThickness": @cli.opt_double(
      defaults.flange_thickness_mm,
      help="Axial thickness of the bolted casing flanges in mm",
    ),
    "flangeExtra": @cli.opt_double(
      defaults.flange_extra_mm,
      help="Radial protrusion of the bolted casing flanges beyond the barrel in mm",
    ),
    "carrierThickness": @cli.opt_double(
      defaults.carrier_thickness_mm,
      help="Carrier plate thickness in mm",
    ),
    "couplingShaft": @cli.opt_double(
      defaults.coupling_shaft_mm,
      help="Intermediate carrier/sun coupling shaft diameter in mm",
    ),
    "outputBearing": @cli.opt_string(
      help="Output bearing designation (default \{defaults.output_bearing})",
    ),
    "outputFree": @cli.opt_double(
      defaults.output_free_length_mm,
      help="Exposed output shaft length beyond the output hub in mm",
    ),
    "collarWidth": @cli.opt_double(
      defaults.collar_width_mm,
      help="Shaft collar width in mm",
    ),
    "collarOuter": @cli.opt_double(
      defaults.collar_outer_mm,
      help="Shaft collar outside diameter in mm",
    ),
    "noOutputHub": @cli.flag(help="Omit the output bolt-circle hub"),
    "noTire": @cli.flag(help="Build the bare gearbox without the tier-1 tire"),
    "singleBearing": @cli.flag(
      help="Use a single output bearing instead of twin spaced bearings",
    ),
    "noShroud": @cli.flag(help="Omit the protective rear shroud over moteus C1"),
    "motorSource": @cli.opt_string(
      help="Motor geometry: a12, preset, brushless, or a NEMA preset (nema8..nema42); default \{defaults.motor_source}",
    ),
    "motorDeg": @cli.opt_double(
      defaults.motor_deg,
      help="Motor shaft angle in degrees",
    ),
    "explode": @cli.flag(
      help="Write an exploded, color-coded view instead of the assembled STEP",
    ),
  }
  let spec = @common.with_output_args(base_spec)
  let args = @common.parse_args(
    spec,
    prog=defaults.prog,
    description=defaults.description,
  )
  let output = @common.output_paths(args)
  let detail = output.print_detail_level()
  let cfg : @common.GearboxConfig = {
    ..defaults,
    num_stages: args.int("numStages"),
    stage_types: args.string_opt("stageTypes").unwrap_or(defaults.stage_types),
    cycloid_lobes: args
    .string_opt("cycloidLobes")
    .unwrap_or(defaults.cycloid_lobes),
    cycloid_disks: args
    .string_opt("cycloidDisks")
    .unwrap_or(defaults.cycloid_disks),
    cycloid_radius: args
    .string_opt("cycloidRadius")
    .unwrap_or(defaults.cycloid_radius),
    cycloid_eccentricity: args
    .string_opt("cycloidEccentricity")
    .unwrap_or(defaults.cycloid_eccentricity),
    harmonic_teeth: args
    .string_opt("harmonicTeeth")
    .unwrap_or(defaults.harmonic_teeth),
    harmonic_module: args
    .string_opt("harmonicModule")
    .unwrap_or(defaults.harmonic_module),
    harmonic_cup_length: args
    .string_opt("harmonicCupLength")
    .unwrap_or(defaults.harmonic_cup_length),
    preset: args.string_opt("preset").unwrap_or(defaults.preset),
    motor_source: args
    .string_opt("motorSource")
    .unwrap_or(defaults.motor_source),
    modules: args.string_opt("module").unwrap_or(defaults.modules),
    sun_teeth: args.string_opt("sunTeeth").unwrap_or(defaults.sun_teeth),
    planet_teeth: args
    .string_opt("planetTeeth")
    .unwrap_or(defaults.planet_teeth),
    num_planets: args.string_opt("numPlanets").unwrap_or(defaults.num_planets),
    gear_lengths: args.string_opt("gearLength").unwrap_or(defaults.gear_lengths),
    num_elbows: args.string_opt("numElbows").unwrap_or(defaults.num_elbows),
    tolerance_mm: args.double("tolerance"),
    planet_bearings: args
    .string_opt("planetBearing")
    .unwrap_or(defaults.planet_bearings),
    casing_wall_mm: args.double("casingWall"),
    flange_thickness_mm: args.double("flangeThickness"),
    flange_extra_mm: args.double("flangeExtra"),
    carrier_thickness_mm: args.double("carrierThickness"),
    coupling_shaft_mm: args.double("couplingShaft"),
    output_bearing: args
    .string_opt("outputBearing")
    .unwrap_or(defaults.output_bearing),
    output_free_length_mm: args.double("outputFree"),
    collar_width_mm: args.double("collarWidth"),
    collar_outer_mm: args.double("collarOuter"),
    no_output_hub: args.flag("noOutputHub"),
    no_tire: defaults.no_tire || args.flag("noTire"),
    dual_output_bearing: defaults.dual_output_bearing &&
    !args.flag("singleBearing"),
    moteus_shroud: defaults.moteus_shroud && !args.flag("noShroud"),
    motor_deg: args.double("motorDeg"),
  }

  //
  let (assembly, stage_specs, motor_source, preset) = build_knee_joint(
    config=cfg,
    detail~,
  )
  let command_joint = assembly.parameters
    .get("command_joint")
    .unwrap_or(cfg.gearbox_name + "_motor_rotor_joint")
  let positions : Map[String, Double] = Map([])
  positions.set(command_joint, cfg.motor_deg * @math.PI / 180.0)
  let explode = args.flag("explode")
  let explode_name = "\{defaults.prog}-exploded"
  @common.write_output(
    assembly,
    output,
    joint_positions=positions,
    example_dir="examples/" + cfg.prog,
    custom_explode=fn(design) {
      (
        @common.gearbox_exploded_design(design, name=explode_name),
        @common.gearbox_explode_offsets(design),
      )
    },
    explode_flag=explode,
    explode_name~,
  )

  //
  match output.build_package {
    Some(dir) =>
      for k in 0..<cfg.num_stages {
        if stage_specs[k].is_print_in_place_cartridge() {
          let raw_cart = @components.motorized_stage_cartridge(
            name=cfg.gearbox_name,
            preset~,
            stages=stage_specs,
            stage_index=k + 1,
            casing_wall_mm=cfg.casing_wall_mm,
            flange_thickness_mm=cfg.flange_thickness_mm,
            flange_extra_mm=cfg.flange_extra_mm,
            carrier_thickness_mm=cfg.carrier_thickness_mm,
            coupling_shaft_mm=cfg.coupling_shaft_mm,
            tolerance_mm=cfg.tolerance_mm,
            motor_source~,
            detail~,
          )
          @step_cad.write_text_file(
            @cad.orient_print_design(raw_cart.to_design()).to_csg_step(),
            Some(dir + "/printable/MG-STAGE\{k + 1}-CARTRIDGE.step"),
          )
        }
      }
    None => ()
  }
}
