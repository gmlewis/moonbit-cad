///|
fn fox_smoothstep(u : Double) -> Double {
  let x = if u < 0.0 { 0.0 } else if u > 1.0 { 1.0 } else { u }

  //
  x * x * (3.0 - 2.0 * x)
}

///|
fn fox_lerp(a : Double, b : Double, u : Double) -> Double {
  a + (b - a) * u
}

///|
fn fox_pose(
  params : FoxBotParams,
  lf_deg~ : Double,
  rf_deg~ : Double,
  rr_deg~ : Double,
  lr_deg~ : Double,
  wheel_rad~ : Double = 0.0,
) -> Map[String, Double] {
  let legs : Array[(String, Double)] = [
    ("lf", lf_deg),
    ("rf", rf_deg),
    ("rr", rr_deg),
    ("lr", lr_deg),
  ]
  let pos : Map[String, Double] = Map([])
  for entry in legs {
    let (prefix, deg) = entry
    let clamped = fox_clamp(deg, 22.9, 57.9)
    let sol = solve_fox_leg(params, clamped)
    pos.set(prefix + "_hip_joint", sol.hip_joint_rad)
    pos.set(prefix + "_knee_joint", sol.knee_joint_rad)
    pos.set(prefix + "_guide_joint", sol.guide_joint_rad)
    pos.set(prefix + "_wheel_joint", wheel_rad)
  }

  //
  pos
}

///|
fn fox_cruise_roll_clip(params : FoxBotParams) -> @cad.MotionClip {
  let dur = 2.0
  let two_pi = 2.0 * @math.PI

  //
  @cad.MotionClip::from_joints(
    name="cruise_roll",
    label="Cruise Roll",
    description="Smooth wheeled cruise across all four wheels with subtle suspension breathing",
    duration_s=dur,
    fps=30,
    default_loop=true,
    tags=["locomotion", "wheeled"],
    fn(t) {
      let u = t / dur
      let h = 40.4 + 2.5 * @math.sin(two_pi * u)
      let wheel = two_pi * 2.0 * u

      //
      fox_pose(params, lf_deg=h, rf_deg=h, rr_deg=h, lr_deg=h, wheel_rad=wheel)
    },
  )
}

///|
fn fox_active_suspension_clip(params : FoxBotParams) -> @cad.MotionClip {
  let dur = 2.8
  let two_pi = 2.0 * @math.PI

  //
  @cad.MotionClip::from_joints(
    name="active_suspension",
    label="Active Suspension",
    description="Independent phase-shifted four-corner terrain absorption while rolling forward",
    duration_s=dur,
    fps=30,
    default_loop=true,
    tags=["suspension", "locomotion"],
    fn(t) {
      let u = t / dur
      let amp = 13.0
      let lf = 40.4 + amp * @math.sin(two_pi * u)
      let rf = 40.4 + amp * @math.sin(two_pi * (u + 0.25))
      let rr = 40.4 + amp * @math.sin(two_pi * (u + 0.5))
      let lr = 40.4 + amp * @math.sin(two_pi * (u + 0.75))
      let wheel = two_pi * 2.0 * u

      //
      fox_pose(
        params,
        lf_deg=lf,
        rf_deg=rf,
        rr_deg=rr,
        lr_deg=lr,
        wheel_rad=wheel,
      )
    },
  )
}

///|
fn fox_crouch_stand_clip(params : FoxBotParams) -> @cad.MotionClip {
  let dur = 2.4
  let two_pi = 2.0 * @math.PI

  //
  @cad.MotionClip::from_joints(
    name="crouch_stand",
    label="Crouch & Stand",
    description="Symmetric four-leg pantograph squat and tall extension cycle",
    duration_s=dur,
    fps=30,
    default_loop=true,
    tags=["posture", "suspension"],
    fn(t) {
      let wave = 0.5 * (1.0 - @math.cos(two_pi * t / dur))
      let h = fox_lerp(24.0, 56.0, wave)

      //
      fox_pose(params, lf_deg=h, rf_deg=h, rr_deg=h, lr_deg=h)
    },
  )
}

///|
fn fox_hop_clip(params : FoxBotParams) -> @cad.MotionClip {
  let crouch = @cad.MotionClip::from_joints(
    name="fox_hop_crouch",
    duration_s=0.4,
    fps=30,
    default_loop=false,
    fn(t) {
      let h = fox_lerp(40.4, 24.0, fox_smoothstep(t / 0.4))
      fox_pose(params, lf_deg=h, rf_deg=h, rr_deg=h, lr_deg=h)
    },
  )
  let launch = @cad.MotionClip::from_joints(
    name="fox_hop_launch",
    duration_s=0.3,
    fps=30,
    default_loop=false,
    fn(t) {
      let h = fox_lerp(24.0, 57.0, fox_smoothstep(t / 0.3))
      fox_pose(params, lf_deg=h, rf_deg=h, rr_deg=h, lr_deg=h)
    },
  )
  let tuck = @cad.MotionClip::from_joints(
    name="fox_hop_tuck",
    duration_s=0.4,
    fps=30,
    default_loop=false,
    fn(t) {
      let h = fox_lerp(57.0, 30.0, fox_smoothstep(t / 0.4))
      fox_pose(params, lf_deg=h, rf_deg=h, rr_deg=h, lr_deg=h)
    },
  )
  let land = @cad.MotionClip::from_joints(
    name="fox_hop_land",
    duration_s=0.5,
    fps=30,
    default_loop=false,
    fn(t) {
      let h = fox_lerp(30.0, 40.4, fox_smoothstep(t / 0.5))
      fox_pose(params, lf_deg=h, rf_deg=h, rr_deg=h, lr_deg=h)
    },
  )

  //
  @cad.MotionClip::sequence(
    name="hop",
    label="Quadruped Hop",
    description="Synchronized four-leg crouch, launch extension, tuck, and cushioned landing",
    [crouch, launch, tuck, land],
    default_loop=false,
    tags=["dynamic", "jump"],
  )
}

///|
fn fox_tilt_roll_clip(params : FoxBotParams) -> @cad.MotionClip {
  let dur = 2.8
  let two_pi = 2.0 * @math.PI

  //
  @cad.MotionClip::from_joints(
    name="tilt_roll",
    label="Active Roll Banking",
    description="Left/right active roll banking for high-speed cornering while rolling",
    duration_s=dur,
    fps=30,
    default_loop=true,
    tags=["suspension", "cornering"],
    fn(t) {
      let u = t / dur
      let bank = 14.0 * @math.sin(two_pi * u)
      let left_h = 40.4 + bank
      let right_h = 40.4 - bank
      let wheel = two_pi * 2.0 * u

      //
      fox_pose(
        params,
        lf_deg=left_h,
        rf_deg=right_h,
        rr_deg=right_h,
        lr_deg=left_h,
        wheel_rad=wheel,
      )
    },
  )
}

///|
fn fox_motion_clips(params : FoxBotParams) -> Array[@cad.MotionClip] {
  [
    fox_cruise_roll_clip(params),
    fox_active_suspension_clip(params),
    fox_crouch_stand_clip(params),
    fox_hop_clip(params),
    fox_tilt_roll_clip(params),
  ]
}
