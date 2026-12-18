///|
fn parsed(
  args : Array[String],
  default_name~ : String = "part",
  extra~ : Map[String, @step_cli.Arg] = Map([]),
) -> CliOptions raise {
  match parse_cli_args(args, default_name~, extra~) {
    Parsed(opts) => opts
    HelpRequested(_) => fail("expected parsed options, got help")
    UsageError(code, msg) =>
      fail("expected parsed options, got error \{code}: \{msg}")
  }
}

///|
fn expect_error(
  args : Array[String],
  code~ : Int32,
  contains~ : String = "",
  default_name~ : String = "part",
) -> Unit raise {
  match parse_cli_args(args, default_name~) {
    UsageError(actual, msg) => {
      assert_eq(actual, code)
      if contains != "" {
        assert_true(msg.contains(contains))
      }
    }
    Parsed(_) => fail("expected usage error, got parsed options")
    HelpRequested(_) => fail("expected usage error, got help")
  }
}

///|
test "out extension routing picks each output kind" {
  let step = parsed(["-o", "part.step"])
  assert_eq(step.step, Some("part.step"))
  assert_false(step.no_step_output)
  assert_eq(parsed(["-o", "part.stp"]).step, Some("part.stp"))
  assert_eq(parsed(["-o", "part"]).step, Some("part"))
  let stl = parsed(["-o", "part.stl"])
  assert_eq(stl.stl, Some("part.stl"))
  assert_eq(stl.step, None)
  assert_eq(parsed(["-o", "part.3mf"]).threemf, Some("part.3mf"))
  assert_eq(parsed(["-o", "part.png"]).png, Some("part.png"))
  let gltf = parsed(["-o", "part.gltf"])
  assert_eq(gltf.gltf, Some("part.gltf"))
  assert_true(gltf.no_step_output)
  let urdf = parsed(["-o", "part.urdf"])
  assert_eq(urdf.urdf, Some("part.urdf"))
  assert_true(urdf.no_step_output)
  let blend = parsed(["-o", "part.blend"])
  assert_eq(blend.blend, Some("part.blend"))
  assert_true(blend.no_step_output)
  let bpy = parsed(["-o", "part.py"])
  assert_eq(bpy.bpy, Some("part.py"))
  assert_true(bpy.no_step_output)
}

///|
test "out combines distinct kinds and rejects conflicting repeats" {
  let all = parsed([
    "-o", "part.step", "-o", "part.stl", "-o", "part.3mf", "-o", "part.png",
  ])
  assert_eq(all.step, Some("part.step"))
  assert_eq(all.stl, Some("part.stl"))
  assert_eq(all.threemf, Some("part.3mf"))
  assert_eq(all.png, Some("part.png"))
  let repeat = parsed(["-o", "./part.stl", "-o", "part.stl"])
  assert_eq(repeat.stl, Some("./part.stl"))
  expect_error(["-o", "a.stl", "-o", "b.stl"], code=2, contains="a.stl")
  expect_error(["-o", "a.3mf", "--3mf", "b.3mf"], code=2)
  let inline = parsed(["-o=part.stl", "--3mf=out.3mf"])
  assert_eq(inline.stl, Some("part.stl"))
  assert_eq(inline.threemf, Some("out.3mf"))
}

///|
test "step flag rejects non-STEP extensions" {
  assert_eq(parsed(["--step", "part.step"]).step, Some("part.step"))
  for
    bad in [
      "part.stl", "part.3mf", "part.png", "part.gltf", "part.urdf", "part.blend",
      "part.py",
    ] {
    expect_error(["--step", bad], code=2, contains="-o " + bad)
  }
}

///|
test "optional value flags derive default siblings" {
  let sibling = parsed(["-o", "/tmp/dir/part.step", "--stl", "--3mf", "--png"])
  assert_eq(sibling.stl, Some("/tmp/dir/part.stl"))
  assert_eq(sibling.threemf, Some("/tmp/dir/part.3mf"))
  assert_eq(sibling.png, Some("/tmp/dir/part.png"))
  let by_name = parsed(["--name", "widget", "--stl", "--3mf", "--png"])
  assert_eq(by_name.name, "widget")
  assert_eq(by_name.stl, Some("widget.stl"))
  assert_eq(by_name.threemf, Some("widget.3mf"))
  assert_eq(by_name.png, Some("widget.png"))
  let view = parsed(["--name", "widget", "--view"])
  assert_eq(view.view, Some("_build/solidcraft-view/widget.step"))
  assert_eq(parsed(["--stl", "out.stl"]).stl, Some("out.stl"))
  assert_eq(parsed(["--stl=out.stl"]).stl, Some("out.stl"))
  assert_eq(parsed(["-stl", "out.stl"]).stl, Some("out.stl"))
  assert_eq(parsed(["--3mf", "out.3mf"]).threemf, Some("out.3mf"))
  assert_eq(parsed(["--png", "out.png"]).png, Some("out.png"))
  assert_eq(parsed(["--view", "out.step"]).view, Some("out.step"))
  match @env.get_env_var("HOME") {
    Some(home) if home != "" => {
      let tilde = parsed(["--3mf=~/Downloads/out.3mf"])
      assert_eq(tilde.threemf, Some(home + "/Downloads/out.3mf"))
    }
    _ => ()
  }
}

