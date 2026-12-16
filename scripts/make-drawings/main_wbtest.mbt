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
test "sheet_svg annotates nominal dimensions and the bore diameter" {
  let views : Map[String, Array[Array[(Double, Double)]]] = Map([
    ("top", [[(0.0, 0.0), (40.0, 0.0), (40.0, 20.0), (0.0, 20.0)]]),
    ("front", [[(0.0, 0.0), (40.0, 0.0), (40.0, 10.0), (0.0, 10.0)]]),
  ])
  let dimensions : SheetDimensions = {
    width_mm: 40.0,
    depth_mm: 20.0,
    height_mm: 10.0,
    holes: [{ diameter_mm: 8.0, x_mm: 20.0, y_mm: 10.0, }],
  }
  let svg = sheet_svg("plate", 1, [], None, views, dimensions=Some(dimensions))
  // Overall length, depth, height, and the bore diameter measured from the
  // STEP model all appear on the sheet.
  assert_true(svg.contains("40.000"))
  assert_true(svg.contains("20.000"))
  assert_true(svg.contains("10.000"))
  assert_true(svg.contains("Ø8.000"))
  assert_true(svg.contains("Nominal dimensions"))
  assert_true(svg.contains("GD&amp;T"))
}

///|
test "parse_dxf_circles extracts CIRCLE entities only" {
  let dxf =
    #|0
    #|LINE
    #|10
    #|0
    #|20
    #|0
    #|11
    #|1
    #|21
    #|1
    #|0
    #|CIRCLE
    #|10
    #|20
    #|20
    #|10
    #|40
    #|8
    #|
  let circles = parse_dxf_circles(dxf)
  assert_eq(circles.length(), 1)
  assert_eq(circles[0].0, 20.0)
  assert_eq(circles[0].1, 10.0)
  assert_eq(circles[0].2, 8.0)
}

///|
test "holes_from_circles keeps interior holes and drops the outer silhouette" {
  let circles = [(20.0, 10.0, 4.0), (20.0, 10.0, 20.0)]
  let polylines = [[(0.0, 0.0), (40.0, 0.0), (40.0, 20.0), (0.0, 20.0)]]
  let holes = holes_from_circles(circles, polylines)
  assert_eq(holes.length(), 1)
  assert_eq(holes[0].diameter_mm, 8.0)
  assert_eq(holes[0].x_mm, 20.0)
  assert_eq(holes[0].y_mm, 10.0)
}

///|
test "dimensions_json carries the schema and measured values" {
  let row : SheetRow = {
    sheet: 1,
    link: "plate",
    numbers: ["P-1"],
    settings: None,
    dimensions: {
      width_mm: 40.0,
      depth_mm: 20.0,
      height_mm: 10.0,
      holes: [{ diameter_mm: 8.0, x_mm: 20.0, y_mm: 10.0, }],
    },
    svg_name: "plate.svg",
    svg_stem: "plate",
    has_pdf: false,
    dxf_names: [],
  }
  let json = dimensions_json([row])
  assert_true(json.has_prefix("{\n  \"schema\": \"gmlewis/cad/dimensions@1\""))
  assert_true(json.contains("\"x\": 40.000"))
  assert_true(json.contains("\"diameter_mm\": 8.000"))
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

///|
test "dimensions_json records component parameters including tolerance_mm" {
  let row : SheetRow = {
    sheet: 1,
    link: "gearbox",
    numbers: ["P-1"],
    settings: None,
    dimensions: { width_mm: 40.0, depth_mm: 20.0, height_mm: 10.0, holes: [], },
    svg_name: "gearbox.svg",
    svg_stem: "gearbox",
    has_pdf: false,
    dxf_names: [],
  }
  let params : Map[String, String] = Map([("tolerance_mm", "0.002")])
  let json = dimensions_json([row], parameters=params)
  assert_true(json.has_prefix("{\n  \"schema\": \"gmlewis/cad/dimensions@1\""))
  assert_true(json.contains("\"parameters\""))
  assert_true(json.contains("\"tolerance_mm\": \"0.002\""))
}

///|
test "sheet_svg notes the modeled print-in-place clearance" {
  let views : Map[String, Array[Array[(Double, Double)]]] = Map([])
  let parameters : Map[String, String] = Map([("tolerance_mm", "0.002")])
  let svg = sheet_svg("gearbox", 1, [], None, views, parameters~)
  assert_true(
    svg.contains(
      "Modeled print-in-place gear clearance (tolerance_mm): 0.002 mm",
    ),
  )
}
