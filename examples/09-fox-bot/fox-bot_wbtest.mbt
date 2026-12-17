///|
test "FOX_BOT 2D sketches have clean bolt-hole edge margins" {
  let params = FoxBotParams::default()
  let bracket_warnings = fox_hip_bracket_sketch(params).validate_edge_margins(
    2.0,
  )
  assert_eq(bracket_warnings.length(), 0)
  let crank_warnings = fox_hip_crank_sketch(params).validate_edge_margins(2.0)
  assert_eq(crank_warnings.length(), 0)
  let guide_warnings = fox_guide_link_sketch(params).validate_edge_margins(2.0)
  assert_eq(guide_warnings.length(), 0)
  let calf_warnings = fox_calf_strut_sketch(params).validate_edge_margins(2.0)
  assert_eq(calf_warnings.length(), 0)
}
