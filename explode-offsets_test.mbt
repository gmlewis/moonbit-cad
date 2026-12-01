///|
/// Contract tests for the declared explode-offset value shared by all three
/// explode mechanisms and the `ExplodeStack` producer.
test "ExplodeOffsets serializes the canonical contract" {
  let offs = @cad.ExplodeOffsets::coaxial([
    @cad.ExplodeOffsetNode::new(name="a", offset_mm=(0.0, 0.0, 10.0)),
    @cad.ExplodeOffsetNode::new(
      name="b",
      offset_mm=(0.0, 0.0, 50.0),
      assembled_center_mm=(0.0, 0.0, 20.0),
      color=@step_cad.Rgb::new(0.1, 0.2, 0.3),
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

///|
test "validate reports an empty node list" {
  let offs = @cad.ExplodeOffsets::coaxial([])
  assert_true(offs.validate().length() > 0)
}

///|
test "validate reports non-finite offsets" {
  let huge = 1.0e300 * 1.0e300
  let offs = @cad.ExplodeOffsets::freeform([
    @cad.ExplodeOffsetNode::new(name="bad", offset_mm=(huge, 0.0, 0.0)),
  ])
  assert_true(offs.validate().length() > 0)
}

///|
test "validate accepts a well-formed offsets value" {
  let offs = @cad.ExplodeOffsets::coaxial([
    @cad.ExplodeOffsetNode::new(name="a", offset_mm=(0.0, 0.0, 10.0)),
  ])
  assert_eq(offs.validate().length(), 0)
}

///|
test "canonical offsets serialize to a stable document" {
  let offs = @cad.ExplodeOffsets::coaxial([
    @cad.ExplodeOffsetNode::new(name="a", offset_mm=(0.0, 0.0, 10.0)),
  ])
  inspect(
    offs.to_json(),
    content=(
      #|{"schema":"gmlewis/cad/explode-offsets@1","layout":"coaxial","source":"declared","nodes":[{"name":"a","offset_mm":[0,0,10],"assembled_center_mm":null,"color":null}],"layers":[]}
    ),
  )
}

///|
test "optional node metadata takes plain values" {
  let node = @cad.ExplodeOffsetNode::new(
    name="a",
    offset_mm=(0.0, 0.0, 10.0),
    assembled_center_mm=(1.0, 2.0, 3.0),
    color=@step_cad.Rgb::new(0.4, 0.5, 0.6),
  )
  let center = match node.assembled_center_mm {
    Some(c) => c.0
    None => -1.0
  }
  assert_true((center - 1.0).abs() < 1.0e-6)
  let (r, _, _) = match node.color {
    Some(c) => c.channels()
    None => (-1.0, -1.0, -1.0)
  }
  assert_true((r - 0.4).abs() < 1.0e-6)
}
