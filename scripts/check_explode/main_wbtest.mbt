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
