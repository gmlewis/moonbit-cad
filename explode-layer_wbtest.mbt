///|
/// `ExplodeLayer` is a public value: build it fluently, then hand the single
/// value to `group()`. These tests define that API before it exists.
fn sample_layer() -> ExplodeLayer {
  ExplodeLayer::new(label="fan", patterns=["krc_cover_fan"])
  .exact()
  .with_color(@step_cad.Rgb::new(0.30, 0.30, 0.34))
  .with_host("cover_body")
  .with_reason("cooling fan lifted out of its pocket")
}

///|
fn layer_design() -> @step_cad.Design {
  @step_cad.Design::new(name="layer")
  .add(@step_cad.Cylinder::new(10.0, 5.0).with_name("base").translate(z=0.0))
  .add(@step_cad.Cylinder::new(8.0, 4.0).with_name("bearing").translate(z=7.0))
}

///|
test "ExplodeLayer::new has safe defaults" {
  let l = ExplodeLayer::new(label="fan", patterns=["fan"])
  assert_eq(l.label, "fan")
  assert_eq(l.patterns, ["fan"])
  assert_eq(l.reason, "")
  let above = match l.side {
    Above => true
    _ => false
  }
  assert_true(above)
  let contains = match l.match_mode {
    Contains => true
    _ => false
  }
  assert_true(contains)
  let no_host = match l.host {
    None => true
    _ => false
  }
  assert_true(no_host)
  let no_color = match l.color {
    None => true
    _ => false
  }
  assert_true(no_color)
  assert_true(l.slide_mm.2.abs() < 1.0e-6)
}

///|
test "with_* builders set every declared option" {
  let l = sample_layer()
    .glob()
    .with_side(Below)
    .with_slide((0.0, -12.0, 0.0))
    .with_gap(7.0)
  let host_ok = match l.host {
    Some(h) => h == "cover_body"
    None => false
  }
  assert_true(host_ok)
  assert_eq(l.reason, "cooling fan lifted out of its pocket")
  let glob = match l.match_mode {
    Glob => true
    _ => false
  }
  assert_true(glob)
  let below = match l.side {
    Below => true
    _ => false
  }
  assert_true(below)
  let gap = match l.gap_override_mm {
    Some(g) => (g - 7.0).abs() < 1.0e-6
    None => false
  }
  assert_true(gap)
  assert_true((l.slide_mm.1 + 12.0).abs() < 1.0e-6)
  let (r, g, b) = match l.color {
    Some(c) => c.channels()
    None => (-1.0, -1.0, -1.0)
  }
  assert_true(
    (r - 0.30).abs() < 1.0e-6 &&
    (g - 0.30).abs() < 1.0e-6 &&
    (b - 0.34).abs() < 1.0e-6,
  )
}

///|
test "with_predicate keeps the filter callable" {
  let l = ExplodeLayer::new(label="a", patterns=["a"]).with_predicate(fn(n) {
    n.name == "bearing"
  })
  let ok = match l.predicate {
    Some(p) => p(layer_design().nodes()[1])
    None => false
  }
  assert_true(ok)
}

///|
test "group takes exactly one layer value" {
  let stack = ExplodeStack::z_axis(anchor="base", gap_mm=10.0).group(
    ExplodeLayer::new(label="bearing", patterns=["bearing"]),
  )
  assert_eq(stack.placements(layer_design()).length(), 1)
}

///|
test "a layer value carries color and side through apply" {
  let applied = ExplodeStack::z_axis(anchor="base", gap_mm=10.0)
    .group(
      ExplodeLayer::new(label="bearing", patterns=["bearing"])
      .with_color(@step_cad.Rgb::new(0.1, 0.2, 0.3))
      .with_side(Below),
    )
    .apply(layer_design())
  let node = applied.nodes()[1]
  let (r, g, b) = node.color.channels()
  assert_true((r - 0.1).abs() < 1.0e-6)
  assert_true((g - 0.2).abs() < 1.0e-6)
  assert_true((b - 0.3).abs() < 1.0e-6)
}
