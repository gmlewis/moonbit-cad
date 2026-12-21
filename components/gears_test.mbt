///|
test "default planetary gearbox compiles to a mimic-coupled robot" {
  let gearbox = @components.planetary_gearbox()
  let robot = gearbox.to_robot()
  assert_eq(robot.links.length(), 7)
  assert_eq(robot.joints.length(), 6)
  let mut continuous = 0
  let mut mimics = 0
  for joint in robot.joints {
    if joint.joint_type == @urdf.JointType::Continuous {
      continuous = continuous + 1
    }
    match joint.mimic {
      Some(mimic) => {
        mimics = mimics + 1
        if joint.name.has_prefix("planetary_gearbox_planet_") {
          // 12/12/36 with a fixed ring: the planet's spin relative to the
          // carrier is -Zs*Zr / (Zp*(Zs+Zr)) = -0.75 of the sun.
          assert_true((mimic.multiplier + 0.75).abs() < 1.0e-9)
        } else if joint.name == "planetary_gearbox_carrier_joint" {
          assert_true((mimic.multiplier - 0.25).abs() < 1.0e-9)
        }
      }
      None => ()
    }
  }
  assert_eq(continuous, 6)
  assert_eq(mimics, 5)
  if robot.has_errors() {
    let mut msg = "gearbox diagnostics:"
    for diagnostic in robot.diagnostics() {
      msg = msg + "\n  " + diagnostic.message()
    }
    fail(msg)
  }
}

///|
test "gearbox exports every gear as a printable part" {
  let gearbox = @components.planetary_gearbox()
  let parts = gearbox.printable_parts()
  let names : Array[String] = []
  for part in parts {
    names.push(part.part_number)
    assert_true(part.design.nodes.length() > 0)
  }
  assert_true(names.contains("PGB-RING"))
  assert_true(names.contains("PGB-SUN"))
  let mut has_planet = false
  for name in names {
    if name.has_prefix("PGB-PLANET-") {
      has_planet = true
    }
  }
  assert_true(has_planet)
  assert_true(names.contains("PGB-CARRIER"))
}

///|
test "herringbone gear accepts detail levels" {
  if test_short_mode() {
    return
  }

  //
  let simple = @components.involute_gear_component(
    "gear",
    gear_module=2.0,
    num_teeth=20,
    gear_length_mm=12.0,
    detail=@step_common.DetailLevel::Simplified,
  )
  let full = @components.involute_gear_component(
    "gear",
    gear_module=2.0,
    num_teeth=20,
    gear_length_mm=12.0,
    detail=@step_common.DetailLevel::FullyModeled,
  )
  assert_true(simple.total_mass_kg() > 0.0)
  assert_true(full.total_mass_kg() > 0.0)
  assert_true(full.to_step_file().length() > simple.to_step_file().length())
}

///|
test "Tier-1 spur gear wrapper is printable" {
  let gear = @components.spur_gear_part(
    module_mm=1.5,
    teeth=12,
    face_width_mm=8.0,
    bore_diameter_mm=5.0,
    detail=@step_common.DetailLevel::Simplified,
  )
  assert_true(gear.total_mass_kg() > 0.0)
  let parts = gear.printable_parts()
  assert_eq(parts.length(), 1)
  assert_true(parts[0].design.nodes.length() > 0)
  let robot = gear.to_robot()
  assert_true(!robot.has_errors())
}

///|
test "planetary gearbox and smooth spur gear export glTF" {
  if test_short_mode() {
    return
  }

  //
  let gearbox = @components.planetary_gearbox(
    detail=@step_common.DetailLevel::Simplified,
  )
  let design = gearbox.to_design()
  let gltf = @cad.gltf_safe_design(design).to_gltf()
  assert_true(gltf.contains("\"2.0\""))
  let spur = @components.spur_gear_part(
    module_mm=1.5,
    teeth=10,
    smooth=true,
    detail=@step_common.DetailLevel::Simplified,
  )
  let spur_gltf = @cad.gltf_safe_design(spur.to_design()).to_gltf()
  assert_true(spur_gltf.contains("\"2.0\""))
}

///|
test "planetary gear components record tolerance_mm parameter" {
  let params : @components.PlanetaryGearboxParams = {
    ..@components.PlanetaryGearboxParams::default(),
    tolerance_mm: 0.042,
  }
  let gearbox = @components.planetary_gearbox(
    params~,
    detail=@step_common.DetailLevel::Simplified,
  )
  assert_eq(gearbox.parameters.get("tolerance_mm"), Some("0.042"))
  let print_in_place = @components.planetary_print_in_place(
    params~,
    detail=@step_common.DetailLevel::Simplified,
  )
  assert_eq(print_in_place.parameters.get("tolerance_mm"), Some("0.042"))
}
