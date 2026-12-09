///|
test "regex alternation and case-insensitive search" {
  let re = match compile_regex("fastener|bolt|screw|gear_cartridge") {
    Ok(r) => r
    Err(e) => fail(e)
  }
  assert_true(re.search("M3_Fastener_1"))
  assert_true(re.search("hex_BOLT_top"))
  assert_true(re.search("left_gear_cartridge_0"))
  assert_false(re.search("chassis_plate"))
}

///|
test "regex classes, anchors, and quantifiers" {
  let re = match compile_regex("^m[0-9]+_screw\\d*$") {
    Ok(r) => r
    Err(e) => fail(e)
  }
  assert_true(re.search("M3_screw"))
  assert_true(re.search("m12_screw42"))
  assert_false(re.search("prefix_m3_screw"))
  assert_false(re.search("m3_screw_extra"))
}

///|
test "invalid regex returns error" {
  assert_true(compile_regex("(unclosed") is Err(_))
  assert_true(compile_regex("[abc") is Err(_))
  assert_true(compile_regex("*bad") is Err(_))
  assert_true(compile_regex("a)") is Err(_))
}

///|
test "filter_hits filters by min_volume, excludes pattern, and sorts descending" {
  let raw =
    #|{
    #|  "checked": 4,
    #|  "interferences": [
    #|    {"a": "plate", "b": "bracket", "volume_mm3": 12.5, "center": [1, 2, 3]},
    #|    {"a": "plate", "b": "M3_bolt", "volume_mm3": 50.0, "center": [0, 0, 0]},
    #|    {"a": "housing", "b": "shaft", "volume_mm3": 250.0, "center": [7.5, 5.0, 5.0]},
    #|    {"a": "tiny_a", "b": "tiny_b", "volume_mm3": 0.5, "center": [0, 0, 0]}
    #|  ],
    #|  "unchecked": [],
    #|  "truncated": false,
    #|  "budget_exceeded": false
    #|}
  let parsed = try! @json.parse(raw)
  let re = match compile_regex("bolt|screw") {
    Ok(r) => Some(r)
    Err(e) => fail(e)
  }
  let (hits, excluded) = filter_hits(parsed, 1.0, re)
  assert_eq(excluded, 1)
  assert_eq(hits.length(), 2)
  assert_eq(json_str(json_field(hits[0], "a"), ""), "housing")
  assert_eq(json_str(json_field(hits[1], "a"), ""), "plate")
}

///|
test "format helpers match expected table formatting" {
  assert_eq(format_fixed(500.0, 3), "500.000")
  assert_eq(format_fixed(7.5, 2), "7.50")
  assert_eq(format_fixed(-1.256, 2), "-1.26")
  assert_eq(format_g(1.0), "1")
  assert_eq(format_g(1.5), "1.5")
  assert_eq(pad_right_trunc("box_a", 8), "box_a   ")
  assert_eq(pad_right_trunc("abcdefghij", 5), "abcde")
  assert_eq(pad_left("500.000", 10), "   500.000")
  let c = try! @json.parse("[7.5, 5.0, 5.0]")
  assert_eq(format_center(Some(c)), "(7.50, 5.00, 5.00)")
  assert_eq(format_center(None), "(?, ?, ?)")
}

///|
test "build_summary_json contains expected fields" {
  let raw = "{\"checked\": 2, \"interferences\": [], \"unchecked\": [], \"truncated\": false, \"budget_exceeded\": false}"
  let parsed = try! @json.parse(raw)
  let summary = build_summary_json("model.step", parsed, [], 3, 1.0, "bolt")
  assert_eq(json_str(json_field(summary, "step"), ""), "model.step")
  assert_eq(json_int(json_field(summary, "checked"), 0), 2)
  assert_eq(json_int(json_field(summary, "excluded_count"), 0), 3)
  assert_eq(json_str(json_field(summary, "exclude_pattern"), ""), "bolt")
  assert_eq(json_array(json_field(summary, "interferences")).length(), 0)
}
