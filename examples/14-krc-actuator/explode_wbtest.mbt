///|
/// One representative node per exploded layer, named exactly as `to_design()`
/// emits them. `placements()` groups them by layer, so the golden label order
/// below pins the physical assembly sequence that was fixed by hand.
fn krc_fixture_design() -> @step_cad.Design {
  let names = [
    "krc_cover_cover_body", "krc_cover_insert_d4_1", "krc_cover_insert_d5_1", "krc_cover_fan",
    "krc_cover_fan_cover", "krc_cover_m3x5_1", "krc_pcb_pcb_board", "krc_thermal_pad_thermal_pad_strip",
    "krc_custom_motor_custom_motor", "krc_housing_m3x16_1", "krc_housing_m3x8_1",
    "krc_housing_bearing_top", "krc_output_m3x17_21_1", "krc_output_output_bush_lower_1",
    "krc_output_output_body_bottom", "bearing_50_65_in_bearing-6810", "krc_ring_gear_housing_in",
    "krc_rotor_eccentric_shaft", "krc_rotor_rotor_bearing_lower", "krc_rotor_m3x30_1",
    "krc_disk1_disk1", "krc_disk2_disk2", "krc_ring_gear_ring_pin_1", "krc_ring_gear_ring_bush_lower_1",
    "krc_housing_front_housing_front", "bearing_50_65_front_bearing-6810", "krc_output_insert_m3_1",
    "krc_output_output_body_top", "krc_ring_gear_m3x45_1",
  ]
  let mut design = @step_cad.Design::new(name="krc-fixture")
  for name in names {
    design = design.add(
      @step_cad.Cylinder::new(2.0, 2.0).with_name(name).translate(z=0.0),
    )
  }

  //
  design
}

///|
/// Looks up a node's offset in the stack's `offsets()` result.
fn offset_z(
  offsets : Array[(String, (Double, Double, Double))],
  name : String,
) -> Double {
  for entry in offsets {
    if entry.0 == name {
      return entry.1.2
    }
  }
  -1.0
}

///|
fn label_index(ps : Array[@cad.LayerPlacement], label : String) -> Int32 {
  for k in 0..<ps.length() {
    if ps[k].label == label {
      return k
    }
  }
  -1
}

///|
test "krc explode stack classifies every fixture node and all layers match" {
  let diag = krc_explode_stack().diagnostics(krc_fixture_design())
  assert_eq(diag.unmatched, [])
  assert_eq(diag.empty_layers, [])
  assert_eq(diag.host_violations.length(), 0)
  assert_true(diag.is_ok())
}

///|
test "krc explode layer labels follow the assembly order" {
  let ps = krc_explode_stack().placements(krc_fixture_design())
  let labels = ps.map(fn(p) { p.label })
  assert_eq(labels, [
    "cover d4 inserts", "cover d5 inserts", "fan", "fan cover", "cover m3x5 screws",
    "controller", "motor core", "motor m3x8 flange screws", "top bearing", "output shoulder bolts",
    "output carrier", "inner 6810 bearing", "KRC-HOUSING-IN", "eccentric shaft",
    "shaft m3x30 screws", "disk 1", "disk 2", "ring pins", "KRC-HOUSING-FRONT", "front 6810 bearing",
    "output inserts", "KRC-OUTPUT-TOP", "ring m3x45 screws",
  ])
}

///|
test "m3x8 sits above the motor core and m3x16 travels with it" {
  let design = krc_fixture_design()
  let offs = krc_explode_stack().offsets(design)
  let motor = offset_z(offs, "krc_custom_motor_custom_motor")
  assert_true(offset_z(offs, "krc_housing_m3x16_1") == motor)
  assert_true(offset_z(offs, "krc_housing_m3x8_1") > motor)
}

///|
test "m3x30 sits directly above the eccentric shaft" {
  let ps = krc_explode_stack().placements(krc_fixture_design())
  let shaft = label_index(ps, "eccentric shaft")
  let screws = label_index(ps, "shaft m3x30 screws")
  assert_eq(screws, shaft + 1)
}

///|
test "bearing, carrier and inner housing nest in that order" {
  let ps = krc_explode_stack().placements(krc_fixture_design())
  let carrier = label_index(ps, "output carrier")
  let bearing = label_index(ps, "inner 6810 bearing")
  let housing = label_index(ps, "KRC-HOUSING-IN")
  assert_true(carrier < bearing)
  assert_true(bearing < housing)
  assert_true(ps[carrier].final_span_mm.1 <= ps[bearing].final_span_mm.0)
  assert_true(ps[bearing].final_span_mm.1 <= ps[housing].final_span_mm.0)
}

///|
test "controller is the only layer with a declared side slide" {
  let ps = krc_explode_stack().placements(krc_fixture_design())
  let mut slides = 0
  for p in ps {
    if p.slide_mm.1 != 0.0 {
      slides += 1
      assert_eq(p.label, "controller")
      assert_true(p.slide_mm.1 < 0.0)
    }
  }
  assert_eq(slides, 1)
}

///|
test "all six screw groups carry a host assertion" {
  let ps = krc_explode_stack().placements(krc_fixture_design())
  let mut hosted = 0
  for p in ps {
    match p.host {
      Some(_) => hosted += 1
      None => ()
    }
  }
  assert_true(hosted >= 6)
}

///|
/// Looks up a node's applied color in an exploded design.
fn node_color(
  design : @step_cad.Design,
  name : String,
) -> (Double, Double, Double) {
  for node in design.nodes() {
    if node.name == name {
      return node.color.channels()
    }
  }
  (-1.0, -1.0, -1.0)
}

///|
fn near(a : Double, b : Double) -> Bool {
  (a - b).abs() < 1.0e-6
}

///|
test "krc stack applies one role color per layer" {
  let applied = krc_explode_stack().apply(krc_fixture_design())
  let board = node_color(applied, "krc_pcb_pcb_board")
  assert_true(near(board.0, 0.05) && near(board.1, 0.38) && near(board.2, 0.16))
  let fan = node_color(applied, "krc_cover_fan")
  assert_true(near(fan.0, 0.30) && near(fan.1, 0.30) && near(fan.2, 0.34))
  let bearing = node_color(applied, "krc_housing_bearing_top")
  assert_true(
    near(bearing.0, 0.80) && near(bearing.1, 0.80) && near(bearing.2, 0.84),
  )
  let screw = node_color(applied, "krc_cover_m3x5_1")
  assert_true(near(screw.0, 0.20) && near(screw.1, 0.45) && near(screw.2, 0.90))
}
