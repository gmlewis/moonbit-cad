///|
test "parse_csv_rows handles quoted fields and commas" {
  let csv = "part_number,description,quantity\nP-1,\"Bracket, 90 deg\",2\nP-2,\"Plate \"\"A\"\"\",1\n"
  let rows = parse_csv_rows(csv)
  assert_eq(rows.length(), 2)
  assert_eq(rows[0].get("part_number"), Some("P-1"))
  assert_eq(rows[0].get("description"), Some("Bracket, 90 deg"))
  assert_eq(rows[0].get("quantity"), Some("2"))
  assert_eq(rows[1].get("description"), Some("Plate \"A\""))
}

///|
test "parse_dxf_text parses LINE, LWPOLYLINE, CIRCLE, and ARC" {
  let dxf =
    #|0
    #|LINE
    #|10
    #|0.0
    #|20
    #|0.0
    #|11
    #|10.0
    #|21
    #|5.0
    #|0
    #|LWPOLYLINE
    #|70
    #|1
    #|10
    #|0
    #|20
    #|0
    #|10
    #|10
    #|20
    #|0
    #|10
    #|10
    #|20
    #|10
    #|0
    #|CIRCLE
    #|10
    #|5
    #|20
    #|5
    #|40
    #|2
    #|0
    #|ARC
    #|10
    #|0
    #|20
    #|0
    #|40
    #|10
    #|50
    #|0
    #|51
    #|90
    #|
  let polys = parse_dxf_text(dxf)
  assert_eq(polys.length(), 4)
  assert_eq(polys[0].length(), 2)
  // Closed triangle has 4 vertices (start repeated)
  assert_eq(polys[1].length(), 4)
  // Circle has 73 points (72 segments + closure)
  assert_eq(polys[2].length(), 73)
  // 90 deg arc -> 18 segments -> 19 points
  assert_eq(polys[3].length(), 19)
}

///|
test "fit_text truncates cleanly" {
  assert_eq(fit_text("short", 10), "short")
  assert_eq(fit_text("hello, world, foo", 10), "hello...")
}

///|
test "sheet_svg renders views, title block, and notes" {
  let views : Map[String, Array[Array[(Double, Double)]]] = Map([
    ("front", [[(0.0, 0.0), (10.0, 0.0), (10.0, 5.0)]]),
  ])
  let part : Map[String, String] = Map([
    ("part_number", "P-100"),
    ("description", "Base Flange"),
    ("material", "PETG"),
    ("process", "FDM"),
    ("quantity", "2"),
  ])
  let settings : Map[String, String] = Map([
    ("orientation", "flat on Z=0"),
    ("layer_height_mm", "0.20"),
    ("infill_percent", "25"),
  ])
  let svg = sheet_svg("base_flange", 1, [part], Some(settings), views)
  assert_true(svg.contains("<polyline points="))
  assert_true(svg.contains("NO GEOMETRY"))
  assert_true(svg.contains("base_flange"))
  assert_true(svg.contains("P-100"))
  assert_true(svg.contains("QTY 2   SHEET 01   SCALE NTS"))
  assert_true(svg.contains("Print orientation: flat on Z=0."))
  assert_true(svg.contains("Layer height: 0.20 mm.  Infill: 25%."))
}
