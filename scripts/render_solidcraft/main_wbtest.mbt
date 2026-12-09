///|
test "xml_escape escapes special characters" {
  assert_eq(xml_escape("a & b <c> \"d\""), "a &amp; b &lt;c&gt; &quot;d&quot;")
}

///|
test "parent_dir handles relative, nested, and root paths" {
  assert_eq(parent_dir("preview.png"), ".")
  assert_eq(parent_dir("build/01/preview.png"), "build/01")
  assert_eq(parent_dir("/preview.png"), "/")
}

///|
test "svg_composite produces 2x2 grid with labels and watermark" {
  let views : Map[String, String] = Map([
    ("iso", "/tmp/iso.png"),
    ("top", "/tmp/top.png"),
    ("front", "/tmp/front.png"),
    ("right", "/tmp/right.png"),
  ])
  let labels : Map[String, String] = Map([
    ("iso", "ISOMETRIC"),
    ("top", "TOP (XY)"),
    ("front", "FRONT (XZ)"),
    ("right", "RIGHT (YZ)"),
  ])
  let svg = svg_composite(views, labels, 512, 512)
  assert_true(svg.contains("width=\"1024\" height=\"1024\""))
  assert_true(svg.contains("xlink:href=\"/tmp/iso.png\""))
  assert_true(svg.contains("xlink:href=\"/tmp/right.png\""))
  assert_true(svg.contains(">ISOMETRIC</text>"))
  assert_true(svg.contains(">TOP (XY)</text>"))
  assert_true(svg.contains(">FRONT (XZ)</text>"))
  assert_true(svg.contains(">RIGHT (YZ)</text>"))
  assert_true(svg.contains("gmlewis/cad"))
}
