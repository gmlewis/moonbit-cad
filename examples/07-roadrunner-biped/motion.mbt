///|
fn rr_smoothstep(u : Double) -> Double {
  let x = if u < 0.0 { 0.0 } else if u > 1.0 { 1.0 } else { u }

  //
  x * x * (3.0 - 2.0 * x)
}

///|
fn rr_lerp(a : Double, b : Double, u : Double) -> Double {
  a + (b - a) * u
}

///|
fn rr_pose_deg(
  l_roll~ : Double,
  r_roll~ : Double,
  l_pitch~ : Double,
  r_pitch~ : Double,
  l_knee~ : Double,
  r_knee~ : Double,
  l_wheel_rad~ : Double = 0.0,
  r_wheel_rad~ : Double = 0.0,
) -> Map[String, Double] {
  let deg = @math.PI / 180.0
  let pos : Map[String, Double] = Map([])
  pos.set("l_hip_roll_joint", l_roll * deg)
  pos.set("r_hip_roll_joint", -r_roll * deg)
  pos.set("l_hip_pitch_joint", l_pitch * deg)
  pos.set("r_hip_pitch_joint", -r_pitch * deg)
  pos.set("l_knee_joint", l_knee * deg)
  pos.set("r_knee_joint", -r_knee * deg)
  pos.set("l_wheel_joint", l_wheel_rad)
  pos.set("r_wheel_joint", -r_wheel_rad)

  //
  pos
}

///|
fn rr_balance_sway_clip() -> @cad.MotionClip {
  let dur = 2.4
  let two_pi = 2.0 * @math.PI

  //
  @cad.MotionClip::from_joints(
    name="balance_sway",
    label="Balance Sway",
    description="Gentle lateral hip-roll sway with alternating knee compensation and wheel micro-balancing",
    duration_s=dur,
    fps=30,
    default_loop=true,
    tags=["balance", "posture"],
    fn(t) {
      let s = @math.sin(two_pi * t / dur)
      let c = @math.cos(two_pi * t / dur)
      let l_roll = 10.0 * s
      let r_roll = -10.0 * s
      let l_pitch = 18.0 + 4.0 * s
      let r_pitch = 18.0 - 4.0 * s
      let l_knee = 36.0 + 8.0 * s
      let r_knee = 36.0 - 8.0 * s
      let wheel = 0.45 * c

      //
      rr_pose_deg(
        l_roll~,
        r_roll~,
        l_pitch~,
        r_pitch~,
        l_knee~,
        r_knee~,
        l_wheel_rad=wheel,
        r_wheel_rad=-wheel,
      )
    },
  )
}

///|
fn rr_roll_forward_clip() -> @cad.MotionClip {
  let dur = 2.0
  let two_pi = 2.0 * @math.PI

  //
  @cad.MotionClip::from_joints(
    name="roll_forward",
    label="Roll Forward",
    description="Coordinated forward wheel propulsion with slight dynamic forward lean",
    duration_s=dur,
    fps=30,
    default_loop=true,
    tags=["locomotion", "wheeled"],
    fn(t) {
      let u = t / dur
      let bob = @math.sin(two_pi * u)
      let pitch = 23.0 + 2.5 * bob
      let knee = 44.0 + 5.0 * bob
      let wheel = two_pi * 2.0 * u

      //
      rr_pose_deg(
        l_roll=0.0,
        r_roll=0.0,
        l_pitch=pitch,
        r_pitch=pitch,
        l_knee=knee,
        r_knee=knee,
        l_wheel_rad=wheel,
        r_wheel_rad=wheel,
      )
    },
  )
}

