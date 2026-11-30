///|
test "Fastener::new defaults host and accepts an explicit value" {
  let f = Fastener::new("bolt", FastenerKind::Screw)
  assert_eq(f.host, "")
  let g = Fastener::new("bolt", FastenerKind::Screw, host="krc_custom_motor")
  assert_eq(g.host, "krc_custom_motor")
}

///|
/// Small fixture: a stack of discs plus one deliberately unclassified node.
fn es_design() -> @step_cad.Design {
  @step_cad.Design::new(name="es")
  .add(@step_cad.Cylinder::new(10.0, 5.0).with_name("base").translate(z=0.0))
  .add(@step_cad.Cylinder::new(8.0, 4.0).with_name("bearing").translate(z=7.0))
  .add(@step_cad.Cylinder::new(6.0, 3.0).with_name("screw").translate(z=14.0))
  .add(@step_cad.Cylinder::new(2.0, 2.0).with_name("orphan").translate(z=20.0))
}

///|
test "placements reports assembled and final spans in millimetres" {
  let design = es_design()
  let stack = ExplodeStack::z_axis(anchor="base", gap_mm=10.0)
    .group(label="bearing", patterns=["bearing"])
    .group(label="screw", patterns=["screw"])
  let ps = stack.placements(design)
  assert_eq(ps.length(), 2)
  assert_eq(ps[0].matched_names, ["bearing"])
  assert_eq(ps[1].matched_names, ["screw"])
  // Assembled spans are the fixture Z extents, untouched by the explode.
  assert_true((ps[0].assembled_span_mm.0 - 7.0).abs() < 1.0e-6)
  assert_true((ps[0].assembled_span_mm.1 - 11.0).abs() < 1.0e-6)
  // Final spans are collision-free and separated by at least the declared gap.
  assert_true(ps[0].final_span_mm.1 + 9.99 <= ps[1].final_span_mm.0)
  assert_eq(ps[0].declared_gap_mm, 10.0)
  // offsets() must agree with the Z component of each layer's offset vector.
  let offs = stack.allow_unmatched(["orphan"]).offsets(design)
  assert_eq(offs.length(), 4)
  assert_true((offs[1].1.2 - ps[0].offset_mm.2).abs() < 1.0e-6)
  assert_true((offs[2].1.2 - ps[1].offset_mm.2).abs() < 1.0e-6)
}

///|
test "diagnostics reports unmatched nodes and empty layers" {
  let design = es_design()
  let stack = ExplodeStack::z_axis(anchor="base", gap_mm=10.0)
    .group(label="bearing", patterns=["bearing"])
    .group(label="missing", patterns=["no_such_part"])
  let diag = stack.diagnostics(design)
  assert_true(diag.unmatched.contains("orphan"))
  assert_true(diag.unmatched.contains("screw"))
  assert_eq(diag.empty_layers.length(), 1)
  assert_true(!diag.is_ok())
}

///|
test "allow_unmatched clears the unmatched report" {
  let design = es_design()
  let stack = ExplodeStack::z_axis(anchor="base", gap_mm=10.0)
    .group(label="bearing", patterns=["bearing"])
    .allow_unmatched(["orphan", "screw"])
  let diag = stack.diagnostics(design)
  assert_eq(diag.unmatched.length(), 0)
}

///|
test "offsets is strict by default and raises on unmatched nodes" {
  let design = es_design()
  let stack = ExplodeStack::z_axis(anchor="base", gap_mm=10.0).group(
    label="bearing",
    patterns=["bearing"],
  )
  let mut raised = false
  try {
    let _ = stack.offsets(design)
  } catch {
    ExplodeError(_) => raised = true
  }
  assert_true(raised)
  let clean = ExplodeStack::z_axis(anchor="base", gap_mm=10.0)
    .group(label="bearing", patterns=["bearing"])
    .group(label="screw", patterns=["screw"])
    .group(label="orphan", patterns=["orphan"])
  assert_eq(clean.offsets(design).length(), 4)
}

