///|
/// Reusable, physically accurate gearbox and actuator kinematic motion builders.
///
/// Each builder constructs `@cad.MotionClip` suites backed by exact Willis,
/// cycloidal, strain-wave, or lead-screw kinematics that work in both
/// assembled and exploded views (`supports_exploded = true`).

///|
let motion_two_pi : Double = 2.0 * @math.PI

///|
/// Builds the standard four-clip motion suite (`drive_forward`,
/// `drive_reverse`, `slow_inspection`, `high_speed`) from a direction-signed
/// `@cad.MotionRig` factory (`+1.0` forward, `-1.0` reverse).
fn standard_actuator_clips(
  duration_s : Double,
  fps : Int32,
  description : String,
  tags : Array[String],
  build_rig : (Double) -> @cad.MotionRig,
) -> Array[@cad.MotionClip] {
  let forward = build_rig(1.0).to_clip(
    name="drive_forward",
    label="Drive Forward",
    description~,
    duration_s~,
    fps~,
    default_loop=true,
    reversible=true,
    supports_exploded=true,
    tags~,
  )
  let reverse = build_rig(-1.0).to_clip(
    name="drive_reverse",
    label="Drive Reverse",
    description=description + " (reverse input)",
    duration_s~,
    fps~,
    default_loop=true,
    reversible=true,
    supports_exploded=true,
    tags~,
  )
  let slow = forward.time_scaled(
    0.25,
    name="slow_inspection",
    label="Slow Inspection",
  )
  let fast = forward.time_scaled(2.5, name="high_speed", label="High Speed")

  //
  [forward, reverse, slow, fast]
}

///|
/// Builds the four-clip rigid-body motion suite for a strain-wave harmonic
/// stage: the wave generator rotates at the input rate, the flexspline output
/// rotates at `-omega_in * (Z_c - Z_f) / Z_f`, and the circular spline stays
/// fixed. Continuous flexspline mesh deformation is not represented by the
/// rigid-body motion format.
fn harmonic_stage_motions(
  flexspline_teeth~ : Int32,
  circular_spline_teeth~ : Int32,
  z_center_mm~ : Double,
  axis~ : @step_cad.Vec3,
  wave_generator_pattern~ : String,
  flexspline_pattern~ : String,
  circular_spline_pattern~ : String,
  duration_s~ : Double,
  fps~ : Int32,
  input_turns_per_cycle~ : Double,
) -> Array[@cad.MotionClip] {
  let zf = flexspline_teeth.to_double()
  let zc = circular_spline_teeth.to_double()
  let out_ratio = -(zc - zf) / zf
  let omega_in_mag = motion_two_pi * input_turns_per_cycle / duration_s
  let center : @step_cad.Vec3 = (0.0, 0.0, z_center_mm)

  //
  let build_rig = fn(sign : Double) -> @cad.MotionRig {
    let omega_in = sign * omega_in_mag
    let omega_out = omega_in * out_ratio
    let mut rig = @cad.MotionRig::new().add_revolute(
      name="wave_generator",
      target=wave_generator_pattern,
      axis~,
      pivot_mm=center,
      joint_name="wave_generator_rad",
      fn(t) { omega_in * t },
    )
    if flexspline_pattern != "" {
      rig = rig.add_revolute(
        name="flexspline",
        target=flexspline_pattern,
        axis~,
        pivot_mm=center,
        joint_name="output_rad",
        fn(t) { omega_out * t },
      )
    }
    if circular_spline_pattern != "" {
      rig = rig.add_node({
        name: "circular_spline",
        target: circular_spline_pattern,
        match_mode: @cad.MotionMatchMode::Contains,
        pivot_mm: center,
        pivot_mode: @cad.MotionPivotMode::Local,
        parent: None,
        driver: @cad.MotionDriver::Fixed,
        joint_name: None,
      })
    }
    rig
  }

  //
  let description = "Harmonic drive (Zf=" +
    flexspline_teeth.to_string() +
    ", Zc=" +
    circular_spline_teeth.to_string() +
    ") strain-wave kinematics."
  standard_actuator_clips(
    duration_s,
    fps,
    description,
    ["gearbox", "harmonic"],
    build_rig,
  )
}