///|
fn rr_crouch_jump_clip() -> @cad.MotionClip {
  let crouch = @cad.MotionClip::from_joints(
    name="rr_jump_crouch",
    duration_s=0.45,
    fps=30,
    default_loop=false,
    fn(t) {
      let u = rr_smoothstep(t / 0.45)
      let pitch = rr_lerp(18.0, 44.0, u)
      let knee = rr_lerp(36.0, 90.0, u)
      rr_pose_deg(
        l_roll=0.0,
        r_roll=0.0,
        l_pitch=pitch,
        r_pitch=pitch,
        l_knee=knee,
        r_knee=knee,
      )
    },
  )
  let launch = @cad.MotionClip::from_joints(
    name="rr_jump_launch",
    duration_s=0.35,
    fps=30,
    default_loop=false,
    fn(t) {
      let u = rr_smoothstep(t / 0.35)
      let pitch = rr_lerp(44.0, 4.0, u)
      let knee = rr_lerp(90.0, 8.0, u)
      rr_pose_deg(
        l_roll=0.0,
        r_roll=0.0,
        l_pitch=pitch,
        r_pitch=pitch,
        l_knee=knee,
        r_knee=knee,
      )
    },
  )
  let tuck = @cad.MotionClip::from_joints(
    name="rr_jump_tuck",
    duration_s=0.45,
    fps=30,
    default_loop=false,
    fn(t) {
      let u = rr_smoothstep(t / 0.45)
      let pitch = rr_lerp(4.0, 36.0, u)
      let knee = rr_lerp(8.0, 74.0, u)
      rr_pose_deg(
        l_roll=0.0,
        r_roll=0.0,
        l_pitch=pitch,
        r_pitch=pitch,
        l_knee=knee,
        r_knee=knee,
      )
    },
  )
  let land = @cad.MotionClip::from_joints(
    name="rr_jump_land",
    duration_s=0.55,
    fps=30,
    default_loop=false,
    fn(t) {
      let u = rr_smoothstep(t / 0.55)
      let pitch = rr_lerp(36.0, 18.0, u)
      let knee = rr_lerp(74.0, 36.0, u)
      rr_pose_deg(
        l_roll=0.0,
        r_roll=0.0,
        l_pitch=pitch,
        r_pitch=pitch,
        l_knee=knee,
        r_knee=knee,
      )
    },
  )

  //
  @cad.MotionClip::sequence(
    name="crouch_jump",
    label="Crouch Jump",
    description="Deep knee/hip crouch, explosive vertical jump extension, mid-air tuck, and landing",
    [crouch, launch, tuck, land],
    default_loop=false,
    tags=["dynamic", "jump"],
  )
}

///|
fn rr_dance_clip() -> @cad.MotionClip {
  let dur = 3.2
  let two_pi = 2.0 * @math.PI

  //
  @cad.MotionClip::from_joints(
    name="dance",
    label="Groove Dance",
    description="Rhythmic alternating hip-roll and knee groove with counter-rotating wheels",
    duration_s=dur,
    fps=30,
    default_loop=true,
    tags=["demo", "dynamic"],
    fn(t) {
      let beat = two_pi * t / dur
      let bounce = 0.5 * (1.0 - @math.cos(2.0 * beat))
      let sway = @math.sin(beat)
      let l_roll = 14.0 * sway
      let r_roll = -14.0 * sway
      let l_pitch = 18.0 + 12.0 * bounce + 6.0 * sway
      let r_pitch = 18.0 + 12.0 * bounce - 6.0 * sway
      let l_knee = 36.0 + 24.0 * bounce + 10.0 * sway
      let r_knee = 36.0 + 24.0 * bounce - 10.0 * sway
      let twist = 0.85 * @math.sin(2.0 * beat)

      //
      rr_pose_deg(
        l_roll~,
        r_roll~,
        l_pitch~,
        r_pitch~,
        l_knee~,
        r_knee~,
        l_wheel_rad=twist,
        r_wheel_rad=-twist,
      )
    },
  )
}

///|
fn rr_kneel_stand_clip() -> @cad.MotionClip {
  let kneel = @cad.MotionClip::from_joints(
    name="rr_kneel_down",
    duration_s=1.2,
    fps=30,
    default_loop=false,
    fn(t) {
      let u = rr_smoothstep(t / 1.2)
      let roll = rr_lerp(0.0, 14.0, u)
      let pitch = rr_lerp(18.0, 48.0, u)
      let knee = rr_lerp(36.0, 100.0, u)
      rr_pose_deg(
        l_roll=roll,
        r_roll=roll,
        l_pitch=pitch,
        r_pitch=pitch,
        l_knee=knee,
        r_knee=knee,
      )
    },
  )
  let hold = @cad.MotionClip::from_joints(
    name="rr_kneel_hold",
    duration_s=0.6,
    fps=30,
    default_loop=false,
    fn(_t) {
      rr_pose_deg(
        l_roll=14.0,
        r_roll=14.0,
        l_pitch=48.0,
        r_pitch=48.0,
        l_knee=100.0,
        r_knee=100.0,
      )
    },
  )
  let stand = kneel.reversed(name="rr_stand_up", label="Stand Up")

  //
  @cad.MotionClip::sequence(
    name="kneel_stand",
    label="Kneel & Stand",
    description="Smooth descent into a low kneeling stance followed by a controlled stand-up",
    [kneel, hold, stand],
    default_loop=false,
    tags=["posture", "demo"],
  )
}

///|
fn roadrunner_motion_clips() -> Array[@cad.MotionClip] {
  [
    rr_balance_sway_clip(),
    rr_roll_forward_clip(),
    rr_crouch_jump_clip(),
    rr_dance_clip(),
    rr_kneel_stand_clip(),
  ]
}
