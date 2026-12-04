///|
test "snap_camera targets the box center at a distance that frames it" {
  let camera = snap_camera((0.0, 0.0, 0.0), (30.0, 40.0, 0.0), -0.7, 0.35, 1.0)
  // Diagonal 50 mm, so the camera sits 70 mm from the center (15, 20, 0).
  assert_true(camera.contains("\"target\":[15,20,0]"))
  assert_true(camera.contains("\"distance\":70"))
  // Zooming in halves the distance.
  assert_true(
    snap_camera((0.0, 0.0, 0.0), (30.0, 40.0, 0.0), 0.0, 0.0, 2.0).contains(
      "\"distance\":35",
    ),
  )

  //
  // Distance halves when zooming in.
  assert_true(
    snap_camera((0.0, 0.0, 0.0), (30.0, 40.0, 0.0), 0.0, 0.0, 2.0).contains(
      "\"distance\":35",
    ),
  )
}

///|
test "snap_grow unions bounding boxes" {
  let (lo, hi) = snap_grow(
    (1.0e9, 1.0e9, 1.0e9),
    (-1.0e9, -1.0e9, -1.0e9),
    (3.0, 4.0, 5.0),
    (9.0, 8.0, 7.0),
  )
  assert_eq(lo.0, 3.0)
  assert_eq(hi.2, 7.0)

  //
  // A later box extends the union on both ends.
  let (lo2, hi2) = snap_grow(lo, hi, (1.0, 20.0, 5.0), (2.0, 22.0, 30.0))
  assert_eq(lo2.0, 1.0)
  assert_eq(hi2.1, 22.0)
  assert_eq(hi2.2, 30.0)
  assert_eq(snap_base("/tmp/dir/13-home-blinds.step"), "13-home-blinds")
}