///|
/// Builds physically accurate kinematic motion clips for a single
/// `MotorizedStageSpec`, dispatching across all six `GearboxStageKind`
/// topologies (`Planetary`, `Cycloidal`, `Harmonic`, `SteppedPlanetary`,
/// `Wolfrom`, and `FlatHarmonic`).
///
/// Uses the stage's real tooth counts, planet counts, orbit radii, and
/// eccentricities, returning four clips (`drive_forward`, `drive_reverse`,
/// `slow_inspection`, `high_speed`) with `supports_exploded = true`.
pub fn gearbox_stage_motions(
  spec : MotorizedStageSpec,
  prefix~ : String = "",
  z_center_mm~ : Double = 0.0,
  axis~ : @step_cad.Vec3 = (0.0, 0.0, 1.0),
  duration_s~ : Double = 4.0,
  fps~ : Int32 = 30,
  input_turns_per_cycle~ : Double = 1.0,
) -> Array[@cad.MotionClip] {
  match spec.kind {
    Planetary => {
      let ring_teeth = spec.sun_teeth + 2 * spec.planet_teeth
      let orbit_radius_mm = spec.module_mm *
        (spec.sun_teeth + spec.planet_teeth).to_double() /
        2.0
      let sun_pattern = if prefix == "" { "sun" } else { "\{prefix}_sun" }
      let planet_patterns : Array[String] = []
      if prefix != "" {
        for i in 0..<spec.planet_count {
          planet_patterns.push("\{prefix}_planet_\{i}")
        }
      }
      let carrier_pattern = if prefix == "" {
        "carrier"
      } else {
        "\{prefix}_carrier"
      }
      let ring_pattern = if prefix == "" { "ring" } else { "\{prefix}_ring" }

      //
      @step_kinematics.planetary_gearbox_motions(
        sun_teeth=spec.sun_teeth,
        planet_teeth=spec.planet_teeth,
        ring_teeth~,
        num_planets=spec.planet_count,
        orbit_radius_mm~,
        z_center_mm~,
        axis~,
        sun_pattern~,
        planet_patterns~,
        carrier_pattern~,
        ring_pattern~,
        duration_s~,
        fps~,
        sun_turns_per_cycle=input_turns_per_cycle,
      )
    }
    Cycloidal => {
      let cs = match spec.cycloidal {
        Some(c) => c
        None => MotorizedStageSpec::cycloidal().cycloidal.unwrap()
      }
      let input_pattern = if prefix == "" {
        "eccentric"
      } else {
        "\{prefix}_eccentric"
      }
      let disk1_pattern = if prefix == "" {
        "cycloid_disk_1"
      } else {
        "\{prefix}_carrier_cycloid_disk_1"
      }
      let disk2_pattern = if cs.num_disks >= 2 {
        if prefix == "" {
          "cycloid_disk_2"
        } else {
          "\{prefix}_carrier_cycloid_disk_2"
        }
      } else {
        ""
      }
      let output_pattern = if prefix == "" {
        "carrier_plate"
      } else {
        "\{prefix}_carrier_plate"
      }

      //
      @step_kinematics.cycloidal_gearbox_motions(
        num_lobes=cs.num_lobes,
        eccentricity_mm=cs.eccentricity_mm,
        z_center_mm~,
        input_pattern~,
        disk1_pattern~,
        disk2_pattern~,
        output_pattern~,
        duration_s~,
        fps~,
        input_turns_per_cycle~,
      )
    }
    Harmonic => {
      let hs = match spec.harmonic {
        Some(h) => h
        None => MotorizedStageSpec::harmonic().harmonic.unwrap()
      }
      let circular_spline_teeth = hs.flexspline_teeth + hs.tooth_diff
      let wave_generator_pattern = if prefix == "" {
        "wave_gen"
      } else {
        "\{prefix}_wave_gen"
      }
      let flexspline_pattern = if prefix == "" {
        "flexspline"
      } else {
        "\{prefix}_carrier"
      }
      let circular_spline_pattern = if prefix == "" {
        "ring"
      } else {
        "\{prefix}_ring"
      }

      //
      harmonic_stage_motions(
        flexspline_teeth=hs.flexspline_teeth,
        circular_spline_teeth~,
        z_center_mm~,
        axis~,
        wave_generator_pattern~,
        flexspline_pattern~,
        circular_spline_pattern~,
        duration_s~,
        fps~,
        input_turns_per_cycle~,
      )
    }
    SteppedPlanetary => {
      let ss = match spec.stepped {
        Some(s) => s
        None => MotorizedStageSpec::stepped_planetary().stepped.unwrap()
      }
      let ring_teeth = ss.sun_teeth + ss.planet_sun_teeth + ss.planet_ring_teeth
      let orbit_radius_mm = ss.module_mm *
        (ss.sun_teeth + ss.planet_sun_teeth).to_double() /
        2.0
      let sun_pattern = if prefix == "" {
        "stepped_sun"
      } else {
        "\{prefix}_stepped_sun"
      }
      let planet_patterns : Array[String] = []
      for i in 0..<ss.planet_count {
        if prefix == "" {
          planet_patterns.push("stepped_planet_\{i + 1}")
        } else {
          planet_patterns.push("\{prefix}_carrier_stepped_planet_\{i + 1}")
        }
      }
      let carrier_pattern = if prefix == "" {
        "carrier_plate"
      } else {
        "\{prefix}_carrier_plate"
      }
      let ring_pattern = if prefix == "" { "ring" } else { "\{prefix}_ring" }

      //
      @step_kinematics.stepped_planetary_motions(
        sun_teeth=ss.sun_teeth,
        planet1_teeth=ss.planet_sun_teeth,
        planet2_teeth=ss.planet_ring_teeth,
        ring_teeth~,
        num_planets=ss.planet_count,
        orbit_radius_mm~,
        z_center_mm~,
        axis~,
        sun_pattern~,
        planet_patterns~,
        carrier_pattern~,
        ring_pattern~,
        duration_s~,
        fps~,
        sun_turns_per_cycle=input_turns_per_cycle,
      )
    }
    Wolfrom => {
      let ws = match spec.wolfrom {
        Some(w) => w
        None => MotorizedStageSpec::wolfrom().wolfrom.unwrap()
      }
      let ring1_teeth = ws.sun_teeth + 2 * ws.planet_teeth
      let ring2_teeth = ring1_teeth + ws.ring_tooth_diff
      let orbit_radius_mm = ws.module_mm *
        (ws.sun_teeth + ws.planet_teeth).to_double() /
        2.0
      let sun_pattern = if prefix == "" {
        "wolfrom_sun"
      } else {
        "\{prefix}_wolfrom_sun"
      }
      let planet1_patterns : Array[String] = []
      let planet2_patterns : Array[String] = []
      for i in 0..<ws.planet_count {
        if prefix == "" {
          planet1_patterns.push("wolfrom_planet_\{i + 1}_fixed")
          planet2_patterns.push("wolfrom_planet_\{i + 1}_output")
        } else {
          planet1_patterns.push(
            "\{prefix}_carrier_wolfrom_planet_\{i + 1}_fixed",
          )
          planet2_patterns.push(
            "\{prefix}_carrier_wolfrom_planet_\{i + 1}_output",
          )
        }
      }
      let ring1_pattern = if prefix == "" { "ring" } else { "\{prefix}_ring" }
      let ring2_pattern = if prefix == "" {
        "wolfrom_ring_output"
      } else {
        "\{prefix}_carrier_wolfrom_ring_output"
      }

      //
      @step_kinematics.wolfrom_gearbox_motions(
        sun_teeth=ws.sun_teeth,
        planet1_teeth=ws.planet_teeth,
        ring1_teeth~,
        planet2_teeth=ws.planet_teeth,
        ring2_teeth~,
        num_planets=ws.planet_count,
        orbit_radius_mm~,
        z_center_mm~,
        axis~,
        sun_pattern~,
        planet1_patterns~,
        planet2_patterns~,
        ring1_pattern~,
        ring2_pattern~,
        duration_s~,
        fps~,
        sun_turns_per_cycle=input_turns_per_cycle,
      )
    }
    FlatHarmonic => {
      let fs = match spec.flat_harmonic {
        Some(f) => f
        None => MotorizedStageSpec::flat_harmonic().flat_harmonic.unwrap()
      }
      let circular_spline_teeth = fs.flexspline_teeth + fs.tooth_diff
      let wave_generator_pattern = if prefix == "" {
        "wave_gen"
      } else {
        "\{prefix}_wave_gen"
      }
      let flexspline_pattern = if prefix == "" {
        "flexspline"
      } else {
        "\{prefix}_carrier"
      }
      let circular_spline_pattern = if prefix == "" {
        "ring"
      } else {
        "\{prefix}_ring"
      }

      //
      harmonic_stage_motions(
        flexspline_teeth=fs.flexspline_teeth,
        circular_spline_teeth~,
        z_center_mm~,
        axis~,
        wave_generator_pattern~,
        flexspline_pattern~,
        circular_spline_pattern~,
        duration_s~,
        fps~,
        input_turns_per_cycle~,
      )
    }
  }
}

