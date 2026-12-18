///|
/// Contract tests for the standalone `cad-starter` template.

///|
test "starter part compiles to exact analytical cylinder geometry" {
  let step = plate_and_spacer("starter-plate").to_step_file()
  assert_true(step.has_prefix("ISO-10303-21;"))
  assert_true(step.contains("END-ISO-10303-21;"))
  let mut cylinders = 0
  for line in step.split("\n") {
    if line.to_owned().contains("CYLINDRICAL_SURFACE(") {
      cylinders += 1
    }
  }
  // 4 rounded plate corners + 4 M5 bolt holes + 1 center bore + 4 spacer outer
  // wall arcs + 1 spacer inner bore, all exact analytic cylinders.
  assert_true(cylinders >= 14)
}

///|
test "starter assembly has links, mate joint, positive mass, and no collisions" {
  let comp = plate_and_spacer("starter-plate")
  let inspect = comp.inspect_json()
  assert_true(inspect.contains("\"schema\":\"gmlewis/cad/inspect@1\""))
  assert_true(inspect.contains("\"name\":\"starter-plate\""))
  assert_true(inspect.contains("\"name\":\"spacer\""))
  assert_true(inspect.contains("\"name\":\"spacer_seat\""))
  assert_true(inspect.contains("\"type\":\"fixed\""))
  assert_true(inspect.contains("\"total_mass_kg\":"))
  assert_true(inspect.contains("\"collisions\":0"))
  assert_true(comp.total_mass_kg() > 0.0)
}

///|
test "starter exports valid glTF and URDF content" {
  let comp = plate_and_spacer("starter-plate")
  let gltf = comp.to_gltf()
  assert_true(gltf.contains("\"asset\""))
  assert_true(gltf.contains("\"2.0\""))
  let urdf = comp.to_robot().to_urdf_xml()
  assert_true(urdf.contains("<robot"))
}

///|
test "starter help documents every core flag" {
  let help = @cli.help_text(
    prog="cad-starter",
    description="A rounded plate with a bolt circle and a seated spacer.",
    default_name="starter-plate",
  )
  for
    flag in [
      "-o", "--step", "--stl", "--3mf", "--png", "--view", "--headless", "--bake",
      "--inspect-json", "--name",
    ] {
    assert_true(help.contains(flag))
  }
}

///|
async test "starter CLI returns the documented exit codes" {
  let dir = @fs.tmpdir(prefix="cad-starter-test-") catch {
    err => fail("tmpdir: \{err}")
  }
  assert_eq(
    @cli.run_args(
      ["--help"],
      prog="cad-starter",
      default_name="starter-plate",
      plate_and_spacer,
    ),
    0,
  )
  assert_eq(
    @cli.run_args(
      ["--not-an-option"],
      prog="cad-starter",
      default_name="starter-plate",
      plate_and_spacer,
    ),
    2,
  )
  assert_eq(
    @cli.run_args(
      ["--headless", "--view"],
      prog="cad-starter",
      default_name="starter-plate",
      plate_and_spacer,
    ),
    1,
  )
  assert_eq(
    @cli.run_args(
      ["--step", dir + "/bad.stl"],
      prog="cad-starter",
      default_name="starter-plate",
      plate_and_spacer,
    ),
    2,
  )
  assert_eq(
    @cli.run_args(
      ["-o", dir + "/cad-starter-test.step"],
      prog="cad-starter",
      default_name="starter-plate",
      plate_and_spacer,
    ),
    0,
  )
  assert_eq(
    @cli.run_args(
      ["-o", dir + "/cad-starter-test.gltf"],
      prog="cad-starter",
      default_name="starter-plate",
      plate_and_spacer,
    ),
    0,
  )
  assert_eq(
    @cli.run_args(
      ["-o", dir + "/cad-starter-test.urdf"],
      prog="cad-starter",
      default_name="starter-plate",
      plate_and_spacer,
    ),
    0,
  )

  //
  @fs.rmdir(dir, recursive=true, allow_missing=true) catch {
    _ => ()
  }
}