///|
test "apply is strict by default and raises on unmatched nodes" {
  let design = es_design()
  let stack = ExplodeStack::z_axis(anchor="base", gap_mm=10.0).group(
    label="bearing",
    patterns=["bearing"],
  )
  let mut raised = false
  try {
    let _ = stack.apply(design)
  } catch {
    ExplodeError(_) => raised = true
  }
  assert_true(raised)
}

///|
test "allow_unmatched makes a partial stack strict-safe" {
  let design = es_design()
  let stack = ExplodeStack::z_axis(anchor="base", gap_mm=10.0)
    .group(label="bearing", patterns=["bearing"])
    .allow_unmatched(["screw", "orphan"])
  assert_eq(stack.offsets(design).length(), 4)
  assert_eq(stack.apply(design).nodes().length(), 4)
}

///|
test "group color is applied by apply" {
  let design = es_design()
  let c = @step_cad.Rgb::new(0.1, 0.2, 0.3)
  let stack = ExplodeStack::z_axis(anchor="base", gap_mm=10.0)
    .group(label="bearing layer", patterns=["bearing"], color=Some(c))
    .allow_unmatched(["screw", "orphan"])
  let node = stack.apply(design).nodes()[1]
  let (r, g, b) = node.color.channels()
  assert_true((r - 0.1).abs() < 1.0e-6)
  assert_true((g - 0.2).abs() < 1.0e-6)
  assert_true((b - 0.3).abs() < 1.0e-6)
}

///|
test "Exact and Glob match modes do not swallow longer names" {
  let design = @step_cad.Design::new(name="es")
    .add(@step_cad.Cylinder::new(10.0, 5.0).with_name("base").translate(z=0.0))
    .add(@step_cad.Cylinder::new(4.0, 2.0).with_name("cap").translate(z=7.0))
    .add(
      @step_cad.Cylinder::new(4.0, 2.0).with_name("cap_cover").translate(z=10.0),
    )
    .add(
      @step_cad.Cylinder::new(4.0, 2.0).with_name("bolt_a").translate(z=13.0),
    )
    .add(
      @step_cad.Cylinder::new(4.0, 2.0).with_name("bolt_b").translate(z=16.0),
    )
  let exact = ExplodeStack::z_axis(anchor="base", gap_mm=10.0).group(
    label="cap",
    patterns=["cap"],
    match_mode=Exact,
  )
  assert_eq(exact.diagnostics(design).unmatched, [
    "cap_cover", "bolt_a", "bolt_b",
  ])
  let glob = ExplodeStack::z_axis(anchor="base", gap_mm=10.0).group(
    label="bolts",
    patterns=["bolt_*"],
    match_mode=Glob,
  )
  assert_eq(glob.diagnostics(design).unmatched, ["cap", "cap_cover"])
}

///|
test "group declares slide, label and reason on one layer" {
  let design = es_design()
  let stack = ExplodeStack::z_axis(anchor="base", gap_mm=10.0)
    .group(
      label="controller",
      patterns=["bearing", "screw"],
      slide_mm=(0.0, -135.0, 0.0),
      reason="side bay",
    )
    .allow_unmatched(["orphan"])
  let ps = stack.placements(design)
  assert_eq(ps.length(), 1)
  assert_eq(ps[0].label, "controller")
  assert_eq(ps[0].reason, "side bay")
  assert_true((ps[0].offset_mm.1 + 135.0).abs() < 1.0e-6)
  let exploded = stack.apply(design)
  let (_, _, y0, y1, _, _) = exploded.nodes()[1].bounding_box()
  assert_true(y0 < -100.0 && y1 < -100.0)
}

///|
test "host assertion flags a fastener in the wrong layer" {
  let design = es_design()
  let bad = ExplodeStack::z_axis(anchor="base", gap_mm=10.0).group(
    label="screw",
    patterns=["screw"],
    host="bearing",
  )
  assert_true(bad.diagnostics(design).host_violations.length() > 0)
  let good = ExplodeStack::z_axis(anchor="base", gap_mm=10.0)
    .group(label="bearing", patterns=["bearing"])
    .group(label="screw", patterns=["screw"], host="bearing")
  assert_eq(good.diagnostics(design).host_violations.length(), 0)
}

