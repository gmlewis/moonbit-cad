/// Benchmarks for the explode-stack computation paths.
///
/// The stack performs a bounding-box pass over every node of the design;
/// `offsets`/`apply`/`to_offsets`/`plan_json` used to each pay for it
/// multiple times. These benchmarks guard against reintroducing redundant
/// classification passes.
///
/// Run with: moon bench --release -f explode-stack_bench_test.mbt

///|
fn bench_arc_circle(d : Double) -> Array[@step_cad.ProfileSegment] {
  let r = d / 2.0

  //
  [
    @step_cad.ProfileSegment::SegmentArc((r, 0.0), (0.0, r), (0.0, 0.0)),
    @step_cad.ProfileSegment::SegmentArc((0.0, r), (-r, 0.0), (0.0, 0.0)),
    @step_cad.ProfileSegment::SegmentArc((-r, 0.0), (0.0, -r), (0.0, 0.0)),
    @step_cad.ProfileSegment::SegmentArc((0.0, -r), (r, 0.0), (0.0, 0.0)),
  ]
}

///|
fn bench_design(nodes_per_layer : Int32) -> @step_cad.Design {
  let mut design = @step_cad.Design::new(name="bench").add(
    @step_cad.Cylinder::new(40.0, 30.0).with_name("housing").translate(z=0.0),
  )
  for i in 0..<nodes_per_layer {
    let z = 40.0 + i.to_double() * 12.0
    design = design.add(
      @step_cad.ExtrudedArcProfile::new(bench_arc_circle(30.0), 6.0)
      .as_shape()
      .with_name("gear_stage_\{i}")
      .translate(z~),
    )
    design = design.add(
      @step_cad.Cylinder::new(3.0, 4.0).with_name("heatset_\{i}").translate(z~),
    )
    design = design.add(
      @step_cad.ExtrudedArcProfile::new(bench_arc_circle(44.0), 10.0)
      .as_shape()
      .with_name("bldc_motor_\{i}")
      .translate(z=-40.0 - i.to_double() * 12.0),
    )
    design = design.add(
      @step_cad.Cylinder::new(8.0, 12.0)
      .with_name("moteus_\{i}")
      .translate(z=-40.0 - i.to_double() * 12.0 - 20.0),
    )
  }

  //
  design
}

///|
fn bench_stack() -> @cad.ExplodeStack {
  @cad.ExplodeStack::z_axis(anchor="housing", gap_mm=5.0)
  .group(@cad.ExplodeLayer::new(label="gear stages", patterns=["gear_stage"]))
  .group(@cad.ExplodeLayer::new(label="heat set inserts", patterns=["heatset"]))
  .group(
    @cad.ExplodeLayer::new(label="motors", patterns=["bldc_motor"]).with_side(
      @cad.ExplodeSide::Below,
    ),
  )
  .group(
    @cad.ExplodeLayer::new(label="controllers", patterns=["moteus"]).with_side(
      @cad.ExplodeSide::Below,
    ),
  )
}

///|
test "bench offsets" (it : @bench.T) {
  let design = bench_design(30)
  let stack = bench_stack()
  it.bench(fn() { it.keep(Some(stack.offsets(design)) catch { _ => None }) })
}

///|
test "bench diagnostics" (it : @bench.T) {
  let design = bench_design(30)
  let stack = bench_stack()
  it.bench(fn() { it.keep(stack.diagnostics(design).is_ok()) })
}

///|
test "bench placements" (it : @bench.T) {
  let design = bench_design(30)
  let stack = bench_stack()
  it.bench(fn() { it.keep(stack.placements(design).length()) })
}

///|
test "bench plan_json" (it : @bench.T) {
  let design = bench_design(30)
  let stack = bench_stack()
  it.bench(fn() { it.keep(stack.plan_json(design, example="bench").length()) })
}

///|
test "bench to_offsets" (it : @bench.T) {
  let design = bench_design(30)
  let stack = bench_stack()
  it.bench(fn() { it.keep(Some(stack.to_offsets(design)) catch { _ => None }) })
}
