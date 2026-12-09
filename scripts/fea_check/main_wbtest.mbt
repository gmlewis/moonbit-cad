///|
fn nodes_grid() -> Map[Int32, Vec3] {
  let nodes : Map[Int32, Vec3] = Map([])
  let mut nid = 1
  for z in [0.0, 1.0] {
    for x in [-2.0, -1.0, 0.0, 1.0, 2.0] {
      for y in [-2.0, -1.0, 0.0, 1.0, 2.0] {
        nodes[nid] = (x, y, z)
        nid += 1
      }
    }
  }
  nodes
}

///|
fn approx_eq(a : Double, b : Double, delta : Double) -> Bool {
  (a - b).abs() <= delta
}

///|
test "select_nodes cylinder_bore" {
  let nodes : Map[Int32, Vec3] = Map([])
  let mut nid = 1
  for z in [0.0, 2.5, 5.0] {
    for deg in [0.0, 90.0, 180.0, 270.0] {
      let a = deg * @math.PI / 180.0
      nodes[nid] = (10.0 * @math.cos(a), 10.0 * @math.sin(a), z)
      nid += 1
    }
  }
  nodes[999] = (10.0, 0.0, 6.0)
  nodes[1000] = (12.0, 0.0, 2.5)
  let region = @json.parse(
    "{\"kind\":\"cylinder_bore\",\"center_mm\":[0,0,0],\"axis\":[0,0,1],\"radius_mm\":10,\"z_min_mm\":0,\"z_max_mm\":5,\"tol_mm\":0.5}",
  )
  let selected = select_nodes(nodes, region)
  selected.sort()
  assert_eq(selected, [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12])
}

///|
test "select_nodes plane_face" {
  let nodes = nodes_grid()
  let region = @json.parse(
    "{\"kind\":\"plane_face\",\"axis\":[0,0,1],\"offset_mm\":0,\"tol_mm\":0.05}",
  )
  let selected = select_nodes(nodes, region)
  assert_eq(selected.length(), nodes.length() / 2)
}

///|
test "select_nodes box_region" {
  let nodes = nodes_grid()
  let region = @json.parse(
    "{\"kind\":\"box_region\",\"min_mm\":[-1,-1,0],\"max_mm\":[1,1,0]}",
  )
  let selected = select_nodes(nodes, region)
  assert_eq(selected.length(), 9)
}

///|
test "select_nodes bolt_circle" {
  let nodes : Map[Int32, Vec3] = Map([])
  let mut nid = 1
  for deg in [45.0, 135.0, 225.0, 315.0] {
    let a = deg * @math.PI / 180.0
    let cx = 20.0 * @math.cos(a)
    let cy = 20.0 * @math.sin(a)
    for bdeg in [0.0, 90.0, 180.0, 270.0] {
      let b = bdeg * @math.PI / 180.0
      nodes[nid] = (cx + 2.0 * @math.cos(b), cy + 2.0 * @math.sin(b), 1.0)
      nid += 1
    }
  }
  nodes[900] = (0.0, 0.0, 1.0)
  nodes[901] = (50.0, 50.0, 1.0)
  let region = @json.parse(
    "{\"kind\":\"bolt_circle\",\"center_mm\":[0,0,0],\"bcd_mm\":40,\"hole_diam_mm\":4,\"count\":4,\"start_angle_deg\":45,\"z_min_mm\":0,\"z_max_mm\":2,\"tol_mm\":0.3}",
  )
  let selected = select_nodes(nodes, region)
  selected.sort()
  assert_eq(selected.length(), 16)
  assert_eq(selected[0], 1)
  assert_eq(selected[15], 16)
}

///|
test "select_nodes empty and bogus raise" {
  let nodes : Map[Int32, Vec3] = { 1: (0.0, 0.0, 0.0) }
  let empty_region = @json.parse(
    "{\"kind\":\"box_region\",\"min_mm\":[100,100,100],\"max_mm\":[101,101,101]}",
  )
  let r1 : Result[Array[Int32], FeaError] = Ok(
    select_nodes(nodes, empty_region),
  ) catch {
    e => Err(e)
  }
  assert_true(r1 is Err(_))
  let bogus = @json.parse("{\"kind\":\"bogus\"}")
  let r2 : Result[Array[Int32], FeaError] = Ok(select_nodes(nodes, bogus)) catch {
    e => Err(e)
  }
  assert_true(r2 is Err(_))
}

///|
test "torque_forces conservation" {
  let nodes : Map[Int32, Vec3] = Map([])
  let selected : Array[Int32] = []
  let radius = 10.0
  let count = 12
  for i in 0..<count {
    let a = 2.0 * @math.PI * i.to_double() / count.to_double()
    nodes[i + 1] = (radius * @math.cos(a), radius * @math.sin(a), 3.0)
    selected.push(i + 1)
  }
  let forces = torque_forces(
    nodes,
    selected,
    (0.0, 0.0, 0.0),
    (0.0, 0.0, 1.0),
    20.0,
  )
  let mut nx = 0.0
  let mut ny = 0.0
  let mut nz = 0.0
  let mut torque_z = 0.0
  for nid, f in forces {
    nx += f.0
    ny += f.1
    nz += f.2
    let pt = nodes.get(nid).unwrap()
    torque_z += pt.0 * f.1 - pt.1 * f.0
  }
  assert_true(approx_eq(nx, 0.0, 1.0e-9))
  assert_true(approx_eq(ny, 0.0, 1.0e-9))
  assert_true(approx_eq(nz, 0.0, 1.0e-9))
  assert_true(approx_eq(torque_z, 20000.0, 1.0e-6))
}

