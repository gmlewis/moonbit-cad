///|
fn fea_json_has_case(json : @json.Json, name : String) -> Bool {
  match json {
    @json.Json::Object(map) =>
      match map.get("load_cases") {
        Some(@json.Json::Array(cases)) =>
          cases.fold(init=false, fn(acc, item) {
            acc || jstr(jfield(item, "name")) == name
          })
        _ => false
      }
    _ => false
  }
}

///|
test "material presets carry FDM-aware constants" {
  let pla = @cad.MaterialProperties::pla()
  assert_true((pla.e_mpa - 3200.0).abs() < 1.0e-9)
  assert_true((pla.nu - 0.36).abs() < 1.0e-9)
  assert_true((pla.yield_xy_mpa - 50.0).abs() < 1.0e-9)
  assert_true((pla.interlayer_z_mpa - 18.0).abs() < 1.0e-9)
  assert_true((pla.density_kg_m3 - 1240.0).abs() < 1.0e-9)

  let petg = @cad.MaterialProperties::petg()
  assert_true((petg.e_mpa - 2100.0).abs() < 1.0e-9)
  assert_true((petg.nu - 0.38).abs() < 1.0e-9)
  assert_true((petg.yield_xy_mpa - 45.0).abs() < 1.0e-9)
  assert_true((petg.interlayer_z_mpa - 16.0).abs() < 1.0e-9)
  assert_true((petg.density_kg_m3 - 1270.0).abs() < 1.0e-9)

  let pa_cf = @cad.MaterialProperties::pa_cf()
  assert_true((pa_cf.e_mpa - 5500.0).abs() < 1.0e-9)
  assert_true((pa_cf.nu - 0.35).abs() < 1.0e-9)
  assert_true((pa_cf.yield_xy_mpa - 70.0).abs() < 1.0e-9)
  assert_true((pa_cf.interlayer_z_mpa - 24.0).abs() < 1.0e-9)
  assert_true((pa_cf.density_kg_m3 - 1180.0).abs() < 1.0e-9)

  let aluminum = @cad.MaterialProperties::aluminum_6061()
  assert_true((aluminum.e_mpa - 68900.0).abs() < 1.0e-9)
  assert_true((aluminum.nu - 0.33).abs() < 1.0e-9)
  assert_true((aluminum.yield_xy_mpa - 276.0).abs() < 1.0e-9)
  assert_true((aluminum.interlayer_z_mpa - 276.0).abs() < 1.0e-9)
  assert_true((aluminum.density_kg_m3 - 2700.0).abs() < 1.0e-9)

  let steel = @cad.MaterialProperties::steel_mild()
  assert_true((steel.e_mpa - 205000.0).abs() < 1.0e-9)
  assert_true((steel.nu - 0.29).abs() < 1.0e-9)
  assert_true((steel.yield_xy_mpa - 250.0).abs() < 1.0e-9)
  assert_true((steel.interlayer_z_mpa - 250.0).abs() < 1.0e-9)
  assert_true((steel.density_kg_m3 - 7850.0).abs() < 1.0e-9)
}

///|
test "material lookup matches printable material names case-insensitively" {
  assert_true(@cad.MaterialProperties::from_name("PLA").e_mpa == 3200.0)
  assert_true(@cad.MaterialProperties::from_name("petg").e_mpa == 2100.0)
  assert_true(
    @cad.MaterialProperties::from_name("carbon fiber nylon").e_mpa == 5500.0,
  )
  assert_true(@cad.MaterialProperties::from_name("PA-CF").e_mpa == 5500.0)
  assert_true(
    @cad.MaterialProperties::from_name("6061 aluminum").e_mpa == 68900.0,
  )
  assert_true(
    @cad.MaterialProperties::from_name("6061 aluminium").e_mpa == 68900.0,
  )
  assert_true(
    @cad.MaterialProperties::from_name("mild steel").e_mpa == 205000.0,
  )
  // Unknown materials fall back to PLA.
  assert_true(@cad.MaterialProperties::from_name("unobtainium").e_mpa == 3200.0)
}

