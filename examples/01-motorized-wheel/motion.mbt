///|
/// Motion clips for `01-motorized-wheel`.
///
/// Implements zero-slip Willis planetary kinematics for the 1-stage (5.33:1)
/// A12 motorized wheel drive: motor rotor, rotor adapter, stage-1 sun, four
/// orbiting/spinning planets, carrier, output hub, tire mount, and 7-inch tire.

///|
/// Builds the kinematic motion clips (`drive_forward`, `drive_reverse`,
/// `slow_inspection`, `high_speed`) for `01-motorized-wheel`.
///
/// Uses the exact Willis planetary ratios for each stage in `stages` and emits
/// both per-part world-frame transforms (matching the compiled STEP/glTF node
/// prefixes) and named joint tracks (`<gearbox>_motor_rotor_joint`,
/// `<gearbox>_stage<k>_sun_joint`, `<gearbox>_stage<k>_planet_<i>_joint`, and
/// `<gearbox>_stage<k>_carrier_joint`). All clips set `supports_exploded = true`.
pub fn wheel_motions(
  config : @common.GearboxConfig,
  stages : Array[@components.MotorizedStageSpec],
) -> Array[@cad.MotionClip] {
  let name = config.gearbox_name
  let two_pi = 2.0 * @math.PI
  let duration_s = 4.0
  let fps : Int32 = 30
  let axis : (Double, Double, Double) = (0.0, 0.0, 1.0)
  let sun_turns_per_cycle = 2.0
  let omega_in_mag = two_pi * sun_turns_per_cycle / duration_s

  //
  // Build a hierarchical rig parameterized by input direction (+1 or -1).
  let build_rig = fn(sign : Double) -> @cad.MotionRig {
    let omega_0 = sign * omega_in_mag
    let rotor_joint = name + "_motor_rotor_joint"
    let mut rig = @cad.MotionRig::new()
      .add_revolute(
        name="motor_rotor",
        target=name + "_motor_rotor_",
        axis~,
        pivot_mm=(0.0, 0.0, 0.0),
        match_mode=@cad.MotionMatchMode::Prefix,
        pivot_mode=@cad.MotionPivotMode::World,
        joint_name=rotor_joint,
        fn(t) { omega_0 * t },
      )
      .add_revolute(
        name="rotor_adapter",
        target=name + "_rotor_adapter_",
        axis~,
        pivot_mm=(0.0, 0.0, 0.0),
        match_mode=@cad.MotionMatchMode::Prefix,
        pivot_mode=@cad.MotionPivotMode::World,
        fn(t) { omega_0 * t },
      )

    //
    // Cascade Willis planetary kinematics across all configured stages.
    let mut omega_in = omega_0
    let mut z_cursor = 0.0
    for k in 0..<stages.length() {
      let spec = stages[k]
      let idx = k + 1
      let zs = spec.sun_teeth.to_double()
      let zp = spec.planet_teeth.to_double()
      let zr = (spec.sun_teeth + 2 * spec.planet_teeth).to_double()
      let carrier_ratio = zs / (zs + zr)
      let planet_world_ratio = carrier_ratio - (1.0 - carrier_ratio) * (zs / zp)
      let omega_s = omega_in
      let omega_c = omega_s * carrier_ratio
      let omega_p = omega_s * planet_world_ratio
      let orbit_r = spec.module_mm * (zs + zp) / 2.0
      let z_mid = z_cursor + spec.gear_length_mm / 2.0

      //
      rig = rig.add_revolute(
        name="stage\{idx}_sun",
        target="\{name}_stage\{idx}_sun_",
        axis~,
        pivot_mm=(0.0, 0.0, z_mid),
        match_mode=@cad.MotionMatchMode::Prefix,
        pivot_mode=@cad.MotionPivotMode::World,
        joint_name="\{name}_stage\{idx}_sun_joint",
        fn(t) { omega_s * t },
      )

      //
      let count = spec.planet_count
      for i in 0..<count {
        let phase = -two_pi * i.to_double() / count.to_double()
        let px = orbit_r * @math.cos(phase)
        let py = orbit_r * @math.sin(phase)
        rig = rig.add_orbit_spin(
          name="stage\{idx}_planet_\{i}",
          target="\{name}_stage\{idx}_planet_\{i}_",
          orbit_axis=axis,
          orbit_radius_mm=orbit_r,
          initial_phase_rad=phase,
          pivot_mm=(px, py, z_mid),
          match_mode=@cad.MotionMatchMode::Prefix,
          pivot_mode=@cad.MotionPivotMode::World,
          joint_name="\{name}_stage\{idx}_planet_\{i}_joint",
          orbit_angle_fn=fn(t) { omega_c * t },
          spin_angle_fn=fn(t) { omega_p * t },
        )
      }

      //
      // Carrier link also contains the output hub, tire mount, and 7-inch tire.
      rig = rig.add_revolute(
        name="stage\{idx}_carrier",
        target="\{name}_stage\{idx}_carrier_",
        axis~,
        pivot_mm=(0.0, 0.0, z_mid),
        match_mode=@cad.MotionMatchMode::Prefix,
        pivot_mode=@cad.MotionPivotMode::World,
        joint_name="\{name}_stage\{idx}_carrier_joint",
        fn(t) { omega_c * t },
      )
      omega_in = omega_c
      z_cursor += spec.gear_length_mm + config.carrier_thickness_mm + 7.5
    }

    //
    rig
  }

  //
  let tags = ["actuator", "planetary", "wheel"]
  let desc = "1-stage 5.33:1 A12 planetary motorized wheel drive zero-slip Willis kinematics."
  let forward = build_rig(1.0).to_clip(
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
  let reverse = build_rig(-1.0).to_clip(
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
  let fast = forward.time_scaled(2.5, name="high_speed", label="High Speed")

  //
  [forward, reverse, slow, fast]
}
