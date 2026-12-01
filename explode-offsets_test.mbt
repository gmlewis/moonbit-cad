///|
/// All three mechanisms share one declared output value. These tests define
/// that value and the `ExplodeStack` producer before they exist.
test "ExplodeOffsets serializes the canonical contract" {
  let offs = @cad.ExplodeOffsets::coaxial([
    @cad.ExplodeOffsetNode::new(name="a", offset_mm=(0.0, 0.0, 10.0)),
    @cad.ExplodeOffsetNode::new(
      name="b",
      offset_mm=(0.0, 0.0, 50.0),
      assembled_center_mm=Some((0.0, 0.0, 20.0)),
      color=Some(@step_cad.Rgb::new(0.1, 0.2, 0.3)),
    ),
  ])
  let json = offs.to_json()
  assert_true(json.contains("gmlewis/cad/explode-offsets@1"))
  assert_true(json.contains("coaxial"))
  assert_true(json.contains("declared"))
  assert_true(json.contains("\"a\""))
  assert_true(json.contains("0.1"))
}

///|
test "ExplodeOffsets freeform declares its layout" {
  let offs = @cad.ExplodeOffsets::freeform([
    @cad.ExplodeOffsetNode::new(name="screw", offset_mm=(24.0, 0.0, 475.0)),
  ])
  assert_eq(offs.layout, "freeform")
  assert_eq(offs.source, "declared")
  assert_true(offs.to_json().contains("freeform"))
}

///|
test "ExplodeStack::to_offsets declares coaxial offsets for every node" {
  let design = @step_cad.Design::new(name="es")
    .add(@step_cad.Cylinder::new(10.0, 5.0).with_name("base").translate(z=0.0))
    .add(
      @step_cad.Cylinder::new(8.0, 4.0).with_name("bearing").translate(z=7.0),
    )
  let stack = @cad.ExplodeStack::z_axis(anchor="base", gap_mm=10.0).group(
    @cad.ExplodeLayer::new(label="bearing", patterns=["bearing"]),
  )
  let offs = stack.to_offsets(design)
  assert_eq(offs.layout, "coaxial")
  assert_eq(offs.nodes.length(), 2)
  assert_true(offs.nodes[0].offset_mm.2 == 0.0)
  assert_true(offs.nodes[1].offset_mm.2 > 0.0)
  assert_true(offs.to_json().contains("bearing"))
}
