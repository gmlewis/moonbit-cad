///|
test "stepped_snap_cartridge builds support-free bottom and flipped top halves" {
  let params = match @step_stepped.SteppedPlanetaryParams::new(num_elbows=4) {
    Ok(p) => p
    Err(e) => abort(e.message())
  }
  let pair = match @components.stepped_snap_cartridge(params) {
    Ok(p) => p
    Err(e) => abort(e.message())
  }
  assert_eq(pair.kind, "stepped")
  assert_true(pair.snap_count >= 9)
  assert_true(pair.bottom_print.nodes().length() >= 5)
  assert_true(pair.top_print.nodes().length() >= 4)
  assert_true(
    pair.exploded.nodes().any(fn(n) { n.name.contains("_snap_line_") }),
  )
  // Both print halves rest flat on z = 0.
  let mut bot_min_z = 1.0e9
  for n in pair.bottom_print.nodes() {
    let (_, _, _, _, z0, _) = n.bounding_box()
    if z0 < bot_min_z {
      bot_min_z = z0
    }
  }
  assert_true(bot_min_z.abs() < 0.5, msg="bottom_print min z = \{bot_min_z}")
  let mut top_min_z = 1.0e9
  for n in pair.top_print.nodes() {
    let (_, _, _, _, z0, _) = n.bounding_box()
    if z0 < top_min_z {
      top_min_z = z0
    }
  }
  assert_true(top_min_z.abs() < 0.5, msg="top_print min z = \{top_min_z}")
}

///|
test "wolfrom_snap_cartridge builds support-free bottom and flipped top halves" {
  let params = match @step_wolfrom.WolfromParams::new(num_elbows=4) {
    Ok(p) => p
    Err(e) => abort(e.message())
  }
  let pair = match @components.wolfrom_snap_cartridge(params) {
    Ok(p) => p
    Err(e) => abort(e.message())
  }
  assert_eq(pair.kind, "wolfrom")
  assert_true(pair.snap_count >= 9)
  assert_true(pair.bottom_print.nodes().length() >= 5)
  assert_true(pair.top_print.nodes().length() >= 4)
  assert_true(
    pair.exploded.nodes().any(fn(n) { n.name.contains("_snap_line_") }),
  )
  // Both print halves rest flat on z = 0.
  let mut bot_min_z = 1.0e9
  for n in pair.bottom_print.nodes() {
    let (_, _, _, _, z0, _) = n.bounding_box()
    if z0 < bot_min_z {
      bot_min_z = z0
    }
  }
  assert_true(bot_min_z.abs() < 0.5, msg="bottom_print min z = \{bot_min_z}")
  let mut top_min_z = 1.0e9
  for n in pair.top_print.nodes() {
    let (_, _, _, _, z0, _) = n.bounding_box()
    if z0 < top_min_z {
      top_min_z = z0
    }
  }
  assert_true(top_min_z.abs() < 0.5, msg="top_print min z = \{top_min_z}")
}