///|
/// Appends one cascaded stage's kinematic nodes onto `rig` using the incoming
/// angular speed `stage_omega` (rad/s) and returns the stage's output angular
/// speed (rad/s).
fn append_motorized_stage_nodes(
  rig : @cad.MotionRig,
  spec : MotorizedStageSpec,
  prefix : String,
  z_center_mm : Double,
  stage_omega : Double,
) -> (@cad.MotionRig, Double) {
  let center : @step_cad.Vec3 = (0.0, 0.0, z_center_mm)
  let out_omega = stage_omega / spec.signed_reduction()

  //
  match spec.kind {
    Planetary => {
      let zs = spec.sun_teeth.to_double()
      let zp = spec.planet_teeth.to_double()
      let zr = (spec.sun_teeth + 2 * spec.planet_teeth).to_double()
      let carrier_ratio = zs / (zs + zr)
      let planet_world_omega = stage_omega *
        (carrier_ratio - (1.0 - carrier_ratio) * (zs / zp))
      let orbit_r = spec.module_mm *
        (spec.sun_teeth + spec.planet_teeth).to_double() /
        2.0
      let mut r = rig.add_revolute(
        name="\{prefix}_sun",
        target="\{prefix}_sun",
        axis=(0.0, 0.0, 1.0),
        pivot_mm=center,
        joint_name="\{prefix}_sun_joint",
        fn(t) { stage_omega * t },
      )
      for i in 0..<spec.planet_count {
        let phase = motion_two_pi *
          i.to_double() /
          spec.planet_count.to_double()
        let pivot : @step_cad.Vec3 = (
          orbit_r * @math.cos(phase),
          orbit_r * @math.sin(phase),
          z_center_mm,
        )
        r = r.add_orbit_spin(
          name="\{prefix}_planet_\{i}",
          target="\{prefix}_planet_\{i}",
          orbit_axis=(0.0, 0.0, 1.0),
          orbit_radius_mm=orbit_r,
          initial_phase_rad=phase,
          pivot_mm=pivot,
          joint_name="\{prefix}_planet_\{i}_joint",
          orbit_angle_fn=fn(t) { out_omega * t },
          spin_angle_fn=fn(t) { planet_world_omega * t },
        )
      }
      r = r.add_revolute(
        name="\{prefix}_carrier",
        target="\{prefix}_carrier",
        axis=(0.0, 0.0, 1.0),
        pivot_mm=center,
        joint_name="\{prefix}_carrier_joint",
        fn(t) { out_omega * t },
      )

      //
      (r, out_omega)
    }
    Cycloidal => {
      let cs = match spec.cycloidal {
        Some(c) => c
        None => MotorizedStageSpec::cycloidal().cycloidal.unwrap()
      }
      let mut r = rig.add_revolute(
        name="\{prefix}_eccentric",
        target="\{prefix}_eccentric",
        axis=(0.0, 0.0, 1.0),
        pivot_mm=center,
        joint_name="\{prefix}_sun_joint",
        fn(t) { stage_omega * t },
      )
      for d in 0..<cs.num_disks {
        let phase = motion_two_pi * d.to_double() / cs.num_disks.to_double()
        let pivot : @step_cad.Vec3 = (
          cs.eccentricity_mm * @math.cos(phase),
          cs.eccentricity_mm * @math.sin(phase),
          z_center_mm,
        )
        r = r.add_eccentric_disk(
          name="\{prefix}_disk_\{d + 1}",
          target="\{prefix}_carrier_cycloid_disk_\{d + 1}",
          eccentricity_mm=cs.eccentricity_mm,
          phase_offset_rad=phase,
          pivot_mm=pivot,
          joint_name="\{prefix}_disk_\{d + 1}_rad",
          input_angle_fn=fn(t) { stage_omega * t },
          disk_angle_fn=fn(t) { out_omega * t },
        )
      }
      r = r
        .add_revolute(
          name="\{prefix}_carrier_plate",
          target="\{prefix}_carrier_plate",
          axis=(0.0, 0.0, 1.0),
          pivot_mm=center,
          joint_name="\{prefix}_carrier_joint",
          fn(t) { out_omega * t },
        )
        .add_revolute(
          name="\{prefix}_carrier_shaft",
          target="\{prefix}_carrier_output_shaft",
          axis=(0.0, 0.0, 1.0),
          pivot_mm=center,
          fn(t) { out_omega * t },
        )

      //
      (r, out_omega)
    }
    Harmonic => {
      let r = rig
        .add_revolute(
          name="\{prefix}_wave_gen",
          target="\{prefix}_wave_gen",
          axis=(0.0, 0.0, 1.0),
          pivot_mm=center,
          joint_name="\{prefix}_sun_joint",
          fn(t) { stage_omega * t },
        )
        .add_revolute(
          name="\{prefix}_carrier",
          target="\{prefix}_carrier",
          axis=(0.0, 0.0, 1.0),
          pivot_mm=center,
          joint_name="\{prefix}_carrier_joint",
          fn(t) { out_omega * t },
        )

      //
      (r, out_omega)
    }
    SteppedPlanetary => {
      let ss = match spec.stepped {
        Some(s) => s
        None => MotorizedStageSpec::stepped_planetary().stepped.unwrap()
      }
      let zs = ss.sun_teeth.to_double()
      let zp1 = ss.planet_sun_teeth.to_double()
      let zp2 = ss.planet_ring_teeth.to_double()
      let zr = (ss.sun_teeth + ss.planet_sun_teeth + ss.planet_ring_teeth).to_double()
      let carrier_ratio = zs * zp2 / (zs * zp2 + zp1 * zr)
      let planet_world_omega = stage_omega *
        (carrier_ratio - (1.0 - carrier_ratio) * (zs / zp1))
      let orbit_r = ss.module_mm *
        (ss.sun_teeth + ss.planet_sun_teeth).to_double() /
        2.0
      let mut r = rig.add_revolute(
        name="\{prefix}_stepped_sun",
        target="\{prefix}_stepped_sun",
        axis=(0.0, 0.0, 1.0),
        pivot_mm=center,
        joint_name="\{prefix}_sun_joint",
        fn(t) { stage_omega * t },
      )
      for i in 0..<ss.planet_count {
        let phase = motion_two_pi * i.to_double() / ss.planet_count.to_double()
        let pivot : @step_cad.Vec3 = (
          orbit_r * @math.cos(phase),
          orbit_r * @math.sin(phase),
          z_center_mm,
        )
        r = r.add_orbit_spin(
          name="\{prefix}_stepped_planet_\{i + 1}",
          target="\{prefix}_carrier_stepped_planet_\{i + 1}",
          orbit_axis=(0.0, 0.0, 1.0),
          orbit_radius_mm=orbit_r,
          initial_phase_rad=phase,
          pivot_mm=pivot,
          joint_name="\{prefix}_planet_\{i + 1}_rad",
          orbit_angle_fn=fn(t) { out_omega * t },
          spin_angle_fn=fn(t) { planet_world_omega * t },
        )
      }
      r = r
        .add_revolute(
          name="\{prefix}_carrier_plate",
          target="\{prefix}_carrier_plate",
          axis=(0.0, 0.0, 1.0),
          pivot_mm=center,
          joint_name="\{prefix}_carrier_joint",
          fn(t) { out_omega * t },
        )
        .add_revolute(
          name="\{prefix}_carrier_shaft",
          target="\{prefix}_carrier_output_shaft",
          axis=(0.0, 0.0, 1.0),
          pivot_mm=center,
          fn(t) { out_omega * t },
        )

      //
      (r, out_omega)
    }
    Wolfrom => {
      let ws = match spec.wolfrom {
        Some(w) => w
        None => MotorizedStageSpec::wolfrom().wolfrom.unwrap()
      }
      let zs = ws.sun_teeth.to_double()
      let zp = ws.planet_teeth.to_double()
      let zr1 = (ws.sun_teeth + 2 * ws.planet_teeth).to_double()
      let carrier_omega = stage_omega * zs / (zs + zr1)
      let planet_world_omega = carrier_omega * (1.0 - zr1 / zp)
      let orbit_r = ws.module_mm *
        (ws.sun_teeth + ws.planet_teeth).to_double() /
        2.0
      let mut r = rig.add_revolute(
        name="\{prefix}_wolfrom_sun",
        target="\{prefix}_wolfrom_sun",
        axis=(0.0, 0.0, 1.0),
        pivot_mm=center,
        joint_name="\{prefix}_sun_joint",
        fn(t) { stage_omega * t },
      )
      for i in 0..<ws.planet_count {
        let phase = motion_two_pi * i.to_double() / ws.planet_count.to_double()
        let pivot : @step_cad.Vec3 = (
          orbit_r * @math.cos(phase),
          orbit_r * @math.sin(phase),
          z_center_mm,
        )
        r = r.add_orbit_spin(
          name="\{prefix}_wolfrom_planet_\{i + 1}",
          target="\{prefix}_carrier_wolfrom_planet_\{i + 1}",
          orbit_axis=(0.0, 0.0, 1.0),
          orbit_radius_mm=orbit_r,
          initial_phase_rad=phase,
          pivot_mm=pivot,
          joint_name="\{prefix}_planet_\{i + 1}_rad",
          orbit_angle_fn=fn(t) { carrier_omega * t },
          spin_angle_fn=fn(t) { planet_world_omega * t },
        )
      }
      r = r
        .add_revolute(
          name="\{prefix}_wolfrom_output_ring",
          target="\{prefix}_carrier_wolfrom_ring_output",
          axis=(0.0, 0.0, 1.0),
          pivot_mm=center,
          joint_name="\{prefix}_carrier_joint",
          fn(t) { out_omega * t },
        )
        .add_revolute(
          name="\{prefix}_carrier_plate",
          target="\{prefix}_carrier_plate",
          axis=(0.0, 0.0, 1.0),
          pivot_mm=center,
          fn(t) { out_omega * t },
        )
        .add_revolute(
          name="\{prefix}_carrier_shaft",
          target="\{prefix}_carrier_output_shaft",
          axis=(0.0, 0.0, 1.0),
          pivot_mm=center,
          fn(t) { out_omega * t },
        )

      //
      (r, out_omega)
    }
    FlatHarmonic => {
      let r = rig
        .add_revolute(
          name="\{prefix}_wave_gen",
          target="\{prefix}_wave_gen",
          axis=(0.0, 0.0, 1.0),
          pivot_mm=center,
          joint_name="\{prefix}_sun_joint",
          fn(t) { stage_omega * t },
        )
        .add_revolute(
          name="\{prefix}_carrier",
          target="\{prefix}_carrier",
          axis=(0.0, 0.0, 1.0),
          pivot_mm=center,
          joint_name="\{prefix}_carrier_joint",
          fn(t) { out_omega * t },
        )

      //
      (r, out_omega)
    }
  }
}

