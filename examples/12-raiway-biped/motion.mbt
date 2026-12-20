///|
fn raiway_smoothstep(u : Double) -> Double {
  let x = if u < 0.0 { 0.0 } else if u > 1.0 { 1.0 } else { u }

  //
  x * x * (3.0 - 2.0 * x)
}

///|
fn raiway_lerp(a : Double, b : Double, u : Double) -> Double {
  a + (b - a) * u
}

///|
fn raiway_pose(
  params : RaiwayParams,
  dz_l~ : Double,
  dz_r~ : Double,
  wheel_l~ : Double = 0.0,
  wheel_r~ : Double = 0.0,
) -> Map[String, Double] {
  let ik_l = solve_leg_ik(params, dz_l)
  let ik_r = solve_leg_ik(params, dz_r)
  let pos : Map[String, Double] = Map([])
  pos.set("hip_left", ik_l.hip_rad)
  pos.set("knee_left", ik_l.knee_rad)
  pos.set("wheel_left", wheel_l)
  pos.set("hip_right", ik_r.hip_rad)
  pos.set("knee_right", ik_r.knee_rad)
  pos.set("wheel_right", wheel_r)

  //
  pos
}

///|
fn raiway_roll_forward_clip(params : RaiwayParams) -> @cad.MotionClip {
  let dur = 2.0
  let two_pi = 2.0 * @math.PI
  let stand_dz = standing_leg_drop_mm(params)

  //
  @cad.MotionClip::from_joints(
    name="roll_forward",
    label="Roll Forward",
    description="Large-wheel forward cruise with balanced torso posture and gentle suspension",
    duration_s=dur,
    fps=30,
    default_loop=true,
    tags=["locomotion", "wheeled"],
    fn(t) {
      let u = t / dur
      let dz = stand_dz + 12.0 * @math.sin(two_pi * u)
      let wheel = two_pi * 2.0 * u

      //
      raiway_pose(params, dz_l=dz, dz_r=dz, wheel_l=wheel, wheel_r=wheel)
    },
  )
}

///|
fn raiway_crouch_stand_clip(params : RaiwayParams) -> @cad.MotionClip {
  let dur = 2.6
  let two_pi = 2.0 * @math.PI
  let stand_dz = standing_leg_drop_mm(params)

  //
  @cad.MotionClip::from_joints(
    name="crouch_stand",
    label="Crouch & Stand",
    description="Coordinated hip and knee crouch and tall extension cycle",
    duration_s=dur,
    fps=30,
    default_loop=true,
    tags=["posture", "suspension"],
    fn(t) {
      let wave = 0.5 * (1.0 - @math.cos(two_pi * t / dur))
      let dz = raiway_lerp(stand_dz - 115.0, stand_dz + 125.0, wave)

      //
      raiway_pose(params, dz_l=dz, dz_r=dz)
    },
  )
}

///|
fn raiway_balance_sway_clip(params : RaiwayParams) -> @cad.MotionClip {
  let dur = 2.4
  let two_pi = 2.0 * @math.PI
  let stand_dz = standing_leg_drop_mm(params)

  //
  @cad.MotionClip::from_joints(
    name="balance_sway",
    label="Balance Sway",
    description="Alternating leg height articulation with wheel counter-stabilization",
    duration_s=dur,
    fps=30,
    default_loop=true,
    tags=["balance", "posture"],
    fn(t) {
      let s = @math.sin(two_pi * t / dur)
      let c = @math.cos(two_pi * t / dur)
      let dz_l = stand_dz + 55.0 * s
      let dz_r = stand_dz - 55.0 * s
      let stab = 0.45 * c

      //
      raiway_pose(params, dz_l~, dz_r~, wheel_l=stab, wheel_r=stab)
    },
  )
}

///|
fn raiway_step_turn_clip(params : RaiwayParams) -> @cad.MotionClip {
  let dur = 2.8
  let two_pi = 2.0 * @math.PI
  let stand_dz = standing_leg_drop_mm(params)

  //
  @cad.MotionClip::from_joints(
    name="step_turn",
    label="Step Turn",
    description="Differential wheel turn paired with alternating hip/knee weight shift",
    duration_s=dur,
    fps=30,
    default_loop=true,
    tags=["locomotion", "steering"],
    fn(t) {
      let u = t / dur
      let shift = 45.0 * @math.sin(two_pi * u)
      let spin = two_pi * u

      //
      raiway_pose(
        params,
        dz_l=stand_dz + shift,
        dz_r=stand_dz - shift,
        wheel_l=spin,
        wheel_r=-spin,
      )
    },
  )
}

///|
fn raiway_jump_prep_clip(params : RaiwayParams) -> @cad.MotionClip {
  let stand_dz = standing_leg_drop_mm(params)
  let crouch = @cad.MotionClip::from_joints(
    name="raiway_jump_crouch",
    duration_s=0.5,
    fps=30,
    default_loop=false,
    fn(t) {
      let dz = raiway_lerp(
        stand_dz,
        stand_dz - 120.0,
        raiway_smoothstep(t / 0.5),
      )
      raiway_pose(params, dz_l=dz, dz_r=dz)
    },
  )
  let launch = @cad.MotionClip::from_joints(
    name="raiway_jump_launch",
    duration_s=0.35,
    fps=30,
    default_loop=false,
    fn(t) {
      let dz = raiway_lerp(
        stand_dz - 120.0,
        stand_dz + 135.0,
        raiway_smoothstep(t / 0.35),
      )
      raiway_pose(params, dz_l=dz, dz_r=dz)
    },
  )
  let tuck = @cad.MotionClip::from_joints(
    name="raiway_jump_tuck",
    duration_s=0.4,
    fps=30,
    default_loop=false,
    fn(t) {
      let dz = raiway_lerp(
        stand_dz + 135.0,
        stand_dz - 45.0,
        raiway_smoothstep(t / 0.4),
      )
      raiway_pose(params, dz_l=dz, dz_r=dz)
    },
  )
  let settle = @cad.MotionClip::from_joints(
    name="raiway_jump_settle",
    duration_s=0.55,
    fps=30,
    default_loop=false,
    fn(t) {
      let dz = raiway_lerp(
        stand_dz - 45.0,
        stand_dz,
        raiway_smoothstep(t / 0.55),
      )
      raiway_pose(params, dz_l=dz, dz_r=dz)
    },
  )

  //
  @cad.MotionClip::sequence(
    name="jump_prep",
    label="Jump Launch",
    description="Deep IK crouch, explosive vertical launch extension, mid-air tuck, and settle",
    [crouch, launch, tuck, settle],
    default_loop=false,
    tags=["dynamic", "jump"],
  )
}

///|
fn raiway_motion_clips(params : RaiwayParams) -> Array[@cad.MotionClip] {
  [
    raiway_roll_forward_clip(params),
    raiway_crouch_stand_clip(params),
    raiway_balance_sway_clip(params),
    raiway_step_turn_clip(params),
    raiway_jump_prep_clip(params),
  ]
}
