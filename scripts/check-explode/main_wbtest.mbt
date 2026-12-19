///|
fn check_plan(plan : Json) -> (Array[String], Int32, String) {
  let d = check_plan_detailed(plan)
  (d.problems, d.layers, d.layout)
}

///|
test "check_plan passes valid coaxial plan" {
  let raw =
    #|{
    #|  "schema": "gmlewis/cad/explode-plan@1",
    #|  "layout": "coaxial",
    #|  "gap_mm": 10.0,
    #|  "layers": [
    #|    {"label": "base", "matched_names": ["a"], "final_span_mm": [0.0, 10.0]},
    #|    {"label": "top", "matched_names": ["b"], "final_span_mm": [20.0, 30.0]}
    #|  ]
    #|}
  let (problems, count, layout) = check_plan(@json.parse(raw))
  assert_eq(problems.length(), 0)
  assert_eq(count, 2)
  assert_eq(layout, "coaxial")
}

///|
test "check_plan catches overlap and gap violations on coaxial plan" {
  let raw =
    #|{
    #|  "schema": "gmlewis/cad/explode-plan@1",
    #|  "layout": "coaxial",
    #|  "gap_mm": 10.0,
    #|  "layers": [
    #|    {"label": "base", "matched_names": ["a"], "final_span_mm": [0.0, 15.0]},
    #|    {"label": "top", "matched_names": ["b"], "final_span_mm": [10.0, 25.0]}
    #|  ]
    #|}
  let (problems, _, _) = check_plan(@json.parse(raw))
  assert_true(problems.length() > 0)
  assert_true(problems[0].contains("overlap"))
}

///|
test "check_plan relaxes gap checks on freeform plan" {
  let raw =
    #|{
    #|  "schema": "gmlewis/cad/explode-plan@1",
    #|  "layout": "freeform",
    #|  "gap_mm": 10.0,
    #|  "layers": [
    #|    {"label": "base", "matched_names": ["a"], "final_span_mm": [0.0, 15.0]},
    #|    {"label": "side", "matched_names": ["b"], "final_span_mm": [5.0, 25.0]}
    #|  ]
    #|}
  let (problems, _, layout) = check_plan(@json.parse(raw))
  assert_eq(problems.length(), 0)
  assert_eq(layout, "freeform")
}

///|
test "check_plan allows a compact exploded gap" {
  let raw =
    #|{
    #|  "schema": "gmlewis/cad/explode-plan@1",
    #|  "layout": "freeform",
    #|  "gap_mm": 10.0,
    #|  "layers": [
    #|    {"label": "base", "matched_names": ["a"], "assembled_span_mm": [0.0, 10.0], "final_span_mm": [0.0, 10.0]},
    #|    {"label": "top", "matched_names": ["b"], "assembled_span_mm": [10.0, 20.0], "final_span_mm": [15.0, 25.0]}
    #|  ]
    #|}
  let (problems, _, _) = check_plan(@json.parse(raw))
  assert_eq(problems.length(), 0)
}

///|
test "check_plan rejects a runaway exploded gap" {
  // A one-stage gearbox that kept the two-stage output tier leaves a hundreds
  // of millimeters empty band between the carrier and the output bearing.
  let raw =
    #|{
    #|  "schema": "gmlewis/cad/explode-plan@1",
    #|  "layout": "freeform",
    #|  "gap_mm": 10.0,
    #|  "layers": [
    #|    {"label": "carrier", "matched_names": ["a"], "assembled_span_mm": [20.0, 40.0], "final_span_mm": [20.0, 40.0]},
    #|    {"label": "output bearing", "matched_names": ["b"], "assembled_span_mm": [20.0, 25.0], "final_span_mm": [300.0, 305.0]}
    #|  ]
    #|}
  let (problems, _, _) = check_plan(@json.parse(raw))
  assert_true(problems.length() > 0)
  assert_true(problems[0].contains("exploded gap too large"))
}

///|
test "check_plan catches split brushless motor stator and rotor" {
  let raw =
    #|{
    #|  "schema": "gmlewis/cad/explode-plan@1",
    #|  "layout": "freeform",
    #|  "gap_mm": 0.0,
    #|  "layers": [
    #|    {"label": "stator", "matched_names": ["wheel_gearbox_motor_stator_stator-lamination", "wheel_gearbox_motor_stator_stator-coil-1"], "offset_mm": [0.0, 0.0, -85.5], "assembled_span_mm": [-41.0, -18.0], "final_span_mm": [-126.5, -103.5]},
    #|    {"label": "rotor", "matched_names": ["wheel_gearbox_motor_rotor_bell-face", "wheel_gearbox_motor_rotor_shaft"], "offset_mm": [0.0, 0.0, -55.0], "assembled_span_mm": [-26.0, -10.0], "final_span_mm": [-81.0, -65.0]}
    #|  ]
    #|}
  let (problems, _, _) = check_plan(@json.parse(raw))
  assert_true(problems.length() > 0)
  assert_true(
    problems.iter().any(fn(p) { p.contains("indivisible brushless motor") }),
  )
}

