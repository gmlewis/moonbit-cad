///|
/// Motion clips for `04-knee-joint`.
///
/// Implements exact cascaded 2-stage (28.44:1) Willis planetary kinematics for
/// the A12 knee actuator: motor rotor, rotor adapter, stage-1 sun/planets/carrier,
/// stage-2 sun/planets/carrier, and the 66 mm bolted output flange.

///|
/// Builds the kinematic motion clips (`drive_forward`, `drive_reverse`,
/// `slow_inspection`, `knee_flex`) for `04-knee-joint`.
///
/// Cascades exact Willis planetary ratios across all stages in `stages`,
/// emitting world-frame transforms for every moving link plus named joint tracks
/// (`<gearbox>_motor_rotor_joint` and per-stage sun/planet/carrier joints).
/// All clips set `supports_exploded = true`.
pub fn knee_joint_motions(
  config : @common.GearboxConfig,
  stages : Array[@components.MotorizedStageSpec],
) -> Array[@cad.MotionClip] {
  let name = config.gearbox_name
  let two_pi = 2.0 * @math.PI
  let duration_s = 4.0
  let fps : Int32 = 30
  let axis : (Double, Double, Double) = (0.0, 0.0, 1.0)

  //
  // Build a cascaded multi-stage planetary rig from an input-shaft angle profile.
  let build_rig = fn(theta_in : (Double) -> Double) -> @cad.MotionRig {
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
        theta_in,
      )
      .add_revolute(
        name="rotor_adapter",
        target=name + "_rotor_adapter_",
        axis~,
        pivot_mm=(0.0, 0.0, 0.0),
        match_mode=@cad.MotionMatchMode::Prefix,
        pivot_mode=@cad.MotionPivotMode::World,
        theta_in,
      )

    //
    let mut scale_in = 1.0
    let mut z_cursor = 0.0
    for k in 0..<stages.length() {
      let spec = stages[k]
      let idx = k + 1
      let zs = spec.sun_teeth.to_double()
      let zp = spec.planet_teeth.to_double()
      let zr = (spec.sun_teeth + 2 * spec.planet_teeth).to_double()
      let carrier_ratio = zs / (zs + zr)
      let planet_world_ratio = carrier_ratio - (1.0 - carrier_ratio) * (zs / zp)
      let s_in = scale_in
      let s_c = s_in * carrier_ratio
      let s_p = s_in * planet_world_ratio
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
        fn(t) { theta_in(t) * s_in },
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
          orbit_angle_fn=fn(t) { theta_in(t) * s_c },
          spin_angle_fn=fn(t) { theta_in(t) * s_p },
        )
      }

      //
      // Final carrier link also carries the 66 mm bolted output flange.
      rig = rig.add_revolute(
        name="stage\{idx}_carrier",
        target="\{name}_stage\{idx}_carrier_",
        axis~,
        pivot_mm=(0.0, 0.0, z_mid),
        match_mode=@cad.MotionMatchMode::Prefix,
        pivot_mode=@cad.MotionPivotMode::World,
        joint_name="\{name}_stage\{idx}_carrier_joint",
        fn(t) { theta_in(t) * s_c },
      )
      scale_in = s_c
      z_cursor += spec.gear_length_mm + config.carrier_thickness_mm + 7.5
    }

    //
    rig
  }

  //
  // Compute total reduction so `knee_flex` flexes the output flange 0..90..0 deg.
  let mut total_ratio = 1.0
  for spec in stages {
    let zs = spec.sun_teeth.to_double()
    let zr = (spec.sun_teeth + 2 * spec.planet_teeth).to_double()
    total_ratio *= (zs + zr) / zs
  }
  let omega_mag = two_pi * 4.0 / duration_s
  let tags = ["actuator", "planetary", "knee"]
  let desc = "2-stage 28.44:1 A12 planetary knee actuator cascaded zero-slip Willis kinematics."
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
  let flex_peak_rad = @math.PI / 2.0 * total_ratio
  let knee_flex = build_rig(fn(t) {
    flex_peak_rad * 0.5 * (1.0 - @math.cos(two_pi * t / duration_s))
  }).to_clip(
    name="knee_flex",
    label="Knee Flex",
    description="Smooth 0 to 90 deg knee flexion/extension cycle through cascaded 2-stage Willis kinematics.",
    duration_s~,
    fps~,
    default_loop=true,
    reversible=true,
    supports_exploded=true,
    tags=["actuator", "planetary", "knee", "flex"],
  )

  //
  [forward, reverse, slow, knee_flex]
}
