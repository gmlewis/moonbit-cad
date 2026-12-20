///|
fn galileo_smoothstep(u : Double) -> Double {
  let x = if u < 0.0 { 0.0 } else if u > 1.0 { 1.0 } else { u }

  //
  x * x * (3.0 - 2.0 * x)
}

///|
fn galileo_lerp(a : Double, b : Double, u : Double) -> Double {
  a + (b - a) * u
}

///|
fn galileo_set_leg(
  pos : Map[String, Double],
  prefix : String,
  hip_pitch_deg~ : Double,
  hip_swivel_deg~ : Double,
  knee_deg~ : Double,
  wheel_rad~ : Double,
  wheeled~ : Bool,
) -> Unit {
  let deg = @math.PI / 180.0
  let is_front = prefix == "fl" || prefix == "fr"
  let side = if prefix == "fl" || prefix == "rl" { 1.0 } else { -1.0 }
  let front_sign = if is_front { 1.0 } else { -1.0 }

  //
  pos.set("\{prefix}_hip_pitch_joint", hip_pitch_deg * front_sign * deg * side)
  pos.set(
    "\{prefix}_hip_swivel_joint",
    -hip_swivel_deg * side * front_sign * deg,
  )
  pos.set("\{prefix}_knee_joint", knee_deg * front_sign * deg * side)
  if wheeled {
    pos.set("\{prefix}_wheel_joint", wheel_rad * side)
  }
}

///|
fn galileo_all_legs_pose(
  hip_pitch_deg~ : Double,
  hip_swivel_deg~ : Double = 0.0,
  knee_deg~ : Double,
  wheel_rad~ : Double = 0.0,
  wheeled~ : Bool = true,
) -> Map[String, Double] {
  let pos : Map[String, Double] = Map([])
  for prefix in ["fl", "fr", "rl", "rr"] {
    galileo_set_leg(
      pos,
      prefix,
      hip_pitch_deg~,
      hip_swivel_deg~,
      knee_deg~,
      wheel_rad~,
      wheeled~,
    )
  }

  //
  pos
}

///|
fn galileo_walk_clip(wheeled~ : Bool) -> @cad.MotionClip {
  let dur = 2.4
  let two_pi = 2.0 * @math.PI
  let legs : Array[(String, Double)] = [
    ("fl", 0.0),
    ("rr", 0.25),
    ("fr", 0.5),
    ("rl", 0.75),
  ]

  //
  @cad.MotionClip::from_joints(
    name="walk",
    label="Quadruped Walk",
    description="Alternating four-beat quadruped gait with coordinated hip/knee lift and wheel roll",
    duration_s=dur,
    fps=30,
    default_loop=true,
    tags=["locomotion", "gait", "quadruped"],
    fn(t) {
      let pos : Map[String, Double] = Map([])
      let base_wheel = two_pi * (t / dur)
      for entry in legs {
        let (prefix, phase_off) = entry
        let phase = two_pi * (t / dur + phase_off)
        let swing = @math.sin(phase)
        let lift = if swing > 0.0 { swing } else { 0.0 }
        let hip_pitch = 56.0 + 14.0 * @math.cos(phase) - 6.0 * lift
        let knee = -72.0 - 24.0 * lift
        let wheel = base_wheel + 0.35 * lift
        galileo_set_leg(
          pos,
          prefix,
          hip_pitch_deg=hip_pitch,
          hip_swivel_deg=0.0,
          knee_deg=knee,
          wheel_rad=wheel,
          wheeled~,
        )
      }

      //
      pos
    },
  )
}

///|
fn galileo_trot_clip(wheeled~ : Bool) -> @cad.MotionClip {
  let dur = 1.4
  let two_pi = 2.0 * @math.PI
  let legs : Array[(String, Double)] = [
    ("fl", 0.0),
    ("rr", 0.0),
    ("fr", 0.5),
    ("rl", 0.5),
  ]

  //
  @cad.MotionClip::from_joints(
    name="trot",
    label="Diagonal Trot",
    description="Dynamic diagonal-pair trot gait (FL+RR and FR+RL) with brisk leg lift",
    duration_s=dur,
    fps=30,
    default_loop=true,
    tags=["locomotion", "gait", "dynamic"],
    fn(t) {
      let pos : Map[String, Double] = Map([])
      let base_wheel = two_pi * 1.5 * (t / dur)
      for entry in legs {
        let (prefix, phase_off) = entry
        let phase = two_pi * (t / dur + phase_off)
        let s = @math.sin(phase)
        let lift = if s > 0.0 { s } else { 0.0 }
        let hip_pitch = 54.0 + 18.0 * @math.cos(phase) - 8.0 * lift
        let knee = -70.0 - 30.0 * lift
        galileo_set_leg(
          pos,
          prefix,
          hip_pitch_deg=hip_pitch,
          hip_swivel_deg=0.0,
          knee_deg=knee,
          wheel_rad=base_wheel,
          wheeled~,
        )
      }

      //
      pos
    },
  )
}

