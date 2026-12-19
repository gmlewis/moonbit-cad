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

///|
test "shape_needs_kernel sees a Difference nested inside a Union" {
  let box = @step_cad.Cuboid::new(10.0, 10.0, 10.0).with_name("box")
  let cutter = @step_cad.Cuboid::new(2.0, 2.0, 2.0).with_name("cutter")
  let trimmed = @step_cad.difference(box, [cutter], name="trimmed")
  let housing = @step_cad.union_all([box, trimmed], name="housing")
  assert_true(!shape_needs_kernel(box.shape))
  assert_true(shape_needs_kernel(trimmed.shape))
  assert_true(shape_needs_kernel(housing.shape))
  let plain = @step_cad.Design::new(name="plain").add(box)
  let nested = @step_cad.Design::new(name="nested").add(housing)
  assert_true(!design_needs_kernel(plain))
  assert_true(design_needs_kernel(nested))
}

///|
test "view path helpers derive script and leaves from the STEP base" {
  assert_eq(view_base_path("/tmp/a/view.step"), "/tmp/a/view")
  assert_eq(view_base_path("/tmp/a/view.stp"), "/tmp/a/view")
  assert_eq(view_base_path("/tmp/a/view"), "/tmp/a/view")
  assert_eq(absolute_path("/tmp/a/view"), "/tmp/a/view")
}

///|
async test "write_view_artifact writes a STEP when no kernel work is needed" {
  let dir = @fs.tmpdir(prefix="view_step_")
  let path = dir + "/plain.step"
  let stale_script = dir + "/plain.json"
  @fs.write_file(stale_script, b"stale")
  let design = @step_cad.Design::new(name="plain").add(
    @step_cad.Cuboid::new(10.0, 20.0, 30.0).with_name("block"),
  )
  write_view_artifact(design, path, false)
  let step_exists = @fs.exists(path) catch { _ => false }
  let script_exists = @fs.exists(stale_script) catch { _ => false }
  let leaves_exists = @fs.exists(dir + "/plain.leaves") catch { _ => false }
  assert_true(step_exists)
  assert_true(!script_exists)
  assert_true(!leaves_exists)
  let text = @fs.read_file(path).text() catch {
    err => fail("cannot read view STEP: \{err}")
  }
  assert_true(text.contains("ISO-10303-21"))

  //
  @fs.rmdir(dir, recursive=true, allow_missing=true) catch {
    _ => ()
  }
}

///|
async test "write_view_artifact streams a SolidCraft script for boolean designs" {
  let dir = @fs.tmpdir(prefix="view_script_")
  let path = dir + "/trimmed.step"
  @fs.write_file(path, b"stale")
  let box = @step_cad.Cuboid::new(20.0, 20.0, 10.0).with_name("block")
  let cutter = @step_cad.Cuboid::new(5.0, 5.0, 12.0).with_name("hole")
  let trimmed = @step_cad.difference(box, [cutter], name="trimmed")
  let housing = @step_cad.union_all([box, trimmed], name="housing")
  let design = @step_cad.Design::new(name="nested").add(housing)
  write_view_artifact(design, path, false)
  let step_exists = @fs.exists(path) catch { _ => false }
  let script_path = dir + "/trimmed.json"
  let script_exists = @fs.exists(script_path) catch { _ => false }
  assert_true(!step_exists)
  assert_true(script_exists)
  let script = @fs.read_file(script_path).text() catch {
    err => fail("cannot read SolidCraft script: \{err}")
  }
  assert_true(script.contains("\"file.new\""))
  assert_true(script.contains("\"solid.combine\""))
  assert_true(script.contains("\"join\""))
  assert_true(script.contains("\"cut\""))

  //
  @fs.rmdir(dir, recursive=true, allow_missing=true) catch {
    _ => ()
  }
}

