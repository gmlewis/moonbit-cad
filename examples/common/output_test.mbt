///|
// Black-box tests for the shared example CLI flags and the assembly-detail
// cap mechanism.

///|
fn cap_fixture() -> @cad.Component {
  let tagged = @cad.BodyPart::box_mm("tagged_body", 8.0, 8.0, 8.0).with_part(
    @cad.PartMeta::new("TAGGED-1", process="print").with_detail(
      @step_common.DetailLevel::FullyModeled,
    ),
  )
  let plain = @cad.BodyPart::box_mm("plain_body", 8.0, 8.0, 8.0).with_part(
    @cad.PartMeta::new("PLAIN-1", process="print"),
  )

  //
  @cad.Component::new("cap_fixture").add_body(tagged).add_body(plain)
}

///|
async test "assembly-detail flag parses; absent flag leaves assembly uncapped" {
  let spec = @common.with_output_args(Map([]))
  let parsed = @cli.parse(spec, prog="test", description="test", cli_args=[
    "--assembly-detail", "simplified",
  ])
  match parsed {
    Some(args) => {
      let paths = @common.output_paths(args)
      assert_eq(paths.assembly_detail, "simplified")
      assert_true(
        paths.assembly_detail_level()
        is Some(@step_common.DetailLevel::Simplified),
      )
      // Printables never drop below Detailed when the flag is set.
      assert_true(
        paths.print_detail_level() is @step_common.DetailLevel::Detailed,
      )
    }
    None => fail("expected a successful parse")
  }
  let parsed_default = @cli.parse(spec, prog="test", description="test", cli_args=[
    "--fdm",
  ])
  match parsed_default {
    Some(args) => {
      let paths = @common.output_paths(args)
      assert_eq(paths.assembly_detail, "")
      assert_true(paths.assembly_detail_level() is None)
      assert_true(
        paths.print_detail_level() is @step_common.DetailLevel::Simplified,
      )
    }
    None => fail("expected a successful parse")
  }
}

///|
async test "print_detail_level honors a fully-modeled build request" {
  let spec = @common.with_output_args(Map([]))
  let parsed = @cli.parse(spec, prog="test", description="test", cli_args=[
    "--detail", "fully-modeled", "--assembly-detail", "simplified",
  ])
  match parsed {
    Some(args) => {
      let paths = @common.output_paths(args)
      assert_true(
        paths.print_detail_level() is @step_common.DetailLevel::FullyModeled,
      )
      assert_true(
        paths.assembly_detail_level()
        is Some(@step_common.DetailLevel::Simplified),
      )
    }
    None => fail("expected a successful parse")
  }
}

///|
test "a FullyModeled-tagged body is absent from the capped assembly design" {
  let comp = cap_fixture()
  let full = comp.to_design()
  assert_eq(full.nodes.length(), 2)
  let capped = comp.to_design(cap=Some(@step_common.DetailLevel::Simplified))
  assert_eq(capped.nodes.length(), 1)
  assert_true(capped.nodes[0].name.contains("plain_body"))
  let detailed = comp.to_design(cap=Some(@step_common.DetailLevel::Detailed))
  assert_eq(detailed.nodes.length(), 1)
  assert_true(detailed.nodes[0].name.contains("plain_body"))
}

///|
test "the printable part set is unaffected by the assembly detail cap" {
  let comp = cap_fixture()
  let parts = comp.printable_parts()
  let names : Array[String] = []
  for part in parts {
    names.push(part.part_number)
  }
  names.sort()
  assert_eq(names, ["PLAIN-1", "TAGGED-1"])
}

///|
test "an untagged body survives any cap" {
  let comp = cap_fixture()
  let capped = comp.to_design(cap=Some(@step_common.DetailLevel::Simplified))
  assert_true(capped.nodes.iter().any(fn(n) { n.name.contains("plain_body") }))
}

///|
async test "an oversize printable STEP is left unchamfered, not an error" {
  let dir = @fs.tmpdir(prefix="chamfer_cap_")
  let path = dir + "/oversize.step"
  let oversize = 10 * 1024 * 1024 + 1
  @fs.write_file(path, Bytes::make(oversize, b' '))
  @common.apply_bottom_chamfer(path)
  assert_eq(@fs.file_size(path), oversize.to_int64())

  //
  @fs.rmdir(dir, recursive=true, allow_missing=true) catch {
    _ => ()
  }
}

///|
async test "motions and list-motions flags parse cleanly" {
  let spec = @common.with_output_args(Map([]))
  let parsed = @cli.parse(spec, prog="test", description="test", cli_args=[
    "--motions", "/tmp/demo-motions.json", "--list-motions",
  ])
  match parsed {
    Some(args) => {
      let paths = @common.output_paths(args)
      assert_eq(paths.motions, Some("/tmp/demo-motions.json"))
      assert_true(paths.list_motions)
    }
    None => fail("expected a successful parse")
  }
}