///|
/// Builds multi-stage cascaded kinematic motion clips for a `motorized_gearbox`
/// (motor rotor, rotor adapter, every cascaded stage in `stages`, and the
/// output hub/flange).
///
/// Works in both assembled and exploded views (`supports_exploded = true`) and
/// returns four clips: `drive_forward`, `drive_reverse`, `slow_inspection`,
/// and `high_speed`.
pub fn motorized_gearbox_motions(
  stages : Array[MotorizedStageSpec],
  name~ : String = "motorized_gearbox",
  duration_s~ : Double = 4.0,
  fps~ : Int32 = 30,
  input_turns_per_cycle~ : Double = 1.0,
) -> Array[@cad.MotionClip] {
  let omega_in_mag = motion_two_pi * input_turns_per_cycle / duration_s
  let mut signed_ratio = 1.0
  for spec in stages {
    signed_ratio = signed_ratio * spec.signed_reduction()
  }

  //
  let build_rig = fn(sign : Double) -> @cad.MotionRig {
    let omega_in = sign * omega_in_mag
    let mut rig = @cad.MotionRig::new()
      .add_revolute(
        name="motor_rotor",
        target="\{name}_motor_rotor",
        axis=(0.0, 0.0, 1.0),
        pivot_mm=(0.0, 0.0, 0.0),
        joint_name="\{name}_motor_rotor_joint",
        fn(t) { omega_in * t },
      )
      .add_revolute(
        name="rotor_adapter",
        target="\{name}_rotor_adapter",
        axis=(0.0, 0.0, 1.0),
        pivot_mm=(0.0, 0.0, 0.0),
        fn(t) { omega_in * t },
      )
    let mut cur_omega = omega_in
    let mut cur_z = 0.0
    for k in 0..<stages.length() {
      let spec = stages[k]
      let z_mid = cur_z + spec.gear_length_mm / 2.0
      let (next_rig, next_omega) = append_motorized_stage_nodes(
        rig,
        spec,
        "\{name}_stage\{k + 1}",
        z_mid,
        cur_omega,
      )
      rig = next_rig
      cur_omega = next_omega
      cur_z = cur_z + spec.gear_length_mm + 21.5
    }
    let out_omega = cur_omega
    rig = rig
      .add_revolute(
        name="output_hub",
        target="\{name}_output_hub",
        axis=(0.0, 0.0, 1.0),
        pivot_mm=(0.0, 0.0, cur_z),
        joint_name="output_rad",
        fn(t) { out_omega * t },
      )
      .add_revolute(
        name="output_flange",
        target="\{name}_output_flange",
        axis=(0.0, 0.0, 1.0),
        pivot_mm=(0.0, 0.0, cur_z),
        fn(t) { out_omega * t },
      )

    //
    rig
  }

  //
  standard_actuator_clips(
    duration_s,
    fps,
    "Motorized \{stages.length()}-stage gearbox (signed reduction \{signed_ratio}:1) cascaded kinematics.",
    ["actuator", "gearbox", "motorized"],
    build_rig,
  )
}

