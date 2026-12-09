///|
test "parse_csv_rows handles quoted descriptions with commas" {
  let csv =
    #|part_number,description,process,supplier,supplier_url,quantity
    #|BOLT-1,"M3 x 8 mm, stainless",purchased,Amazon,https://example.com,4
    #|PART-2,Printed plate,3D print,in-house,,1
    #|BOLT-3,Unlinked screw,purchased,generic,,2
  let rows = parse_csv_rows(csv)
  assert_eq(rows.length(), 3)
  let purchased = rows.filter(is_purchased)
  assert_eq(purchased.length(), 2)
  assert_true(is_linked(purchased[0]))
  assert_true(!is_linked(purchased[1]))
  assert_eq(
    purchased[0].get("description").unwrap_or(""),
    "M3 x 8 mm, stainless",
  )
}
