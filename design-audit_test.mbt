///|
fn audit_test_circle(
  cx : Double,
  cy : Double,
  r : Double,
) -> Array[@step_cad.ProfileSegment] {
  [
    @step_cad.SegmentArc((cx + r, cy), (cx, cy + r), (cx, cy)),
    @step_cad.SegmentArc((cx, cy + r), (cx - r, cy), (cx, cy)),
    @step_cad.SegmentArc((cx - r, cy), (cx, cy - r), (cx, cy)),
    @step_cad.SegmentArc((cx, cy - r), (cx + r, cy), (cx, cy)),
  ]
}

///|
fn audit_test_plate(name : String) -> @cad.BodyPart {
  let node = @step_cad.ExtrudedArcProfile::new(
      [
        @step_cad.SegmentLine((0.0, 0.0), (40.0, 0.0)),
        @step_cad.SegmentLine((40.0, 0.0), (40.0, 30.0)),
        @step_cad.SegmentLine((40.0, 30.0), (0.0, 30.0)),
        @step_cad.SegmentLine((0.0, 30.0), (0.0, 0.0)),
      ],
      3.0,
      holes=[audit_test_circle(10.0, 15.0, 2.0)],
    )
    .as_shape()
    .with_name(name)

  //
  @cad.BodyPart::from_scene_node(
    node.rotate_x(-90.0).translate(x=5.0, y=20.0, z=-10.0),
    density=@urdf.Density::petg(),
  )
}

///|
test "audit_report lists world bounds and accepts real inertials" {
  let plate = audit_test_plate("plate")
  let comp = @cad.Component::new("base", description="base")
    .add_body(@cad.BodyPart::box_mm("block", 20.0, 20.0, 10.0, z_mm=5.0))
    .add_body(plate)

  //
  let report = comp.audit_report()
  assert_eq(report.errors, 0)
  assert_true(report.text.contains("base/plate"))

  //
  // rotate_x(-90) maps local (u, v, w) to (u, w, -v): the plate spans
  // x = 5..45, lies 3 mm thick along y at y = 20, and z = -40..-10.
  let bodies = comp.audit_bodies()
  let found = bodies.filter(fn(a) { a.body == "plate" })
  assert_eq(found.length(), 1)
  let a = found[0]
  assert_true((a.min.0 - 5.0).abs() < 1.0e-6)
  assert_true((a.max.0 - 45.0).abs() < 1.0e-6)
  assert_true((a.min.1 - 20.0).abs() < 1.0e-6)
  assert_true((a.max.1 - 23.0).abs() < 1.0e-6)
  assert_true((a.min.2 + 40.0).abs() < 1.0e-6)
  assert_true((a.max.2 + 10.0).abs() < 1.0e-6)
  // A 40 x 30 x 3 mm PETG plate weighs about 4.6 g.
  assert_true(a.mass_kg * 1000.0 > 4.0 && a.mass_kg * 1000.0 < 4.8)
}

///|
test "audit_report flags a body that kept a placeholder inertia" {
  let node = @step_cad.ExtrudedArcProfile::new(
      [
        @step_cad.SegmentLine((0.0, 0.0), (40.0, 0.0)),
        @step_cad.SegmentLine((40.0, 0.0), (40.0, 30.0)),
        @step_cad.SegmentLine((40.0, 30.0), (0.0, 30.0)),
        @step_cad.SegmentLine((0.0, 30.0), (0.0, 0.0)),
      ],
      3.0,
    )
    .as_shape()
    .with_name("stale")
  let placeholder = @cad.BodyPart::box_mm(
    "stale",
    1.0,
    1.0,
    1.0,
    density=@urdf.Density::petg(),
  )
  let stale = { ..placeholder, node, }
  let comp = @cad.Component::new("base", description="base").add_body(stale)

  //
  let report = comp.audit_report()
  assert_eq(report.errors, 1)
  assert_true(report.text.contains("stale placeholder inertia: base/stale"))
}

///|
test "audit_report advises on bodies that touch nothing" {
  let comp = @cad.Component::new("base", description="base")
    .add_body(@cad.BodyPart::box_mm("block", 20.0, 20.0, 10.0))
    .add_body(@cad.BodyPart::box_mm("floater", 4.0, 4.0, 4.0, x_mm=50.0))

  //
  let report = comp.audit_report()
  assert_eq(report.errors, 0)
  assert_eq(report.warnings, 2)
  assert_true(report.text.contains("floating?): base/floater"))
}

