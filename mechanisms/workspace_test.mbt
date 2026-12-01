///|
fn test_four_bar() -> @mechanisms.FourBarParams {
  @mechanisms.FourBarParams::new(
    ax=0.0,
    az=0.0,
    cx=50.0,
    cz=0.0,
    crank_len_mm=10.0,
    coupler_len_mm=45.5,
    guide_len_mm=15.0,
    output_len_mm=30.0,
  )
}

///|
fn test_five_bar() -> @mechanisms.FiveBarParams {
  @mechanisms.FiveBarParams::new(
    ax=-30.0,
    az=0.0,
    ex=30.0,
    ez=0.0,
    crank1_len_mm=40.0,
    crank2_len_mm=40.0,
    coupler1_len_mm=75.0,
    coupler2_len_mm=75.0,
  )
}

///|
test "four-bar workspace covers the crank revolution for a Grashof linkage" {
  let report = @mechanisms.four_bar_workspace(test_four_bar(), steps=360)
  assert_eq(report.samples, 360)
  assert_eq(report.solved, 360)
  assert_eq(report.dead_zones.length(), 0)
  assert_true(report.min_reach_mm > 0.0)
  assert_true(report.max_reach_mm >= report.min_reach_mm)
  assert_true(report.min_transmission_deg > 0.0)
}

///|
test "four-bar workspace reports dead zones for a rocker linkage" {
  // Ground longer than crank + coupler: the crank cannot rotate fully, so
  // some crank angles are unreachable.
  let rocker = @mechanisms.FourBarParams::new(
    ax=0.0,
    az=0.0,
    cx=70.0,
    cz=0.0,
    crank_len_mm=20.0,
    coupler_len_mm=35.0,
    guide_len_mm=20.0,
    output_len_mm=25.0,
  )
  let report = @mechanisms.four_bar_workspace(rocker, steps=180)
  assert_true(report.solved < report.samples)
  assert_true(report.dead_zones.length() > 0)
  for zone in report.dead_zones {
    assert_true(zone.end_deg > zone.start_deg)
    assert_true(zone.start_deg >= 0.0)
    assert_true(zone.end_deg <= 362.0)
  }
}

///|
test "five-bar workspace covers the crank grid for a compact linkage" {
  let report = @mechanisms.five_bar_workspace(test_five_bar(), steps=18)
  assert_eq(report.samples, 324)
  assert_eq(report.solved, 324)
  assert_eq(report.dead_zones.length(), 0)
  assert_true(report.max_reach_mm > report.min_reach_mm)
}

///|
test "five-bar workspace flags unreachable crank-1 columns" {
  // Huge ground span: no pose solves anywhere.
  let stretched = @mechanisms.FiveBarParams::new(
    ax=-300.0,
    az=0.0,
    ex=300.0,
    ez=0.0,
    crank1_len_mm=30.0,
    crank2_len_mm=30.0,
    coupler1_len_mm=60.0,
    coupler2_len_mm=60.0,
  )
  let report = @mechanisms.five_bar_workspace(stretched, steps=12)
  assert_eq(report.solved, 0)
  assert_eq(report.min_reach_mm, 0.0)
  assert_eq(report.dead_zones.length(), 1)
}

///|
test "workspace report serializes to stable JSON" {
  let report = @mechanisms.four_bar_workspace(test_four_bar(), steps=72)
  let json = report.to_json().stringify()
  assert_true(json.contains("\"samples\":72"))
  assert_true(json.contains("\"solved\":72"))
  assert_true(json.contains("\"dead_zones\":[]"))
  assert_true(json.contains("\"min_reach_mm\":"))
  assert_true(json.contains("\"min_transmission_deg\":"))
}

///|
test "workspace report shows a one-line summary" {
  let report = @mechanisms.four_bar_workspace(test_four_bar(), steps=36)
  let text = "\{report}"
  assert_true(text.contains("36/36"))
  assert_true(text.contains("reach"))
}
