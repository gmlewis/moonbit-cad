///|
/// Motion clips for `13-home-blinds`.
///
/// Implements kinematic pinch-capstan cord-tilt animations (`tilt_open`,
/// `tilt_close`, `tilt_cycle`) rotating the drive wheel, carrier/hub, planetary
/// gear stage (when geared: 4:1 herringbone planetary, 12T sun / 4x 12T planets
/// / 36T ring), sun clamp hub, and motor rotor about the capstan axis (`+X`),
/// while emitting the `capstan_joint` joint track.

///|
/// Builds the kinematic motion clips (`tilt_open`, `tilt_close`, `tilt_cycle`)
/// for `13-home-blinds`.
///
/// Uses the exact drive ratio for the selected motor (`4.0:1` planetary Willis
/// kinematics for `Micro3Ph` / `A2212`, or `1.0:1` direct drive for `Bldc5010`).
/// All clips set `supports_exploded = true`.
pub fn home_blinds_motions(params : BlindsParams) -> Array[@cad.MotionClip] {
  let lay = blinds_layout(params)
  let two_pi = 2.0 * @math.PI
  let fps : Int32 = 30
  let axis : (Double, Double, Double) = (1.0, 0.0, 0.0)
  let travel_half_rad = params.capstan_travel_rad() / 2.0
  let ratio = params.gear_ratio()
  let gear_x_mid = lay.gear_x0 + gear_face_mm / 2.0

  //
  // Build a kinematic rig driven by a capstan angle profile `theta_capstan(t)`.
  let build_rig = fn(theta_capstan : (Double) -> Double) -> @cad.MotionRig {
    let theta_motor = fn(t) { theta_capstan(t) * ratio }
    let mut rig = @cad.MotionRig::new()

    //
    // 1. Motor rotor bell, cap, and shaft about the +X axis.
    match params.motor {
      Micro3Ph =>
        rig = rig
          .add_revolute(
            name="motor_rotor_bell",
            target="micro3ph_rotor_bell",
            axis~,
            pivot_mm=(0.0, 0.0, 0.0),
            match_mode=@cad.MotionMatchMode::Contains,
            pivot_mode=@cad.MotionPivotMode::World,
            theta_motor,
          )
          .add_revolute(
            name="motor_rotor_cap",
            target="micro3ph_rotor_cap",
            axis~,
            pivot_mm=(0.0, 0.0, 0.0),
            match_mode=@cad.MotionMatchMode::Contains,
            pivot_mode=@cad.MotionPivotMode::World,
            theta_motor,
          )
          .add_revolute(
            name="motor_shaft",
            target="micro3ph_shaft",
            axis~,
            pivot_mm=(0.0, 0.0, 0.0),
            match_mode=@cad.MotionMatchMode::Contains,
            pivot_mode=@cad.MotionPivotMode::World,
            theta_motor,
          )
      A2212 =>
        rig = rig
          .add_revolute(
            name="motor_rotor_bell",
            target="a2212_bell",
            axis~,
            pivot_mm=(0.0, 0.0, 0.0),
            match_mode=@cad.MotionMatchMode::Contains,
            pivot_mode=@cad.MotionPivotMode::World,
            theta_motor,
          )
          .add_revolute(
            name="motor_shaft",
            target="a2212_shaft",
            axis~,
            pivot_mm=(0.0, 0.0, 0.0),
            match_mode=@cad.MotionMatchMode::Contains,
            pivot_mode=@cad.MotionPivotMode::World,
            theta_motor,
          )
      Bldc5010 =>
        rig = rig
          .add_revolute(
            name="motor_rotor_bell_ring",
            target="m5010_bell_ring",
            axis~,
            pivot_mm=(0.0, 0.0, 0.0),
            match_mode=@cad.MotionMatchMode::Contains,
            pivot_mode=@cad.MotionPivotMode::World,
            theta_motor,
          )
          .add_revolute(
            name="motor_rotor_bell_cap",
            target="m5010_bell_cap",
            axis~,
            pivot_mm=(0.0, 0.0, 0.0),
            match_mode=@cad.MotionMatchMode::Contains,
            pivot_mode=@cad.MotionPivotMode::World,
            theta_motor,
          )
          .add_revolute(
            name="motor_shaft",
            target="m5010_shaft",
            axis~,
            pivot_mm=(0.0, 0.0, 0.0),
            match_mode=@cad.MotionMatchMode::Contains,
            pivot_mode=@cad.MotionPivotMode::World,
            theta_motor,
          )
    }

    //
    // 2. Geared 4:1 planetary stage (12T sun, 4x 12T planets, 36T ring).
    if params.uses_gearbox() {
      let zs = 12.0
      let zp = 12.0
      let zr = 36.0
      let carrier_ratio = zs / (zs + zr)
      let planet_world_ratio = carrier_ratio - (1.0 - carrier_ratio) * (zs / zp)
      let orbit_r = CARRIER_PIN_RADIUS_MM
      rig = rig
        .add_revolute(
          name="sun_clamp_hub",
          target="sun_clamp_",
          axis~,
          pivot_mm=(gear_x_mid, 0.0, 0.0),
          match_mode=@cad.MotionMatchMode::Prefix,
          pivot_mode=@cad.MotionPivotMode::World,
          theta_motor,
        )
        .add_revolute(
          name="sun_gear",
          target="herringbone-planetary-m1-z12/sun",
          axis~,
          pivot_mm=(gear_x_mid, 0.0, 0.0),
          match_mode=@cad.MotionMatchMode::Contains,
          pivot_mode=@cad.MotionPivotMode::World,
          theta_motor,
        )

      //
      // Planet centers in the YZ plane perpendicular to +X (u = +Y, v = +Z):
      // planet-1: (0, -12) -> -pi/2; planet-2: (-12, 0) -> pi;
      // planet-3: (0, +12) -> +pi/2; planet-4: (+12, 0) -> 0.
      let planet_phases : Array[(Int32, Double)] = [
        (1, -@math.PI / 2.0),
        (2, @math.PI),
        (3, @math.PI / 2.0),
        (4, 0.0),
      ]
      for entry in planet_phases {
        let (pidx, phase) = entry
        let py = orbit_r * @math.cos(phase)
        let pz = orbit_r * @math.sin(phase)
        rig = rig.add_orbit_spin(
          name="planet_\{pidx}",
          target="herringbone-planetary-m1-z12/planet-\{pidx}",
          orbit_axis=axis,
          orbit_radius_mm=orbit_r,
          initial_phase_rad=phase,
          pivot_mm=(gear_x_mid, py, pz),
          match_mode=@cad.MotionMatchMode::Contains,
          pivot_mode=@cad.MotionPivotMode::World,
          orbit_angle_fn=theta_capstan,
          spin_angle_fn=fn(t) { theta_motor(t) * planet_world_ratio },
        )
      }

      //
      rig = rig
        .add_revolute(
          name="carrier",
          target="carrier_",
          axis~,
          pivot_mm=(lay.capstan_axis_x, 0.0, 0.0),
          match_mode=@cad.MotionMatchMode::Prefix,
          pivot_mode=@cad.MotionPivotMode::World,
          joint_name="capstan_joint",
          theta_capstan,
        )
        .add_revolute(
          name="drive_wheel",
          target="drive_wheel_",
          axis~,
          pivot_mm=(lay.capstan_axis_x, 0.0, 0.0),
          match_mode=@cad.MotionMatchMode::Prefix,
          pivot_mode=@cad.MotionPivotMode::World,
          theta_capstan,
        )
    } else {
      // Direct drive (5010): drive wheel is the capstan_joint link directly.
      rig = rig.add_revolute(
        name="drive_wheel",
        target="drive_wheel_",
        axis~,
        pivot_mm=(lay.capstan_axis_x, 0.0, 0.0),
        match_mode=@cad.MotionMatchMode::Prefix,
        pivot_mode=@cad.MotionPivotMode::World,
        joint_name="capstan_joint",
        theta_capstan,
      )
    }

    //
    rig
  }

  //
  // 1. Tilt open: smooth cosine S-curve from 0 to +travel_half_rad.
  let open_dur = 2.5
  let tilt_open = build_rig(fn(t) {
    let u = t / open_dur
    let clamped = if u < 0.0 { 0.0 } else if u > 1.0 { 1.0 } else { u }
    travel_half_rad * 0.5 * (1.0 - @math.cos(@math.PI * clamped))
  }).to_clip(
    name="tilt_open",
    label="Tilt Open",
    description="Smooth pinch-capstan rotation tilting the Venetian blind slats open.",
    duration_s=open_dur,
    fps~,
    default_loop=false,
    reversible=true,
    supports_exploded=true,
    tags=["actuator", "capstan", "blinds", "open"],
  )

  //
  // 2. Tilt close: smooth cosine S-curve from 0 to -travel_half_rad.
  let tilt_close = build_rig(fn(t) {
    let u = t / open_dur
    let clamped = if u < 0.0 { 0.0 } else if u > 1.0 { 1.0 } else { u }
    -travel_half_rad * 0.5 * (1.0 - @math.cos(@math.PI * clamped))
  }).to_clip(
    name="tilt_close",
    label="Tilt Close",
    description="Smooth pinch-capstan rotation tilting the Venetian blind slats closed.",
    duration_s=open_dur,
    fps~,
    default_loop=false,
    reversible=true,
    supports_exploded=true,
    tags=["actuator", "capstan", "blinds", "close"],
  )

  //
  // 3. Tilt cycle: continuous open-to-closed-to-open sinusoidal sweep.
  let cycle_dur = 5.0
  let tilt_cycle = build_rig(fn(t) {
    travel_half_rad * @math.sin(two_pi * t / cycle_dur)
  }).to_clip(
    name="tilt_cycle",
    label="Tilt Cycle",
    description="Full continuous open/close blind-tilt cycle with coupled motor and planetary gear train.",
    duration_s=cycle_dur,
    fps~,
    default_loop=true,
    reversible=true,
    supports_exploded=true,
    tags=["actuator", "capstan", "blinds", "cycle"],
  )

  //
  [tilt_open, tilt_close, tilt_cycle]
}
