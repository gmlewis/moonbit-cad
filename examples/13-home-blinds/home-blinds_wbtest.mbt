///|
test "13-home-blinds default micro3ph parameters" {
  let p = BlindsParams::new()
  assert_eq(motor_kind_name(p.motor), "micro3ph")
  assert_true(p.uses_gearbox())
  assert_eq(p.gear_ratio(), 4.0)
  assert_eq(p.pod_width_mm(), 68.0)
  assert_eq(p.capstan_pitch_diam_mm, 26.0)
  assert_eq(p.capstan_width_mm, 10.0)
  assert_true(p.capstan_center_x_mm() >= 38.0)
  assert_true(p.peak_cord_force_n() >= 10.0)
}

///|
test "13-home-blinds motor variants keep forward cord layout" {
  for
    kind in [
      BlindMotorKind::Micro3Ph,
      BlindMotorKind::A2212,
      BlindMotorKind::Bldc5010,
    ] {
    let p = BlindsParams::new(motor=kind)
    assert_eq(p.pod_width_mm(), 68.0)
    assert_true(p.capstan_center_x_mm() >= 29.0)
    assert_true(p.peak_cord_force_n() >= 10.0)
  }
}

///|
test "13-home-blinds 5010 uses 1:1 direct drive with zero gears" {
  let p = BlindsParams::new(motor=BlindMotorKind::Bldc5010)
  assert_true(!p.uses_gearbox())
  assert_eq(p.gear_ratio(), 1.0)
  assert_true(p.capstan_center_x_mm() >= 29.0)
  assert_true(p.peak_cord_force_n() >= 18.0)
}
