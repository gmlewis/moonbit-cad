///|
fn build_stage() -> @cad.Component {
  match @mechanisms.lead_screw_stage(name="test_stage") {
    Ok(stage) => stage
    Err(e) => abort("lead_screw_stage failed: " + e)
  }
}

///|
test "lead screw stage builds with expected BOM contents" {
  let stage = build_stage()
  let bom = stage.bom()
  let by_part : Map[String, Int32] = Map([])
  for line in bom.lines {
    by_part.set(line.part_number, line.quantity)
  }
  assert_eq(by_part.get("TR8x2-200"), Some(1))
  assert_eq(by_part.get("TR8x2-200-NUT"), Some(1))
  assert_eq(by_part.get("COUPLER-5x8"), Some(1))
  assert_eq(by_part.get("625"), Some(2))
  assert_eq(by_part.get("ISO4762-M4x12"), Some(8))
  assert_eq(by_part.get("ISO4762-M3x5"), Some(4))
}

///|
test "anti-backlash option swaps in the AB nut part number" {
  match @mechanisms.lead_screw_stage(name="test_stage_ab", anti_backlash=true) {
    Ok(stage) => {
      let bom = stage.bom()
      let ab = bom.lines.filter(fn(l) { l.part_number == "TR8x2-200-NUT-AB" })
      assert_eq(ab.length(), 1)
      assert_eq(stage.parameters.get("anti_backlash"), Some("true"))
    }
    Err(e) => fail(e)
  }
}

///|
test "lead screw stage passes assembly checks" {
  let stage = build_stage()
  assert_eq(stage.assembly_checks(), [])
}

///|
test "lead screw stage reports lead, travel, efficiency and DOF" {
  let stage = build_stage()
  assert_eq(stage.parameters.get("drive_type"), Some("lead_screw"))
  assert_eq(stage.parameters.get("lead_mm"), Some("2"))
  assert_eq(
    stage.parameters.get("dof"),
    Some("1 (screw rotation; carriage coupled via mimic)"),
  )
  assert_eq(stage.parameters.get("anti_backlash"), Some("false"))
  // 200 mm screw minus a 22 mm nut leaves 178 mm of travel, in millimeters.
  match stage.parameters.get("travel_mm") {
    Some(raw) => assert_eq(raw, "178")
    None => fail("travel_mm param missing")
  }
  match stage.parameters.get("efficiency_note") {
    Some(note) => assert_true(note.contains("trapezoidal"))
    None => fail("efficiency_note param missing")
  }
}

///|
test "lead screw stage geometry is deterministic" {
  let stage = build_stage()
  inspect(
    stage.link_parts_csv(),
    content=(
      #|"link","part_numbers","body_count","fabricated"
      #|"test_stage","",0,"false"
      #|"test_stage_screw","TR8x2-200",1,"false"
      #|"test_stage_coupler","COUPLER-5x8",1,"false"
      #|"test_stage_support_a","test_stage-SUPPORT",1,"true"
      #|"test_stage_support_b","test_stage-SUPPORT",1,"true"
      #|"test_stage_bearing_a","625",10,"false"
      #|"test_stage_bearing_b","625",10,"false"
      #|"test_stage_nut","TR8x2-200-NUT",1,"false"
      #|
    ),
  )
  inspect(
    stage.to_bom_csv(),
    content=(
      #|"part_number","description","quantity","supplier","supplier_url","material","process","finish","unit_cost_usd","total_cost_usd","notes"
      #|"ISO4762-M4x12","Socket head cap screw M4 x 12",8,"MISUMI / McMaster-Carr","https://www.mcmaster.com/","alloy steel, black oxide","purchased","","0.15","1.2",""
      #|"ISO4762-M3x5","Socket head set screw M3 x 5",4,"MISUMI / McMaster-Carr","https://www.mcmaster.com/","alloy steel","purchased","","0.1","0.4",""
      #|"TR8x2-200","Trapezoidal lead screw TR8x2, 200 mm long",1,"MISUMI / generic","https://www.misumi-ec.com/","C45 steel, rolled thread","purchased","","12","12",""
      #|"COUPLER-5x8","Flexible shaft coupler, 5 mm bore (motor) to 8 mm bore (screw)",1,"MISUMI / generic","https://www.misumi-ec.com/","aluminum 6061","purchased","","6","6",""
      #|"test_stage-SUPPORT","Lead screw end support block",2,"in-house","","PETG","FDM print","","1","2","print two; press bearing in from the outside face"
      #|"625","Deep-groove ball bearing 625 (bore 5 mm)",2,"vxb.com / generic","https://www.vxb.com/","chrome steel","purchased","","1.2","2.4",""
      #|"TR8x2-200-NUT","Flanged lead screw nut for TR8x2",1,"MISUMI / generic","https://www.misumi-ec.com/","brass","purchased","","4.5","4.5",""
      #|
    ),
  )
}

///|
test "lead screw stage rejects impossible inputs" {
  match @mechanisms.lead_screw_stage(lead_mm=0.0) {
    Err(_) => ()
    Ok(_) => fail("expected an error for a zero lead")
  }
  match @mechanisms.lead_screw_stage(screw_length_mm=10.0) {
    Err(_) => ()
    Ok(_) => fail("expected an error for a screw shorter than the nut")
  }
  match @mechanisms.lead_screw_stage(nut_outer_diameter_mm=6.0) {
    Err(_) => ()
    Ok(_) => fail("expected an error for a nut smaller than the screw")
  }
  match @mechanisms.lead_screw_stage(bearing="nope") {
    Err(_) => ()
    Ok(_) => fail("expected an error for an unknown bearing")
  }
}

///|
test "shorter nut increases travel" {
  match
    @mechanisms.lead_screw_stage(name="test_stage_short", nut_length_mm=10.0) {
    Ok(stage) => assert_eq(stage.parameters.get("travel_mm"), Some("190"))
    Err(e) => fail(e)
  }
}
