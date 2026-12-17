///|
test "raiway default params match raiway-large-wheel-robot.png specs" {
  let p = RaiwayParams::new()
  assert_eq(p.total_height_mm, 1140.0)
  assert_eq(p.torso_height_mm, 488.0)
  assert_eq(p.thigh_len_mm, 320.0)
  assert_eq(p.shin_len_mm, 320.0)
  assert_eq(p.wheel_radius_mm, 254.0)
  assert_eq(p.track_width_mm, 586.0)
  assert_eq(standing_hip_z_mm(p), 578.0)
  assert_eq(standing_leg_drop_mm(p), 324.0)
}
