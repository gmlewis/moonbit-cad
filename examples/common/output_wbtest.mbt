///|
async test "provenance json declares its schema first and records parameters" {
  let dir = @fs.tmpdir(prefix="provenance_test_")
  let comp = @cad.Component::new("demo")
    .add_body(@cad.BodyPart::box_mm("block", 10.0, 10.0, 10.0))
    .with_param("tolerance_mm", "0.002")
  write_provenance_json(dir, comp)
  let text = @fs.read_file(dir + "/provenance.json").text() catch {
    err => fail("cannot read provenance.json: \{err}")
  }
  assert_true(
    text.has_prefix(
      "{\n  \"schema\": \"gmlewis/cad/provenance@1\",\n  \"component\": \"demo\",",
    ),
  )
  assert_true(text.contains("\"parameters\": {\"tolerance_mm\": \"0.002\"}"))
  @fs.rmdir(dir, recursive=true, allow_missing=true) catch {
    _ => ()
  }
}
