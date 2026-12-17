///|
test "roadrunner pose presets return symmetric 8-joint maps" {
  for mode in ["side-by-side", "in-line", "one-wheel", "wide"] {
    let pos = pose_positions(mode~)
    assert_eq(pos.length(), 8)
    for
      joint in [
        "l_hip_roll_joint", "r_hip_roll_joint", "l_hip_pitch_joint", "r_hip_pitch_joint",
        "l_knee_joint", "r_knee_joint", "l_wheel_joint", "r_wheel_joint",
      ] {
      assert_true(pos.get(joint) is Some(_))
    }
  }
  let side = pose_positions(mode="side-by-side")
  assert_true(side.get("l_hip_pitch_joint") == Some(18.0 * @math.PI / 180.0))
  assert_true(side.get("l_knee_joint") == Some(36.0 * @math.PI / 180.0))
  assert_true(side.get("r_hip_pitch_joint") == Some(-18.0 * @math.PI / 180.0))
  assert_true(side.get("r_knee_joint") == Some(-36.0 * @math.PI / 180.0))
}
