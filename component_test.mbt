///|
test "component bodies, mates, and total mass" {
  let base = @cad.Component::new("base", description="test base")
    .add_body(
      @cad.BodyPart::box_mm("plate", 40.0, 40.0, 6.0, x_mm=0.0, y_mm=0.0),
    )
    .add_body(@cad.BodyPart::cylinder_mm("boss", 12.0, 20.0, z_mm=13.0))
    .add_mate_mm_deg("top", z=3.0)
  assert_eq(base.name, "base")
  assert_eq(base.description, "test base")
  assert_eq(base.bodies.length(), 2)
  assert_true(base.get_mate("top") is Some(_))
  assert_true(base.get_mate("origin") is Some(_))
  assert_true(base.get_mate("missing") is None)

  let arm = @cad.Component::new("arm").add_body(
    @cad.BodyPart::cylinder_mm("shaft", 8.0, 40.0),
  )
  let limit = @urdf.JointLimit::new(
    effort=1.5,
    velocity=3.0,
    lower=Some(-1.0),
    upper=Some(1.0),
  )
  let comp = base.attach(
    "elbow",
    parent_mate="top",
    arm,
    child_mate="origin",
    spec=@cad.JointSpec::revolute(limit, transmission_reduction=Some(2.0)),
  )
  assert_eq(comp.attachments.length(), 1)
  let expected = base.bodies[0].inertial.mass +
    base.bodies[1].inertial.mass +
    arm.bodies[0].inertial.mass
  let got = comp.total_mass_kg()
  assert_true((got - expected).abs() < 1.0e-12)
  assert_true(got > 0.0)
}

///|
test "component parameters are recorded" {
  let comp = @cad.Component::new("part")
    .with_param("module", "3.0")
    .with_param("teeth", "12")
  assert_eq(comp.parameters.get("module"), Some("3.0"))
  assert_eq(comp.parameters.get("teeth"), Some("12"))
}

///|
test "joint spec constructors" {
  let merge = @cad.JointSpec::merge_rigid(offset_mm=2.0)
  assert_true(merge.kind is @cad.MergeRigid)
  assert_true(merge.pair.offset_mm == 2.0)
  assert_true(@cad.JointSpec::fixed().kind is @cad.Fixed)
  let limit = @urdf.JointLimit::new(effort=1.0, velocity=1.0)
  let rev = @cad.JointSpec::revolute(limit)
  assert_true(rev.kind is @cad.Revolute(_))
  let cont = @cad.JointSpec::continuous(limit=Some(limit))
  assert_true(cont.kind is @cad.Continuous(Some(_)))
  let pris = @cad.JointSpec::prismatic(limit)
  assert_true(pris.kind is @cad.Prismatic(_))
}

///|
test "body from sketch extrudes on a plane" {
  let body = @cad.BodyPart::extruded_sketch_mm(
    "sketch_body",
    @step_cad.Sketch2D::rect(20.0, 10.0),
    @step_cad.Plane::XY,
    4.0,
    density=@urdf.Density::pla(),
  )
  let (x0, x1, y0, y1, z0, z1) = body.node.bounding_box()
  assert_true((x0 + 10.0).abs() < 1.0e-9)
  assert_true((x1 - 10.0).abs() < 1.0e-9)
  assert_true((y0 + 5.0).abs() < 1.0e-9)
  assert_true((y1 - 5.0).abs() < 1.0e-9)
  assert_true((z0 - 0.0).abs() < 1.0e-9)
  assert_true((z1 - 4.0).abs() < 1.0e-9)
  assert_true(body.inertial.mass > 0.0)
}

///|
test "box body matches its inertial and collision" {
  let body = @cad.BodyPart::box_mm(
    "cube",
    100.0,
    100.0,
    100.0,
    density=@urdf.Density::kg_per_m3(1000.0),
  )
  assert_true((body.inertial.mass - 1.0).abs() < 1.0e-9)
  assert_eq(body.collisions.length(), 1)
  let bbox = body.node.bounding_box()
  assert_true((bbox.0 + 50.0).abs() < 1.0e-9)
  assert_true((bbox.1 - 50.0).abs() < 1.0e-9)
}

///|
test "extruded sketch centers collision and inertial on asymmetric profile" {
  // Asymmetric link from x = -100..0 in XZ plane (center at x = -50, y = 0, z = 0)
  let sk = @step_cad.Sketch2D::stadium_link(
    (0.0, 0.0),
    (-100.0, 0.0),
    10.0,
    10.0,
  )
  let body = @cad.BodyPart::extruded_sketch_mm(
    "arm",
    sk,
    @step_cad.Plane::XZ,
    12.0,
    centered=true,
    density=@urdf.Density::pla(),
  )
  let (x0, x1, y0, y1, z0, z1) = body.node.bounding_box()
  let col_xyz = body.collisions[0].origin.xyz
  let in_xyz = body.inertial.origin.xyz
  assert_true((col_xyz.0 - (x0 + x1) / 2000.0).abs() < 1.0e-6)
  assert_true((col_xyz.1 - (y0 + y1) / 2000.0).abs() < 1.0e-6)
  assert_true((col_xyz.2 - (z0 + z1) / 2000.0).abs() < 1.0e-6)
  assert_true((in_xyz.0 - col_xyz.0).abs() < 1.0e-9)
}