///|
fn galileo_cruise_roll_clip(wheeled~ : Bool) -> @cad.MotionClip {
  let dur = 2.0
  let two_pi = 2.0 * @math.PI
  let legs : Array[(String, Double)] = [
    ("fl", 0.0),
    ("fr", 0.15),
    ("rl", 0.5),
    ("rr", 0.65),
  ]

  //
  @cad.MotionClip::from_joints(
    name="cruise_roll",
    label="Cruise Roll",
    description="Wheeled rolling locomotion with gentle active suspension across all four legs",
    duration_s=dur,
    fps=30,
    default_loop=true,
    tags=["locomotion", "wheeled"],
    fn(t) {
      let pos : Map[String, Double] = Map([])
      let wheel_rad = two_pi * 2.0 * (t / dur)
      for entry in legs {
        let (prefix, phase_off) = entry
        let ripple = @math.sin(two_pi * (t / dur + phase_off))
        let hip_pitch = 56.0 + 4.5 * ripple
        let knee = -72.0 - 7.5 * ripple
        galileo_set_leg(
          pos,
          prefix,
          hip_pitch_deg=hip_pitch,
          hip_swivel_deg=0.0,
          knee_deg=knee,
          wheel_rad~,
          wheeled~,
        )
      }

      //
      pos
    },
  )
}

///|
fn galileo_crouch_stand_clip(wheeled~ : Bool) -> @cad.MotionClip {
  let dur = 2.4
  let two_pi = 2.0 * @math.PI

  //
  @cad.MotionClip::from_joints(
    name="crouch_stand",
    label="Crouch & Stand",
    description="Symmetric squat and tall stand cycle across all four legs",
    duration_s=dur,
    fps=30,
    default_loop=true,
    tags=["posture", "suspension"],
    fn(t) {
      let wave = 0.5 * (1.0 - @math.cos(two_pi * t / dur))
      let hip_pitch = galileo_lerp(56.0, 32.0, wave)
      let knee = galileo_lerp(-72.0, -108.0, wave)

      //
      galileo_all_legs_pose(hip_pitch_deg=hip_pitch, knee_deg=knee, wheeled~)
    },
  )
}

///|
fn galileo_jump_clip(wheeled~ : Bool) -> @cad.MotionClip {
  let crouch = @cad.MotionClip::from_joints(
    name="jump_crouch",
    duration_s=0.45,
    fps=30,
    default_loop=false,
    fn(t) {
      let u = galileo_smoothstep(t / 0.45)
      galileo_all_legs_pose(
        hip_pitch_deg=galileo_lerp(56.0, 28.0, u),
        knee_deg=galileo_lerp(-72.0, -112.0, u),
        wheeled~,
      )
    },
  )
  let launch = @cad.MotionClip::from_joints(
    name="jump_launch",
    duration_s=0.35,
    fps=30,
    default_loop=false,
    fn(t) {
      let u = galileo_smoothstep(t / 0.35)
      galileo_all_legs_pose(
        hip_pitch_deg=galileo_lerp(28.0, 82.0, u),
        knee_deg=galileo_lerp(-112.0, -28.0, u),
        wheeled~,
      )
    },
  )
  let tuck = @cad.MotionClip::from_joints(
    name="jump_tuck",
    duration_s=0.45,
    fps=30,
    default_loop=false,
    fn(t) {
      let u = galileo_smoothstep(t / 0.45)
      galileo_all_legs_pose(
        hip_pitch_deg=galileo_lerp(82.0, 40.0, u),
        knee_deg=galileo_lerp(-28.0, -96.0, u),
        wheeled~,
      )
    },
  )
  let land = @cad.MotionClip::from_joints(
    name="jump_land",
    duration_s=0.55,
    fps=30,
    default_loop=false,
    fn(t) {
      let u = galileo_smoothstep(t / 0.55)
      galileo_all_legs_pose(
        hip_pitch_deg=galileo_lerp(40.0, 56.0, u),
        knee_deg=galileo_lerp(-96.0, -72.0, u),
        wheeled~,
      )
    },
  )

  //
  @cad.MotionClip::sequence(
    name="jump",
    label="Vertical Jump",
    description="Crouch, explosive four-leg launch extension, mid-air tuck, and cushioned landing",
    [crouch, launch, tuck, land],
    default_loop=false,
    tags=["dynamic", "jump"],
  )
}

