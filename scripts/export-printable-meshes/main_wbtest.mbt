///|
const TEST_MODEL_NS : String = "http://schemas.microsoft.com/3dmanufacturing/core/2015/02"

///|
test "parse_version_mbt and parse_moon_mod_version" {
  assert_eq(
    parse_version_mbt("///|\nlet version = \"0.2.44\"\n"),
    Some("0.2.44"),
  )
  assert_eq(
    parse_moon_mod_version("name = \"gmlewis/cad\"\nversion = \"0.2.44\"\n"),
    Some("0.2.44"),
  )
}

///|
test "parse_step_header_text reads CAD version, command, and print settings" {
  let step =
    #|ISO-10303-21;
    #|HEADER;
    #|/*
    #|  Version:    0.2.24
    #|  CAD version: 9.8.7
    #|  Command:    ./run-example.sh 13 -o part.step
    #|  maker=Bambu; layer_height_mm=0.20; infill_pct=20; support=none; nozzle_mm=0.4
    #|  Parameters:
    #|    --tolerance=0.15
    #|*/
    #|ENDSEC;
    #|DATA;
    #|ENDSEC;
    #|END-ISO-10303-21;
    #|
  let meta = parse_step_header_text(step)
  assert_eq(meta.fields.get("version"), Some("9.8.7"))
  assert_eq(
    meta.fields.get("command"),
    Some("./run-example.sh 13 -o part.step"),
  )
  assert_eq(meta.print_settings.get("maker"), Some("Bambu"))
  assert_eq(meta.print_settings.get("layer_height_mm"), Some("0.20"))
  assert_eq(meta.parameters.get("--tolerance"), Some("0.15"))
}

///|
test "splice_3dmodel_xml injects metadata and replaces managed tags" {
  let prov : Map[String, @json.Json] = Map([
    ("version", @json.Json::string("9.8.7")),
    ("command", @json.Json::string("./run-example.sh 13 --3mf")),
    ("source_step", @json.Json::string("part.step")),
  ])
  let model = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<model unit=\"millimeter\" xmlns=\"\{TEST_MODEL_NS}\"><metadata name=\"Title\">old</metadata><resources/></model>"
  let spliced = splice_3dmodel_xml(model, prov, "part")
  assert_true(
    spliced.contains("<metadata name=\"MoonBit:Version\">9.8.7</metadata>"),
  )
  assert_true(spliced.contains("gmlewis/cad 9.8.7"))
  assert_true(!spliced.contains("<metadata name=\"Title\">old</metadata>"))
  assert_true(spliced.contains("<metadata name=\"Title\">part.step</metadata>"))
}

///|
test "splice_3dmodel_xml wraps multi-body build items into composite assembly" {
  let prov : Map[String, @json.Json] = Map([
    ("version", @json.Json::string("0.2.44")),
  ])
  let model = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<model unit=\"millimeter\" xmlns=\"\{TEST_MODEL_NS}\">\n  <resources>\n    <object id=\"1\" type=\"model\"><mesh/></object>\n    <object id=\"2\" type=\"model\"><mesh/></object>\n  </resources>\n  <build>\n    <item objectid=\"1\"/>\n    <item objectid=\"2\" transform=\"1 0 0 0 1 0 0 0 1 10 0 0\"/>\n  </build>\n</model>\n"
  let spliced = splice_3dmodel_xml(model, prov, "TWOBOX")
  assert_true(
    spliced.contains("<object id=\"3\" type=\"model\" name=\"TWOBOX\">"),
  )
  assert_true(spliced.contains("<component objectid=\"1\"/>"))
  assert_true(
    spliced.contains(
      "<component objectid=\"2\" transform=\"1 0 0 0 1 0 0 0 1 10 0 0\"/>",
    ),
  )
  assert_true(
    spliced.contains("<build>\n    <item objectid=\"3\"/>\n  </build>"),
  )
}

///|
test "format_json_sorted produces deterministic sorted keys" {
  let obj : Map[String, @json.Json] = Map([
    ("z", @json.Json::number(1.0)),
    ("a", @json.Json::string("hello")),
  ])
  assert_eq(
    format_json_sorted(@json.Json::object(obj), 0),
    "{\"a\": \"hello\", \"z\": 1}",
  )
}
