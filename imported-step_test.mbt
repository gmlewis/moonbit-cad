///|
/// Black-box tests for the imported STEP query and edit layer.

///|
fn vendor_cuboid_step() -> String {
  @step_cad.Design::new(name="vendor")
  .add(@step_cad.Cuboid::new(10.0, 20.0, 30.0).with_name("vendor-board"))

  //
  .to_step_file()
}

///|
test "imported STEP body queries repository metadata and faces" {
  let body = @cad.BodyPart::imported_step(
    "board",
    vendor_cuboid_step(),
    source="test",
    x_mm=5.0,
  )
  assert_true(body.is_imported_step())
  let summary = match body.imported_step_summary() {
    Some(value) => value
    None => fail("imported body should have a summary")
  }
  assert_eq(summary.solids, 1)
  assert_true(summary.faces >= 6)
  assert_true(summary.points >= 8)
  assert_eq(summary.dangling_references, 0)
  let products = body.imported_step_products()
  assert_eq(products.length(), 1)
  assert_eq(products[0].name, "board")
  assert_eq(
    body.imported_step_entity_type_name(products[0].entity_id),
    Some("PRODUCT"),
  )
  assert_true(
    body.imported_step_references_from(products[0].entity_id).length() >= 0,
  )
  assert_true(
    body.imported_step_referrers_of(products[0].entity_id).length() >= 1,
  )
  let color_ids = body.imported_step_entity_ids("COLOUR_RGB")
  assert_eq(color_ids.length(), body.imported_step_colors().length())
  assert_true(body.imported_step_dangling_references().is_empty())
  let faces = match body.imported_step_planar_faces() {
    Some(value) => value
    None => fail("imported body should expose planar faces")
  }
  assert_eq(faces.length(), 6)
  assert_eq(faces.aligned_with((0.0, 0.0, 1.0)).length(), 1)
  let text = match body.imported_step_text() {
    Some(value) => value
    None => fail("imported body should serialize its repository")
  }
  assert_true(text.contains("PRODUCT('board'"))
  assert_true(text.contains("MANIFOLD_SOLID_BREP"))

  // Non-imported bodies answer the same queries as absent.
  let box = @cad.BodyPart::box_mm("box", 10.0, 10.0, 10.0)
  assert_true(!box.is_imported_step())
  assert_true(box.imported_step_summary() is None)
  assert_eq(box.imported_step_products().length(), 0)
  assert_eq(box.imported_step_colors().length(), 0)
  assert_true(box.imported_step_planar_faces() is None)
  assert_true(box.imported_step_text() is None)
  assert_eq(box.imported_step_entity_ids("PRODUCT").length(), 0)
}

///|
test "imported STEP body edits update product, color, and direction" {
  let body = @cad.BodyPart::imported_step(
    "board",
    vendor_cuboid_step(),
    source="test",
    x_mm=5.0,
  )
  let product_id = body.imported_step_products()[0].entity_id
  let color_id = body.imported_step_colors()[0].entity_id
  let direction_id = body.imported_step_entity_ids("DIRECTION")[0]
  let renamed = match
    body.edit_imported_step(
      @cad.ImportedStepEdit::SetProductName(product_id, "renamed-board"),
    ) {
    Ok(value) => value
    Err(message) => fail("product rename failed: " + message)
  }
  assert_eq(renamed.imported_step_products()[0].name, "renamed-board")
  // The original body is unchanged.
  assert_eq(body.imported_step_products()[0].name, "board")
  assert_true(
    renamed.imported_step_text().unwrap().contains("PRODUCT('renamed-board'"),
  )
  let recolored = match
    renamed.edit_imported_step(
      @cad.ImportedStepEdit::SetColor(color_id, 0.2, 0.4, 0.6),
    ) {
    Ok(value) => value
    Err(message) => fail("color edit failed: " + message)
  }
  let colors = recolored.imported_step_colors()
  assert_true((colors[0].red - 0.2).abs() < 1.0e-9)
  assert_true((colors[0].green - 0.4).abs() < 1.0e-9)
  assert_true((colors[0].blue - 0.6).abs() < 1.0e-9)
  let text = recolored.imported_step_text().unwrap()
  assert_true(
    text.contains("0.2") && text.contains("0.4") && text.contains("0.6"),
  )
  let redirected = match
    recolored.edit_imported_step(
      @cad.ImportedStepEdit::SetDirection(direction_id, [0.0, 0.6, 0.8]),
    ) {
    Ok(value) => value
    Err(message) => fail("direction edit failed: " + message)
  }
  assert_true(
    redirected.imported_step_text().unwrap().contains("(0.0,0.6,0.8)"),
  )
  // The edited repository reaches the component STEP output (the exporter
  // normalizes product names to the design node name, so check the color).
  let comp = @cad.Component::new("edited").add_body(recolored)
  let step = comp.to_step_file()
  assert_true(
    step.contains("0.2") && step.contains("0.4") && step.contains("0.6"),
  )
  assert_true(step.contains("MANIFOLD_SOLID_BREP"))
}

