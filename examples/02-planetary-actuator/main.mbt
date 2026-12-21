///|
/// 02-planetary-actuator
///
/// A motorized, printable planetary actuator. The default build is an
/// inexpensive low-KV BLDC outrunner driving a printed herringbone planetary
/// stage inside a printed housing. The sun is clamped to the motor shaft, the
/// planets run on 688 bearings on steel carrier pins, and the carrier output
/// shaft turns in two 608 bearings in a printed cover. An on-axis AS5047P
/// reads a diametrically magnetized magnet on the output shaft, giving absolute
/// joint position for a moteus-style controller.
///
/// `--motor exposed` drives the same motor into an exposed
/// `planetary_gearset_stage` with no printed housing, useful for viewing or
/// bench testing the gear train. Both layouts accept the low-KV BLDC presets
/// and the common NEMA stepper presets (`nema8` through `nema42`).
///
/// # Third-party asset
///
/// `components/vendor/20240305-moteus-c1-r1_2.step` is the exact moteus C1 r1.2 controller board
/// from the open-source moteus hardware project. The housed layout imports it
/// as the motor controller and on-axis output sensor: its centered AS5047P chip
/// faces a diameter/height-parameterized magnet on the output shaft across a
/// parameterized air gap. © mjbots and the moteus contributors, Apache-2.0.
/// Upstream:
/// <https://github.com/mjbots/moteus/blob/main/hw/c1/r1.2/20240305-moteus-c1-r1_2.step>.
/// See `examples/02-planetary-actuator/README.md` for the full attribution.

///|
/// Maps a motor mounting-hole clearance diameter to a matching metric socket
/// head cap screw: `(thread, length_mm, unit_cost_usd, torque_nm)`.
fn metric_mount_screw(hole_d_mm : Double) -> (String, Double, Double, Double) {
  if hole_d_mm <= 2.95 {
    ("M2.5", 8.0, 0.25, 0.4)
  } else if hole_d_mm <= 3.6 {
    ("M3", 10.0, 0.35, 0.8)
  } else if hole_d_mm <= 4.7 {
    ("M4", 12.0, 0.50, 2.0)
  } else if hole_d_mm <= 5.7 {
    ("M5", 16.0, 0.70, 4.0)
  } else if hole_d_mm <= 6.7 {
    ("M6", 16.0, 1.00, 7.0)
  } else if hole_d_mm <= 8.7 {
    ("M8", 25.0, 1.50, 15.0)
  } else {
    ("M10", 30.0, 2.00, 25.0)
  }
}

