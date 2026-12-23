///|
/// Returns true when `MOON_TEST_SHORT=1` is set (fast local gate, analogous
/// to Go's `go test -short`). CI leaves it unset so all heavy B-Rep tests run.
fn test_short_mode() -> Bool {
  match @env.get_env_vars().get("MOON_TEST_SHORT") {
    Some("1") | Some("true") => true
    _ => false
  }
}

///|
fn build_drive() -> @cad.Component {
  match @mechanisms.belt_drive(name="test_drive") {
    Ok(drive) => drive
    Err(e) => abort("belt_drive failed: " + e)
  }
}

///|
test "belt drive BOM, assembly checks, geometry, coupling, and pitch length" {
  if test_short_mode() {
    return
  }

  //
  let drive = build_drive()

  // BOM contents.
  let bom = drive.bom()
  let qty : Map[String, Int32] = Map([])
  for line in bom.lines {
    qty.set(line.part_number, line.quantity)
  }
  // GT2 belt line carries the stock pitch length for the default geometry.
  let belt_lines = bom.lines.filter(fn(l) {
    l.part_number.has_prefix("GT2-") && l.material == "neoprene / fiberglass"
  })
  assert_eq(belt_lines.length(), 1)
  let belt_pn = belt_lines[0].part_number
  assert_true(belt_pn.contains("-9")) // 9 mm belt width suffix
  // Pulleys, bearings, and screws are all present.
  let pulley_lines = bom.lines.filter(fn(l) {
    l.part_number.has_prefix("GT2-PULLEY-")
  })
  assert_eq(pulley_lines.length(), 2)
  let bearing_lines = bom.lines.filter(fn(l) { l.part_number == "625" })
  assert_eq(bearing_lines.length(), 1)
  assert_eq(bearing_lines[0].quantity, 2)
  let screw_lines = bom.lines.filter(fn(l) { l.part_number == "ISO4762-M3x10" })
  assert_eq(screw_lines.length(), 1)
  assert_eq(screw_lines[0].quantity, 4)

  // Assembly checks.
  let warnings = drive.assembly_checks()
  assert_eq(warnings, [])

  // Deterministic geometry and BOM CSV.
  inspect(
    drive.link_parts_csv(),
    content=(
      #|"link","part_numbers","body_count","fabricated"
      #|"test_drive_frame","test_drive-FRAME",1,"true"
      #|"test_drive_belt","GT2-246-9",1,"false"
      #|"test_drive_driver_bearing","625",10,"false"
      #|"test_drive_driven_bearing","625",10,"false"
      #|"test_drive_driver_pulley","GT2-PULLEY-16T-9MM",3,"false"
      #|"test_drive_driven_pulley","GT2-PULLEY-48T-9MM",3,"false"
      #|
    ),
  )
  inspect(
    drive.to_bom_csv(),
    content=(
      #|"part_number","description","quantity","supplier","supplier_url","material","process","finish","unit_cost_usd","total_cost_usd","notes"
      #|"test_drive-FRAME","Timing belt drive frame plate",1,"in-house","","PETG","FDM print","","1.5","1.5","print flat, no supports"
      #|"ISO4762-M3x10","Socket head cap screw M3 x 10",4,"MISUMI / McMaster-Carr","https://www.mcmaster.com/","alloy steel, black oxide","purchased","","0.12","0.48",""
      #|"GT2-246-9","GT2 closed-loop timing belt, 9 mm wide; pitch length 245.2 mm (stock length 246 mm)",1,"MISUMI / generic","https://www.misumi-ec.com/","neoprene / fiberglass","purchased","","4","4",""
      #|"625","Flanged deep-groove ball bearing 625 (bore 5 mm)",2,"vxb.com / generic","https://www.vxb.com/","chrome steel","purchased","","1.2","2.4",""
      #|"GT2-PULLEY-16T-9MM","GT2 16-tooth pulley, 9 mm belt, 5 mm bore",1,"MISUMI / generic","https://www.misumi-ec.com/","aluminum 6061-T6 (or printed)","purchased","","3.5","3.5",""
      #|"GT2-PULLEY-48T-9MM","GT2 48-tooth pulley, 9 mm belt, 5 mm bore",1,"MISUMI / generic","https://www.misumi-ec.com/","aluminum 6061-T6 (or printed)","purchased","","3.5","3.5",""
      #|
    ),
  )

  // Joint coupling enforces the tooth ratio.
  assert_eq(drive.get_mate("driver_mount") != None, true)
  assert_eq(drive.get_mate("driven_mount") != None, true)
  assert_eq(drive.parameters.get("drive_type"), Some("timing_belt"))
  assert_eq(drive.parameters.get("reduction"), Some("3"))
  assert_eq(
    drive.parameters.get("dof"),
    Some("1 (driver rotation; driven is coupled by the belt ratio)"),
  )

  // Belt pitch length matches the two-pulley closed form.
  let expected = expected_pitch_length()
  match drive.parameters.get("belt_pitch_length_mm") {
    Some(raw) => assert_eq(raw, expected.to_string())
    None => fail("belt_pitch_length_mm param missing")
  }
  let stock = (expected / 2.0).round() * 2.0
  match drive.parameters.get("belt_stock_length_mm") {
    Some(raw) => assert_eq(raw, stock.to_string())
    None => fail("belt_stock_length_mm param missing")
  }
}

///|
test "belt drive rejects impossible inputs" {
  match @mechanisms.belt_drive(driver_teeth=4) {
    Err(_) => ()
    Ok(_) => fail("expected an error for fewer than 10 teeth")
  }
  match @mechanisms.belt_drive(center_distance_mm=5.0) {
    Err(_) => ()
    Ok(_) => fail("expected an error for a too-small center distance")
  }
  match @mechanisms.belt_drive(bearing="no-such-bearing") {
    Err(_) => ()
    Ok(_) => fail("expected an error for an unknown bearing designation")
  }
}

///|
fn expected_pitch_length() -> Double {
  let pd1 = 16.0 * 2.0 / @math.PI
  let pd2 = 48.0 * 2.0 / @math.PI
  let r1 = pd1 / 2.0
  let r2 = pd2 / 2.0
  let dr = r2 - r1
  let c = 90.0

  //
  @math.PI * (r1 + r2) +
  2.0 * @math.asin(dr / c) * dr +
  2.0 * (c * c - dr * dr).sqrt()
}
