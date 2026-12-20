///|
/// Motion clips for `02-planetary-actuator`.
///
/// Implements exact zero-slip Willis planetary kinematics for both the housed
/// BLDC planetary actuator (`--motor bldc`, 1 or 2 stages, including rotor,
/// rear encoder magnet, sun, orbiting/spinning planets, and carrier/output
/// flange) and the exposed bench variant (`--motor exposed`).

///|
/// Builds the kinematic motion clips (`drive_forward`, `drive_reverse`,
/// `slow_inspection`, `oscillate`) for `02-planetary-actuator`.
///
/// All clips set `supports_exploded = true` and emit both part-space transforms
/// and named joint tracks for the input rotor and output carrier joints.
fn planetary_actuator_motions(
  motor_kind~ : String,
  stages~ : Int32,
  module_mm~ : Double,
  sun_teeth~ : Int32,
  planet_teeth~ : Int32,
  planet_count~ : Int32,
  gear_length_mm~ : Double,
) -> Array[@cad.MotionClip] {
  let two_pi = 2.0 * @math.PI
  let duration_s = 4.0
  let fps : Int32 = 30
  let axis : (Double, Double, Double) = (0.0, 0.0, 1.0)
  let zs = sun_teeth.to_double()
  let zp = planet_teeth.to_double()
  let zr = (sun_teeth + 2 * planet_teeth).to_double()
  let carrier_ratio = zs / (zs + zr)
  let planet_world_ratio = carrier_ratio - (1.0 - carrier_ratio) * (zs / zp)
  let orbit_r = module_mm * (zs + zp) / 2.0
  let effective_stages = if motor_kind == "exposed" { 1 } else { stages }

  //
  // Build a kinematic rig from an arbitrary input-shaft angle profile `theta_in(t)`.
  let build_rig = fn(theta_in : (Double) -> Double) -> @cad.MotionRig {
    let mut rig = @cad.MotionRig::new()
    if motor_kind == "exposed" {
      rig = rig
        .add_revolute(
          name="motor_rotor",
          target="bldc_motor_rotor_",
          axis~,
          pivot_mm=(0.0, 0.0, 0.0),
          match_mode=@cad.MotionMatchMode::Prefix,
          pivot_mode=@cad.MotionPivotMode::World,
          joint_name="bldc_motor_rotor_joint",
          theta_in,
        )
        .add_revolute(
          name="sun",
          target="planetary_gearbox_sun_",
          axis~,
          pivot_mm=(0.0, 0.0, gear_length_mm / 2.0),
          match_mode=@cad.MotionMatchMode::Prefix,
          pivot_mode=@cad.MotionPivotMode::World,
          joint_name="planetary_gearbox_sun_joint",
          theta_in,
        )
      for i in 0..<planet_count {
        let phase = -two_pi * i.to_double() / planet_count.to_double()
        let px = orbit_r * @math.cos(phase)
        let py = orbit_r * @math.sin(phase)
        rig = rig.add_orbit_spin(
          name="planet_\{i}",
          target="planetary_gearbox_planet_\{i}_",
          orbit_axis=axis,
          orbit_radius_mm=orbit_r,
          initial_phase_rad=phase,
          pivot_mm=(px, py, gear_length_mm / 2.0),
          match_mode=@cad.MotionMatchMode::Prefix,
          pivot_mode=@cad.MotionPivotMode::World,
          joint_name="planetary_gearbox_planet_\{i}_joint",
          orbit_angle_fn=fn(t) { theta_in(t) * carrier_ratio },
          spin_angle_fn=fn(t) { theta_in(t) * planet_world_ratio },
        )
      }
      rig = rig.add_revolute(
        name="carrier",
        target="planetary_gearbox_carrier_",
        axis~,
        pivot_mm=(0.0, 0.0, gear_length_mm / 2.0),
        match_mode=@cad.MotionMatchMode::Prefix,
        pivot_mode=@cad.MotionPivotMode::World,
        joint_name="planetary_gearbox_carrier_joint",
        fn(t) { theta_in(t) * carrier_ratio },
      )
    } else {
      // Housed BLDC actuator: rotor + rear sense magnet + 1 or 2 planetary stages.
      rig = rig
        .add_revolute(
          name="motor_rotor",
          target="bldc_actuator_motor_rotor_",
          axis~,
          pivot_mm=(0.0, 0.0, 0.0),
          match_mode=@cad.MotionMatchMode::Prefix,
          pivot_mode=@cad.MotionPivotMode::World,
          joint_name="bldc_actuator_motor_rotor_joint",
          theta_in,
        )
        .add_revolute(
          name="rear_magnet",
          target="bldc_actuator_rear_magnet",
          axis~,
          pivot_mm=(0.0, 0.0, -45.25),
          match_mode=@cad.MotionMatchMode::Contains,
          pivot_mode=@cad.MotionPivotMode::World,
          theta_in,
        )

      //
      let mut scale_in = 1.0
      let mut z_mid = 4.0 + gear_length_mm / 2.0
      for k in 0..<effective_stages {
        let idx = k + 1
        let s_in = scale_in
        let s_c = s_in * carrier_ratio
        let s_p = s_in * planet_world_ratio
        rig = rig.add_revolute(
          name="stage\{idx}_sun",
          target="bldc_actuator_stage\{idx}_sun_",
          axis~,
          pivot_mm=(0.0, 0.0, z_mid),
          match_mode=@cad.MotionMatchMode::Prefix,
          pivot_mode=@cad.MotionPivotMode::World,
          joint_name="bldc_actuator_stage\{idx}_sun_joint",
          fn(t) { theta_in(t) * s_in },
        )
        for i in 0..<planet_count {
          let phase = -two_pi * i.to_double() / planet_count.to_double()
          let px = orbit_r * @math.cos(phase)
          let py = orbit_r * @math.sin(phase)
          rig = rig.add_orbit_spin(
            name="stage\{idx}_planet_\{i}",
            target="bldc_actuator_stage\{idx}_planet_\{i}_",
            orbit_axis=axis,
            orbit_radius_mm=orbit_r,
            initial_phase_rad=phase,
            pivot_mm=(px, py, z_mid),
            match_mode=@cad.MotionMatchMode::Prefix,
            pivot_mode=@cad.MotionPivotMode::World,
            joint_name="bldc_actuator_stage\{idx}_planet_\{i}_joint",
            orbit_angle_fn=fn(t) { theta_in(t) * s_c },
            spin_angle_fn=fn(t) { theta_in(t) * s_p },
          )
        }
        rig = rig.add_revolute(
          name="stage\{idx}_carrier",
          target="bldc_actuator_stage\{idx}_carrier_",
          axis~,
          pivot_mm=(0.0, 0.0, z_mid),
          match_mode=@cad.MotionMatchMode::Prefix,
          pivot_mode=@cad.MotionPivotMode::World,
          joint_name="bldc_actuator_stage\{idx}_carrier_joint",
          fn(t) { theta_in(t) * s_c },
        )
        scale_in = s_c
        z_mid += gear_length_mm + 14.0
      }
    }

    //
    rig
  }

  //
  let omega_mag = two_pi * 2.0 / duration_s
  let tags = ["actuator", "planetary", "bldc"]
  let desc = "Planetary BLDC actuator (Zs=\{sun_teeth}, Zp=\{planet_teeth}, \{effective_stages}-stage) zero-slip Willis kinematics."
  let forward = build_rig(fn(t) { omega_mag * t }).to_clip(
    name="drive_forward",
    label="Drive Forward",
    description=desc,
    duration_s~,
    fps~,
    default_loop=true,
    reversible=true,
    supports_exploded=true,
    tags~,
  )
  let reverse = build_rig(fn(t) { -omega_mag * t }).to_clip(
    name="drive_reverse",
    label="Drive Reverse",
    description=desc + " (reverse rotation)",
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

  //
  // Oscillate the output flange smoothly by +/-60 deg using exact Willis gearing.
  let mut total_ratio = 1.0
  for _ in 0..<effective_stages {
    total_ratio *= 1.0 / carrier_ratio
  }
  let osc_amp_rad = @math.PI / 3.0 * total_ratio
  let oscillate = build_rig(fn(t) {
    osc_amp_rad * @math.sin(two_pi * t / duration_s)
  }).to_clip(
    name="oscillate",
    label="Oscillate",
    description="Smooth sinusoidal +/-60 deg output-hub oscillation through exact planetary Willis kinematics.",
    duration_s~,
    fps~,
    default_loop=true,
    reversible=true,
    supports_exploded=true,
    tags=["actuator", "planetary", "oscillate"],
  )

  //
  [forward, reverse, slow, oscillate]
}