///|
/// Builds exact Willis kinematic motion clips for the reusable A12 8318 +
/// single-stage 4-elbow herringbone planetary actuator (`a12_planetary_actuator`).
///
/// Drives the A12 rotor, sun adapter, herringbone sun gear, orbiting/spinning
/// planet gears and planet bearings, planet carrier, planet pins, output shaft,
/// and output hub. Returns `drive_forward`, `drive_reverse`, `slow_inspection`,
/// and `high_speed` with `supports_exploded = true`.
pub fn a12_actuator_motions(
  params : A12ActuatorParams,
  duration_s~ : Double = 4.0,
  fps~ : Int32 = 30,
  input_turns_per_cycle~ : Double = 1.0,
) -> Array[@cad.MotionClip] {
  let zs = params.sun_teeth.to_double()
  let zp = params.planet_teeth.to_double()
  let zr = (params.sun_teeth + 2 * params.planet_teeth).to_double()
  let carrier_ratio = zs / (zs + zr)
  let planet_world_ratio = carrier_ratio - (1.0 - carrier_ratio) * (zs / zp)
  let orbit_r = params.center_distance_mm()
  let omega_in_mag = motion_two_pi * input_turns_per_cycle / duration_s
  let gear_z0 = 42.0
  let gear_z_mid = gear_z0 + params.gear_length_mm / 2.0
  let carrier_z = gear_z0 + params.gear_length_mm + 5.0
  let hub_z = params.total_len_mm() + params.hub_offset_mm + 4.0
  let is_simple = match params.detail {
    @step_common.DetailLevel::Simplified => true
    _ => false
  }
  let sun_target = if is_simple { params.name + "_sun_simple" } else { "sun" }

  //
  let build_rig = fn(sign : Double) -> @cad.MotionRig {
    let omega_s = sign * omega_in_mag
    let omega_c = omega_s * carrier_ratio
    let omega_p = omega_s * planet_world_ratio
    let mut rig = @cad.MotionRig::new()
      .add_revolute(
        name="a12_rotor",
        target=params.name + "_a12_rotor",
        axis=(0.0, 0.0, 1.0),
        pivot_mm=(0.0, 0.0, 20.0),
        joint_name=params.name + "_a12_rotor_joint",
        fn(t) { omega_s * t },
      )
      .add_revolute(
        name="sun_adapter",
        target=params.name + "_sun_adapter",
        axis=(0.0, 0.0, 1.0),
        pivot_mm=(0.0, 0.0, gear_z0 - 2.5),
        fn(t) { omega_s * t },
      )
      .add_revolute(
        name="sun",
        target=sun_target,
        axis=(0.0, 0.0, 1.0),
        pivot_mm=(0.0, 0.0, gear_z_mid),
        joint_name="sun_rad",
        fn(t) { omega_s * t },
      )
    for j in 0..<params.planet_count {
      let phase = motion_two_pi *
        j.to_double() /
        params.planet_count.to_double()
      let pivot : @step_cad.Vec3 = (
        orbit_r * @math.cos(phase),
        orbit_r * @math.sin(phase),
        gear_z_mid,
      )
      let planet_target = if is_simple {
        params.name + "_planet_simple_\{j}"
      } else {
        "planet-\{j + 1}"
      }
      rig = rig
        .add_orbit_spin(
          name="planet_\{j + 1}",
          target=planet_target,
          orbit_axis=(0.0, 0.0, 1.0),
          orbit_radius_mm=orbit_r,
          initial_phase_rad=phase,
          pivot_mm=pivot,
          joint_name="planet_\{j + 1}_rad",
          orbit_angle_fn=fn(t) { omega_c * t },
          spin_angle_fn=fn(t) { omega_p * t },
        )
        .add_orbit_spin(
          name="planet_bearing_\{j + 1}",
          target=params.name + "_planet_bearing_\{j}",
          orbit_axis=(0.0, 0.0, 1.0),
          orbit_radius_mm=orbit_r,
          initial_phase_rad=phase,
          pivot_mm=pivot,
          orbit_angle_fn=fn(t) { omega_c * t },
          spin_angle_fn=fn(t) { omega_p * t },
        )
        .add_revolute(
          name="planet_pin_\{j + 1}",
          target=params.name + "_planet_pin_\{j}",
          axis=(0.0, 0.0, 1.0),
          pivot_mm=(0.0, 0.0, gear_z_mid),
          fn(t) { omega_c * t },
        )
    }
    rig = rig
      .add_revolute(
        name="carrier",
        target=params.name + "_carrier",
        axis=(0.0, 0.0, 1.0),
        pivot_mm=(0.0, 0.0, carrier_z),
        joint_name="carrier_rad",
        fn(t) { omega_c * t },
      )
      .add_revolute(
        name="output_shaft",
        target=params.name + "_output_shaft",
        axis=(0.0, 0.0, 1.0),
        pivot_mm=(0.0, 0.0, carrier_z + 10.0),
        fn(t) { omega_c * t },
      )
      .add_revolute(
        name="output_hub",
        target=params.name + "_output_hub",
        axis=(0.0, 0.0, 1.0),
        pivot_mm=(0.0, 0.0, hub_z),
        joint_name="output_rad",
        fn(t) { omega_c * t },
      )

    //
    rig
  }

  //
  let reduction = 1.0 + zr / zs
  standard_actuator_clips(
    duration_s,
    fps,
    "A12 8318 planetary actuator (Zs=\{params.sun_teeth}, Zp=\{params.planet_teeth}, Zr=\{params.sun_teeth + 2 * params.planet_teeth}, \{reduction}:1) zero-slip Willis kinematics.",
    ["actuator", "a12", "planetary"],
    build_rig,
  )
}