///|
test "conflicting and mutually exclusive flags are rejected" {
  expect_error(["--headless", "--view"], code=1, contains="mutually exclusive")
  expect_error(["--no-open", "--view"], code=1, contains="mutually exclusive")
  expect_error(
    ["--view", "-o", "scene.gltf"],
    code=1,
    contains="cannot be combined",
  )
  expect_error(
    ["--view", "a.step", "-o", "b.step"],
    code=1,
    contains="either --view",
  )
  expect_error(
    ["--stl", "-o", "scene.gltf"],
    code=1,
    contains="need a STEP file",
  )
  expect_error(
    ["--3mf", "--bundle", "out_dir"],
    code=1,
    contains="cannot be combined",
  )
  expect_error(["--not-an-option"], code=2, contains="--not-an-option")
}

///|
test "headless defaults to a /tmp step only for a bare run" {
  let bare = parsed(["--headless"])
  assert_true(bare.headless)
  assert_eq(bare.step, Some("/tmp/part.step"))
  let no_open = parsed(["--no-open"])
  assert_true(no_open.headless)
  assert_eq(no_open.step, Some("/tmp/part.step"))
  let custom = parsed(["--headless", "-o", "/tmp/custom.step"])
  assert_eq(custom.step, Some("/tmp/custom.step"))
  let inspect = parsed(["--headless", "--inspect-json"])
  assert_true(inspect.inspect_json)
  assert_eq(inspect.step, None)
  let named = parsed(["--headless", "--name", "foo"])
  assert_eq(named.step, Some("/tmp/foo.step"))
}

///|
test "help text lists every supported flag" {
  match parse_cli_args(["--help"], prog="cad-starter") {
    HelpRequested(text) => {
      assert_true(text.contains("Usage:"))
      for
        flag in [
          "--name", "-o", "--out", "--step", "--stl", "--3mf", "--png", "--view",
          "--headless", "--no-open", "--verbose", "--bake", "--package", "--bundle",
          "--gltf", "--urdf", "--blend", "--bpy", "--inspect-json", "--deflection",
          "-h", "--help",
        ] {
        assert_true(text.contains(flag))
      }
    }
    _ => fail("--help must produce help text")
  }
  match parse_cli_args(["-h"], prog="cad-starter") {
    HelpRequested(_) => ()
    _ => fail("-h must produce help text")
  }
}

///|
test "plain args request no outputs and validate deflection" {
  let plain = parsed([])
  assert_eq(plain.step, None)
  assert_eq(plain.name, "part")
  assert_false(plain.inspect_json)
  assert_true((plain.deflection_mm - 0.01).abs() < 1.0e-12)
  let fine = parsed(["--deflection", "0.005"])
  assert_true((fine.deflection_mm - 0.005).abs() < 1.0e-12)
  expect_error(["--deflection", "0"], code=2, contains="--deflection")
  expect_error(["--deflection", "-1"], code=2, contains="--deflection")
}

///|
test "double dash is a no-op and paths expand tilde" {
  let sep = parsed(["--", "-o", "part.step"])
  assert_eq(sep.step, Some("part.step"))
  match @env.get_env_var("HOME") {
    Some(home) if home != "" => {
      let out = parsed(["-o", "~/part.step"])
      assert_eq(out.step, Some(home + "/part.step"))
    }
    _ => ()
  }
}

///|
test "extra args are passed through untouched" {
  let extra : Map[String, @step_cli.Arg] = Map([
    ("width", @step_cli.opt_double(80.0)),
    ("thickness", @step_cli.opt_double(8.0)),
  ])
  let opts = match
    parse_cli_args(
      ["--width", "100", "-o", "part.step", "--thickness=4"],
      extra~,
    ) {
    Parsed(o) => o
    _ => fail("expected parsed options")
  }
  assert_eq(opts.step, Some("part.step"))
  assert_eq(opts.extra_tokens, ["--width", "100", "--thickness=4"])
}

