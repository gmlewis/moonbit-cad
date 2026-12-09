///|
let bom_header : String = "part_number,description,quantity,supplier,supplier_url,material,process,finish,unit_cost_usd,total_cost_usd,notes\n"

///|
let bom_screws : String = "ISO4762-M3x12,socket cap screw,6,Amazon,https://example.com,Steel,purchased,,0.06,0.36,\nSPRING-5x8,compression spring,2,Amazon,https://example.com,Steel,purchased,,0.22,0.44,\nPRINT-1,printed bracket,1,in-house,,PETG,3D print,,0.5,0.5,\n"

///|
let bom_fasteners : String = "component,name,kind,thread,length_mm,engagement_mm,quantity,torque_nm,references,part_number\nbase,pivots,screw,M3,10,3.5,2,0.4,base,ISO4762-M3x10\n"

///|
let bom_links : String = "# links\nISO4762-M3x12 | Amazon | https://example.com | screw | 0.06\nSPRING-5x8 | Amazon | https://example.com | spring | 0.22\n"

///|
test "check_bom accepts a consistent package" {
  let problems = check_bom(bom_header + bom_screws, "", bom_links)
  assert_eq(problems.length(), 0)
}

///|
test "check_bom reports missing, stale, and mismatched entries" {
  // The spring has no link, the screws cost differently, and a stale M3x16
  // link is still listed.
  let links = "ISO4762-M3x12 | Amazon | https://example.com | screw | 0.06\nISO4762-M3x16 | Amazon | https://example.com | old screw | 0.07\n"
  let problems = check_bom(bom_header + bom_screws, "", links, strict=true)
  assert_eq(check_bom(bom_header + bom_screws, "", links).length(), 1)
  assert_true(
    problems.any(fn(p) { p.contains("SPRING-5x8 has no supplier-links") }),
  )
  assert_true(
    problems.any(fn(p) { p.contains("ISO4762-M3x16 is not in the BOM") }),
  )
  assert_eq(problems.length(), 2)
}

///|
test "check_bom reports cost drift and malformed link lines" {
  let links = "ISO4762-M3x12 | Amazon | https://example.com | screw | 0.1\nSPRING-5x8 | Amazon | https://example.com | spring\n"
  let problems = check_bom(bom_header + bom_screws, "", links)
  assert_true(
    problems.any(fn(p) { p.contains("costs 0.06 in bom.csv but 0.1") }),
  )
  assert_true(problems.any(fn(p) { p.contains("expected 5 fields") }))
}

///|
test "check_bom cross-checks the fastener schedule" {
  // M3x10 pivots: not in the BOM, and the length in the part number agrees.
  let missing = check_bom(bom_header + bom_screws, bom_fasteners, bom_links)
  assert_true(
    missing.any(fn(p) {
      p.contains("pivots uses ISO4762-M3x10, which is not in the BOM")
    }),
  )
  assert_false(missing.any(fn(p) { p.contains("says") }))

  //
  // Two used of six stocked is fine. The stale spring and M3x12 links are
  // not reported here: they may belong to another build variant.
  let stocked = bom_header +
    "ISO4762-M3x10,screw,6,Amazon,https://example.com,Steel,purchased,,0.06,0.36,\n"
  let links = bom_links +
    "ISO4762-M3x10 | Amazon | https://example.com | screw | 0.06\n"
  assert_eq(check_bom(stocked, bom_fasteners, links).length(), 0)
  assert_eq(check_bom(stocked, bom_fasteners, links, strict=true).length(), 2)
  let over = bom_fasteners.replace(old=",2,0.4,", new=",8,0.4,")
  assert_true(
    check_bom(stocked, over, links).any(fn(p) {
      p.contains("fasteners need 8 of ISO4762-M3x10 but the BOM lists 6")
    }),
  )
}

///|
test "check_bom catches a part number that disagrees with its length" {
  let wrong = bom_fasteners.replace(old="M3,10,3.5", new="M3,12,3.5")
  let problems = check_bom(
    bom_header + bom_screws,
    wrong,
    bom_links + "ISO4762-M3x10 | Amazon | https://example.com | screw | 0.06\n",
  )
  assert_true(
    problems.any(fn(p) { p.contains("is 12 mm long but its part number") }),
  )

  //
  // A screw cannot engage more material than its own length.
  let deep = bom_fasteners.replace(old="M3,10,3.5", new="M3,6,9")
  assert_true(
    check_bom(bom_header + bom_screws, deep, bom_links).any(fn(p) {
      p.contains("engages 9 mm in a 6 mm long screw")
    }),
  )
}

///|
test "csv_rows handles quotes, commas, and blank lines" {
  let rows = csv_rows("\"a,b\",\"c\"\"d\"\nplain,x\n\nlast\n")

  //
  let flat = rows.map(fn(row) { row.join("|") }).join(";")
  assert_eq(flat, "a,b|c\"d;plain|x;last")
  assert_eq(rows.length(), 3)
  assert_eq(bom_metric_length("ISO4762-M3x12"), Some(12.0))
  assert_eq(bom_metric_length("ISO4762-M3x8.5"), Some(8.5))
  assert_eq(bom_metric_length("WOODSCREW-8x0.75"), None)
}