///|
fn galileo_omni_strafe_clip(wheeled~ : Bool) -> @cad.MotionClip {
  let dur = 3.0
  let two_pi = 2.0 * @math.PI

  //
  @cad.MotionClip::from_joints(
    name="omni_strafe",
    label="Omni Strafe",
    description="Swivel pods turned for sideways omnidirectional rolling with active lateral balance",
    duration_s=dur,
    fps=30,
    default_loop=true,
    tags=["locomotion", "omni", "wheeled"],
    fn(t) {
      let pos : Map[String, Double] = Map([])
      let u = t / dur
      let sway = @math.sin(two_pi * u)
      let wheel_rad = two_pi * 2.0 * u
      for prefix in ["fl", "fr", "rl", "rr"] {
        let is_left = prefix == "fl" || prefix == "rl"
        let side = if is_left { 1.0 } else { -1.0 }
        let hip_pitch = 48.0 + 4.0 * side * sway
        let knee = -66.0 - 6.0 * side * sway
        galileo_set_leg(
          pos,
          prefix,
          hip_pitch_deg=hip_pitch,
          hip_swivel_deg=90.0,
          knee_deg=knee,
          wheel_rad=wheel_rad * side,
          wheeled~,
        )
      }

      //
      pos
    },
  )
}

///|
fn galileo_wave_hello_clip(wheeled~ : Bool) -> @cad.MotionClip {
  let dur = 3.0
  let two_pi = 2.0 * @math.PI

  //
  @cad.MotionClip::from_joints(
    name="wave_hello",
    label="Wave Hello",
    description="Shifts weight onto three support legs and lifts the front-right leg to wave",
    duration_s=dur,
    fps=30,
    default_loop=false,
    tags=["gesture", "demo"],
    fn(t) {
      let pos : Map[String, Double] = Map([])
      let lift_env = if t < 0.6 {
        galileo_smoothstep(t / 0.6)
      } else if t < 2.3 {
        1.0
      } else {
        1.0 - galileo_smoothstep((t - 2.3) / 0.7)
      }
      let wave_osc = if t >= 0.6 && t <= 2.3 {
        @math.sin(two_pi * 3.0 * (t - 0.6) / 1.7)
      } else {
        0.0
      }

      //
      galileo_set_leg(
        pos,
        "fl",
        hip_pitch_deg=galileo_lerp(56.0, 50.0, lift_env),
        hip_swivel_deg=0.0,
        knee_deg=galileo_lerp(-72.0, -80.0, lift_env),
        wheel_rad=0.0,
        wheeled~,
      )
      galileo_set_leg(
        pos,
        "rl",
        hip_pitch_deg=galileo_lerp(56.0, 48.0, lift_env),
        hip_swivel_deg=0.0,
        knee_deg=galileo_lerp(-72.0, -82.0, lift_env),
        wheel_rad=0.0,
        wheeled~,
      )
      galileo_set_leg(
        pos,
        "rr",
        hip_pitch_deg=galileo_lerp(56.0, 52.0, lift_env),
        hip_swivel_deg=0.0,
        knee_deg=galileo_lerp(-72.0, -78.0, lift_env),
        wheel_rad=0.0,
        wheeled~,
      )
      galileo_set_leg(
        pos,
        "fr",
        hip_pitch_deg=galileo_lerp(56.0, -24.0, lift_env),
        hip_swivel_deg=26.0 * wave_osc * lift_env,
        knee_deg=galileo_lerp(-72.0, -34.0, lift_env) +
          18.0 * wave_osc * lift_env,
        wheel_rad=0.4 * wave_osc * lift_env,
        wheeled~,
      )

      //
      pos
    },
  )
}

///|
fn galileo_motion_clips(wheeled~ : Bool = true) -> Array[@cad.MotionClip] {
  [
    galileo_walk_clip(wheeled~),
    galileo_trot_clip(wheeled~),
    galileo_cruise_roll_clip(wheeled~),
    galileo_crouch_stand_clip(wheeled~),
    galileo_jump_clip(wheeled~),
    galileo_omni_strafe_clip(wheeled~),
    galileo_wave_hello_clip(wheeled~),
  ]
}