///|
async test "extra args reach the builder through run_with_args" {
  let dir = @fs.tmpdir(prefix="cad-cli-extra-") catch {
    err => fail("tmpdir: \{err}")
  }
  let out = dir + "/extra.step"
  let extra : Map[String, @step_cli.Arg] = Map([
    ("width", @step_cli.opt_double(80.0)),
  ])
  let mut width = ""
  let code = run_extra_args(
    ["--width", "100", "-o", out],
    prog="test",
    extra_args=extra,
    args => {
      width = args.string_opt("width").unwrap_or("")
      @cad.Component::new("part").add_body(
        @cad.BodyPart::box_mm("box", 10.0, 10.0, 10.0),
      )
    },
  )
  assert_eq(code, 0)
  assert_eq(width, "100")
  assert_true(@fs.read_file(out).text().has_prefix("ISO-10303-21;"))
  @fs.rmdir(dir, recursive=true, allow_missing=true) catch {
    _ => ()
  }
}

///|
test "blend accepts a python path and path hints match each format" {
  match parse_cli_args(["--blend"], default_name="part") {
    UsageError(code, msg) => {
      assert_eq(code, 2)
      assert_true(msg.contains("--blend out.py"))
      assert_false(msg.contains("out.step"))
    }
    _ => fail("--blend without a path must be a usage error")
  }
  let py = parsed(["--blend", "out.py"])
  assert_eq(py.bpy, Some("out.py"))
  assert_eq(py.blend, None)
  assert_true(py.no_step_output)
  let blend = parsed(["--blend", "out.blend"])
  assert_eq(blend.blend, Some("out.blend"))
  assert_eq(blend.bpy, None)
  expect_error(["--gltf"], code=2, contains="--gltf out.gltf")
  expect_error(["--bpy"], code=2, contains="--bpy out.py")
  expect_error(["--package"], code=2, contains="--package out_dir")
}

///|
async test "is_regular_file and is_directory return false for nonexistent paths" {
  assert_false(is_regular_file("/nonexistent-cad-cli-path"))
  assert_false(is_directory("/nonexistent-cad-cli-path"))
}

///|
test "default STEP stdout is suppressed for check, audit, and holes" {
  assert_true(should_emit_default_step(parsed([])))
  assert_false(should_emit_default_step(parsed(["--check"])))
  assert_false(should_emit_default_step(parsed(["--audit"])))
  assert_false(should_emit_default_step(parsed(["--holes"])))
  assert_false(should_emit_default_step(parsed(["--analyze"])))
  assert_false(should_emit_default_step(parsed(["--inspect-json"])))
  assert_false(should_emit_default_step(parsed(["--collisions"])))
  assert_false(should_emit_default_step(parsed(["-o", "part.step"])))
}

///|
test "deflection_explicit tracks whether --deflection was passed" {
  assert_false(parsed([]).deflection_explicit)
  let explicit = parsed(["--deflection", "0.02"])
  assert_true(explicit.deflection_explicit)
  assert_true((explicit.deflection_mm - 0.02).abs() < 1.0e-12)
}

///|
test "blender_cli_args includes --python-exit-code 1" {
  let args = blender_cli_args("/tmp/script.py", "import bpy")
  assert_true(args.contains("--python-exit-code"))
  let mut found = false
  for i in 0..<(args.length() - 1) {
    if args[i] == "--python-exit-code" && args[i + 1] == "1" {
      found = true
    }
  }
  assert_true(found)
}

///|
test "stl_bytes_to_3mf_xml records the truthful mesh export tool" {
  // Minimal valid 1-triangle binary STL (84 header+count + 50 bytes).
  let buf : Array[Byte] = Array::make(134, b'\x00')
  buf[80] = b'\x01'
  // v0 = (0,0,0), v1 = (1,0,0) = 0x3f800000, v2 = (0,1,0)
  // Triangle starts at byte 84: normal=84..95, v0=96..107, v1=108..119, v2=120..131
  buf[111] = b'\x3f'
  buf[110] = b'\x80'
  buf[127] = b'\x3f'
  buf[126] = b'\x80'
  let raw = Bytes::from_array(buf)
  let (sc_xml, sc_tris) = stl_bytes_to_3mf_xml(
    raw,
    "part",
    StlExportBackend::SolidCraftFine.tool_label(),
    "test --3mf",
    "gmlewis/cad",
    "0.1.0",
  )
  assert_eq(sc_tris, 1)
  assert_true(sc_xml.contains("solidcraft-cli (quality=fine)"))
  assert_false(sc_xml.contains("moonbit+occt"))
  let (occt_xml, occt_tris) = stl_bytes_to_3mf_xml(
    raw,
    "part",
    StlExportBackend::OcctDeflection(0.02).tool_label(),
    "test --3mf --deflection 0.02",
    "gmlewis/cad",
    "0.1.0",
  )
  assert_eq(occt_tris, 1)
  assert_true(occt_xml.contains("moonbit+occt (deflection=0.02mm)"))
}

