///|
fn cli_component(name : String) -> @cad.Component {
  @cad.Component::new(name)
  .add_body(
    @cad.BodyPart::rect_plate_mm(
      "plate",
      width_mm=40.0,
      height_mm=20.0,
      thickness_mm=4.0,
      corner_radius_mm=3.0,
      bore_diam_mm=6.0,
      bolt_circles=[(2, 24.0, 3.0)],
    ),
  )
  .add_mate_mm_deg("top", z=2.0)
}

///|
async test "run_args writes step, gltf, and urdf" {
  let dir = @fs.tmpdir(prefix="cad-cli-test-") catch {
    err => fail("tmpdir: \{err}")
  }
  let step_path = dir + "/part.step"
  assert_eq(@cli.run_args(["-o", step_path], prog="test", cli_component), 0)
  let step = @fs.read_file(step_path).text()
  assert_true(step.has_prefix("ISO-10303-21;"))
  assert_true(step.contains("END-ISO-10303-21;"))
  assert_true(step.contains("CYLINDRICAL_SURFACE("))
  let gltf_path = dir + "/part.gltf"
  assert_eq(@cli.run_args(["-o", gltf_path], prog="test", cli_component), 0)
  let gltf = @fs.read_file(gltf_path).text()
  assert_true(gltf.contains("\"2.0\""))
  let urdf_path = dir + "/part.urdf"
  assert_eq(@cli.run_args(["-o", urdf_path], prog="test", cli_component), 0)
  let urdf = @fs.read_file(urdf_path).text()
  assert_true(urdf.contains("<robot"))
  assert_eq(@cli.run_args(["--inspect-json"], prog="test", cli_component), 0)

  //
  @fs.rmdir(dir, recursive=true, allow_missing=true) catch {
    _ => ()
  }
}

///|
async test "run_args reports usage and conflict exit codes" {
  assert_eq(@cli.run_args(["--help"], prog="test", cli_component), 0)
  assert_eq(@cli.run_args(["--not-an-option"], prog="test", cli_component), 2)
  assert_eq(
    @cli.run_args(["--headless", "--view"], prog="test", cli_component),
    1,
  )
  assert_eq(
    @cli.run_args(["--step", "part.stl"], prog="test", cli_component),
    2,
  )
  assert_eq(@cli.run_args(["--deflection", "0"], prog="test", cli_component), 2)
  assert_eq(
    @cli.run_args(["-o", "a.stl", "-o", "b.stl"], prog="test", cli_component),
    2,
  )
}

///|
test "help_text documents the cli contract" {
  let text = @cli.help_text(
    prog="cad-starter",
    description="a plate and spacer",
    default_name="starter-plate",
  )
  assert_true(text.contains("Usage:"))
  assert_true(text.contains("cad-starter"))
  assert_true(text.contains("-o, --out <path>"))
  assert_true(text.contains("--step <path>"))
  assert_true(text.contains("--3mf [<path>]"))
  assert_true(text.contains("--headless"))
  assert_true(text.contains("--inspect-json"))
  assert_true(text.contains("--name <text>"))
}

///|
async test "check, audit, and holes succeed without writing STEP to stdout" {
  assert_eq(@cli.run_args(["--check"], prog="test", cli_component), 0)
  assert_eq(@cli.run_args(["--audit"], prog="test", cli_component), 0)
  assert_eq(@cli.run_args(["--holes"], prog="test", cli_component), 0)
}

///|
async fn has_cad_kernel() -> Bool {
  match @env.get_env_vars().get("SKIP_CAD_KERNEL") {
    Some(v) if v == "1" || v == "true" => return false
    _ => ()
  }
  let code = @process.run("sh", [
    "-c", "command -v solidcraft-cli >/dev/null 2>&1 || command -v occt-draw >/dev/null 2>&1 || command -v DRAWEXE >/dev/null 2>&1 || command -v draw >/dev/null 2>&1 || [ -x \"$HOME/tools/bin/solidcraft-cli\" ]",
  ]) catch {
    _ => 1
  }
  code == 0
}

///|
fn require_cad_kernel_env() -> Bool {
  match @env.get_env_vars().get("REQUIRE_CAD_KERNEL") {
    Some(v) => v == "1" || v == "true"
    None => false
  }
}

///|
async test "bpy and gltf bake and tessellate ImportedStep and Difference designs" {
  if !has_cad_kernel() {
    if require_cad_kernel_env() {
      fail(
        "REQUIRE_CAD_KERNEL=1 set, but neither solidcraft-cli nor occt-draw/DRAWEXE was found",
      )
    }
    return
  }
  let step_text = cli_component("box").to_step_file()
  let imported = match
    @step_cad.ImportedStep::from_string(step_text, source="vendor_part") {
    Ok(s) => s
    Err(_) => fail("expected valid ImportedStep")
  }
  let imported_comp = fn(name : String) -> @cad.Component {
    @cad.Component::new(name).add_body(
      @cad.BodyPart::from_scene_node(
        imported.as_shape().with_name("vendor_part"),
        density=@urdf.Density::steel(),
      ),
    )
  }
  let dir = @fs.tmpdir(prefix="cad-cli-imported-") catch {
    err => fail("tmpdir: \{err}")
  }
  let bpy_path = dir + "/out.py"
  assert_eq(@cli.run_args(["--bpy", bpy_path], prog="test", imported_comp), 0)
  let bpy_text = @fs.read_file(bpy_path).text()
  assert_true(bpy_text.contains("stl_import"))
  assert_true(bpy_text.contains("out.stl"))
  assert_true(@fs.exists(dir + "/out.stl"))
  let gltf_path = dir + "/out.gltf"
  assert_eq(@cli.run_args(["--gltf", gltf_path], prog="test", imported_comp), 0)
  let gltf_text = @fs.read_file(gltf_path).text()
  assert_true(gltf_text.contains("\"2.0\""))
  assert_true(gltf_text.contains("data:application/octet-stream;base64,"))
  // Also verify a Difference boolean design routes through baked glTF.
  let diff_comp = fn(name : String) -> @cad.Component {
    let base = @step_cad.Cuboid::new(20.0, 20.0, 6.0).with_name("base")
    let hole = @step_cad.Cylinder::new(6.0, 10.0)
      .with_name("hole")
      .translate(x=10.0, y=10.0, z=-2.0)
    let drilled = @step_cad.difference(base, [hole], name="drilled")
    @cad.Component::new(name).add_body(@cad.BodyPart::from_scene_node(drilled))
  }
  let diff_gltf = dir + "/diff.gltf"
  assert_eq(@cli.run_args(["--gltf", diff_gltf], prog="test", diff_comp), 0)
  let diff_gltf_text = @fs.read_file(diff_gltf).text()
  assert_true(diff_gltf_text.contains("\"2.0\""))
  assert_true(diff_gltf_text.contains("data:application/octet-stream;base64,"))
  @fs.rmdir(dir, recursive=true, allow_missing=true) catch {
    _ => ()
  }
}
