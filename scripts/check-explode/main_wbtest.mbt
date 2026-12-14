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
  // of millimetres empty band between the carrier and the output bearing.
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
