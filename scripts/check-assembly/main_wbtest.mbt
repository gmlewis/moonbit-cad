///|
test "check_start_here_title flags generic internal link names" {
  assert_eq(
    check_start_here_title("# Start here — wall_chassis\n").length(),
    1,
  )
  assert_eq(check_start_here_title("# Start here — base_link\n").length(), 1)
  assert_eq(
    check_start_here_title("# Start here — 13-home-blinds\n").length(),
    0,
  )
}

///|
test "check_explode_offsets_json catches duplicate exploded node names" {
  let bad =
    #|{"nodes":[
    #|  {"name":"wall_chassis_backplate","offset_mm":[0,0,0],"assembled_center_mm":[1,0,0]},
    #|  {"name":"clamp_ISO4762-M3-8/body","offset_mm":[50,0,0],"assembled_center_mm":[20,5,0]},
    #|  {"name":"clamp_ISO4762-M3-8/body","offset_mm":[50,0,0],"assembled_center_mm":[20,-5,0]}
    #|]}
  let issues = check_explode_offsets_json(bad)
  assert_eq(issues.length(), 1)
  assert_true(issues[0].contains("duplicate exploded node name"))
}

///|
test "several solids of one part share a name and center legitimately" {
  let multi_solid =
    #|{"nodes":[
    #|  {"name":"chassis_link_frame_fl_vslot-corner-bracket-20","offset_mm":[0,0,0],"assembled_center_mm":[314.5,96,195]},
    #|  {"name":"chassis_link_frame_fl_vslot-corner-bracket-20","offset_mm":[0,0,0],"assembled_center_mm":[314.5,96,195]},
    #|  {"name":"chassis_link_frame_fl_vslot-corner-bracket-20","offset_mm":[0,0,0],"assembled_center_mm":[314.5,96,195]},
    #|  {"name":"chassis_link_frame_fl_vslot-corner-bracket-20","offset_mm":[0,0,0],"assembled_center_mm":[314.5,96,195]}
    #|]}
  assert_eq(check_explode_offsets_json(multi_solid).length(), 0)
}

///|
test "check_step_for_leaked_cutters catches raw boolean cutter solids" {
  let bad = "#10=PRODUCT('carrier_hub_bolt_countersink','carrier_hub_bolt_countersink','',(#2));"
  assert_eq(check_step_for_leaked_cutters("assembly.step", bad).length(), 1)
  let ok = "#10=PRODUCT('carrier_carrier_plate_rear','carrier_carrier_plate_rear','',(#2));"
  assert_eq(check_step_for_leaked_cutters("assembly.step", ok).length(), 0)
}