///|
/// The exploded view's declarative layer order, bottom-to-top. Every layer is
/// named and reasoned so `diagnostics()` catches a mis-specified stack and
/// `plan_json()` carries the labels and reasons into `explode-plan.json`.
/// Layers are declared nearest the housing first; `ExplodeStack` spaces them
/// collision-free from the anchor.
fn planetary_explode_stack(a12_layers~ : Bool = true) -> @cad.ExplodeStack {
  // Match the stationary housing by exact node name so `stage1_ring_housing`
  // (the print-in-place ring gear and its anti-rotation keys) and
  // `housing_screw_*` are never swallowed by a broad `_housing` substring.
  let base = @cad.ExplodeStack::z_axis(anchor="__exact_anchor__", gap_mm=10.0)
    .with_anchor_exact("bldc_actuator_bldc_actuator_housing")
    .with_anchor_exact("bldc_actuator_bldc_actuator_housing_lower")
  let stack = if a12_layers {
    base
    // Below the housing: motor, encoder and controller, nearest the motor first.
    .group(
      @cad.ExplodeLayer::new(label="motor cap screws", patterns=[
        "M4-8", "M4-14", "motor_cap_screw",
      ])
      .with_side(@cad.ExplodeSide::Below)
      .with_reason("M4 cap screws bolting the rotor adapter onto the motor")
      .with_color(@step_cad.Rgb::new(0.20, 0.45, 0.90)),
    )
    .group(
      @cad.ExplodeLayer::new(label="rotor adapter", patterns=["_rotor_adapter"])
      .with_side(@cad.ExplodeSide::Below)
      .with_reason("adapter flange pressed onto the rear motor shaft")
      .with_color(@step_cad.Rgb::new(0.88, 0.45, 0.14)),
    )
  } else {
    base
  }
  stack
  .group(
    @cad.ExplodeLayer::new(label="motor core", patterns=[
      "motor_rotor", "motor_stator",
    ])
    .with_side(@cad.ExplodeSide::Below)
    .with_reason("rotor bell, magnets, shaft, stator and coils stay together")
    .with_color(@step_cad.Rgb::new(0.55, 0.55, 0.60)),
  )
  .group(
    @cad.ExplodeLayer::new(label="motor plate", patterns=["motor_plate"])
    .with_side(@cad.ExplodeSide::Below)
    .with_reason("rear motor plate carrying the moteus standoffs")
    .with_color(@step_cad.Rgb::new(0.35, 0.35, 0.40)),
  )
  .group(
    @cad.ExplodeLayer::new(label="rear M3x10 screws", patterns=["M3-10"])
    .with_side(@cad.ExplodeSide::Below)
    .with_reason("M3x10 screws behind the moteus C1")
    .with_host("rear_magnet")
    .with_color(@step_cad.Rgb::new(0.20, 0.45, 0.90)),
  )
  .group(
    @cad.ExplodeLayer::new(label="rear magnet", patterns=[
      "rear_magnet", "output_magnet",
    ])
    .with_side(@cad.ExplodeSide::Below)
    .with_reason("encoder magnet lifted off the rear of the motor")
    .with_color(@step_cad.Rgb::new(0.65, 0.20, 0.85)),
  )
  .group(
    @cad.ExplodeLayer::new(label="board standoffs", patterns=["board_standoff"])
    .with_side(@cad.ExplodeSide::Below)
    .with_reason("four standoffs holding the moteus C1 board")
    .with_host("moteus")
    .with_color(@step_cad.Rgb::new(0.75, 0.55, 0.20)),
  )
  .group(
    @cad.ExplodeLayer::new(label="moteus C1", patterns=["moteus"])
    .with_side(@cad.ExplodeSide::Below)
    .with_reason(
      "rear-mounted moteus C1 controller slides out behind the motor",
    )
    .with_color(@step_cad.Rgb::new(0.10, 0.60, 0.25)),
  )
  // Above the housing: fasteners, gear train and output hardware.
  .group(
    @cad.ExplodeLayer::new(label="front heat-set inserts", patterns=[
      "HEATSET", "cover_insert", "rear_insert",
    ])
    .with_reason("brass heat-set inserts in the housing")
    .with_color(@step_cad.Rgb::new(0.95, 0.75, 0.10)),
  )
  .group(
    @cad.ExplodeLayer::new(label="stage1 gear set", patterns=[
      "herringbone-planetary", "stage1_sun", "ring_key", "/ring",
    ])
    .with_reason("print-in-place gear set lifts out of the housing keyways")
    .with_color(@step_cad.Rgb::new(0.15, 0.65, 0.95)),
  )
  .group(
    @cad.ExplodeLayer::new(label="planet bearings", patterns=[
      "bearing-688", "bearing_shoulder",
    ])
    .with_reason("planet bearings lifted out of the gear set")
    .with_color(@step_cad.Rgb::new(0.45, 0.65, 0.85)),
  )
  .group(
    @cad.ExplodeLayer::new(label="pin washers and nuts", patterns=[
      "pin_washer", "m4_nut",
    ])
    .with_reason("carrier pin washers and captive M4 nuts")
    .with_host("bearing-688")
    .with_color(@step_cad.Rgb::new(0.85, 0.85, 0.90)),
  )
  .group(
    @cad.ExplodeLayer::new(label="carrier plate", patterns=[
      "stage1_carrier_plate",
    ])
    .with_reason("stage1 carrier plate")
    .with_color(@step_cad.Rgb::new(0.20, 0.80, 0.40)),
  )
  .group(
    @cad.ExplodeLayer::new(label="carrier pins", patterns=[
      "carrier_pin", "carrier_output_shaft",
    ])
    .with_reason("four carrier pins and the output shaft")
    .with_color(@step_cad.Rgb::new(0.72, 0.72, 0.78)),
  )
  .group(
    @cad.ExplodeLayer::new(label="output cover", patterns=["output_cover"])
    .with_reason("output cover plate and tube")
    .with_color(@step_cad.Rgb::new(0.22, 0.24, 0.30)),
  )
  .group(
    @cad.ExplodeLayer::new(label="output bearing", patterns=[
      "bearing-6808", "bearing-608",
    ])
    .with_reason("output bearing lifted off the cover")
    .with_color(@step_cad.Rgb::new(0.78, 0.78, 0.82)),
  )
  .group(
    @cad.ExplodeLayer::new(label="M3x12 screws", patterns=["M3-12"])
    .with_reason("M3x12 screws through the output cover")
    .with_color(@step_cad.Rgb::new(0.40, 0.75, 0.95)),
  )
  .group(
    @cad.ExplodeLayer::new(label="output flange", patterns=["output_flange"])
    .with_predicate(fn(n) {
      !n.name.contains("drive_screw") && !n.name.contains("M4-20")
    })
    .with_reason("bolted output hub")
    .with_color(@step_cad.Rgb::new(0.10, 0.72, 0.85)),
  )
  .group(
    @cad.ExplodeLayer::new(label="M4x20 drive screws", patterns=[
      "M4-20", "output_flange_drive_screw",
    ])
    .with_reason("four M4x20 drive screws above the output flange")
    .with_host("output_flange")
    .with_color(@step_cad.Rgb::new(0.20, 0.45, 0.90)),
  )
}

///|
/// Builds a display-only exploded design from the assembled design. The stack
/// declares every layer's offset, color and host, so this is a single strict
/// `apply()` call with no name-based branch.
fn exploded_design(
  design : @step_cad.Design,
  name~ : String,
  a12_layers~ : Bool = true,
) -> @step_cad.Design {
  let applied = planetary_explode_stack(a12_layers~).apply(design) catch {
    @cad.ExplodeError(msg) =>
      @common.report_failure(
        @common.json_errors_flag(),
        @common.EXIT_FAILURE,
        "explode_failed",
        [msg],
      )
  }
  let mut out = @step_cad.Design::new(
    name~,
    description="Exploded, color-coded view",
  )
  for node in applied.nodes() {
    out = out.add(node)
  }

  //
  out
}