///|
async test "write_view_artifact writes leaf STEP pieces for complex booleans" {
  let dir = @fs.tmpdir(prefix="view_leaves_")
  let path = dir + "/puck.step"
  let base = @step_cad.RevolvedProfile::chamfered_cylinder(
      30.0,
      8.0,
      bottom_chamfer=0.35,
    )
    .as_shape()
    .with_name("puck")
  let cutter = @step_cad.Cuboid::new(5.0, 5.0, 20.0)
    .with_name("slot")
    .translate(z=-1.0)
  let trimmed = @step_cad.difference(base, [cutter], name="trimmed")
  let design = @step_cad.Design::new(name="disk").add(trimmed)
  write_view_artifact(design, path, false)
  let script_path = dir + "/puck.json"
  let script = @fs.read_file(script_path).text() catch {
    err => fail("cannot read SolidCraft script: \{err}")
  }
  let leaves_dir = dir + "/puck.leaves"
  assert_true(script.contains("\"file.insert_step\""))
  assert_true(script.contains(leaves_dir + "/"))
  assert_true(script.contains("\"cut\""))
  let entries = @fs.readdir(leaves_dir, sort=true) catch {
    err => fail("cannot list leaves dir: \{err}")
  }
  assert_eq(entries.length(), 1)

  //
  @fs.rmdir(dir, recursive=true, allow_missing=true) catch {
    _ => ()
  }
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
async fn has_cad_kernel() -> Bool {
  match @env.get_env_vars().get("SKIP_CAD_KERNEL") {
    Some(v) if v == "1" || v == "true" => return false
    _ => ()
  }
  find_executable_tool(["solidcraft-cli", "occt-draw", "DRAWEXE", "draw"])
  is Some(_)
}

///|
fn require_cad_kernel_env() -> Bool {
  match @env.get_env_vars().get("REQUIRE_CAD_KERNEL") {
    Some(v) => v == "1" || v == "true"
    None => false
  }
}

///|
async test "write_blender_python_baked exports ImportedStep via baked STL" {
  if !has_cad_kernel() {
    if require_cad_kernel_env() {
      fail(
        "REQUIRE_CAD_KERNEL=1 set, but neither solidcraft-cli nor occt-draw/DRAWEXE was found",
      )
    }
    return
  }
  let dir = @fs.tmpdir(prefix="bpy_baked_")
  let box = @step_cad.Cuboid::new(10.0, 10.0, 10.0).with_name("box")
  let step_text = @step_cad.Design::new(name="plain").add(box).to_step_file()
  let imported = match
    @step_cad.ImportedStep::from_string(step_text, source="vendor") {
    Ok(s) => s
    Err(_) => fail("expected valid ImportedStep")
  }
  let design = @step_cad.Design::new(name="imp").add(
    imported.as_shape().with_name("vendor"),
  )
  let bpy_path = dir + "/out.py"
  write_blender_python_baked(design, bpy_path, false)
  let bpy_text = @fs.read_file(bpy_path).text() catch {
    err => fail("cannot read bpy script: \{err}")
  }
  assert_true(bpy_text.contains("stl_import"))
  assert_true(bpy_text.contains("out.stl"))
  assert_true(@fs.exists(dir + "/out.stl"))

  //
  @fs.rmdir(dir, recursive=true, allow_missing=true) catch {
    _ => ()
  }
}

///|
async test "write_posed_parts bakes kernel-dependent bodies before writing STEP" {
  if !has_cad_kernel() {
    if require_cad_kernel_env() {
      fail(
        "REQUIRE_CAD_KERNEL=1 set, but neither solidcraft-cli nor occt-draw/DRAWEXE was found",
      )
    }
    return
  }
  let dir = @fs.tmpdir(prefix="posed_baked_")
  let plate = @step_cad.Cuboid::new(20.0, 20.0, 6.0).with_name("plate")
  let hole = @step_cad.Cylinder::new(6.0, 10.0)
    .with_name("hole")
    .translate(x=10.0, y=10.0, z=-2.0)
  let drilled = @step_cad.difference(plate, [hole], name="drilled")
  let comp = @cad.Component::new("link_test").add_body(
    @cad.BodyPart::from_scene_node(drilled),
  )
  let robot = comp.to_robot()
  write_posed_parts(comp, robot, dir, joint_positions=Map([]))
  let step = @fs.read_file(dir + "/link_test.step").text() catch {
    err => fail("cannot read posed STEP: \{err}")
  }
  assert_true(step.contains("MANIFOLD_SOLID_BREP"))
  assert_false(step.contains("BOOLEAN_RESULT"))

  //
  @fs.rmdir(dir, recursive=true, allow_missing=true) catch {
    _ => ()
  }
}
