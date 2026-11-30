///|
test "high-torque A12 actuator emits ACT-HOUSING and PGB-CARRIER load cases" {
  let act = @components.planetary_bldc_actuator(
    name="bldc_actuator",
    preset="a12_8318_100kv",
    stages=1,
    module_mm=1.5,
    sun_teeth=12,
    planet_teeth=18,
    planet_count=4,
    gear_length_mm=10.0,
    num_elbows=4,
    output_encoder=false,
    output_shaft_extension_mm=12.0,
    high_torque_output=true,
  )
  let cases = act.fea_load_cases()
  assert_eq(cases.length(), 2)
  let mut housing = None
  let mut carrier = None
  for load_case in cases {
    if load_case.part_number == "ACT-HOUSING" {
      housing = Some(load_case)
    }
    if load_case.part_number == "PGB-CARRIER" {
      carrier = Some(load_case)
    }
  }
  let housing = match housing {
    Some(load_case) => load_case
    None => fail("missing ACT-HOUSING FEA load case")
  }
  let carrier = match carrier {
    Some(load_case) => load_case
    None => fail("missing PGB-CARRIER FEA load case")
  }
  for load_case in [housing, carrier] {
    assert_true(load_case.constraints.length() >= 1)
    assert_true(load_case.loads.length() >= 1)
    assert_true(load_case.mesh_size_mm > 0.0)
    assert_true(load_case.safety_factor_target >= 1.0)
    // The serialized case must be valid JSON with the same part number.
    let json = @json.parse(load_case.to_json())
    assert_true(json is @json.Json::Object(_))
    assert_true(load_case.to_json().contains(load_case.part_number))
  }
  assert_true((housing.material.e_mpa - 5500.0).abs() < 1.0e-9)
  assert_true((carrier.material.e_mpa - 5500.0).abs() < 1.0e-9)
  // ACT-HOUSING is clamped at the VESA-100 M5 bolt circle and twisted on the
  // keyed ring bore.
  let mut housing_has_bolt_circle = false
  for region in housing.constraints {
    if region is @cad.BoundaryRegion::BoltCircle(..) {
      housing_has_bolt_circle = true
    }
  }
  assert_true(housing_has_bolt_circle)
  let mut housing_has_torque = false
  for load in housing.loads {
    if load is @cad.FeaLoad::Torque(..) {
      housing_has_torque = true
    }
  }
  assert_true(housing_has_torque)
  // PGB-CARRIER is clamped at the M4 drive bolts and twisted on the planet
  // pin sockets.
  let mut carrier_has_bolt_circle = false
  for region in carrier.constraints {
    if region is @cad.BoundaryRegion::BoltCircle(..) {
      carrier_has_bolt_circle = true
    }
  }
  assert_true(carrier_has_bolt_circle)
  let mut carrier_has_torque = false
  for load in carrier.loads {
    if load is @cad.FeaLoad::Torque(..) {
      carrier_has_torque = true
    }
  }
  assert_true(carrier_has_torque)
  // The build package surfaces the load cases for the FEA runner.
  let paths : Array[String] = act
    .build_package_files(name="02")
    .map(fn(file) { file.path })
  assert_true(paths.contains("fea/load-cases.json"))
}