///|
async fn main {
  let base_spec = {
    "motor": @cli.opt_string(
      help="Motor layout: bldc (housed actuator), exposed (gearset on an exposed mount), or a NEMA preset (nema8..nema42); default bldc",
    ),
    "preset": @cli.opt_string(
      help="Motor preset: a12_8318_100kv, 5010_360kv, 5008_335kv, 5208_180kv, 5065_270kv, 6354_190kv, or nema8, nema11, nema14, nema17, nema23, nema24, nema34, nema42 (default a12_8318_100kv)",
    ),
    "gearType": @cli.opt_string(
      help="Gear type: herringbone (swept) or spur (smooth exact arcs); default herringbone",
    ),
    "numElbows": @cli.opt_int(
      4,
      help="Herringbone elbows (4 = print-in-place gear set; 0 = straight)",
    ),
    "stages": @cli.opt_int(
      1,
      help="Housed actuator planetary stages: 1 or 2 (the exposed variant is single-stage)",
    ),
    "module": @cli.opt_double(1.5, help="Gear module (tooth size)"),
    "sunTeeth": @cli.opt_int(12, help="Sun gear tooth count"),
    "planetTeeth": @cli.opt_int(18, help="Planet gear tooth count"),
    "numPlanets": @cli.opt_int(
      4,
      help="Number of orbiting planets (default 4 for load sharing)",
    ),
    "gearLength": @cli.opt_double(10.0, help="Face width in mm"),
    "motorDeg": @cli.opt_double(0.0, help="Motor shaft angle in degrees"),
    "magnetDiam": @cli.opt_double(
      6.0,
      help="Output encoder magnet diameter in mm",
    ),
    "magnetHeight": @cli.opt_double(
      2.5,
      help="Output encoder magnet height in mm",
    ),
    "sensorGap": @cli.opt_double(
      2.7,
      help="Air gap between the AS5047P chip and the magnet top in mm",
    ),
    "explode": @cli.flag(
      help="Write an exploded, color-coded view instead of the assembled STEP",
    ),
  }
  let spec = @common.with_output_args(base_spec)
  let args = @common.parse_args(
    spec,
    prog="02-planetary-actuator",
    description="Low-KV BLDC plus a Tier-1 planetary gearbox actuator module.",
  )
  let output = @common.output_paths(args)
  let detail = output.print_detail_level()
  let mfg_process = output.mfg_process()
  let explode = args.flag("explode")
  let motor_arg = args.string_opt("motor").unwrap_or("bldc")
  let preset_opt = args.string_opt("preset")
  let (motor_kind, preset) = if motor_arg == "bldc" || motor_arg == "exposed" {
    (motor_arg, preset_opt.unwrap_or("a12_8318_100kv"))
  } else if @components.nema_preset(motor_arg) is Some(_) {
    ("bldc", motor_arg)
  } else if motor_arg == "nema" {
    ("bldc", preset_opt.unwrap_or("nema17"))
  } else {
    @common.report_failure(
      output.json_errors,
      @common.EXIT_USAGE,
      "invalid_value",
      [
        "--motor must be 'bldc', 'exposed', 'nema', or a NEMA preset (nema8..nema42)",
      ],
    )
  }
  let nema_opt = @components.nema_preset(preset)
  let is_nema = nema_opt is Some(_)
  let is_a12 = !is_nema && (preset == "a12_8318_100kv" || preset == "a12")
  let gear_type = args.string_opt("gearType").unwrap_or("herringbone")
  let num_elbows = args.int("numElbows")
  let stages = args.int("stages")
  let module_mm = args.double("module")
  let sun_teeth = args.int("sunTeeth")
  let planet_teeth = args.int("planetTeeth")
  let planet_count = args.int("numPlanets")
  let gear_length = args.double("gearLength")
  let effective_module_mm = match nema_opt {
    Some(n) => {
      let teeth_factor = sun_teeth.to_double() / 2.0 - 1.25
      let min_module = if teeth_factor > 0.0 {
        (n.shaft_diameter_mm / 2.0 + 0.1 + 1.5) / teeth_factor
      } else {
        0.0
      }
      module_mm.max(min_module)
    }
    None => module_mm
  }
  let magnet_diameter_mm = args.double("magnetDiam")
  let magnet_height_mm = args.double("magnetHeight")
  let sensor_gap_mm = args.double("sensorGap")
  let deg = @math.PI / 180.0
  let motor_angle = args.double("motorDeg") * deg
  let positions : Map[String, Double] = Map([])
  let comp = if motor_kind == "exposed" {
    let bldc = if is_nema {
      None
    } else {
      match @components.bldc_preset(preset) {
        Some(p) => Some(p)
        None =>
          @common.report_failure(
            output.json_errors,
            @common.EXIT_USAGE,
            "invalid_value",
            [
              "unknown motor preset '\{preset}'; choose a BLDC preset (" +
              @components.bldc_preset_names().join(", ") +
              ") or a NEMA preset (" +
              @components.nema_preset_names().join(", ") +
              ")",
            ],
          )
      }
    }
    let shaft_diameter_mm = match nema_opt {
      Some(n) => n.shaft_diameter_mm
      None =>
        match bldc {
          Some(p) => p.shaft_diameter_mm
          None => 5.0
        }
    }
    let mount_hole_mm = match nema_opt {
      Some(n) => n.mounting_hole_diameter_mm
      None =>
        match bldc {
          Some(p) => p.mount_hole_mm
          None => 3.2
        }
    }
    let sun_bore = if is_a12 { 4.5 } else { shaft_diameter_mm + 0.2 }
    // A 688 bearing needs a planet root radius above about 9.5 mm.
    let use_planet_bearing = effective_module_mm *
      (planet_teeth.to_double() / 2.0 - 1.25) >
      9.5
    let planet_bore = if use_planet_bearing { 16.0 } else { sun_bore }
    let stage = @components.planetary_gearset_stage(
      name="planetary_gearbox",
      module_mm=effective_module_mm,
      sun_teeth~,
      planet_teeth~,
      planet_count~,
      face_width_mm=gear_length,
      pressure_angle_deg=20.0,
      sun_bore_mm=sun_bore,
      planet_bore_mm=planet_bore,
      carrier_pin_diam_mm=if use_planet_bearing { 8.0 } else { 0.0 },
      carrier_bearing=if use_planet_bearing { "688" } else { "" },
      output_shaft_length_mm=12.0,
      smooth=gear_type == "spur",
      // The exposed bench variant deliberately has no ring housing.
      housing=false,
      num_elbows~,
      detail~,
    )
    let (adapter, adapter_mate, motor) = match nema_opt {
      Some(n) => {
        let plate_side = n.frame_mm + 10.0
        let adapter = @components.nema_mount_plate_part(
          name="motor_adapter",
          designation=n.designation,
          width_mm=plate_side,
          height_mm=plate_side,
          thickness_mm=6.0,
          detail~,
        )
        let motor = @components.nema_stepper_by_preset(
          name="bldc_motor",
          preset=n.name,
          detail~,
          joint_name="bldc_motor_rotor_joint",
          include_mount_screws=false,
        )
        (adapter, "mounting-face", motor)
      }
      None => {
        let p = bldc.unwrap()
        // Adapter plate at the BLDC motor's actual mounting circle. The center
        // bore clears the motor's front bearing, which sits in the motor face.
        let bearing_clearance = @components.bldc_front_bearing_outer(preset) +
          0.3
        let adapter_bore = if p.shaft_diameter_mm + 2.0 > bearing_clearance {
          p.shaft_diameter_mm + 2.0
        } else {
          bearing_clearance
        }
        let adapter = @components.flange_plate(
          name="motor_adapter",
          outer_diam_mm=p.diameter_mm * 1.2,
          center_bore_mm=adapter_bore,
          thickness_mm=6.0,
          bolt_count=4,
          bolt_circle_mm=p.bolt_circle_mm,
          bolt_diam_mm=p.mount_hole_mm,
        )
        // The measured Tier-1 brushless-motor envelope from
        // `../moonbit-17-step/components/motors`.
        let motor = @components.step_brushless_motor(
          name="bldc_motor",
          preset~,
          detail~,
        )
        (adapter, "bottom", motor)
      }
    }
    // Drop the adapter and motor together so the planet retaining washers
    // clear the adapter plate.
    let adapter_drop = 1.5
    let motor_offset = if is_a12 { adapter_drop - 32.0 } else { adapter_drop }
    let mut assembly = stage
      .attach(
        "adapter_merge",
        parent_mate="input_flange",
        adapter,
        child_mate=adapter_mate,
        spec=@cad.JointSpec::merge_rigid(offset_mm=adapter_drop),
      )
      .attach(
        "motor_flange_joint",
        parent_mate="input_flange",
        motor,
        child_mate="mount",
        spec=@cad.JointSpec::fixed(offset_mm=motor_offset),
      )
    // The motor envelope is a purchased solid, so the mounting hardware is a
    // schedule rather than screws modeled through it.
    let (screw_thread, screw_length, screw_cost, screw_torque) = metric_mount_screw(
      mount_hole_mm,
    )
    let screw_part = @cad.PartMeta::new(
      "ISO4762-\{screw_thread}x\{screw_length.to_int()}",
      description="ISO 4762 socket head cap screw \{screw_thread} x \{screw_length.to_int()} mm",
      material="steel",
      process="purchased",
      unit_cost_usd=screw_cost,
    )
    assembly = assembly.add_fastener(
      @cad.Fastener::new(
        "motor_mount_screws",
        @cad.FastenerKind::Screw,
        thread=screw_thread,
        length_mm=screw_length,
        engagement_mm=4.0,
        quantity=4,
        torque_nm=screw_torque,
        references=["bldc_motor"],
        part=Some(screw_part),
      ),
    )
    // Clamp the sun to the motor shaft and make the sun follow the rotor.
    let hub_outer = if is_nema {
      (shaft_diameter_mm + 6.0).max(12.0)
    } else if shaft_diameter_mm > 8.0 {
      shaft_diameter_mm * 2.0
    } else {
      12.0
    }
    assembly = assembly.attach_to(
      "planetary_gearbox_sun",
      "bldc_sun_hub_merge",
      parent_mate="bottom",
      @components.sun_clamp_hub(
        "bldc_sun_hub", sun_bore, hub_outer, 4.5, detail,
      ),
      child_mate="top",
      spec=@cad.JointSpec::merge_rigid(),
    )
    @components.set_joint_mimic(
      assembly,
      "planetary_gearbox_sun_joint",
      @urdf.JointMimic::new("bldc_motor_rotor_joint", multiplier=1.0),
    )
    assembly = assembly.add_control_binding(
      @cad.ControlBinding::new(
        "bldc_motor_rotor_joint",
        actuator="bldc_motor_stator",
        channel=if is_nema { "step0" } else { "can0:1" },
        gear_ratio=@components.planetary_reduction(sun_teeth, planet_teeth, 1),
        soft_lower=Some(-1000.0),
        soft_upper=Some(1000.0),
      ),
    )
    positions.set("bldc_motor_rotor_joint", motor_angle)
    assembly
  } else {
    let act = @components.planetary_bldc_actuator(
      name="bldc_actuator",
      preset~,
      stages~,
      module_mm=effective_module_mm,
      sun_teeth~,
      planet_teeth~,
      planet_count~,
      gear_length_mm=gear_length,
      gear_type~,
      num_elbows~,
      detail~,
      motor_source="brushless",
      // Mount moteus C1 on the REAR behind ACT-MOTOR-PLATE (mjbots qdd100
      // layout) and enable the true high-torque QDD output architecture:
      // 6808-2RS (40x52x7 mm) thin-section output bearing, 4xM4 bolted drive
      // hub on 28 mm BCD into captive steel M4 nuts, and standardized 100x100 mm
      // VESA / 2020-extrusion 4xM5 bench-test mounting ears on ACT-HOUSING.
      output_encoder=false,
      output_sensor="none",
      output_shaft_extension_mm=12.0,
      magnet_diameter_mm~,
      magnet_height_mm~,
      high_torque_output=true,
    )
    // The 4-elbow herringbone gear set is print-in-place. Mark it so the build
    // package lists one cartridge instead of separate sun/planet/ring files.
    let act = if gear_type != "spur" && num_elbows >= 4 && stages == 1 {
      act.with_param("print_in_place_gearset", "PGB-CARTRIDGE")
    } else {
      act
    }
    // The exact moteus C1 r1.2 board (Apache-2.0, © mjbots), mounted on the
    // REAR of ACT-MOTOR-PLATE (z = -44 mm) so its AS5047P encoder faces +Z
    // toward the rear shaft sense magnet while leaving the front output open.
    // Vendored at components/vendor/20240305-moteus-c1-r1_2.step.
    let board_path = "components/vendor/20240305-moteus-c1-r1_2.step"
    let board_data = @fs.read_file(board_path) catch {
      _ =>
        @common.report_failure(
          output.json_errors,
          @common.EXIT_FAILURE,
          "input_read_failed",
          ["cannot read " + board_path],
        )
    }
    let board_text = board_data.text() catch {
      _ =>
        @common.report_failure(
          output.json_errors,
          @common.EXIT_FAILURE,
          "input_read_failed",
          ["cannot decode " + board_path + " as text"],
        )
    }
    let rear_plate_z = match act.get_mate("housing_bolt_0") {
      Some(mate) => mate.placement.apply_point((0.0, 0.0, 0.0)).2
      None => -44.0
    }
    // Sense magnet sits on the rear motor shaft centerline flush with the rear
    // face of ACT-MOTOR-PLATE; moteus C1 is flipped (-90 deg about X) so its
    // centered AS5047P chip faces +Z across `sensor_gap_mm`.
    let magnet_bottom_z = rear_plate_z - magnet_height_mm
    let board_z = magnet_bottom_z - sensor_gap_mm - 1.2
    let board_pcb_top_z = board_z - 0.8
    let standoff_length_mm = rear_plate_z - board_pcb_top_z
    let board_part = @cad.PartMeta::new(
      "MOTEUS-C1-R1.2",
      description="moteus C1 r1.2 controller board (rear-mounted qdd100 layout)",
      supplier="mjbots",
      supplier_url="https://github.com/mjbots/moteus",
      material="FR-4",
      process="purchased",
      unit_cost_usd=69.0,
    )
    let board_screw_part = @cad.PartMeta::new(
      "ISO4762-M3x10",
      description="ISO 4762 socket head cap screw M3 x 10 mm",
      material="steel",
      process="purchased",
      unit_cost_usd=0.35,
    )
    let standoff_part = @cad.PartMeta::new(
      "STANDOFF-M3-SENSOR",
      description="M3 tapped hex standoff 5 mm AF x " +
        @step_cad.fmt_double(standoff_length_mm, Some(0.1)) +
        " mm",
      material="brass",
      process="purchased",
      unit_cost_usd=1.2,
    )
    let mut board = @cad.Component::new(
        "moteus_c1",
        description="moteus C1 r1.2 controller and rear-mounted AS5047P encoder",
      )
      .add_body(
        @cad.BodyPart::imported_step(
          "moteus_c1_body",
          board_text,
          source=board_path,
          density=@urdf.Density::g_per_cm3(1.85),
          color=@step_cad.Rgb::green(),
          part=Some(board_part),
          z_mm=board_z,
          rx_deg=-90.0,
        ),
      )
      .add_port(
        @cad.Port::new("power", @cad.PortKind::Power, spec="24 V, 15 A"),
      )
      .add_port(@cad.Port::new("can", @cad.PortKind::Bus, spec="CAN 2.0B"))
      .add_port(@cad.Port::new("motor", @cad.PortKind::Power, spec="3-phase"))
      .add_port(
        @cad.Port::new(
          "encoder",
          @cad.PortKind::Sensor,
          spec="On-board AS5047P, SPI/ABZ",
        ),
      )
      .with_sensor(
        @cad.SensorSpec::new(
          @cad.SensorKind::Encoder,
          model="AS5047P",
          interface="SPI/ABZ",
          voltage_v=3.3,
          current_ma=15.0,
          range="360 deg",
          resolution="14-bit (0.022 deg)",
        ),
      )
      .add_fastener(
        @cad.Fastener::new(
          "board_mount_screws",
          @cad.FastenerKind::Screw,
          thread="M3",
          length_mm=10.0,
          engagement_mm=4.0,
          quantity=4,
          torque_nm=0.6,
          references=["moteus_c1_body"],
          part=Some(board_screw_part),
        ),
      )
    // Four M3 tapped standoffs, four M3 brass heat-set inserts pressed into
    // ACT-MOTOR-PLATE's drilled 4.4 mm holes, and four M3x10 socket-head cap
    // screws passing through moteus C1 and the standoffs into those inserts.
    for i in 0..<4 {
      let sx = if i % 2 == 0 { 16.0 } else { -16.0 }
      let sy = if i < 2 { -16.0 } else { 16.0 }
      board = board
        .add_body(
          @cad.BodyPart::tube_mm(
            "board_standoff_\{i}",
            5.77,
            2.5,
            standoff_length_mm,
            x_mm=sx,
            y_mm=sy,
            z_mm=(rear_plate_z + board_pcb_top_z) / 2.0,
            density=@urdf.Density::g_per_cm3(8.5),
            color=@step_cad.Rgb::gray(),
          ).with_part(standoff_part),
        )
        .add_mate_mm_deg("moteus_insert_mate_\{i}", x=sx, y=sy, z=rear_plate_z)
        .attach(
          "moteus_insert_merge_\{i}",
          parent_mate="moteus_insert_mate_\{i}",
          @components.heat_set_insert(
            name="moteus_c1_insert_\{i}",
            outer_diam_mm=4.5,
            inner_diam_mm=3.0,
            length_mm=4.0,
          ),
          child_mate="seat",
          spec=@cad.JointSpec::merge_rigid(),
        )
        .add_mate_mm_deg(
          "moteus_bolt_mate_\{i}",
          x=sx,
          y=sy,
          z=board_pcb_top_z - 1.6,
          rx_deg=180.0,
        )
        .attach(
          "moteus_bolt_merge_\{i}",
          parent_mate="moteus_bolt_mate_\{i}",
          @components.iso_shcs_screw(
            name="moteus_c1_screw_\{i}",
            size=@step_standards.M3,
            length_mm=10.0,
            detail~,
          ),
          child_mate="head_seat",
          spec=@cad.JointSpec::merge_rigid(),
          bom_external=false,
        )
    }
    let sensor_mount = match act.get_mate("sensor_mount") {
      Some(mate) => mate
      None =>
        @common.report_failure(
          output.json_errors,
          @common.EXIT_FAILURE,
          "assembly_failed",
          ["actuator has no sensor_mount mate"],
        )
    }
    board = board.add_mate({ ..sensor_mount, name: "mount", })
    let mut assembly = act.attach(
      "sensor_merge",
      parent_mate="sensor_mount",
      board,
      child_mate="mount",
      spec=@cad.JointSpec::merge_rigid(),
    )
    // Rear diametric sense magnet on the A12 rotor axis facing moteus C1's AS5047P.
    assembly = assembly
      .add_mate_mm_deg("rear_magnet_seat", z=rear_plate_z)
      .attach(
        "rear_magnet_merge",
        parent_mate="rear_magnet_seat",
        @components.encoder_magnet(
          name="bldc_actuator_rear_magnet",
          diameter_mm=magnet_diameter_mm,
          thickness_mm=magnet_height_mm,
        ),
        child_mate="top",
        spec=@cad.JointSpec::merge_rigid(),
      )
    // High-torque QDD bolted output hub (`ACT-OUTPUT-FLANGE`): runs inside the
    // 6808-2RS (40x52x7 mm) thin-section output bearing in ACT-OUTPUT-COVER,
    // bolts directly to PGB-CARRIER with four counterbored M4x20 steel SHCS
    // into captive M4 steel hex nuts on a 28 mm BCD (3.5x larger lever arm than
    // an 8 mm shaft, zero set-screw slippage), and provides a 58 mm OD front
    // load flange with 6xM4 through-holes on a 46 mm BCD for bolting on a heavy
    // test lever, robot leg, or wheel.
    let flange_part = @cad.PartMeta::new(
      "ACT-OUTPUT-FLANGE",
      description="High-torque QDD bolted output hub (66 mm OD, 6xM4 load mount on 52 mm BCD with underside captive M4 hex nut pockets clearing the 6808 bearing journal, 39.9 mm 6808 bearing journal, 4xM4x20 counterbored drive bolts on 28 mm BCD with 0.3 mm zero-support sacrificial bridge diaphragms, 16 mm hollow bore)",
      material="carbon fiber nylon",
      process="3D print",
      unit_cost_usd=6.0,
      print_bed_orient=@cad.PrintBedOrient::RotateDeg(180.0, 0.0, 0.0),
    )
    let translate_circle = fn(
      diam : Double,
      hx : Double,
      hy : Double,
    ) -> Array[@step_cad.ProfileSegment] {
      @step_gears.arc_circle_segments(diam).map(fn(seg) {
        match seg {
          @step_cad.ProfileSegment::SegmentLine((x0, y0), (x1, y1)) =>
            @step_cad.ProfileSegment::SegmentLine(
              (x0 + hx, y0 + hy),
              (x1 + hx, y1 + hy),
            )
          @step_cad.ProfileSegment::SegmentArc((x0, y0), (x1, y1), (cx, cy)) =>
            @step_cad.ProfileSegment::SegmentArc(
              (x0 + hx, y0 + hy),
              (x1 + hx, y1 + hy),
              (cx + hx, cy + hy),
            )
        }
      })
    }
    let hex_hole = fn(
      apothem : Double,
      hx : Double,
      hy : Double,
      rot_rad : Double,
    ) -> Array[@step_cad.ProfileSegment] {
      let r = apothem / @math.cos(@math.PI / 6.0)
      let pts : Array[(Double, Double)] = []
      for i in 0..<6 {
        let a = rot_rad + 2.0 * @math.PI * i.to_double() / 6.0
        pts.push((hx + r * @math.cos(a), hy + r * @math.sin(a)))
      }
      let segs : Array[@step_cad.ProfileSegment] = []
      for i in 0..<6 {
        segs.push(
          @step_cad.ProfileSegment::SegmentLine(pts[i], pts[(i + 1) % 6]),
        )
      }
      segs
    }
    let drive_bcd_r = 14.0
    let drive_bolt_holes : Array[Array[@step_cad.ProfileSegment]] = [
      @step_gears.arc_circle_segments(16.0),
    ]
    let drive_cbore_holes : Array[Array[@step_cad.ProfileSegment]] = [
      @step_gears.arc_circle_segments(16.0),
    ]
    for i in 0..<4 {
      let ang = (45.0 + 90.0 * i.to_double()) * @math.PI / 180.0
      let dx = drive_bcd_r * @math.cos(ang)
      let dy = drive_bcd_r * @math.sin(ang)
      drive_bolt_holes.push(translate_circle(4.3, dx, dy))
      drive_cbore_holes.push(translate_circle(7.8, dx, dy))
    }
    // Layered ExtrudedArcProfiles (zero boolean Difference) so all 4 topside
    // M4x20 counterbores AND all 6 underside captive M4 hex nut pockets are
    // 100% visible in BOTH SolidCraft AND the 3D glTF viewer!
    // Zone 1: Carrier seat shoulder (Ø36 mm, z = 0..2.2 mm).
    let seat_node = @step_cad.ExtrudedArcProfile::new(
        @step_gears.arc_circle_segments(36.0),
        2.2,
        holes=drive_bolt_holes,
      )
      .as_shape()
      .with_name("bldc_actuator_output_flange_seat")
    // Zone 2: 6808-2RS bearing journal (Ø39.9 mm, z = 2.0..10.7 mm).
    let journal_node = @step_cad.ExtrudedArcProfile::new(
        @step_gears.arc_circle_segments(39.9),
        8.7,
        holes=drive_bolt_holes,
      )
      .as_shape()
      .with_name("bldc_actuator_output_flange_journal")
      .translate(z=2.0)
    // Zone 3a (z = 10.5..12.2 mm): 4x Ø4.3 drive bolt holes + 6x underside M4 hex nut pockets (7.2 mm AF on 52 mm BCD).
    let flange_3a_holes : Array[Array[@step_cad.ProfileSegment]] = []
    for h in drive_bolt_holes {
      flange_3a_holes.push(h)
    }
    // Zone 3-bridge (z = 12.30..12.50 mm): 0.20 mm (1-layer at 0.15 mm LH) zero-support
    // sacrificial bridge diaphragm across the 4x M4 counterbore steps (no Ø4.3 holes here)
    // so upside-down FDM printing bridges straight across the Ø7.8 mm counterbores
    // with zero supports; pops right out by hand with an M4 bolt after printing.
    let flange_bridge_holes : Array[Array[@step_cad.ProfileSegment]] = [
      @step_gears.arc_circle_segments(16.0),
    ]
    // Zone 3b (z = 12.5..14.2 mm): 4x Ø7.8 drive counterbores + 6x underside M4 hex nut pockets (3.6 mm deep total).
    let flange_3b_holes : Array[Array[@step_cad.ProfileSegment]] = []
    for h in drive_cbore_holes {
      flange_3b_holes.push(h)
    }
    // Zone 3c (z = 14.1..18.5 mm): 4x Ø7.8 drive counterbores + 6x Ø4.3 M4 load through-holes.
    let flange_3c_holes : Array[Array[@step_cad.ProfileSegment]] = []
    for h in drive_cbore_holes {
      flange_3c_holes.push(h)
    }
    // Place 6x M4 load holes on a 52 mm BCD (r = 26.0 mm) inside a 66 mm OD
    // flange, orienting each hex pocket with a flat facing inward (rot = a + 30 deg):
    // inner wall to the 19.95 mm bearing journal = 26.0 - 3.6 - 19.95 = 2.45 mm;
    // outer wall to the 33.0 mm rim = 33.0 - (26.0 + 3.6) = 3.40 mm.
    for i in 0..<6 {
      let a = 2.0 * @math.PI * i.to_double() / 6.0
      let lx = 26.0 * @math.cos(a)
      let ly = 26.0 * @math.sin(a)
      let nut_hex = hex_hole(3.6, lx, ly, a + @math.PI / 6.0)
      flange_3a_holes.push(nut_hex)
      flange_bridge_holes.push(nut_hex)
      flange_3b_holes.push(nut_hex)
      flange_3c_holes.push(translate_circle(4.3, lx, ly))
    }
    let flange_outer_66 = @step_gears.arc_circle_segments(66.0)
    let flange_3a_node = @step_cad.ExtrudedArcProfile::new(
        flange_outer_66,
        1.82,
        holes=flange_3a_holes,
      )
      .as_shape()
      .with_name("bldc_actuator_output_flange_disk_lower")
      .translate(z=10.5)
    let flange_bridge_node = @step_cad.ExtrudedArcProfile::new(
        flange_outer_66,
        0.20,
        holes=flange_bridge_holes,
      )
      .as_shape()
      .with_name("bldc_actuator_output_flange_disk_bridge")
      .translate(z=12.30)
    let flange_3b_node = @step_cad.ExtrudedArcProfile::new(
        flange_outer_66,
        1.72,
        holes=flange_3b_holes,
      )
      .as_shape()
      .with_name("bldc_actuator_output_flange_disk_mid")
      .translate(z=12.48)
    let flange_3c_node = @step_cad.ExtrudedArcProfile::new(
        flange_outer_66,
        4.4,
        holes=flange_3c_holes,
      )
      .as_shape()
      .with_name("bldc_actuator_output_flange_disk_top")
      .translate(z=14.1)
    let flange_solid_node = @step_cad.union_all(
      [
        seat_node, journal_node, flange_3a_node, flange_bridge_node, flange_3b_node,
        flange_3c_node,
      ],
      name="bldc_actuator_output_flange",
    ).with_color(@step_cad.Rgb::new(0.10, 0.72, 0.85))
    let flange_ref_body = @cad.BodyPart::tube_mm(
      "bldc_actuator_output_flange",
      66.0,
      16.0,
      18.5,
      z_mm=9.25,
      density=@urdf.Density::carbon_fiber(),
      color=@step_cad.Rgb::new(0.10, 0.72, 0.85),
    )
    let flange_solid_part : @cad.BodyPart = {
      ..flange_ref_body,
      node: flange_solid_node,
    }.with_part(flange_part)
    let mut output_flange_comp = @cad.Component::new(
        "bldc_actuator_output_flange",
        description="High-torque QDD bolted 6xM4 front output hub driven by 4xM4x20 bolts on 28 mm BCD",
      )
      .with_part(flange_part)
      .with_param("mfg_process", mfg_process.to_string())
      .add_body(flange_solid_part)
      .add_mate_mm_deg("carrier_seat")
      .add_mate_mm_deg("load_face", z=18.5)
    for i in 0..<4 {
      let ang = (45.0 + 90.0 * i.to_double()) * @math.PI / 180.0
      output_flange_comp = output_flange_comp
        .add_mate_mm_deg(
          "drive_bolt_\{i}",
          x=drive_bcd_r * @math.cos(ang),
          y=drive_bcd_r * @math.sin(ang),
          z=12.5,
        )
        .attach(
          "output_flange_drive_screw_merge_\{i}",
          parent_mate="drive_bolt_\{i}",
          @components.iso_shcs_screw(
            name="bldc_actuator_output_flange_drive_screw_\{i}",
            size=@step_standards.M4,
            length_mm=20.0,
            detail~,
          ),
          child_mate="head_seat",
          spec=@cad.JointSpec::merge_rigid(),
        )
    }
    let out_carrier_name = act.parameters
      .get("output_joint")
      .unwrap_or("bldc_actuator_stage1_carrier_joint")
      .replace(old="_joint", new="")
    assembly = assembly.attach_to(
      out_carrier_name,
      "output_flange_merge",
      parent_mate="output_flange",
      output_flange_comp,
      child_mate="carrier_seat",
      spec=@cad.JointSpec::merge_rigid(),
    )
    assembly = assembly.add_wire_run(
      @cad.WireRun::new(
        "motor_can",
        from_component="bldc_actuator",
        from_port="can",
        to_component="moteus_c1",
        to_port="can",
        gauge_awg=24,
        length_mm=180.0,
      ),
    )
    if !is_nema {
      assembly = assembly.add_wire_run(
        @cad.WireRun::new(
          "motor_phases",
          from_component="bldc_actuator_motor_stator",
          from_port="phases",
          to_component="moteus_c1",
          to_port="motor",
          gauge_awg=16,
          length_mm=120.0,
        ),
      )
    }
    assembly = assembly.add_cable_route(
      @cad.CableRoute::new(
        "actuator_harness",
        points=[(0.0, 0.0, 0.0), (20.0, 0.0, 40.0), (40.0, 0.0, 44.0)],
        jacket_diameter_mm=6.0,
        wire_names=["motor_can"],
        material="PVC",
        from_component="bldc_actuator",
        from_port="can",
        to_component="moteus_c1",
        to_port="can",
      ),
    )
    if !is_nema {
      assembly = assembly.add_cable_route(
        @cad.CableRoute::new(
          "motor_phase_harness",
          points=[(0.0, 0.0, 0.0), (12.0, 0.0, 36.0), (30.0, 0.0, 44.0)],
          jacket_diameter_mm=5.0,
          wire_names=["motor_phases"],
          material="PVC",
          from_component="bldc_actuator_motor_stator",
          from_port="phases",
          to_component="moteus_c1",
          to_port="motor",
        ),
      )
    }
    positions.set("bldc_actuator_motor_rotor_joint", motor_angle)
    assembly
  }
  // Apply the checked-in purchasing links so the build package's BOM,
  // sourcing CSV, and START-HERE guide all point at real products.
  let links_path = "examples/02-planetary-actuator/supplier-links.txt"
  let links_text = @fs.read_file(links_path).text() catch { _ => "" }
  let comp = { ..comp, motions: Map([]), }
    .with_supplier_links(@cad.parse_supplier_links(links_text))
    .with_param("exploded_view", "exploded.step")
    .with_motions(
      planetary_actuator_motions(
        motor_kind~,
        stages~,
        module_mm=effective_module_mm,
        sun_teeth~,
        planet_teeth~,
        planet_count~,
        gear_length_mm=gear_length,
      ),
    )
  let explode_name = "02-planetary-actuator-exploded"
  @common.write_output(
    comp,
    output,
    joint_positions=positions,
    example_dir="examples/02-planetary-actuator",
    custom_explode=fn(design) {
      let stack = planetary_explode_stack(a12_layers=is_a12)
      let declared = stack.to_offsets(design) catch {
        @cad.ExplodeError(msg) =>
          @common.report_failure(
            output.json_errors,
            @common.EXIT_FAILURE,
            "explode_failed",
            [msg],
          )
      }
      (exploded_design(design, name=explode_name, a12_layers=is_a12), declared)
    },
    explode_flag=explode,
    explode_name~,
  )
  // The 4-elbow herringbone gear set is print-in-place. Add its single
  // cartridge STEP to the build package; the package's START-HERE and
  // print-list replace the separate sun/planet/ring files with this one.
  if motor_kind == "bldc" &&
    gear_type != "spur" &&
    num_elbows >= 4 &&
    stages == 1 {
    match output.build_package {
      Some(dir) => {
        let cartridge = @components.planetary_actuator_cartridge(
          preset~,
          module_mm=effective_module_mm,
          sun_teeth~,
          planet_teeth~,
          planet_count~,
          gear_length_mm=gear_length,
          num_elbows~,
          detail~,
        )
        @step_cad.write_text_file(
          @cad.orient_print_design(cartridge.to_design()).to_step_file(),
          Some(dir + "/printable/PGB-CARTRIDGE.step"),
        )
      }
      None => ()
    }
  }
}