///|
/// Builds cascaded Willis kinematic motion clips for `planetary_bldc_actuator`
/// (BLDC rotor, rotor adapter, 1 or 2 planetary stages, and output flange/hub).
///
/// Returns `drive_forward`, `drive_reverse`, `slow_inspection`, and
/// `high_speed` with `supports_exploded = true`.
pub fn planetary_bldc_actuator_motions(
  name~ : String = "bldc_actuator",
  stages~ : Int32 = 1,
  module_mm~ : Double = 1.0,
  sun_teeth~ : Int32 = 12,
  planet_teeth~ : Int32 = 12,
  planet_count~ : Int32 = 4,
  gear_length_mm~ : Double = 10.0,
  duration_s~ : Double = 4.0,
  fps~ : Int32 = 30,
  input_turns_per_cycle~ : Double = 1.0,
) -> Array[@cad.MotionClip] {
  let stage_count = if stages < 1 { 1 } else if stages > 2 { 2 } else { stages }
  let zs = sun_teeth.to_double()
  let zp = planet_teeth.to_double()
  let zr = (sun_teeth + 2 * planet_teeth).to_double()
  let carrier_ratio = zs / (zs + zr)
  let planet_world_ratio = carrier_ratio - (1.0 - carrier_ratio) * (zs / zp)
  let orbit_r = module_mm * (sun_teeth + planet_teeth).to_double() / 2.0
  let omega_in_mag = motion_two_pi * input_turns_per_cycle / duration_s
  let stage_pitch = gear_length_mm + 16.0

  //
  let build_rig = fn(sign : Double) -> @cad.MotionRig {
    let omega_in = sign * omega_in_mag
    let mut rig = @cad.MotionRig::new()
      .add_revolute(
        name="motor_rotor",
        target="\{name}_motor_rotor",
        axis=(0.0, 0.0, 1.0),
        pivot_mm=(0.0, 0.0, 0.0),
        joint_name="\{name}_motor_rotor_joint",
        fn(t) { omega_in * t },
      )
      .add_revolute(
        name="rotor_adapter",
        target="\{name}_rotor_adapter",
        axis=(0.0, 0.0, 1.0),
        pivot_mm=(0.0, 0.0, 0.0),
        fn(t) { omega_in * t },
      )
    let mut stage_omega = omega_in
    for s in 0..<stage_count {
      let idx = s + 1
      let prefix = "\{name}_stage\{idx}"
      let z_mid = 4.0 + s.to_double() * stage_pitch + gear_length_mm / 2.0
      let omega_s = stage_omega
      let omega_c = omega_s * carrier_ratio
      let omega_p = omega_s * planet_world_ratio
      rig = rig.add_revolute(
        name="\{prefix}_sun",
        target="\{prefix}_sun",
        axis=(0.0, 0.0, 1.0),
        pivot_mm=(0.0, 0.0, z_mid),
        joint_name="\{prefix}_sun_joint",
        fn(t) { omega_s * t },
      )
      for i in 0..<planet_count {
        let phase = motion_two_pi * i.to_double() / planet_count.to_double()
        let pivot : @step_cad.Vec3 = (
          orbit_r * @math.cos(phase),
          orbit_r * @math.sin(phase),
          z_mid,
        )
        rig = rig.add_orbit_spin(
          name="\{prefix}_planet_\{i}",
          target="\{prefix}_planet_\{i}",
          orbit_axis=(0.0, 0.0, 1.0),
          orbit_radius_mm=orbit_r,
          initial_phase_rad=phase,
          pivot_mm=pivot,
          joint_name="\{prefix}_planet_\{i}_joint",
          orbit_angle_fn=fn(t) { omega_c * t },
          spin_angle_fn=fn(t) { omega_p * t },
        )
      }
      rig = rig.add_revolute(
        name="\{prefix}_carrier",
        target="\{prefix}_carrier",
        axis=(0.0, 0.0, 1.0),
        pivot_mm=(0.0, 0.0, z_mid + gear_length_mm / 2.0 + 4.5),
        joint_name="\{prefix}_carrier_joint",
        fn(t) { omega_c * t },
      )
      stage_omega = omega_c
    }
    let out_omega = stage_omega
    let out_z = 4.0 + stage_count.to_double() * stage_pitch
    rig = rig
      .add_revolute(
        name="output_flange",
        target="\{name}_output_flange",
        axis=(0.0, 0.0, 1.0),
        pivot_mm=(0.0, 0.0, out_z),
        joint_name="output_rad",
        fn(t) { out_omega * t },
      )
      .add_revolute(
        name="output_hub",
        target="\{name}_output_hub",
        axis=(0.0, 0.0, 1.0),
        pivot_mm=(0.0, 0.0, out_z),
        fn(t) { out_omega * t },
      )

    //
    rig
  }

  //
  let reduction = planetary_reduction(sun_teeth, planet_teeth, stage_count)
  standard_actuator_clips(
    duration_s,
    fps,
    "Planetary BLDC actuator (\{stage_count} stage(s), \{reduction}:1) zero-slip Willis kinematics.",
    ["actuator", "bldc", "planetary"],
    build_rig,
  )
}

