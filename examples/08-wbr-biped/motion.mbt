///|
fn wbr_smoothstep(u : Double) -> Double {
  let x = if u < 0.0 { 0.0 } else if u > 1.0 { 1.0 } else { u }

  //
  x * x * (3.0 - 2.0 * x)
}

///|
fn wbr_lerp(a : Double, b : Double, u : Double) -> Double {
  a + (b - a) * u
}

///|
fn wbr_pose(
  params : WbrParams,
  l_hip_deg~ : Double,
  r_hip_deg~ : Double,
  l_wheel_rad~ : Double = 0.0,
  r_wheel_rad~ : Double = 0.0,
) -> Map[String, Double] {
  let l_sol = solve_four_bar(params, l_hip_deg)
  let r_sol = solve_four_bar(params, r_hip_deg)
  let pos : Map[String, Double] = Map([])
  pos.set("l_hip_joint", l_sol.hip_joint_rad)
  pos.set("l_knee_joint", l_sol.knee_joint_rad)
  pos.set("l_guide_joint", l_sol.guide_joint_rad)
  pos.set("l_wheel_joint", l_wheel_rad)
  pos.set("r_hip_joint", r_sol.hip_joint_rad)
  pos.set("r_knee_joint", r_sol.knee_joint_rad)
  pos.set("r_guide_joint", r_sol.guide_joint_rad)
  pos.set("r_wheel_joint", r_wheel_rad)

  //
  pos
}

///|
fn wbr_balance_sway_clip(params : WbrParams) -> @cad.MotionClip {
  let dur = 2.4
  let two_pi = 2.0 * @math.PI

  //
  @cad.MotionClip::from_joints(
    name="balance_sway",
    label="Balance Sway",
    description="Alternating 4-bar hip articulation with wheel micro-balancing",
    duration_s=dur,
    fps=30,
    default_loop=true,
    tags=["balance", "posture"],
    fn(t) {
      let s = @math.sin(two_pi * t / dur)
      let c = @math.cos(two_pi * t / dur)
      let l_hip = 35.0 + 11.0 * s
      let r_hip = 35.0 - 11.0 * s
      let micro = 0.42 * c

      //
      wbr_pose(
        params,
        l_hip_deg=l_hip,
        r_hip_deg=r_hip,
        l_wheel_rad=micro,
        r_wheel_rad=micro,
      )
    },
  )
}

///|
fn wbr_roll_forward_clip(params : WbrParams) -> @cad.MotionClip {
  let dur = 2.0
  let two_pi = 2.0 * @math.PI

  //
  @cad.MotionClip::from_joints(
    name="roll_forward",
    label="Roll Forward",
    description="Coordinated wheel drive with dynamic 4-bar pitch and height modulation",
    duration_s=dur,
    fps=30,
    default_loop=true,
    tags=["locomotion", "wheeled"],
    fn(t) {
      let u = t / dur
      let hip = 34.0 + 5.0 * @math.sin(two_pi * u)
      let wheel = two_pi * 2.0 * u

      //
      wbr_pose(
        params,
        l_hip_deg=hip,
        r_hip_deg=hip,
        l_wheel_rad=wheel,
        r_wheel_rad=wheel,
      )
    },
  )
}

///|
fn wbr_crouch_stand_clip(params : WbrParams) -> @cad.MotionClip {
  let dur = 2.4
  let two_pi = 2.0 * @math.PI

  //
  @cad.MotionClip::from_joints(
    name="crouch_stand",
    label="Crouch & Stand",
    description="Symmetric 4-bar hip crouch and tall extension cycle",
    duration_s=dur,
    fps=30,
    default_loop=true,
    tags=["posture", "suspension"],
    fn(t) {
      let wave = 0.5 * (1.0 - @math.cos(two_pi * t / dur))
      let hip = wbr_lerp(12.0, 58.0, wave)

      //
      wbr_pose(params, l_hip_deg=hip, r_hip_deg=hip)
    },
  )
}

///|
fn wbr_hop_clip(params : WbrParams) -> @cad.MotionClip {
  let crouch = @cad.MotionClip::from_joints(
    name="wbr_hop_crouch",
    duration_s=0.4,
    fps=30,
    default_loop=false,
    fn(t) {
      let hip = wbr_lerp(35.0, 12.0, wbr_smoothstep(t / 0.4))
      wbr_pose(params, l_hip_deg=hip, r_hip_deg=hip)
    },
  )
  let launch = @cad.MotionClip::from_joints(
    name="wbr_hop_extend",
    duration_s=0.3,
    fps=30,
    default_loop=false,
    fn(t) {
      let hip = wbr_lerp(12.0, 60.0, wbr_smoothstep(t / 0.3))
      wbr_pose(params, l_hip_deg=hip, r_hip_deg=hip)
    },
  )
  let tuck = @cad.MotionClip::from_joints(
    name="wbr_hop_tuck",
    duration_s=0.4,
    fps=30,
    default_loop=false,
    fn(t) {
      let hip = wbr_lerp(60.0, 22.0, wbr_smoothstep(t / 0.4))
      wbr_pose(params, l_hip_deg=hip, r_hip_deg=hip)
    },
  )
  let recover = @cad.MotionClip::from_joints(
    name="wbr_hop_recover",
    duration_s=0.5,
    fps=30,
    default_loop=false,
    fn(t) {
      let hip = wbr_lerp(22.0, 35.0, wbr_smoothstep(t / 0.5))
      wbr_pose(params, l_hip_deg=hip, r_hip_deg=hip)
    },
  )

  //
  @cad.MotionClip::sequence(
    name="hop",
    label="Vertical Hop",
    description="Rapid 4-bar crouch, explosive hip extension hop, tuck, and cushioned landing",
    [crouch, launch, tuck, recover],
    default_loop=false,
    tags=["dynamic", "jump"],
  )
}

///|
fn wbr_turn_in_place_clip(params : WbrParams) -> @cad.MotionClip {
  let dur = 2.4
  let two_pi = 2.0 * @math.PI

  //
  @cad.MotionClip::from_joints(
    name="turn_in_place",
    label="Turn In Place",
    description="Opposite wheel spin with subtle hip counter-lean",
    duration_s=dur,
    fps=30,
    default_loop=true,
    tags=["locomotion", "steering"],
    fn(t) {
      let u = t / dur
      let lean = 6.5 * @math.sin(two_pi * u)
      let spin = two_pi * u

      //
      wbr_pose(
        params,
        l_hip_deg=35.0 + lean,
        r_hip_deg=35.0 - lean,
        l_wheel_rad=spin,
        r_wheel_rad=-spin,
      )
    },
  )
}

///|
fn wbr_motion_clips(params : WbrParams) -> Array[@cad.MotionClip] {
  [
    wbr_balance_sway_clip(params),
    wbr_roll_forward_clip(params),
    wbr_crouch_stand_clip(params),
    wbr_hop_clip(params),
    wbr_turn_in_place_clip(params),
  ]
}
