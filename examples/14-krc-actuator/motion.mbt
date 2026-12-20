///|
/// Motion clips for `14-krc-actuator`.
///
/// Implements exact 10:1 dual-disk 9-lobe cycloidal reducer kinematics using
/// `MotionRig` with `EccentricDisk` drivers for both 180-degree-phased
/// cycloidal disks (`krc_disk1_`, `krc_disk2_`), coupled to the eccentric input
/// shaft / rotor (`krc_rotor_`) and the two-piece output hub (`krc_output_`).

///|
/// Builds the kinematic motion clips (`drive_forward`, `drive_reverse`,
/// `slow_inspection`, `high_speed`) for `14-krc-actuator`.
///
/// Uses the measured upstream eccentric bore axes (`DISK1_AXIS_X/Y/Z`,
/// `DISK2_AXIS_X/Y/Z`) and 10:1 reduction (`OUTPUT_MIMIC = -0.1`), emitting
/// both world-frame part transforms and named joint tracks (`krc_rotor_joint`,
/// `krc_disk1_joint`, `krc_disk2_joint`, `krc_output_joint`). All clips set
/// `supports_exploded = true`.
fn krc_actuator_motions() -> Array[@cad.MotionClip] {
  let two_pi = 2.0 * @math.PI
  let duration_s = 4.0
  let fps : Int32 = 30
  let axis : (Double, Double, Double) = (0.0, 0.0, 1.0)
  let omega_in_mag = two_pi * 2.0 / duration_s
  let ecc_mm = (DISK1_AXIS_X * DISK1_AXIS_X + DISK1_AXIS_Y * DISK1_AXIS_Y).sqrt()
  let phase1 = @math.atan2(DISK1_AXIS_Y, DISK1_AXIS_X)
  let phase2 = @math.atan2(DISK2_AXIS_Y, DISK2_AXIS_X)

  //
  // Build a dual-disk cycloidal rig parameterized by input direction (+1 or -1).
  let build_rig = fn(sign : Double) -> @cad.MotionRig {
    let omega_in = sign * omega_in_mag
    let omega_out = omega_in * OUTPUT_MIMIC
    @cad.MotionRig::new()
    .add_revolute(
      name="rotor",
      target="krc_rotor_",
      axis~,
      pivot_mm=(0.0, 0.0, ROTOR_AXIS_Z),
      match_mode=@cad.MotionMatchMode::Prefix,
      pivot_mode=@cad.MotionPivotMode::World,
      joint_name="krc_rotor_joint",
      fn(t) { omega_in * t },
    )
    .add_eccentric_disk(
      name="disk1",
      target="krc_disk1_",
      eccentricity_mm=ecc_mm,
      phase_offset_rad=phase1,
      pivot_mm=(DISK1_AXIS_X, DISK1_AXIS_Y, DISK1_AXIS_Z),
      match_mode=@cad.MotionMatchMode::Prefix,
      pivot_mode=@cad.MotionPivotMode::World,
      joint_name="krc_disk1_joint",
      input_angle_fn=fn(t) { omega_in * t },
      disk_angle_fn=fn(t) { omega_out * t },
    )
    .add_eccentric_disk(
      name="disk2",
      target="krc_disk2_",
      eccentricity_mm=ecc_mm,
      phase_offset_rad=phase2,
      pivot_mm=(DISK2_AXIS_X, DISK2_AXIS_Y, DISK2_AXIS_Z),
      match_mode=@cad.MotionMatchMode::Prefix,
      pivot_mode=@cad.MotionPivotMode::World,
      joint_name="krc_disk2_joint",
      input_angle_fn=fn(t) { omega_in * t },
      disk_angle_fn=fn(t) { omega_out * t },
    )
    .add_revolute(
      name="output_hub",
      target="krc_output_",
      axis~,
      pivot_mm=(0.0, 0.0, OUTPUT_AXIS_Z),
      match_mode=@cad.MotionMatchMode::Prefix,
      pivot_mode=@cad.MotionPivotMode::World,
      joint_name="krc_output_joint",
      fn(t) { omega_out * t },
    )
  }

  //
  let tags = ["actuator", "cycloidal", "krc"]
  let desc = "10:1 dual-disk 9-lobe KRC cycloidal actuator eccentric kinematics."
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
    description=desc + " (reverse input)",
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