///|
/// Builds physically accurate kinematic motion clips for two-piece
/// snap-together gearbox cartridges (`stepped_snap_cartridge` and
/// `wolfrom_snap_cartridge`).
///
/// Pass `kind = "stepped"` for a compound stepped planetary cartridge (using
/// `planet1_teeth` and `planet2_teeth`) or `kind = "wolfrom"` for a 3K
/// differential Wolfrom cartridge (using `planet1_teeth` and `ring_tooth_diff`).
pub fn snap_cartridge_motions(
  kind~ : String,
  name~ : String = "",
  module_mm~ : Double = 1.5,
  sun_teeth~ : Int32 = 12,
  planet1_teeth~ : Int32 = 24,
  planet2_teeth~ : Int32 = 10,
  ring_tooth_diff~ : Int32 = 3,
  planet_count~ : Int32 = 3,
  z_center_mm~ : Double = 0.0,
  duration_s~ : Double = 4.0,
  fps~ : Int32 = 30,
  input_turns_per_cycle~ : Double = 1.0,
) -> Array[@cad.MotionClip] {
  let prefix = if name == "" { "" } else { name + "_" }
  if kind == "wolfrom" {
    let ring1_teeth = sun_teeth + 2 * planet1_teeth
    let ring2_teeth = ring1_teeth + ring_tooth_diff
    let orbit_radius_mm = module_mm *
      (sun_teeth + planet1_teeth).to_double() /
      2.0
    let p1 : Array[String] = []
    let p2 : Array[String] = []
    for i in 0..<planet_count {
      p1.push("\{prefix}planet_\{i + 1}_fixed")
      p2.push("\{prefix}planet_\{i + 1}_output")
    }

    //
    @step_kinematics.wolfrom_gearbox_motions(
      sun_teeth~,
      planet1_teeth~,
      ring1_teeth~,
      planet2_teeth=planet1_teeth,
      ring2_teeth~,
      num_planets=planet_count,
      orbit_radius_mm~,
      z_center_mm~,
      sun_pattern="\{prefix}sun",
      planet1_patterns=p1,
      planet2_patterns=p2,
      ring1_pattern="\{prefix}ring_fixed",
      ring2_pattern="\{prefix}ring_output",
      duration_s~,
      fps~,
      sun_turns_per_cycle=input_turns_per_cycle,
    )
  } else {
    let ring_teeth = sun_teeth + planet1_teeth + planet2_teeth
    let orbit_radius_mm = module_mm *
      (sun_teeth + planet1_teeth).to_double() /
      2.0
    let planets : Array[String] = []
    for i in 0..<planet_count {
      planets.push("\{prefix}planet_\{i + 1}")
    }

    //
    @step_kinematics.stepped_planetary_motions(
      sun_teeth~,
      planet1_teeth~,
      planet2_teeth~,
      ring_teeth~,
      num_planets=planet_count,
      orbit_radius_mm~,
      z_center_mm~,
      sun_pattern="\{prefix}sun",
      planet_patterns=planets,
      carrier_pattern="",
      ring_pattern="\{prefix}top_ring",
      duration_s~,
      fps~,
      sun_turns_per_cycle=input_turns_per_cycle,
    )
  }
}

