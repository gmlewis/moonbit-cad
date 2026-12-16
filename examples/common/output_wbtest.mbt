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
test "rename_step_products matches the SolidCraft leaf body name" {
  let original = "#1=PRODUCT('vendor_orig','vendor_orig',$,(#2));\n#3=PRODUCT('other','other','',(#4));"
  let updated = rename_step_products(original, "leaf_35")
  assert_true(updated.contains("PRODUCT('leaf_35','leaf_35',$,(#2));"))
  assert_true(updated.contains("PRODUCT('leaf_35','leaf_35','',(#4));"))
  assert_true(!updated.contains("vendor_orig"))
  assert_eq(
    rename_step_products("no product here", "leaf_35"),
    "no product here",
  )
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