///|
test "design_needs_baked_mesh detects booleans and imported STEP" {
  let box = @step_cad.Cuboid::new(10.0, 10.0, 10.0).with_name("box")
  let plain = @step_cad.Design::new(name="plain").add(box)
  assert_false(design_needs_baked_mesh(plain))
  let cutter = @step_cad.Cuboid::new(4.0, 4.0, 12.0).with_name("cut")
  let diff = @step_cad.Design::new(name="diff").add(
    @step_cad.difference(box, [cutter], name="drilled"),
  )
  assert_true(design_needs_baked_mesh(diff))
  let union = @step_cad.Design::new(name="union").add(
    @step_cad.union_all([box, cutter], name="joined"),
  )
  assert_true(design_needs_baked_mesh(union))
  let step_text = plain.to_step_file()
  let imported = match
    @step_cad.ImportedStep::from_string(step_text, source="vendor") {
    Ok(s) => s
    Err(_) => fail("expected valid ImportedStep")
  }
  let imp_design = @step_cad.Design::new(name="imp").add(
    imported.as_shape().with_name("vendor"),
  )
  assert_true(design_needs_baked_mesh(imp_design))
}

///|
test "stl_bytes_to_gltf emits valid glTF 2.0 with exact vertex count and bbox" {
  // 1-triangle binary STL: v0=(0,0,0), v1=(2,0,0), v2=(0,4,0), normal=(0,0,1)
  let buf : Array[Byte] = Array::make(134, b'\x00')
  buf[80] = b'\x01'
  // normal.z = 1.0f = 0x3f800000 at bytes 92..95
  buf[95] = b'\x3f'
  buf[94] = b'\x80'
  // v1.x = 2.0f = 0x40000000 at bytes 108..111
  buf[111] = b'\x40'
  // v2.y = 4.0f = 0x40800000 at bytes 124..127
  buf[127] = b'\x40'
  buf[126] = b'\x80'
  let raw = Bytes::from_array(buf)
  let gltf_str = stl_bytes_to_gltf(raw, name="tri_mesh")
  let doc = @json.parse(gltf_str) catch {
    err => fail("invalid glTF JSON: \{err}")
  }
  let asset = jobj_get(doc, "asset").unwrap()
  assert_eq(jobj_str(asset, "version"), Some("2.0"))
  let buffers = match jobj_get(doc, "buffers") {
    Some(@json.Json::Array(arr)) => arr
    _ => fail("expected buffers array")
  }
  assert_eq(buffers.length(), 1)
  let uri = jobj_str(buffers[0], "uri").unwrap_or("")
  assert_true(uri.has_prefix("data:application/octet-stream;base64,"))
  let bvs = match jobj_get(doc, "bufferViews") {
    Some(@json.Json::Array(arr)) => arr
    _ => fail("expected bufferViews array")
  }
  assert_eq(bvs.length(), 2)
  let meshes = match jobj_get(doc, "meshes") {
    Some(@json.Json::Array(arr)) => arr
    _ => fail("expected meshes array")
  }
  assert_eq(meshes.length(), 1)
  assert_eq(jobj_str(meshes[0], "name"), Some("tri_mesh"))
  let accessors = match jobj_get(doc, "accessors") {
    Some(@json.Json::Array(arr)) => arr
    _ => fail("expected accessors array")
  }
  assert_eq(accessors.length(), 2)
  let pos_acc = accessors[0]
  match jobj_get(pos_acc, "count") {
    Some(@json.Json::Number(n, ..)) => assert_eq(n.to_int(), 3)
    _ => fail("expected numeric count")
  }
  let pos_min = match jobj_get(pos_acc, "min") {
    Some(@json.Json::Array(arr)) => arr
    _ => fail("expected min array")
  }
  let pos_max = match jobj_get(pos_acc, "max") {
    Some(@json.Json::Array(arr)) => arr
    _ => fail("expected max array")
  }
  assert_eq(pos_min.length(), 3)
  assert_eq(pos_max.length(), 3)
  match (pos_min[0], pos_min[1], pos_min[2]) {
    (
      @json.Json::Number(x, ..),
      @json.Json::Number(y, ..),
      @json.Json::Number(z, ..),
    ) => {
      assert_true(x.abs() < 1.0e-6)
      assert_true(y.abs() < 1.0e-6)
      assert_true(z.abs() < 1.0e-6)
    }
    _ => fail("expected numeric min")
  }
  match (pos_max[0], pos_max[1], pos_max[2]) {
    (
      @json.Json::Number(x, ..),
      @json.Json::Number(y, ..),
      @json.Json::Number(z, ..),
    ) => {
      assert_true((x - 2.0).abs() < 1.0e-6)
      assert_true((y - 4.0).abs() < 1.0e-6)
      assert_true(z.abs() < 1.0e-6)
    }
    _ => fail("expected numeric max")
  }
}
