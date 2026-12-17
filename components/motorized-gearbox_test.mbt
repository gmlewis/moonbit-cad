///|
test "flanged bearings are the default planet bearing" {
  let spec = @components.flanged_bearing_fr8_2rs()
  // The flange is wider than the bearing body, so a straight planet bore
  // seats it flush and cannot let it slide through.
  assert_true(spec.flange_outer_mm > spec.outer_mm)
  assert_true(spec.flange_thickness_mm > 0.0)
  assert_true(spec.bore_mm == 12.7)
}