///|
test "distribute_force uniform" {
  let forces = distribute_force([1, 2, 3, 4], (0.0, 0.0, -100.0))
  for _, f in forces {
    assert_true(approx_eq(f.2, -25.0, 1.0e-12))
  }
}

///|
test "build_inp structure" {
  let case_json = @json.parse(
    "{\"name\":\"unit\",\"part_number\":\"PART-1\",\"material\":{\"e_mpa\":205000,\"nu\":0.29,\"yield_xy_mpa\":250,\"interlayer_z_mpa\":250,\"density_kg_m3\":7850}}",
  )
  let nodes : Map[Int32, Vec3] = Map([])
  let conn : Array[Int32] = []
  for i in 1..<=10 {
    nodes[i] = (i.to_double(), 0.0, 0.0)
    conn.push(i)
  }
  let elements : Array[(String, Array[Int32])] = [("C3D10", conn)]
  let forces : Map[Int32, Vec3] = { 10: (0.0, 0.0, -100.0) }
  let text = build_inp(case_json, nodes, elements, [1, 2, 3], forces)
  for
    kw in [
      "*NODE", "*ELEMENT", "*MATERIAL", "*ELASTIC", "*SOLID SECTION", "*NSET", "*BOUNDARY",
      "*STEP", "*STATIC", "*CLOAD", "*NODE FILE", "*EL FILE", "*END STEP", "205000",
      "C3D10", "10, 3, -100",
    ] {
    assert_true(text.contains(kw))
  }
}

///|
test "parse_frd and assess_strength" {
  let frd =
    #|    1C
    #| -4  DISP        4    1
    #| -1         1 1.00000E+00 0.00000E+00 0.00000E+00
    #| -1         2 0.00000E+00 3.00000E+00 0.00000E+00
    #| -1         3 0.00000E+00 0.00000E+00 2.00000E+00
    #| -1         4 0.00000E+00 0.00000E+00 0.00000E+00
    #| -3
    #| -4  STRESS      7    1
    #| -1         1 6.00000E+01 0.00000E+00 0.00000E+00 0.00000E+00 0.00000E+00 0.00000E+00
    #| -1         2 0.00000E+00 0.00000E+00 3.00000E+01 0.00000E+00 0.00000E+00 0.00000E+00
    #| -1         3 0.00000E+00 0.00000E+00-4.00000E+01 0.00000E+00 0.00000E+00 0.00000E+00
    #| -1         4 0.00000E+00 0.00000E+00 0.00000E+00 1.00000E+01 0.00000E+00 0.00000E+00
    #| -3
  let parsed = parse_frd(frd)
  assert_eq(parsed.disp.length(), 4)
  assert_eq(parsed.stress.length(), 4)
  assert_true(approx_eq(parsed.disp.get(2).unwrap().1, 3.0, 1.0e-9))
  assert_true(approx_eq(parsed.stress.get(2).unwrap().2, 30.0, 1.0e-9))
  let mut max_vm = 0.0
  let mut max_tension = 0.0
  for _, s in parsed.stress {
    let vm = von_mises(s)
    if vm > max_vm {
      max_vm = vm
    }
    let t = project_stress(s, (0.0, 0.0, 1.0))
    if t > max_tension {
      max_tension = t
    }
  }
  assert_true(approx_eq(max_vm, 60.0, 1.0e-9))
  assert_true(approx_eq(max_tension, 30.0, 1.0e-9))
  let mat = @json.parse(
    "{\"e_mpa\":5500,\"nu\":0.35,\"yield_xy_mpa\":150,\"interlayer_z_mpa\":60,\"density_kg_m3\":1180}",
  )
  let res = assess_strength(max_vm, max_tension, mat, 2.0)
  assert_true(approx_eq(res.sf_xy, 2.5, 1.0e-9))
  assert_true(approx_eq(res.sf_z, 2.0, 1.0e-9))
  assert_eq(res.status, "PASS")
  let warn = assess_strength(60.0, 40.0, mat, 2.0)
  assert_eq(warn.status, "WARN")
  let fail = assess_strength(200.0, 10.0, mat, 2.0)
  assert_eq(fail.status, "FAIL")
}

///|
test "von_mises closed form" {
  assert_true(
    approx_eq(
      von_mises((0.0, 0.0, 0.0, 10.0, 0.0, 0.0)),
      3.0.sqrt() * 10.0,
      1.0e-12,
    ),
  )
  assert_true(
    approx_eq(von_mises((50.0, 0.0, 0.0, 0.0, 0.0, 0.0)), 50.0, 1.0e-12),
  )
}