///|
test "group replaces a fastener schedule with labelled, host-checked layers" {
  let stack = ExplodeStack::z_axis(anchor="base", gap_mm=10.0)
    .group(label="cover_m3x5_screws", patterns=["cover_m3x5"], host="fan_cover")
    .group(
      label="housing_m3x8_screws",
      patterns=["housing_m3x8"],
      host="custom_motor",
    )
    .group(
      label="rotor_m3x30_screws",
      patterns=["rotor_m3x30"],
      host="custom_motor",
    )
  let ps = stack.placements(es_design())
  assert_eq(ps.length(), 3)
  assert_eq(ps[0].label, "cover_m3x5_screws")
  assert_eq(ps[0].host, Some("fan_cover"))
  assert_eq(ps[1].host, Some("custom_motor"))
  assert_eq(ps[2].label, "rotor_m3x30_screws")
}

///|
test "group with side=Below places a layer under the anchor" {
  let design = es_design()
  let stack = ExplodeStack::z_axis(anchor="base", gap_mm=10.0)
    .group(label="rear plate", patterns=["bearing"], side=Below)
    .allow_unmatched(["screw", "orphan"])
  let ps = stack.placements(design)
  assert_eq(ps.length(), 1)
  assert_eq(ps[0].side, -1)
  assert_true(ps[0].final_span_mm.1 < 0.0)
  let offs = stack.offsets(design)
  assert_true(offs[1].1.2 < 0.0)
}

///|
test "group with a predicate splits nodes sharing one name pattern" {
  let design = es_design()
  let stack = ExplodeStack::z_axis(anchor="base", gap_mm=10.0)
    .group(
      label="high bearing",
      patterns=["bearing", "screw", "orphan"],
      predicate=Some(fn(n) { n.tz >= 10.0 }),
    )
    .group(
      label="low parts",
      patterns=["bearing", "screw", "orphan"],
      predicate=Some(fn(n) { n.tz < 10.0 }),
    )
  let ps = stack.placements(design)
  assert_eq(ps.length(), 2)
  assert_eq(ps[0].matched_names, ["screw", "orphan"])
  assert_eq(ps[1].matched_names, ["bearing"])
  assert_eq(stack.diagnostics(design).unmatched, [])
}

///|
test "describe emits layer labels and final spans as Markdown" {
  let design = es_design()
  let md = ExplodeStack::z_axis(anchor="base", gap_mm=10.0)
    .group(
      label="bearing layer",
      patterns=["bearing"],
      reason="lift off the seat",
    )
    .describe(design)
  assert_true(md.contains("bearing layer"))
  assert_true(md.contains("lift off the seat"))
  assert_true(md.contains("Final Z"))
}

///|
test "describe names the Z axis in the generated table" {
  let md = ExplodeStack::z_axis(anchor="base", gap_mm=10.0)
    .group(label="bearing", patterns=["bearing"])
    .describe(es_design())
  assert_true(md.contains("Assembled Z (mm)"))
  assert_true(md.contains("Final Z (mm)"))
}

///|
test "with_anchor keeps a second stationary part in place" {
  let design = @step_cad.Design::new(name="es")
    .add(@step_cad.Cylinder::new(10.0, 5.0).with_name("base").translate(z=0.0))
    .add(
      @step_cad.Cylinder::new(10.0, 5.0).with_name("bracket").translate(z=12.0),
    )
    .add(@step_cad.Cylinder::new(4.0, 2.0).with_name("screw").translate(z=20.0))
  let offs = ExplodeStack::z_axis(anchor="base", gap_mm=10.0)
    .with_anchor("bracket")
    .group(label="screw", patterns=["screw"])
    .offsets(design)
  assert_eq(offs.length(), 3)
  assert_true(offs[0].1.2.abs() < 1.0e-6)
  assert_true(offs[1].1.2.abs() < 1.0e-6)
  assert_true(offs[2].1.2 > 0.0)
}