///|
test "check_plan allows unified brushless motor with separate attached parts" {
  let raw =
    #|{
    #|  "schema": "gmlewis/cad/explode-plan@1",
    #|  "layout": "freeform",
    #|  "gap_mm": 0.0,
    #|  "layers": [
    #|    {"label": "moteus", "matched_names": ["wheel_gearbox_motor_stator_moteus_board"], "offset_mm": [0.0, 0.0, -140.0], "assembled_span_mm": [-50.0, -45.0], "final_span_mm": [-190.0, -185.0]},
    #|    {"label": "encoder magnet", "matched_names": ["wheel_gearbox_motor_rotor_wheel_gearbox_rotor_magnet_magnet"], "offset_mm": [0.0, 0.0, -100.0], "assembled_span_mm": [-43.0, -40.0], "final_span_mm": [-143.0, -140.0]},
    #|    {"label": "motor", "matched_names": ["wheel_gearbox_motor_stator_stator-lamination", "wheel_gearbox_motor_rotor_bell-face", "wheel_gearbox_motor_rotor_shaft"], "offset_mm": [0.0, 0.0, -70.0], "assembled_span_mm": [-41.0, -10.0], "final_span_mm": [-111.0, -80.0]},
    #|    {"label": "adapter", "matched_names": ["wheel_gearbox_motor_rotor_wheel_gearbox_rotor_adapter_body"], "offset_mm": [0.0, 0.0, -40.0], "assembled_span_mm": [-7.0, 0.0], "final_span_mm": [-47.0, -40.0]}
    #|  ]
    #|}
  let (problems, _, _) = check_plan(@json.parse(raw))
  assert_eq(problems.length(), 0)
}

///|
test "check_explode_json catches split print-in-place planetary stage" {
  let raw =
    #|{
    #|  "max_offset_mm": 120.0,
    #|  "parts": {
    #|    "bldc_actuator_bldc_actuator_stage1_ring_housing_herringbone-planetary-m1.5-z12/ring": [{"center": [0.0, 0.0, 0.009], "offset": [0.0, 0.0, 0.0]}],
    #|    "bldc_actuator_stage1_sun_herringbone-planetary-m1.5-z12/sun": [{"center": [0.0, 0.0, 0.009], "offset": [0.0, 0.0, 0.108]}],
    #|    "bldc_actuator_stage1_planet_0_herringbone-planetary-m1.5-z12/planet-1": [{"center": [0.022, 0.0, 0.009], "offset": [0.0, 0.0, 0.108]}]
    #|  }
    #|}
  let (problems, _, _, _) = check_explode_json(
    @json.parse(raw),
    "coaxial",
    true,
  )
  assert_true(problems.length() > 0)
  assert_true(
    problems
    .iter()
    .any(fn(p) { p.contains("indivisible print-in-place stage") }),
  )
}

///|
test "check_explode_json allows unified print-in-place stage with separate bearings" {
  let raw =
    #|{
    #|  "max_offset_mm": 130.0,
    #|  "parts": {
    #|    "bldc_actuator_bldc_actuator_stage1_ring_housing_herringbone-planetary-m1.5-z12/ring": [{"center": [0.0, 0.0, 0.009], "offset": [0.0, 0.0, 0.108]}],
    #|    "bldc_actuator_bldc_actuator_stage1_ring_housing_bldc_actuator_stage1_ring_key_0": [{"center": [0.031, 0.031, 0.009], "offset": [0.0, 0.0, 0.108]}],
    #|    "bldc_actuator_stage1_sun_herringbone-planetary-m1.5-z12/sun": [{"center": [0.0, 0.0, 0.009], "offset": [0.0, 0.0, 0.108]}],
    #|    "bldc_actuator_stage1_planet_0_herringbone-planetary-m1.5-z12/planet-1": [{"center": [0.022, 0.0, 0.009], "offset": [0.0, 0.0, 0.108]}],
    #|    "bldc_actuator_stage1_planet_0_bearing_deep-groove-bearing-688": [{"center": [0.022, 0.0, 0.007], "offset": [0.0, 0.0, 0.128]}]
    #|  }
    #|}
  let (problems, _, _, _) = check_explode_json(
    @json.parse(raw),
    "coaxial",
    true,
  )
  assert_eq(problems.length(), 0)
}

///|
test "check_explode_json flags bloated freeform explode as warning and extreme bloat as error" {
  // Moderate freeform bloat like 09-fox-bot (835 mm offset on a 580 mm robot).
  let fox_raw =
    #|{
    #|  "max_offset_mm": 835.0,
    #|  "parts": {
    #|    "chassis_front": [{"center": [0.29, 0.0, 0.08], "offset": [0.0, 0.0, 0.0]}],
    #|    "chassis_rear": [{"center": [-0.29, 0.0, -0.08], "offset": [0.0, 0.0, 0.0]}],
    #|    "lf_tire": [{"center": [0.26, 0.17, -0.27], "offset": [0.0, 0.835, 0.0]}]
    #|  }
    #|}
  let (fox_probs, fox_warns, _, _) = check_explode_json(
    @json.parse(fox_raw),
    "freeform",
    false,
  )
  assert_eq(fox_probs.length(), 0)
  assert_true(fox_warns.length() > 0)
  assert_true(fox_warns[0].contains("bloated exploded view"))
  // Extreme bloat (>6x assembled extent) is an error.
  let extreme_raw =
    #|{
    #|  "max_offset_mm": 900.0,
    #|  "parts": {
    #|    "base": [{"center": [0.0, 0.0, 0.0], "offset": [0.0, 0.0, 0.0]}],
    #|    "top": [{"center": [0.0, 0.0, 0.1], "offset": [0.0, 0.0, 0.9]}]
    #|  }
    #|}
  let (ext_probs, _, _, _) = check_explode_json(
    @json.parse(extreme_raw),
    "freeform",
    false,
  )
  assert_true(ext_probs.length() > 0)
  assert_true(ext_probs[0].contains("bloated exploded view"))
}
