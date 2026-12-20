///|
/// Motion clip re-exports and `Component` motion builders.
///
/// Components can carry procedural or joint-space `MotionClip` animations that
/// export to `motions.json` (`gmlewis/step/motions@1`) and to MuJoCo MJCF
/// keyframes inside URDF bundles.

///|
/// Re-exported canonical kinematic animation clip type from
/// `gmlewis/step/components/common`.
pub type MotionClip = @step_common.MotionClip

///|
/// Re-exported canonical motion sample type containing per-part rigid
/// transforms and named scalar joint positions.
pub type MotionSample = @step_common.MotionSample

///|
/// Re-exported canonical rigid part transform type expressed in millimeters.
pub type MotionPartTransform = @step_common.MotionPartTransform

///|
/// Re-exported canonical target-matching strategy for `MotionPartTransform`.
pub type MotionMatchMode = @step_common.MotionMatchMode

///|
/// Re-exported canonical pivot coordinate frame selector for
/// `MotionPartTransform`.
pub type MotionPivotMode = @step_common.MotionPivotMode

///|
/// Re-exported hierarchical procedural motion rig builder from
/// `gmlewis/step/components/common`.
pub type MotionRig = @step_common.MotionRig

///|
/// Re-exported procedural motion rig node declaration from
/// `gmlewis/step/components/common`.
pub type MotionNode = @step_common.MotionNode

///|
/// Re-exported kinematic driver enum for `MotionNode` from
/// `gmlewis/step/components/common`.
pub type MotionDriver = @step_common.MotionDriver

///|
/// Re-exported evaluation context passed to `MotionClip` callbacks.
pub type MotionEvalContext = @step_common.MotionEvalContext

///|
/// Re-exported unit quaternion type `(x, y, z, w)` from
/// `gmlewis/step/components/common`.
pub type Quat = @step_common.Quat

///|
/// Maps every compiled link name to its STEP/glTF node prefix (`"<link>_"`) so
/// `MotionPartTransform` entries target every rigid body belonging to that link.
fn link_target_prefix_map(robot : @urdf.Robot) -> Map[String, String] {
  let prefixes : Map[String, String] = Map([])
  for link in robot.links {
    prefixes.set(link.name, link.name + "_")
  }

  //
  prefixes
}

///|
/// Attaches a motion clip to this component, replacing any existing clip with
/// the same canonical name and returning a new component without mutating the
/// receiver.
pub fn Component::with_motion(self : Component, clip : MotionClip) -> Component {
  let motions = self.motions.copy()
  motions.set(clip.name(), clip)

  //
  { ..self, motions, }
}

///|
/// Attaches multiple motion clips to this component in order, replacing any
/// existing clip with the same canonical name and returning a new component
/// without mutating the receiver.
pub fn Component::with_motions(
  self : Component,
  clips : Array[MotionClip],
) -> Component {
  let motions = self.motions.copy()
  for clip in clips {
    motions.set(clip.name(), clip)
  }

  //
  { ..self, motions, }
}

///|
/// Converts a joint-space `MotionClip` into a combined part-and-joint clip via
/// URDF forward kinematics relative to `base_joint_positions` (radians/meters)
/// and attaches it to this component.
///
/// Each moving link is matched by its STEP/glTF node prefix (`"<link>_"`) so
/// `viewer.js` animates every rigid body belonging to that link.
pub fn Component::with_joint_motion(
  self : Component,
  clip : MotionClip,
  base_joint_positions~ : Map[String, Double] = Map([]),
) -> Component {
  let robot = self.to_robot()
  let link_target_prefixes = link_target_prefix_map(robot)

  //
  let baked = robot.motion_to_part_clip(
    clip,
    base_joint_positions~,
    link_target_prefixes~,
    match_mode=@step_common.MotionMatchMode::Prefix,
  )
  self.with_motion(baked)
}

///|
/// Converts multiple joint-space `MotionClip`s via URDF forward kinematics
/// relative to `base_joint_positions` (radians/meters) and attaches them to
/// this component in order.
pub fn Component::with_joint_motions(
  self : Component,
  clips : Array[MotionClip],
  base_joint_positions~ : Map[String, Double] = Map([]),
) -> Component {
  let robot = self.to_robot()
  let link_target_prefixes = link_target_prefix_map(robot)

  //
  let baked = clips.map(fn(clip) {
    robot.motion_to_part_clip(
      clip,
      base_joint_positions~,
      link_target_prefixes~,
      match_mode=@step_common.MotionMatchMode::Prefix,
    )
  })
  self.with_motions(baked)
}

///|
/// Returns a shallow copy of the motion clips attached to this component, keyed
/// by canonical name in insertion order.
pub fn Component::motions(self : Component) -> Map[String, MotionClip] {
  self.motions.copy()
}

///|
/// Serializes all motion clips attached to this component to a `motions.json`
/// document (`gmlewis/step/motions@1`) keyed by `self.display_name()`.
pub fn Component::motions_json(self : Component) -> String {
  @step_common.motions_to_json(
    self.display_name(),
    self.motions.values().collect(),
  )
}