///|
test "extruded arc profile body centers on z and uses exact volume" {
  let profile = @step_cad.ExtrudedArcProfile::new(
    @step_cad.arc_circle_loop(0.0, 0.0, 20.0),
    10.0,
    round_bore=((0.0, 0.0), 8.0),
  )
  let density = @urdf.Density::kg_per_m3(1000.0)
  let body = @cad.BodyPart::extruded_arc_profile_mm(
    "ring",
    profile,
    density~,
    x_mm=3.0,
    y_mm=-2.0,
    z_mm=5.0,
  )
  let (x0, x1, y0, y1, z0, z1) = body.node.bounding_box()
  assert_true((x0 - -7.0).abs() < 1.0e-9)
  assert_true((x1 - 13.0).abs() < 1.0e-9)
  assert_true((y0 - -12.0).abs() < 1.0e-9)
  assert_true((y1 - 8.0).abs() < 1.0e-9)
  assert_true((z0 - 0.0).abs() < 1.0e-9)
  assert_true((z1 - 10.0).abs() < 1.0e-9)
  let expected_mass = profile.volume() / 1.0e9 * 1000.0
  assert_true((body.inertial.mass - expected_mass).abs() < 1.0e-12)
  assert_eq(body.collisions.length(), 1)
}

///|
test "rect plate body emits exact analytic cylinders and net mass" {
  let density = @urdf.Density::kg_per_m3(1000.0)
  let plate = @cad.BodyPart::rect_plate_mm(
    "plate",
    width_mm=80.0,
    height_mm=50.0,
    thickness_mm=8.0,
    corner_radius_mm=6.0,
    bore_diam_mm=12.0,
    bolt_circles=[(4, 30.0, 5.4)],
    density~,
  )
  let (x0, x1, y0, y1, z0, z1) = plate.node.bounding_box()
  assert_true((x0 + 40.0).abs() < 1.0e-9)
  assert_true((x1 - 40.0).abs() < 1.0e-9)
  assert_true((y0 + 25.0).abs() < 1.0e-9)
  assert_true((y1 - 25.0).abs() < 1.0e-9)
  assert_true((z0 + 4.0).abs() < 1.0e-9)
  assert_true((z1 - 4.0).abs() < 1.0e-9)
  let r = 6.0
  let net_area = 80.0 * 50.0 -
    (4.0 * r * r - @math.PI * r * r) -
    @math.PI * 6.0 * 6.0 -
    4.0 * @math.PI * 2.7 * 2.7
  let expected_mass = net_area * 8.0 / 1.0e9 * 1000.0
  assert_true((plate.inertial.mass - expected_mass).abs() < 1.0e-12)
  let step = @cad.Component::new("p").add_body(plate).to_step_file()
  assert_true(step.has_prefix("ISO-10303-21;"))
  assert_true(step.contains("CYLINDRICAL_SURFACE("))
  let mut cylinders = 0
  for line in step.split("\n") {
    if line.to_owned().contains("CYLINDRICAL_SURFACE(") {
      cylinders += 1
    }
  }
  assert_true(cylinders >= 9)
}

///|
test "round plate body keeps exact circles and net mass" {
  let density = @urdf.Density::kg_per_m3(1000.0)
  let plate = @cad.BodyPart::round_plate_mm(
    "round",
    outer_diam_mm=40.0,
    thickness_mm=6.0,
    bore_diam_mm=10.0,
    bolt_circles=[(6, 28.0, 4.5)],
    density~,
  )
  let (x0, x1, y0, y1, z0, z1) = plate.node.bounding_box()
  assert_true((x0 + 20.0).abs() < 1.0e-9)
  assert_true((x1 - 20.0).abs() < 1.0e-9)
  assert_true((y0 + 20.0).abs() < 1.0e-9)
  assert_true((y1 - 20.0).abs() < 1.0e-9)
  assert_true((z0 + 3.0).abs() < 1.0e-9)
  assert_true((z1 - 3.0).abs() < 1.0e-9)
  let net_area = @math.PI * 20.0 * 20.0 -
    @math.PI * 5.0 * 5.0 -
    6.0 * @math.PI * 2.25 * 2.25
  let expected_mass = net_area * 6.0 / 1.0e9 * 1000.0
  assert_true((plate.inertial.mass - expected_mass).abs() < 1.0e-12)
  let step = @cad.Component::new("p").add_body(plate).to_step_file()
  let mut cylinders = 0
  for line in step.split("\n") {
    if line.to_owned().contains("CYLINDRICAL_SURFACE(") {
      cylinders += 1
    }
  }
  assert_true(cylinders >= 11)
}

///|
test "rect plate accepts explicit hole tuples" {
  let density = @urdf.Density::kg_per_m3(1000.0)
  let plate = @cad.BodyPart::rect_plate_mm(
    "plate",
    width_mm=40.0,
    height_mm=20.0,
    thickness_mm=4.0,
    holes=[(10.0, 0.0, 4.0)],
    density~,
  )
  let net_area = 40.0 * 20.0 - @math.PI * 2.0 * 2.0
  let expected_mass = net_area * 4.0 / 1.0e9 * 1000.0
  assert_true((plate.inertial.mass - expected_mass).abs() < 1.0e-12)
}
