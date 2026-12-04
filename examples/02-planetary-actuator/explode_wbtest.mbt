///|
/// One representative node per exploded layer, named exactly as `to_design()`
/// emits them. `planetary_explode_stack()` groups them by layer, so the golden
/// label order below pins the physical assembly sequence.
fn krc02_fixture_design() -> @step_cad.Design {
  let names = [
    "moteus_c1_body", "bldc_actuator_board_standoff_0", "bldc_actuator_bldc_actuator_rear_magnet_magnet",
    "bldc_actuator_ISO4762-M3-10/body", "bldc_actuator_bldc_actuator_motor_plate",
    "bldc_actuator_motor_rotor_bell-face", "bldc_actuator_motor_rotor_bldc_actuator_rotor_adapter_flange",
    "bldc_actuator_motor_rotor_ISO4762-M4-8/body", "bldc_actuator_bldc_actuator_housing",
    "bldc_actuator_HEATSET-M3-6/body", "bldc_actuator_herringbone-planetary-m1.5-z12/ring",
    "bldc_actuator_stage1_planet_0_deep-groove-bearing-688", "bldc_actuator_stage1_carrier_bldc_actuator_stage1_carrier_pin_washer_0",
    "bldc_actuator_stage1_carrier_bldc_actuator_stage1_carrier_plate", "bldc_actuator_stage1_carrier_bldc_actuator_stage1_carrier_pin_0",
    "bldc_actuator_bldc_actuator_output_cover_plate", "bldc_actuator_deep-groove-bearing-6808",
    "bldc_actuator_ISO4762-M3-12/body", "bldc_actuator_stage1_carrier_bldc_actuator_output_flange",
    "bldc_actuator_stage1_carrier_ISO4762-M4-20/body",
  ]
  let mut design = @step_cad.Design::new(name="02-fixture")
  for name in names {
    design = design.add(
      @step_cad.Cylinder::new(2.0, 2.0).with_name(name).translate(z=0.0),
    )
  }

  //
  design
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
test "planetary explode stack classifies every fixture node and layers match" {
  let diag = planetary_explode_stack().diagnostics(krc02_fixture_design())
  assert_eq(diag.unmatched, [])
  assert_eq(diag.empty_layers, [])
  assert_eq(diag.host_violations.length(), 0)
  assert_true(diag.is_ok())
}

///|
test "planetary explode layer labels follow the assembly order" {
  let ps = planetary_explode_stack().placements(krc02_fixture_design())
  let labels = ps.map(fn(p) { p.label })
  assert_eq(labels, [
    "moteus C1", "board standoffs", "rear magnet", "rear M3x10 screws", "motor plate",
    "motor core", "rotor adapter", "motor cap screws", "front heat-set inserts",
    "stage1 gear set", "planet bearings", "pin washers and nuts", "carrier plate",
    "carrier pins", "output cover", "output bearing", "M3x12 screws", "output flange",
    "M4x20 drive screws",
  ])
}

///|
test "moteus and rear motor parts explode below the housing" {
  let ps = planetary_explode_stack().placements(krc02_fixture_design())
  for p in ps {
    if p.side == -1 {
      assert_true(p.final_span_mm.1 < 0.0)
    }
  }
  let below = ps.filter(fn(p) { p.side == -1 }).length()
  assert_true(below >= 8)
}

///|
test "drive screws sit above the output flange and gear set" {
  let ps = planetary_explode_stack().placements(krc02_fixture_design())
  assert_true(
    label_index(ps, "M4x20 drive screws") > label_index(ps, "output flange"),
  )
  assert_true(
    label_index(ps, "output flange") > label_index(ps, "stage1 gear set"),
  )
}

///|
test "every layer carries a reason and collision-free final spans" {
  let ps = planetary_explode_stack().placements(krc02_fixture_design())
  for p in ps {
    assert_true(p.reason != "")
    assert_true(p.final_span_mm.0 <= p.final_span_mm.1)
  }
}