///|
/// Builds physically accurate kinematic motion clips for non-coaxial, linear,
/// and 2-DOF robotics drive components (`"ball_screw"`, `"bevel_differential"`,
/// `"capstan"`, `"timing_belt"`, and `"worm_drive"`).
///
/// `ratio` is the signed/unsigned speed reduction ratio (`omega_in / omega_out`)
/// for rotary drives (`capstan`, `timing_belt`, `worm_drive`,
/// `bevel_differential`). For `"ball_screw"`, `lead_mm` and `stroke_mm`
/// govern the synchronized rotary screw rotation and linear carriage travel.
pub fn robotics_drive_motions(
  kind : String,
  ratio~ : Double = 1.0,
  name~ : String = "",
  center_distance_mm~ : Double = 60.0,
  lead_mm~ : Double = 4.0,
  stroke_mm~ : Double = 40.0,
  travel_deg~ : Double = 180.0,
  duration_s~ : Double = 4.0,
  fps~ : Int32 = 30,
  input_turns_per_cycle~ : Double = 1.0,
) -> Array[@cad.MotionClip] {
  let eff_ratio = if ratio.abs() < 1.0e-9 { 1.0 } else { ratio }
  let prefix = if name == "" { "" } else { name + "_" }
  let omega_in_mag = motion_two_pi * input_turns_per_cycle / duration_s

  //
  match kind {
    "ball_screw" => {
      let eff_lead = if lead_mm.abs() < 1.0e-9 { 4.0 } else { lead_mm }
      let eff_stroke = if stroke_mm <= 0.0 { 40.0 } else { stroke_mm }
      let build_rig = fn(sign : Double) -> @cad.MotionRig {
        let z_fn = fn(t : Double) -> Double {
          let phase = motion_two_pi * t / duration_s
          let s = 0.5 * (1.0 - @math.cos(phase))
          if sign >= 0.0 {
            eff_stroke * s
          } else {
            eff_stroke * (1.0 - s)
          }
        }
        let screw_angle_fn = fn(t : Double) -> Double {
          motion_two_pi * z_fn(t) / eff_lead
        }

        //
        @cad.MotionRig::new()
        .add_revolute(
          name="screw",
          target="\{prefix}screw",
          axis=(0.0, 0.0, 1.0),
          pivot_mm=(0.0, 0.0, 0.0),
          joint_name="\{prefix}screw_joint",
          screw_angle_fn,
        )
        .add_prismatic(
          name="carriage_nut",
          target="\{prefix}nut",
          axis=(0.0, 0.0, 1.0),
          pivot_mm=(0.0, 0.0, 15.0),
          joint_name="\{prefix}carriage_joint",
          z_fn,
        )
      }

      //
      standard_actuator_clips(
        duration_s,
        fps,
        "Ball-screw linear actuator (lead=\{eff_lead} mm, stroke=\{eff_stroke} mm) synchronized rotary-to-linear kinematics.",
        ["drive", "ball-screw", "linear"],
        build_rig,
      )
    }
    "bevel_differential" => {
      let pitch_rig = fn(sign : Double) -> @cad.MotionRig {
        let omega = sign * omega_in_mag
        @cad.MotionRig::new()
        .add_revolute(
          name="bevel_a",
          target="\{prefix}bevel_a_body",
          axis=(1.0, 0.0, 0.0),
          pivot_mm=(0.0, 0.0, 0.0),
          joint_name="\{prefix}motor_a_joint",
          fn(t) { omega * t },
        )
        .add_revolute(
          name="bevel_b",
          target="\{prefix}bevel_b_body",
          axis=(-1.0, 0.0, 0.0),
          pivot_mm=(0.0, 0.0, 0.0),
          joint_name="\{prefix}motor_b_joint",
          fn(t) { -omega * t },
        )
        .add_revolute(
          name="spider",
          target="\{prefix}differential_spider",
          axis=(1.0, 0.0, 0.0),
          pivot_mm=(0.0, 0.0, 0.0),
          joint_name="\{prefix}pitch_joint",
          fn(t) { omega * t },
        )
        .add_revolute(
          name="output_bevel",
          target="\{prefix}bevel_output_body",
          axis=(1.0, 0.0, 0.0),
          pivot_mm=(0.0, 0.0, 0.0),
          joint_name="\{prefix}roll_joint",
          fn(t) { omega * t },
        )
      }
      let roll_rig = fn(sign : Double) -> @cad.MotionRig {
        let omega = sign * omega_in_mag
        let out_omega = omega / eff_ratio
        @cad.MotionRig::new()
        .add_revolute(
          name="bevel_a",
          target="\{prefix}bevel_a_body",
          axis=(1.0, 0.0, 0.0),
          pivot_mm=(0.0, 0.0, 0.0),
          joint_name="\{prefix}motor_a_joint",
          fn(t) { omega * t },
        )
        .add_revolute(
          name="bevel_b",
          target="\{prefix}bevel_b_body",
          axis=(-1.0, 0.0, 0.0),
          pivot_mm=(0.0, 0.0, 0.0),
          joint_name="\{prefix}motor_b_joint",
          fn(t) { omega * t },
        )
        .add_revolute(
          name="output_bevel",
          target="\{prefix}bevel_output_body",
          axis=(0.0, 0.0, 1.0),
          pivot_mm=(0.0, 0.0, 0.0),
          joint_name="\{prefix}roll_joint",
          fn(t) { out_omega * t },
        )
      }
      let pitch_clip = pitch_rig(1.0).to_clip(
        name="pure_pitch",
        label="Pure Pitch",
        description="Bevel differential pure pitch (both input bevels co-rotating).",
        duration_s~,
        fps~,
        default_loop=true,
        reversible=true,
        supports_exploded=true,
        tags=["drive", "bevel-differential", "pitch"],
      )
      let roll_clip = roll_rig(1.0).to_clip(
        name="pure_roll",
        label="Pure Roll",
        description="Bevel differential pure roll (input bevels counter-rotating, ratio \{eff_ratio}:1).",
        duration_s~,
        fps~,
        default_loop=true,
        reversible=true,
        supports_exploded=true,
        tags=["drive", "bevel-differential", "roll"],
      )
      let slow = roll_clip.time_scaled(
        0.25,
        name="slow_inspection",
        label="Slow Inspection",
      )
      let fast = pitch_clip.time_scaled(
        2.5,
        name="high_speed",
        label="High Speed",
      )

      //
      [pitch_clip, roll_clip, slow, fast]
    }
    "capstan" => {
      let half_out_rad = travel_deg * @math.PI / 360.0
      let build_rig = fn(sign : Double) -> @cad.MotionRig {
        let out_fn = fn(t : Double) -> Double {
          sign * half_out_rad * @math.sin(motion_two_pi * t / duration_s)
        }
        let in_fn = fn(t : Double) -> Double { out_fn(t) * eff_ratio }

        //
        @cad.MotionRig::new()
        .add_revolute(
          name="capstan_drum",
          target="\{prefix}capstan_drum",
          axis=(0.0, 0.0, 1.0),
          pivot_mm=(0.0, 0.0, 0.0),
          joint_name="\{prefix}input_joint",
          in_fn,
        )
        .add_revolute(
          name="driven_drum",
          target="\{prefix}capstan_driven_drum",
          axis=(0.0, 0.0, 1.0),
          pivot_mm=(center_distance_mm, 0.0, 0.0),
          joint_name="\{prefix}output_joint",
          out_fn,
        )
      }

      //
      standard_actuator_clips(
        duration_s,
        fps,
        "Capstan cable drive (ratio \{eff_ratio}:1, travel \{travel_deg} deg) limited-travel oscillation.",
        ["drive", "capstan"],
        build_rig,
      )
    }
    "timing_belt" => {
      let build_rig = fn(sign : Double) -> @cad.MotionRig {
        let omega_in = sign * omega_in_mag
        let omega_out = omega_in / eff_ratio

        //
        @cad.MotionRig::new()
        .add_revolute(
          name="driver_pulley",
          target="\{prefix}driver_pulley_body",
          axis=(0.0, 0.0, 1.0),
          pivot_mm=(0.0, 0.0, 0.0),
          joint_name="\{prefix}driver_joint",
          fn(t) { omega_in * t },
        )
        .add_revolute(
          name="driven_pulley",
          target="\{prefix}driven_pulley_body",
          axis=(0.0, 0.0, 1.0),
          pivot_mm=(center_distance_mm, 0.0, 0.0),
          joint_name="\{prefix}driven_joint",
          fn(t) { omega_out * t },
        )
      }

      //
      standard_actuator_clips(
        duration_s,
        fps,
        "Timing belt drive (ratio \{eff_ratio}:1) synchronous pulley kinematics.",
        ["drive", "timing-belt"],
        build_rig,
      )
    }
    _ => {
      // Right-angle worm drive (`"worm_drive"` or fallback).
      let build_rig = fn(sign : Double) -> @cad.MotionRig {
        let omega_in = sign * omega_in_mag
        let omega_out = omega_in / eff_ratio

        //
        @cad.MotionRig::new()
        .add_revolute(
          name="worm_shaft",
          target="\{prefix}worm_shaft",
          axis=(1.0, 0.0, 0.0),
          pivot_mm=(0.0, -center_distance_mm, 0.0),
          joint_name="\{prefix}worm_joint",
          fn(t) { omega_in * t },
        )
        .add_revolute(
          name="worm_wheel",
          target="\{prefix}worm_wheel",
          axis=(0.0, 0.0, 1.0),
          pivot_mm=(0.0, 0.0, 0.0),
          joint_name="\{prefix}wheel_joint",
          fn(t) { omega_out * t },
        )
      }

      //
      standard_actuator_clips(
        duration_s,
        fps,
        "Right-angle worm gear drive (ratio \{eff_ratio}:1) orthogonal shaft-to-wheel kinematics.",
        ["drive", "worm-drive"],
        build_rig,
      )
    }
  }
}
