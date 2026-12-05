/// Benchmarks for the analysis and robot-construction paths.
///
/// `analyze_robot`/`placed_shapes` used to compile the component tree twice
/// (once for the robot, once for the link list), and `to_robot` copied the
/// joints/links arrays on every builder call. These benchmarks guard against
/// regressing to the doubled compile.
///
/// Run with: moon bench --release -f analysis-bench_test.mbt

///|
fn bench_chain(n : Int32) -> @cad.Component {
  let mut current = @cad.Component::new("link_0")
    .add_body(@cad.BodyPart::box_mm("body_0", 20.0, 10.0, 5.0))
    .add_mate_mm_deg("out_0", axis=(0.0, 0.0, 1.0))
  for i in 1..<n {
    let child = @cad.Component::new("link_\{i}")
      .add_body(@cad.BodyPart::box_mm("body_\{i}", 20.0, 10.0, 5.0))
      .add_mate_mm_deg("out_\{i}", axis=(0.0, 0.0, 1.0))
    current = current.attach(
      "joint_\{i}",
      parent_mate="out_\{i - 1}",
      child,
      child_mate="origin",
      spec=@cad.JointSpec::revolute(
        @urdf.JointLimit::new(
          effort=5.0,
          velocity=1.0,
          lower=Some(-3.0),
          upper=Some(3.0),
        ),
      ),
    )
  }
  current
}

///|
test "bench analyze_robot/120" (b : @bench.T) {
  let comp = bench_chain(120)
  b.bench(fn() { b.keep(@cad.analyze_robot(comp, []).poses.length()) })
}

///|
test "bench to_robot/120" (b : @bench.T) {
  let comp = bench_chain(120)
  b.bench(fn() { b.keep(comp.to_robot().links.length()) })
}
