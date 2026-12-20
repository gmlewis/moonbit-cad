///|
fn scooter_drive_pose(
  layout~ : String,
  left_rad~ : Double,
  right_rad~ : Double,
  steer_rad~ : Double,
  front_rad~ : Double,
) -> Map[String, Double] {
  let pos : Map[String, Double] = Map([])
  // Rear planetary drives mount with rx = -90 deg (left) and +90 deg (right),
  // so equal forward travel rotates left and right wheels with opposite sign.
  pos.set("left_wheel_joint", left_rad)
  pos.set("right_wheel_joint", -right_rad)
  if layout == "scooter" {
    pos.set("steering_joint", steer_rad)
    pos.set("front_fork_wheel_joint", front_rad)
  } else {
    pos.set("caster_left_swivel_joint", steer_rad)
    pos.set("caster_right_swivel_joint", steer_rad)
    pos.set("caster_left_wheel_joint", front_rad)
    pos.set("caster_right_wheel_joint", front_rad)
  }

  //
  pos
}

///|
fn scooter_drive_forward_clip(layout~ : String) -> @cad.MotionClip {
  let dur = 2.0
  let two_pi = 2.0 * @math.PI

  //
  @cad.MotionClip::from_joints(
    name="drive_forward",
    label="Drive Forward",
    description="Coordinated straight-ahead drive wheel and front wheel rotation",
    duration_s=dur,
    fps=30,
    default_loop=true,
    tags=["locomotion", "drive"],
    fn(t) {
      let u = t / dur
      let rear = two_pi * 2.0 * u
      let front = two_pi * 3.0 * u

      //
      scooter_drive_pose(
        layout~,
        left_rad=rear,
        right_rad=rear,
        steer_rad=0.0,
        front_rad=front,
      )
    },
  )
}

///|
fn scooter_turn_left_clip(layout~ : String) -> @cad.MotionClip {
  let dur = 2.4
  let two_pi = 2.0 * @math.PI

  //
  @cad.MotionClip::from_joints(
    name="turn_left",
    label="Turn Left",
    description="Differential left turn with right wheel advancing faster and steered front wheels",
    duration_s=dur,
    fps=30,
    default_loop=true,
    tags=["locomotion", "steering"],
    fn(t) {
      let u = t / dur
      let left = -two_pi * 0.5 * u
      let right = two_pi * 2.0 * u
      let front = two_pi * 1.5 * u
      let steer = 0.45 * (0.75 + 0.25 * @math.sin(two_pi * u))

      //
      scooter_drive_pose(
        layout~,
        left_rad=left,
        right_rad=right,
        steer_rad=steer,
        front_rad=front,
      )
    },
  )
}

///|
fn scooter_turn_right_clip(layout~ : String) -> @cad.MotionClip {
  let dur = 2.4
  let two_pi = 2.0 * @math.PI

  //
  @cad.MotionClip::from_joints(
    name="turn_right",
    label="Turn Right",
    description="Differential right turn with left wheel advancing faster and steered front wheels",
    duration_s=dur,
    fps=30,
    default_loop=true,
    tags=["locomotion", "steering"],
    fn(t) {
      let u = t / dur
      let left = two_pi * 2.0 * u
      let right = -two_pi * 0.5 * u
      let front = two_pi * 1.5 * u
      let steer = -0.45 * (0.75 + 0.25 * @math.sin(two_pi * u))

      //
      scooter_drive_pose(
        layout~,
        left_rad=left,
        right_rad=right,
        steer_rad=steer,
        front_rad=front,
      )
    },
  )
}

///|
fn scooter_figure_eight_clip(layout~ : String) -> @cad.MotionClip {
  let dur = 4.8
  let two_pi = 2.0 * @math.PI

  //
  @cad.MotionClip::from_joints(
    name="figure_eight",
    label="Figure Eight",
    description="Smooth S-curve differential drive sequence sweeping left then right",
    duration_s=dur,
    fps=30,
    default_loop=true,
    tags=["locomotion", "steering", "demo"],
    fn(t) {
      let u = t / dur
      let phase = two_pi * u
      let base = two_pi * 3.0 * u
      let diff = 0.9 * (1.0 - @math.cos(phase))
      let left = base - diff
      let right = base + diff
      let front = two_pi * 4.0 * u
      let steer = 0.52 * @math.sin(phase)

      //
      scooter_drive_pose(
        layout~,
        left_rad=left,
        right_rad=right,
        steer_rad=steer,
        front_rad=front,
      )
    },
  )
}

///|
fn scooter_motion_clips(
  layout~ : String = "wheelchair",
) -> Array[@cad.MotionClip] {
  let forward = scooter_drive_forward_clip(layout~)
  let reverse = forward
    .reversed(name="drive_reverse", label="Drive Reverse")
    .with_loop(true)

  //
  [
    forward,
    reverse,
    scooter_turn_left_clip(layout~),
    scooter_turn_right_clip(layout~),
    scooter_figure_eight_clip(layout~),
  ]
}