///|
test "fea load case serializes every region and load variant" {
  let bore = @cad.BoundaryRegion::CylinderBore(
    center_mm=(0.0, 0.0, 0.0),
    axis=(0.0, 0.0, 1.0),
    radius_mm=44.09,
    z_min_mm=38.0,
    z_max_mm=62.0,
    tol_mm=0.8,
  )
  let face = @cad.BoundaryRegion::PlaneFace(
    axis=(0.0, 0.0, 1.0),
    offset_mm=0.0,
    tol_mm=0.1,
  )
  let box_region = @cad.BoundaryRegion::BoxRegion(
    min_mm=(-1.0, -2.0, 0.0),
    max_mm=(1.0, 2.0, 3.0),
  )
  let bolts = @cad.BoundaryRegion::BoltCircle(
    center_mm=(0.0, 0.0, 0.0),
    bcd_mm=141.421,
    hole_diam_mm=5.4,
    count=4,
    start_angle_deg=45.0,
    z_min_mm=0.0,
    z_max_mm=8.0,
    tol_mm=1.0,
  )
  let case = @cad.FeaLoadCase::new("housing", part_number="ACT-HOUSING")
    .with_material(@cad.MaterialProperties::pa_cf())
    .with_fixed(bolts)
    .with_fixed(face)
    .with_fixed(box_region)
    .with_force(bore, (0.0, 0.0, -25.0))
    .with_torque(
      bore,
      origin_mm=(0.0, 0.0, 0.0),
      axis=(0.0, 0.0, 1.0),
      torque_nm=20.0,
    )
    .with_pressure(face, 0.5)
    .with_mesh_size_mm(3.0)
    .with_print_z_axis((0.0, 0.0, 1.0))
    .with_safety_factor_target(2.0)
  assert_eq(case.constraints.length(), 3)
  assert_eq(case.loads.length(), 3)
  let json = @json.parse(case.to_json())
  assert_eq(jstr(jfield(json, "name")), "housing")
  assert_eq(jstr(jfield(json, "part_number")), "ACT-HOUSING")
  let material = jfield(json, "material")
  assert_true((jnum(jfield(material, "e_mpa")) - 5500.0).abs() < 1.0e-9)
  assert_true(
    (jnum(jfield(material, "interlayer_z_mpa")) - 24.0).abs() < 1.0e-9,
  )
  assert_true((jnum(jfield(json, "mesh_size_mm")) - 3.0).abs() < 1.0e-9)
  assert_true((jnum(jfield(json, "safety_factor_target")) - 2.0).abs() < 1.0e-9)
  let fixed = jarr(jfield(json, "fixed"))
  assert_eq(fixed.length(), 3)
  assert_eq(jstr(jfield(fixed[0], "kind")), "bolt_circle")
  assert_true((jnum(jfield(fixed[0], "bcd_mm")) - 141.421).abs() < 1.0e-9)
  assert_true((jnum(jfield(fixed[0], "start_angle_deg")) - 45.0).abs() < 1.0e-9)
  assert_eq(jstr(jfield(fixed[1], "kind")), "plane_face")
  assert_eq(jstr(jfield(fixed[2], "kind")), "box_region")
  let loads = jarr(jfield(json, "loads"))
  assert_eq(loads.length(), 3)
  assert_eq(jstr(jfield(loads[0], "kind")), "force")
  assert_eq(jstr(jfield(loads[1], "kind")), "torque")
  assert_true((jnum(jfield(loads[1], "torque_nm")) - 20.0).abs() < 1.0e-9)
  assert_eq(jstr(jfield(loads[2], "kind")), "pressure")
  assert_true((jnum(jfield(loads[2], "pressure_mpa")) - 0.5).abs() < 1.0e-9)
  // The nested region payload round-trips as a vector.
  let region = jfield(loads[0], "region")
  assert_eq(jstr(jfield(region, "kind")), "cylinder_bore")
  assert_eq(jarr(jfield(region, "axis")).length(), 3)
}

///|
test "fea json escapes strings and preserves all cases" {
  let nasty = "ring \"gear\" \\ keyway\nline"
  let case = @cad.FeaLoadCase::new(nasty, part_number="P\"1").with_fixed(
    @cad.BoundaryRegion::PlaneFace(
      axis=(0.0, 0.0, 1.0),
      offset_mm=0.0,
      tol_mm=0.1,
    ),
  )
  let parsed = @json.parse(case.to_json())
  assert_eq(jstr(jfield(parsed, "name")), nasty)
  assert_eq(jstr(jfield(parsed, "part_number")), "P\"1")

  let cases = [case, @cad.FeaLoadCase::new("second", part_number="P2")]
  let bundle = @json.parse(@cad.fea_load_cases_to_json(cases))
  assert_eq(jstr(jfield(bundle, "schema")), "gmlewis/cad/fea-load-cases@1")
  let items = jarr(jfield(bundle, "load_cases"))
  assert_eq(items.length(), 2)
  assert_eq(jstr(jfield(items[0], "name")), nasty)
  assert_eq(jstr(jfield(items[1], "name")), "second")
}

///|
test "component collects fea load cases recursively" {
  let child_case = @cad.FeaLoadCase::new("child", part_number="CHILD")
  let root_case = @cad.FeaLoadCase::new("root", part_number="ROOT")
  let child = @cad.Component::new("child").add_fea_load_case(child_case)
  let root = @cad.Component::new("root")
    .add_fea_load_case(root_case)
    .attach("child_joint", parent_mate="origin", child)
  let cases = root.fea_load_cases()
  assert_eq(cases.length(), 2)
  let names : Array[String] = cases.map(fn(item) { item.name })
  assert_true(names.contains("root"))
  assert_true(names.contains("child"))
}

///|
test "build package emits fea load cases only when present" {
  let empty = @cad.Component::new("empty")
  let empty_paths : Array[String] = empty
    .build_package_files(name="empty")
    .map(fn(file) { file.path })
  assert_true(!empty_paths.contains("fea/load-cases.json"))

  let case = @cad.FeaLoadCase::new("torque", part_number="ACT-HOUSING")
  let with_fea = @cad.Component::new("with_fea").add_fea_load_case(case)
  let paths : Array[String] = with_fea
    .build_package_files(name="with_fea")
    .map(fn(file) { file.path })
  assert_true(paths.contains("fea/load-cases.json"))
  let bundle = with_fea.fea_load_cases()
  assert_eq(bundle.length(), 1)
  let json = @json.parse(@cad.fea_load_cases_to_json(bundle))
  assert_true(fea_json_has_case(json, "torque"))
}
