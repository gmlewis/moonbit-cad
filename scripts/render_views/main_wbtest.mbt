///|
test "ortho_views contains all 4 standard views" {
  assert_eq(ortho_views.length(), 4)
  assert_eq(ortho_views[0], "iso")
  assert_eq(ortho_views[1], "front")
  assert_eq(ortho_views[2], "left")
  assert_eq(ortho_views[3], "top")
}
