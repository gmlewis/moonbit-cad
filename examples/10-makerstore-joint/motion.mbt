///|
/// Motion clips for `10-makerstore-joint`.
///
/// Provides a smooth 360-degree turntable showcase inspection rotation of the
/// Maker Store L-plate and stacked aluminum spacer assembly.

///|
/// Builds the showcase inspection motion clips (`turntable_inspect`) for
/// `10-makerstore-joint`.
///
/// Rotates the entire L-plate and stacked spacer assembly 360 degrees about the
/// vertical +Z axis centered on the spacer stack at `(plate_leg_mm / 2, 0, 0)`.
/// Sets `supports_exploded = true`.
pub fn makerstore_joint_motions(
  plate_leg_mm~ : Double = 40.0,
) -> Array[@cad.MotionClip] {
  let two_pi = 2.0 * @math.PI
  let duration_s = 6.0
  let fps : Int32 = 30
  let pivot : (Double, Double, Double) = (plate_leg_mm / 2.0, 0.0, 0.0)
  let axis : (Double, Double, Double) = (0.0, 0.0, 1.0)
  let omega = two_pi / duration_s

  //
  let rig = @cad.MotionRig::new()
    .add_revolute(
      name="l_plate",
      target="l_plate_",
      axis~,
      pivot_mm=pivot,
      match_mode=@cad.MotionMatchMode::Prefix,
      pivot_mode=@cad.MotionPivotMode::World,
      fn(t) { omega * t },
    )
    .add_revolute(
      name="spacer_a",
      target="spacer_a_",
      axis~,
      pivot_mm=pivot,
      match_mode=@cad.MotionMatchMode::Prefix,
      pivot_mode=@cad.MotionPivotMode::World,
      fn(t) { omega * t },
    )
    .add_revolute(
      name="spacer_b",
      target="spacer_b_",
      axis~,
      pivot_mm=pivot,
      match_mode=@cad.MotionMatchMode::Prefix,
      pivot_mode=@cad.MotionPivotMode::World,
      fn(t) { omega * t },
    )

  //
  let inspect = rig.to_clip(
    name="turntable_inspect",
    label="Turntable Inspect",
    description="Smooth 360-degree turntable inspection rotation of the Maker Store L-plate and spacer post assembly.",
    duration_s~,
    fps~,
    default_loop=true,
    reversible=true,
    supports_exploded=true,
    tags=["showcase", "turntable", "inspection"],
  )

  //
  [inspect]
}