///|
test "imported STEP body edits reject bad edits and non-imported bodies" {
  let body = @cad.BodyPart::imported_step(
    "board",
    vendor_cuboid_step(),
    source="test",
  )
  let product_id = body.imported_step_products()[0].entity_id
  let color_id = body.imported_step_colors()[0].entity_id
  match
    body.edit_imported_step(
      @cad.ImportedStepEdit::SetPoint(999999, [1.0, 2.0, 3.0]),
    ) {
    Err(message) => assert_true(message.contains("does not exist"))
    Ok(_) => fail("missing entity should fail")
  }
  match
    body.edit_imported_step(
      @cad.ImportedStepEdit::SetPoint(color_id, [1.0, 2.0, 3.0]),
    ) {
    Err(message) => assert_true(message.contains("CARTESIAN_POINT"))
    Ok(_) => fail("wrong entity kind should fail")
  }
  let point_id = body.imported_step_entity_ids("CARTESIAN_POINT")[0]
  match
    body.edit_imported_step(@cad.ImportedStepEdit::SetPoint(point_id, [1.0])) {
    Err(message) => assert_true(message.contains("two or three"))
    Ok(_) => fail("one-coordinate point should fail")
  }
  match
    body.edit_imported_step(@cad.ImportedStepEdit::RemoveEntity(product_id)) {
    Err(message) => assert_true(message.contains("still referenced"))
    Ok(_) => fail("removing a referenced entity should fail")
  }
  let box = @cad.BodyPart::box_mm("box", 10.0, 10.0, 10.0)
  match box.edit_imported_step(@cad.ImportedStepEdit::SetProductName(1, "x")) {
    Err(message) => assert_true(message.contains("not an imported STEP solid"))
    Ok(_) => fail("non-imported body should fail")
  }
}

///|
test "imported STEP point edit rebuilds the body box and preserves placement" {
  let step_src = "ISO-10303-21;\nHEADER;\nFILE_DESCRIPTION(('test'),'2;1');\nFILE_NAME('probe.step','2026-11-19T00:00:00',(''),(''),'','','');\nFILE_SCHEMA(('AUTOMOTIVE_DESIGN { 1 0 10303 214 1 1 1 1 }'));\nENDSEC;\nDATA;\n#1=CARTESIAN_POINT('p1',(0.,0.,0.));\n#2=CARTESIAN_POINT('p2',(10.,20.,30.));\n#3=VERTEX_POINT('',#1);\n#4=VERTEX_POINT('',#2);\nENDSEC;\nEND-ISO-10303-21;\n"
  let body = @cad.BodyPart::imported_step(
    "probe",
    step_src,
    source="test",
    density=@urdf.Density::g_per_cm3(2.0),
    x_mm=5.0,
    part=Some(@cad.PartMeta::new("PROBE-1", process="purchased")),
  )
  let (x0, x1, _, y1, _, z1) = body.node.bounding_box()
  assert_true((x0 - 5.0).abs() < 1.0e-9)
  assert_true((x1 - 15.0).abs() < 1.0e-9)
  assert_true((y1 - 20.0).abs() < 1.0e-9)
  assert_true((z1 - 30.0).abs() < 1.0e-9)
  let edited = match
    body.edit_imported_step(
      @cad.ImportedStepEdit::SetPoint(1, [-5.0, -5.0, -5.0]),
    ) {
    Ok(value) => value
    Err(message) => fail("point edit failed: " + message)
  }
  let (nx0, nx1, ny0, ny1, nz0, nz1) = edited.node.bounding_box()
  assert_true((nx0 - 0.0).abs() < 1.0e-9)
  assert_true((nx1 - 15.0).abs() < 1.0e-9)
  assert_true((ny0 - -5.0).abs() < 1.0e-9)
  assert_true((ny1 - 20.0).abs() < 1.0e-9)
  assert_true((nz0 - -5.0).abs() < 1.0e-9)
  assert_true((nz1 - 30.0).abs() < 1.0e-9)
  assert_true(edited.inertial.mass > body.inertial.mass)
  assert_eq(edited.collisions.length(), 1)
  assert_eq(edited.name, "probe")
  assert_eq(edited.node.tx, body.node.tx)
  assert_eq(edited.node.ty, body.node.ty)
  assert_eq(edited.node.tz, body.node.tz)
  assert_eq(edited.node.rx, body.node.rx)
  assert_eq(edited.node.ry, body.node.ry)
  assert_eq(edited.node.rz, body.node.rz)
  match edited.part {
    Some(part) => assert_eq(part.part_number, "PROBE-1")
    None => fail("part metadata should be preserved")
  }
  assert_true(edited.imported_step_text().unwrap().contains("(-5.0,-5.0,-5.0)"))
}

///|
test "component edit imported step updates a named body" {
  let comp = @cad.Component::new("assembly")
    .add_body(@cad.BodyPart::box_mm("base", 40.0, 30.0, 10.0))
    .add_body(
      @cad.BodyPart::imported_step("board", vendor_cuboid_step(), source="test"),
    )
  let color_id = comp.bodies[1].imported_step_colors()[0].entity_id
  let edited = match
    comp.edit_imported_step(
      "board",
      @cad.ImportedStepEdit::SetColor(color_id, 0.1, 0.2, 0.3),
    ) {
    Ok(value) => value
    Err(message) => fail("component edit failed: " + message)
  }
  assert_eq(edited.bodies.length(), 2)
  assert_eq(edited.bodies[1].imported_step_colors()[0].red, 0.1)
  assert_true(comp.bodies[1].imported_step_colors()[0].red != 0.1)
  let step = edited.to_step_file()
  assert_true(
    step.contains("0.1") && step.contains("0.2") && step.contains("0.3"),
  )
  assert_true(step.contains("MANIFOLD_SOLID_BREP"))
  match
    comp.edit_imported_step("missing", @cad.ImportedStepEdit::RemoveEntity(1)) {
    Err(message) => assert_true(message.contains("has no body"))
    Ok(_) => fail("missing body should fail")
  }
  match
    comp.edit_imported_step(
      "base",
      @cad.ImportedStepEdit::SetPoint(1, [1.0, 2.0, 3.0]),
    ) {
    Err(message) => assert_true(message.contains("not an imported STEP solid"))
    Ok(_) => fail("non-imported body should fail")
  }
}