///|
test "audit_neighbors lists bodies within a radius of a named body" {
  let comp = @cad.Component::new("base", description="base")
    .add_body(@cad.BodyPart::box_mm("spring", 5.0, 5.0, 5.0))
    .add_body(@cad.BodyPart::box_mm("tab", 5.0, 5.0, 5.0, x_mm=6.0))
    .add_body(@cad.BodyPart::box_mm("far", 5.0, 5.0, 5.0, x_mm=40.0))

  //
  let report = comp.audit_neighbors("spring", radius_mm=2.0)
  assert_eq(report.errors, 0)
  assert_true(report.text.contains("1.0 mm  base/tab"))
  assert_false(report.text.contains("base/far"))
  assert_eq(comp.audit_neighbors("nope").errors, 1)
}

///|
test "hole_report prints world centers and rejects a hole outside its plate" {
  let good = audit_test_plate("good_plate")
  let comp = @cad.Component::new("base", description="base")
    .add_body(@cad.BodyPart::box_mm("block", 20.0, 20.0, 10.0))
    .add_body(good)

  //
  let holes = comp.profile_holes()
  assert_eq(holes.length(), 1)
  // Local (10, 15) -> world (5 + 10, 20 + w, -10 - 15); w runs 0..3.
  let hole = holes[0]
  assert_true((hole.from.0 - 15.0).abs() < 0.01)
  assert_true((hole.from.1 - 20.0).abs() < 0.01)
  assert_true((hole.from.2 + 25.0).abs() < 0.01)
  assert_true((hole.to.1 - 23.0).abs() < 0.01)
  assert_true((hole.width_mm - 4.0).abs() < 0.05)

  //
  let report = comp.hole_report()
  assert_eq(report.errors, 0)
  assert_true(report.text.contains("good_plate"))
  if !report.text.contains("(15.0, 20.0, -25.0)") {
    fail(report.text)
  }

  // A Ø4 hole centered on the plate edge breaks out of the profile.
  let bad_node = @step_cad.ExtrudedArcProfile::new(
      [
        @step_cad.SegmentLine((0.0, 0.0), (40.0, 0.0)),
        @step_cad.SegmentLine((40.0, 0.0), (40.0, 30.0)),
        @step_cad.SegmentLine((40.0, 30.0), (0.0, 30.0)),
        @step_cad.SegmentLine((0.0, 30.0), (0.0, 0.0)),
      ],
      3.0,
      holes=[audit_test_circle(40.0, 15.0, 2.0)],
    )
    .as_shape()
    .with_name("bad_plate")
  let bad = @cad.BodyPart::from_scene_node(
    bad_node,
    density=@urdf.Density::petg(),
  )
  let bad_report = @cad.Component::new("base", description="base")
    .add_body(bad)
    .hole_report()
  assert_eq(bad_report.errors, 1)
  assert_true(bad_report.text.contains("another hole: base/bad_plate"))
}

///|
test "hole_report includes round_bore alongside bolt circle holes" {
  let plate = @cad.BodyPart::rect_plate_mm(
    "plate",
    width_mm=80.0,
    height_mm=50.0,
    thickness_mm=8.0,
    corner_radius_mm=6.0,
    bore_diam_mm=12.0,
    bolt_circles=[(4, 30.0, 5.4)],
  )
  let comp = @cad.Component::new("starter", description="plate").add_body(plate)
  let holes = comp.profile_holes()
  assert_eq(holes.length(), 5)
  let mut has_bore = false
  let mut m5_count = 0
  for hole in holes {
    if (hole.width_mm - 12.0).abs() < 0.05 &&
      hole.from.0.abs() < 0.01 &&
      hole.from.1.abs() < 0.01 {
      has_bore = true
    } else if (hole.width_mm - 5.4).abs() < 0.05 {
      m5_count += 1
    }
  }
  assert_true(has_bore)
  assert_eq(m5_count, 4)
  let report = comp.hole_report()
  assert_eq(report.errors, 0)
  assert_true(report.text.contains("12.0"))
}
