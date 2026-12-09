///|
/// Opt-in linear-elastic structural check for `fea/load-cases.json`.
///
/// Meshes each printed part with Gmsh and solves it with CalculiX (`ccx`).
/// Units are consistent throughout CalculiX:
/// - length: millimeters (mm)
/// - force: newtons (N)
/// - stress: megapascals (MPa == N/mm^2)
/// - density: tonnes per cubic millimeter (1 kg/m^3 == 1e-12 tonne/mm^3)
/// - torque: newton-metres (N*m) in JSON input, converted to N*mm (* 1000)
///
/// Usage:
///   moon run scripts/fea_check -- <package-dir-or-load-cases.json> \
///       [--part PART] [--case CASE] [--mesh-size MM] [--json-out FILE] [--keep-tmp]
///
/// Exit codes:
///   0 when every selected case is PASS or WARN
///   1 when any case FAILs or an error occurs
///   2 when Gmsh or CalculiX is missing

///|
let report_schema : String = "gmlewis/cad/fea-report@1"

///|
suberror FeaError {
  FeaError(String)
}

///|
type Vec3 = (Double, Double, Double)

///|
type Stress6 = (Double, Double, Double, Double, Double, Double)

///|
struct StrengthResult {
  max_von_mises_mpa : Double
  max_interlayer_tension_mpa : Double
  sf_xy : Double
  sf_z : Double
  min_safety_factor : Double
  status : String
}

///|
struct CaseResult {
  name : String
  part_number : String
  max_disp_mm : Double
  safety_factor_target : Double
  node_count : Int32
  element_count : Int32
  fixed_node_count : Int32
  mesh_size_mm : Double
  strength : StrengthResult
}

///|
struct FrdData {
  disp : Map[Int32, Vec3]
  stress : Map[Int32, Stress6]
}

///|
fn dot(a : Vec3, b : Vec3) -> Double {
  a.0 * b.0 + a.1 * b.1 + a.2 * b.2
}

///|
fn sub(a : Vec3, b : Vec3) -> Vec3 {
  (a.0 - b.0, a.1 - b.1, a.2 - b.2)
}

///|
fn scale(a : Vec3, s : Double) -> Vec3 {
  (a.0 * s, a.1 * s, a.2 * s)
}

///|
fn cross(a : Vec3, b : Vec3) -> Vec3 {
  (a.1 * b.2 - a.2 * b.1, a.2 * b.0 - a.0 * b.2, a.0 * b.1 - a.1 * b.0)
}

///|
fn norm(a : Vec3) -> Double {
  dot(a, a).sqrt()
}

///|
fn unit(a : Vec3) -> Vec3 raise FeaError {
  let length = norm(a)
  if length == 0.0 {
    raise FeaError("zero-length vector")
  }
  (a.0 / length, a.1 / length, a.2 / length)
}

///|
fn perpendicular_basis(normal : Vec3) -> (Vec3, Vec3) raise FeaError {
  let n = unit(normal)
  let helper : Vec3 = if n.0.abs() < 0.9 {
    (1.0, 0.0, 0.0)
  } else {
    (0.0, 1.0, 0.0)
  }
  let u = unit(cross(n, helper))
  let v = unit(cross(n, u))
  (u, v)
}

///|
fn json_field(obj : Map[String, Json], key : String) -> Json raise FeaError {
  match obj.get(key) {
    Some(v) => v
    None => raise FeaError("missing required field '\{key}'")
  }
}

///|
fn json_as_object(j : Json) -> Map[String, Json] raise FeaError {
  match j {
    Object(m) => m
    _ => raise FeaError("expected JSON object")
  }
}

///|
fn json_as_double(j : Json) -> Double raise FeaError {
  match j {
    Number(n, ..) => n
    _ => raise FeaError("expected JSON number")
  }
}

///|
fn json_as_vec3(j : Json) -> Vec3 raise FeaError {
  match j {
    Array(arr) =>
      if arr.length() >= 3 {
        (json_as_double(arr[0]), json_as_double(arr[1]), json_as_double(arr[2]))
      } else {
        raise FeaError("expected 3-element vector")
      }
    _ => raise FeaError("expected JSON array for vector")
  }
}

///|
fn json_opt_string(
  obj : Map[String, Json],
  key : String,
  default : String,
) -> String {
  match obj.get(key) {
    Some(String(s)) => s
    _ => default
  }
}

///|
fn json_opt_double(
  obj : Map[String, Json],
  key : String,
  default : Double,
) -> Double {
  match obj.get(key) {
    Some(Number(n, ..)) => n
    _ => default
  }
}

///|
fn select_nodes(
  nodes : Map[Int32, Vec3],
  region : Json,
) -> Array[Int32] raise FeaError {
  let obj = json_as_object(region)
  let kind = json_opt_string(obj, "kind", "")
  let selected : Array[Int32] = []
  if kind == "cylinder_bore" {
    let center = json_as_vec3(json_field(obj, "center_mm"))
    let axis = unit(json_as_vec3(json_field(obj, "axis")))
    let radius = json_as_double(json_field(obj, "radius_mm"))
    let z_min = json_as_double(json_field(obj, "z_min_mm"))
    let z_max = json_as_double(json_field(obj, "z_max_mm"))
    let tol = json_as_double(json_field(obj, "tol_mm"))
    for nid, point in nodes {
      let delta = sub(point, center)
      let axial = dot(delta, axis)
      let radial = sub(delta, scale(axis, axial))
      if (norm(radial) - radius).abs() <= tol &&
        axial >= z_min &&
        axial <= z_max {
        selected.push(nid)
      }
    }
  } else if kind == "plane_face" {
    let axis = unit(json_as_vec3(json_field(obj, "axis")))
    let offset = json_as_double(json_field(obj, "offset_mm"))
    let tol = json_as_double(json_field(obj, "tol_mm"))
    for nid, point in nodes {
      if (dot(point, axis) - offset).abs() <= tol {
        selected.push(nid)
      }
    }
  } else if kind == "box_region" {
    let lo = json_as_vec3(json_field(obj, "min_mm"))
    let hi = json_as_vec3(json_field(obj, "max_mm"))
    for nid, point in nodes {
      if point.0 >= lo.0 &&
        point.0 <= hi.0 &&
        point.1 >= lo.1 &&
        point.1 <= hi.1 &&
        point.2 >= lo.2 &&
        point.2 <= hi.2 {
        selected.push(nid)
      }
    }
  } else if kind == "bolt_circle" {
    let center = json_as_vec3(json_field(obj, "center_mm"))
    let bcd = json_as_double(json_field(obj, "bcd_mm"))
    let hole_radius = json_as_double(json_field(obj, "hole_diam_mm")) / 2.0
    let count = json_as_double(json_field(obj, "count")).round().to_int()
    let start = json_as_double(json_field(obj, "start_angle_deg")) *
      @math.PI /
      180.0
    let z_min = json_as_double(json_field(obj, "z_min_mm"))
    let z_max = json_as_double(json_field(obj, "z_max_mm"))
    let tol = json_as_double(json_field(obj, "tol_mm"))
    if count <= 0 {
      raise FeaError("bolt_circle count must be positive")
    }
    let circle_radius = bcd / 2.0
    let hole_centers : Array[(Double, Double)] = []
    for index in 0..<count {
      let angle = start + 2.0 * @math.PI * index.to_double() / count.to_double()
      hole_centers.push(
        (
          center.0 + circle_radius * @math.cos(angle),
          center.1 + circle_radius * @math.sin(angle),
        ),
      )
    }
    for nid, point in nodes {
      if point.2 < z_min || point.2 > z_max {
        continue
      }
      for hc in hole_centers {
        let dx = point.0 - hc.0
        let dy = point.1 - hc.1
        let radial = (dx * dx + dy * dy).sqrt()
        if (radial - hole_radius).abs() <= tol {
          selected.push(nid)
          break
        }
      }
    }
  } else {
    raise FeaError("unknown boundary region kind '\{kind}'")
  }
  if selected.is_empty() {
    raise FeaError("boundary region '\{kind}' selected 0 nodes")
  }
  selected
}

///|
fn distribute_force(
  selected : Array[Int32],
  force_n : Vec3,
) -> Map[Int32, Vec3] raise FeaError {
  if selected.is_empty() {
    raise FeaError("cannot distribute a force over 0 nodes")
  }
  let count = selected.length().to_double()
  let share : Vec3 = (force_n.0 / count, force_n.1 / count, force_n.2 / count)
  let out : Map[Int32, Vec3] = Map([])
  for nid in selected {
    out[nid] = share
  }
  out
}

///|
fn torque_forces(
  nodes : Map[Int32, Vec3],
  selected : Array[Int32],
  origin : Vec3,
  axis : Vec3,
  torque_nm : Double,
) -> Map[Int32, Vec3] raise FeaError {
  if selected.is_empty() {
    raise FeaError("cannot apply a torque over 0 nodes")
  }
  let axis_unit = unit(axis)
  let torque_nmm = torque_nm * 1000.0
  let r_perp : Map[Int32, Vec3] = Map([])
  let mut denominator = 0.0
  for nid in selected {
    match nodes.get(nid) {
      Some(pt) => {
        let delta = sub(pt, origin)
        let rp = sub(delta, scale(axis_unit, dot(delta, axis_unit)))
        r_perp[nid] = rp
        denominator += dot(rp, rp)
      }
      None => ()
    }
  }
  if denominator == 0.0 {
    raise FeaError("torque region lies on the rotation axis")
  }
  let coefficient = torque_nmm / denominator
  let out : Map[Int32, Vec3] = Map([])
  for nid, r in r_perp {
    out[nid] = scale(cross(axis_unit, r), coefficient)
  }
  out
}

///|
fn pressure_forces(
  nodes : Map[Int32, Vec3],
  selected : Array[Int32],
  region : Json,
  pressure_mpa : Double,
) -> Map[Int32, Vec3] raise FeaError {
  if selected.is_empty() {
    raise FeaError("cannot apply pressure over 0 nodes")
  }
  let obj = json_as_object(region)
  let kind = json_opt_string(obj, "kind", "")
  let count = selected.length().to_double()
  if kind == "cylinder_bore" {
    let center = json_as_vec3(json_field(obj, "center_mm"))
    let axis = unit(json_as_vec3(json_field(obj, "axis")))
    let radius = json_as_double(json_field(obj, "radius_mm"))
    let z_max = json_as_double(json_field(obj, "z_max_mm"))
    let z_min = json_as_double(json_field(obj, "z_min_mm"))
    let height = (z_max - z_min).abs()
    let perimeter_area = 2.0 * @math.PI * radius * height
    let share = pressure_mpa * perimeter_area / count
    let forces : Map[Int32, Vec3] = Map([])
    for nid in selected {
      match nodes.get(nid) {
        Some(pt) => {
          let delta = sub(pt, center)
          let axial = dot(delta, axis)
          let radial = sub(delta, scale(axis, axial))
          let length = norm(radial)
          if length == 0.0 {
            continue
          }
          let inward = scale(radial, -1.0 / length)
          forces[nid] = scale(inward, share)
        }
        None => ()
      }
    }
    if forces.is_empty() {
      raise FeaError("pressure region lies on the bore axis")
    }
    return forces
  }
  let normal : Vec3 = if kind == "plane_face" {
    unit(json_as_vec3(json_field(obj, "axis")))
  } else {
    (0.0, 0.0, 1.0)
  }
  let (u, v) = perpendicular_basis(normal)
  let mut min_u = @double.infinity
  let mut max_u = -@double.infinity
  let mut min_v = @double.infinity
  let mut max_v = -@double.infinity
  for nid in selected {
    match nodes.get(nid) {
      Some(pt) => {
        let pu = dot(pt, u)
        let pv = dot(pt, v)
        if pu < min_u {
          min_u = pu
        }
        if pu > max_u {
          max_u = pu
        }
        if pv < min_v {
          min_v = pv
        }
        if pv > max_v {
          max_v = pv
        }
      }
      None => ()
    }
  }
  let raw_area = (max_u - min_u) * (max_v - min_v)
  let area = if raw_area <= 0.0 { 1.0 } else { raw_area }
  let share = pressure_mpa * area / count
  let f = scale(normal, -share)
  let out : Map[Int32, Vec3] = Map([])
  for nid in selected {
    out[nid] = f
  }
  out
}

///|
fn is_solid_element_type(t : String) -> Bool {
  t == "C3D10" || t == "C3D4"
}

///|
fn split_lines(text : String) -> Array[String] {
  let out : Array[String] = []
  for part in text.split("\n") {
    let s = part.to_owned()
    if s.has_suffix("\r") {
      out.push(s[:s.length() - 1].to_owned())
    } else {
      out.push(s)
    }
  }
  out
}

///|
fn parse_mesh_inp(
  text : String,
) -> (Map[Int32, Vec3], Array[(String, Array[Int32])]) {
  let nodes : Map[Int32, Vec3] = Map([])
  let elements : Array[(String, Array[Int32])] = []
  let lines = split_lines(text)
  let n = lines.length()
  let mut index = 0
  while index < n {
    let stripped = lines[index].trim().to_owned()
    let upper = stripped.to_upper()
    if upper.has_prefix("*NODE") {
      index += 1
      while index < n && !lines[index].trim_start().has_prefix("*") {
        let fields : Array[String] = []
        for piece in lines[index].split(",") {
          let trimmed = piece.trim().to_owned()
          if trimmed != "" {
            fields.push(trimmed)
          }
        }
        if fields.length() >= 4 {
          let parsed : (Int32, Double, Double, Double)? = Some(
            (
              @string.parse_int(fields[0]),
              @string.parse_double(fields[1]),
              @string.parse_double(fields[2]),
              @string.parse_double(fields[3]),
            ),
          ) catch {
            _ => None
          }
          match parsed {
            Some((nid, x, y, z)) => nodes[nid] = (x, y, z)
            None => ()
          }
        }
        index += 1
      }
      continue
    }
    if upper.has_prefix("*ELEMENT") {
      let mut element_type = ""
      for piece in stripped.split(",") {
        let p = piece.trim().to_owned()
        if p.to_upper().has_prefix("TYPE=") {
          element_type = p[5:].trim().to_owned().to_upper()
        }
      }
      index += 1
      while index < n && !lines[index].trim_start().has_prefix("*") {
        let fields : Array[String] = []
        for piece in lines[index].split(",") {
          fields.push(piece.trim().to_owned())
        }
        let conn : Array[Int32] = []
        let mut ok = true
        for i in 1..<fields.length() {
          if fields[i] != "" {
            let v : Int32? = Some(@string.parse_int(fields[i])) catch {
              _ => None
            }
            match v {
              Some(id) => conn.push(id)
              None => {
                ok = false
                break
              }
            }
          }
        }
        if ok && is_solid_element_type(element_type) && !conn.is_empty() {
          elements.push((element_type, conn))
        }
        index += 1
      }
      continue
    }
    index += 1
  }
  (nodes, elements)
}

///|
fn split_whitespace(s : String) -> Array[String] {
  let out : Array[String] = []
  let buf = StringBuilder()
  for ch in s {
    if ch == ' ' || ch == '\t' || ch == '\r' || ch == '\n' {
      let cur = buf.to_string()
      if cur != "" {
        out.push(cur)
        buf.reset()
      }
    } else {
      buf.write_char(ch)
    }
  }
  let tail = buf.to_string()
  if tail != "" {
    out.push(tail)
  }
  out
}

///|
fn parse_frd_data(line : String) -> (Int32, Array[Double])? {
  if line.length() >= 13 {
    let node_str = line[3:13].trim().to_owned()
    let parsed_node : Int32? = Some(@string.parse_int(node_str)) catch {
      _ => None
    }
    match parsed_node {
      Some(node) => {
        let rest = line[13:].to_owned()
        let values : Array[Double] = []
        let mut ok = true
        let mut start = 0
        while start < rest.length() {
          let end = if start + 12 < rest.length() {
            start + 12
          } else {
            rest.length()
          }
          let field = rest[start:end].trim().to_owned()
          if field != "" {
            let v : Double? = Some(@string.parse_double(field)) catch {
              _ => None
            }
            match v {
              Some(d) => values.push(d)
              None => {
                ok = false
                break
              }
            }
          }
          start += 12
        }
        if ok && !values.is_empty() {
          return Some((node, values))
        }
      }
      None => ()
    }
  }
  let pieces = split_whitespace(line)
  if pieces.length() < 3 {
    return None
  }
  let node : Int32? = Some(@string.parse_int(pieces[1])) catch { _ => None }
  match node {
    None => None
    Some(nid) => {
      let values : Array[Double] = []
      for i in 2..<pieces.length() {
        let v : Double? = Some(@string.parse_double(pieces[i])) catch {
          _ => None
        }
        match v {
          Some(d) => values.push(d)
          None => return None
        }
      }
      Some((nid, values))
    }
  }
}

///|
fn parse_frd(text : String) -> FrdData {
  let disp : Map[Int32, Vec3] = Map([])
  let stress : Map[Int32, Stress6] = Map([])
  let mut current = ""
  for line in split_lines(text) {
    let stripped = line.trim().to_owned()
    if stripped.has_prefix("-4") {
      let pieces = split_whitespace(stripped)
      current = if pieces.length() > 1 { pieces[1].to_upper() } else { "" }
      continue
    }
    if stripped.has_prefix("-3") {
      current = ""
      continue
    }
    if stripped.has_prefix("-1") && (current == "DISP" || current == "STRESS") {
      match parse_frd_data(line) {
        None => continue
        Some((node, values)) =>
          if current == "DISP" && values.length() >= 3 {
            disp[node] = (values[0], values[1], values[2])
          } else if current == "STRESS" && values.length() >= 6 {
            stress[node] = (
              values[0],
              values[1],
              values[2],
              values[3],
              values[4],
              values[5],
            )
          }
      }
    }
  }
  { disp, stress, }
}

///|
fn von_mises(stress : Stress6) -> Double {
  let (sxx, syy, szz, sxy, syz, szx) = stress
  let d1 = sxx - syy
  let d2 = syy - szz
  let d3 = szz - sxx
  let inner = 0.5 *
    (d1 * d1 + d2 * d2 + d3 * d3 + 6.0 * (sxy * sxy + syz * syz + szx * szx))
  if inner <= 0.0 {
    0.0
  } else {
    inner.sqrt()
  }
}

///|
fn project_stress(stress : Stress6, axis : Vec3) -> Double raise FeaError {
  let n = unit(axis)
  let (sxx, syy, szz, sxy, syz, szx) = stress
  sxx * n.0 * n.0 +
  syy * n.1 * n.1 +
  szz * n.2 * n.2 +
  2.0 * sxy * n.0 * n.1 +
  2.0 * syz * n.1 * n.2 +
  2.0 * szx * n.2 * n.0
}

///|
fn assess_strength(
  max_vm : Double,
  max_szz_tension : Double,
  material : Json,
  target : Double,
) -> StrengthResult raise FeaError {
  let obj = json_as_object(material)
  let yield_xy = json_as_double(json_field(obj, "yield_xy_mpa"))
  let interlayer = json_as_double(json_field(obj, "interlayer_z_mpa"))
  let sf_xy = if max_vm <= 0.0 { @double.infinity } else { yield_xy / max_vm }
  let sf_z = if max_szz_tension <= 0.0 {
    @double.infinity
  } else {
    interlayer / max_szz_tension
  }
  let governing = if sf_xy < sf_z { sf_xy } else { sf_z }
  let status = if governing >= target {
    "PASS"
  } else if governing >= 1.0 {
    "WARN"
  } else {
    "FAIL"
  }
  {
    max_von_mises_mpa: max_vm,
    max_interlayer_tension_mpa: max_szz_tension,
    sf_xy,
    sf_z,
    min_safety_factor: governing,
    status,
  }
}

///|
fn fmt_double(v : Double) -> String {
  if v == 0.0 {
    return "0"
  }
  v.to_string()
}

///|
fn sorted_keys_int(m : Map[Int32, Vec3]) -> Array[Int32] {
  let keys : Array[Int32] = []
  for k, _ in m {
    keys.push(k)
  }
  keys.sort()
  keys
}

///|
fn build_inp(
  case_json : Json,
  nodes : Map[Int32, Vec3],
  elements : Array[(String, Array[Int32])],
  fixed_nodes : Array[Int32],
  nodal_forces : Map[Int32, Vec3],
) -> String raise FeaError {
  let obj = json_as_object(case_json)
  let material = json_as_object(json_field(obj, "material"))
  let name = json_opt_string(obj, "name", "")
  let part_number = json_opt_string(obj, "part_number", "")
  let lines : Array[String] = [
    "*HEADING",
    "FEA check: \{name} part \{part_number}",
    "*NODE",
  ]
  for nid in sorted_keys_int(nodes) {
    match nodes.get(nid) {
      Some((x, y, z)) =>
        lines.push(
          "\{nid}, \{fmt_double(x)}, \{fmt_double(y)}, \{fmt_double(z)}",
        )
      None => ()
    }
  }
  let type_order : Array[String] = []
  let by_type : Map[String, Array[Array[Int32]]] = Map([])
  for elem in elements {
    let (etype, conn) = elem
    match by_type.get(etype) {
      Some(list) => list.push(conn)
      None => {
        type_order.push(etype)
        by_type[etype] = [conn]
      }
    }
  }
  for etype in type_order {
    match by_type.get(etype) {
      Some(conn_list) => {
        lines.push("*ELEMENT, TYPE=\{etype}, ELSET=\{etype}_SET")
        for idx, conn in conn_list {
          let parts = conn.map(fn(nid) { nid.to_string() })
          let joined = parts.join(", ")
          lines.push("\{idx + 1}, \{joined}")
        }
      }
      None => ()
    }
  }
  let sorted_fixed = fixed_nodes.copy()
  sorted_fixed.sort()
  lines.push("*NSET, NSET=FIXED")
  lines.push(sorted_fixed.map(fn(nid) { nid.to_string() }).join(", "))
  if !nodal_forces.is_empty() {
    lines.push("*NSET, NSET=LOADED")
    let loaded_keys = sorted_keys_int(nodal_forces)
    lines.push(loaded_keys.map(fn(nid) { nid.to_string() }).join(", "))
  }
  lines.push("*BOUNDARY")
  lines.push("FIXED, 1, 3, 0.0")
  let e_mpa = json_as_double(json_field(material, "e_mpa"))
  let nu = json_as_double(json_field(material, "nu"))
  let density = json_as_double(json_field(material, "density_kg_m3")) * 1.0e-12
  lines.push("*MATERIAL, NAME=MATERIAL")
  lines.push("*ELASTIC")
  lines.push("\{fmt_double(e_mpa)}, \{fmt_double(nu)}")
  lines.push("*DENSITY")
  lines.push(fmt_double(density))
  for etype in type_order {
    lines.push("*SOLID SECTION, ELSET=\{etype}_SET, MATERIAL=MATERIAL")
  }
  lines.push("*STEP")
  lines.push("*STATIC")
  if !nodal_forces.is_empty() {
    lines.push("*CLOAD")
    for nid in sorted_keys_int(nodal_forces) {
      match nodal_forces.get(nid) {
        Some((fx, fy, fz)) => {
          if fx != 0.0 {
            lines.push("\{nid}, 1, \{fmt_double(fx)}")
          }
          if fy != 0.0 {
            lines.push("\{nid}, 2, \{fmt_double(fy)}")
          }
          if fz != 0.0 {
            lines.push("\{nid}, 3, \{fmt_double(fz)}")
          }
        }
        None => ()
      }
    }
  }
  lines.push("*NODE FILE")
  lines.push("U")
  lines.push("*EL FILE")
  lines.push("S")
  lines.push("*END STEP")
  lines.join("\n") + "\n"
}

///|
fn sanitize_part_number(part_number : String) -> String {
  let buf = StringBuilder()
  let mut in_bad = false
  for ch in part_number {
    let ok = (ch >= 'A' && ch <= 'Z') ||
      (ch >= 'a' && ch <= 'z') ||
      (ch >= '0' && ch <= '9') ||
      ch == '.' ||
      ch == '_' ||
      ch == '-'
    if ok {
      if in_bad {
        buf.write_char('-')
        in_bad = false
      }
      buf.write_char(ch)
    } else {
      in_bad = true
    }
  }
  if in_bad {
    buf.write_char('-')
  }
  buf.to_string()
}

///|
fn path_basename(p : String) -> String {
  let trimmed = if p.length() > 1 && p.has_suffix("/") {
    p[:p.length() - 1].to_owned()
  } else {
    p
  }
  let mut last = -1
  for i, ch in trimmed {
    if ch == '/' {
      last = i
    }
  }
  if last < 0 {
    trimmed
  } else {
    trimmed[last + 1:].to_owned()
  }
}

///|
fn path_dirname(p : String) -> String {
  let trimmed = if p.length() > 1 && p.has_suffix("/") {
    p[:p.length() - 1].to_owned()
  } else {
    p
  }
  let mut last = -1
  for i, ch in trimmed {
    if ch == '/' {
      last = i
    }
  }
  if last < 0 {
    "."
  } else if last == 0 {
    "/"
  } else {
    trimmed[:last].to_owned()
  }
}

///|
fn path_join(a : String, b : String) -> String {
  if a.has_suffix("/") {
    a + b
  } else {
    a + "/" + b
  }
}

///|
async fn which_tool(name : String) -> String? noraise {
  let env_vars = @env.get_env_vars()
  let path_val = match env_vars.get("PATH") {
    Some(p) => p
    None => ""
  }
  for dir_view in path_val.split(":") {
    let dir = dir_view.to_owned()
    if dir == "" {
      continue
    }
    let cand = path_join(dir, name)
    let ok = @fs.can_execute(cand) catch { _ => false }
    if ok {
      return Some(cand)
    }
  }
  None
}

///|
async fn eprintln(msg : String) -> Unit noraise {
  @stdio.stderr.write(msg + "\n") catch {
    _ => ()
  }
}

///|
async fn print_install_hints(missing : Array[String]) -> Unit noraise {
  eprintln(
    "error: required FEA tool(s) not found on PATH: " + missing.join(", "),
  )
  eprintln("Install them and retry:")
  for tool in missing {
    if tool == "gmsh" {
      eprintln(
        "  gmsh  macOS:  brew install gmsh\n        Ubuntu: sudo apt-get install gmsh",
      )
    } else if tool == "ccx" {
      eprintln(
        "  ccx   macOS:  brew install calculix-ccx\n        Ubuntu: sudo apt-get install calculix-ccx",
      )
    }
  }
  eprintln(
    "The FEA check is optional; normal STEP/URDF/3MF builds do not need it.",
  )
}

///|
async fn resolve_inputs(path : String) -> (String, String) noraise {
  let abs_path = @fs.realpath(path) catch { _ => path }
  let is_dir = (@fs.kind(abs_path) catch { _ => @fs.FileKind::Unknown }) ==
    @fs.FileKind::Directory
  if is_dir {
    (abs_path, path_join(path_join(abs_path, "fea"), "load-cases.json"))
  } else {
    let parent = path_dirname(abs_path)
    let pkg_dir = if path_basename(parent) == "fea" {
      path_dirname(parent)
    } else {
      parent
    }
    (pkg_dir, abs_path)
  }
}

///|
async fn load_cases(path : String) -> Array[Json] raise FeaError {
  if !(@fs.exists(path) catch { _ => false }) {
    raise FeaError("load-cases file not found: \{path}")
  }
  let text = @fs.read_file(path).text() catch {
    err => raise FeaError("cannot read \{path}: \{err}")
  }
  let data = @json.parse(text) catch {
    err => raise FeaError("cannot read \{path}: \{err}")
  }
  match data {
    Array(arr) => arr
    Object(obj) =>
      match obj.get("load_cases") {
        Some(Array(arr)) => arr
        _ =>
          raise FeaError(
            "\{path} is not a load-cases document (expected a 'load_cases' array)",
          )
      }
    _ =>
      raise FeaError(
        "\{path} is not a load-cases document (expected a 'load_cases' array)",
      )
  }
}

///|
fn filter_cases(
  cases : Array[Json],
  part : String?,
  case_name : String?,
) -> Array[Json] {
  let selected : Array[Json] = []
  for c in cases {
    match c {
      Object(obj) => {
        match part {
          Some(p) =>
            if json_opt_string(obj, "part_number", "") != p {
              continue
            }
          None => ()
        }
        match case_name {
          Some(n) => if json_opt_string(obj, "name", "") != n { continue }
          None => ()
        }
        selected.push(c)
      }
      _ => ()
    }
  }
  selected
}

///|
async fn step_path_for(
  package_dir : String,
  part_number : String,
) -> String raise FeaError {
  let printable = path_join(package_dir, "printable")
  let candidate = path_join(
    printable,
    sanitize_part_number(part_number) + ".step",
  )
  if (@fs.exists(candidate) catch { _ => false }) {
    return candidate
  }
  let fallback = path_join(printable, part_number + ".step")
  if (@fs.exists(fallback) catch { _ => false }) {
    return fallback
  }
  raise FeaError(
    "STEP file not found for part '\{part_number}' in \{printable}",
  )
}

///|
async fn mesh_step(
  step_path : String,
  mesh_size_mm : Double,
  workdir : String,
) -> (Map[Int32, Vec3], Array[(String, Array[Int32])]) raise FeaError {
  let gmsh = match which_tool("gmsh") {
    Some(p) => p
    None => raise FeaError("gmsh is not on PATH")
  }
  let mesh_inp = path_join(workdir, "mesh.inp")
  let mut last_error = ""
  for order in [2, 1] {
    @fs.remove(mesh_inp, allow_missing=true) catch {
      _ => ()
    }
    let args = [
      step_path,
      "-3",
      "-order",
      order.to_string(),
      "-clmax",
      fmt_double(mesh_size_mm),
      "-format",
      "inp",
      "-o",
      mesh_inp,
    ]
    let (_, stdout_data, stderr_data) = @process.collect_output(gmsh, args) catch {
      err => {
        last_error = err.to_string()
        continue
      }
    }
    if !(@fs.exists(mesh_inp) catch { _ => false }) {
      let err_text = stderr_data.text() catch { _ => "" }
      let out_text = stdout_data.text() catch { _ => "" }
      let detail = if err_text.trim() != "" { err_text } else { out_text }
      last_error = detail.trim().to_owned()
      continue
    }
    let text = @fs.read_file(mesh_inp).text() catch { _ => "" }
    let (nodes, elements) = parse_mesh_inp(text)
    if !elements.is_empty() {
      return (nodes, elements)
    }
    last_error = "gmsh produced no three-dimensional solid elements"
  }
  let base = path_basename(step_path)
  let err_msg = if last_error == "" { "unknown error" } else { last_error }
  raise FeaError(
    "gmsh could not mesh \{base} into 3D solids (\{err_msg}). The STEP may not be a closed manifold solid; evaluate it with Component::to_step_evaluated() (OCCT) or export a watertight STEP.",
  )
}

///|
async fn run_ccx(workdir : String) -> String raise FeaError {
  let ccx = match which_tool("ccx") {
    Some(p) => p
    None => raise FeaError("ccx is not on PATH")
  }
  let (code, stdout_data, stderr_data) = @process.collect_output(
    ccx,
    ["-i", "job"],
    cwd=workdir,
  ) catch {
    err => raise FeaError("CalculiX failed: \{err}")
  }
  let frd_path = path_join(workdir, "job.frd")
  if code != 0 || !(@fs.exists(frd_path) catch { _ => false }) {
    let err_text = stderr_data.text() catch { _ => "" }
    let out_text = stdout_data.text() catch { _ => "" }
    let raw = if err_text.trim() != "" { err_text } else { out_text }
    let detail = split_lines(raw.trim().to_owned())
    let tail : Array[String] = if detail.is_empty() ||
      (detail.length() == 1 && detail[0] == "") {
      ["no solver output"]
    } else {
      let start = if detail.length() > 3 { detail.length() - 3 } else { 0 }
      let t : Array[String] = []
      for i in start..<detail.length() {
        t.push(detail[i])
      }
      t
    }
    raise FeaError("CalculiX failed: " + tail.join(" | "))
  }
  frd_path
}

///|
async fn run_case(
  case_json : Json,
  package_dir : String,
  mesh_size_override : Double?,
  keep_tmp : Bool,
) -> CaseResult raise FeaError {
  let obj = json_as_object(case_json)
  let name = json_opt_string(obj, "name", "")
  let part_number = json_opt_string(obj, "part_number", "")
  let step_path = step_path_for(package_dir, part_number)
  let mesh_size = match mesh_size_override {
    Some(v) => v
    None => json_opt_double(obj, "mesh_size_mm", 3.0)
  }
  if mesh_size <= 0.0 {
    raise FeaError("case '\{name}' has a non-positive node size")
  }
  let workdir = @fs.tmpdir(prefix="fea_check_") catch {
    err => raise FeaError("cannot create temp dir: \{err}")
  }
  let result : Result[CaseResult, FeaError] = try {
    let (raw_nodes, elements) = mesh_step(step_path, mesh_size, workdir)
    let used : Map[Int32, Bool] = Map([])
    for elem in elements {
      for nid in elem.1 {
        used[nid] = true
      }
    }
    let nodes : Map[Int32, Vec3] = Map([])
    for nid, _ in used {
      match raw_nodes.get(nid) {
        Some(pt) => nodes[nid] = pt
        None => ()
      }
    }
    if nodes.is_empty() {
      raise FeaError("mesh has no nodes referenced by solid elements")
    }
    let fixed_set : Map[Int32, Bool] = Map([])
    match obj.get("fixed") {
      Some(Array(regions)) =>
        for region in regions {
          let sel = select_nodes(nodes, region) catch {
            FeaError(msg) => raise FeaError("fixed region error: \{msg}")
          }
          for nid in sel {
            fixed_set[nid] = true
          }
        }
      _ => ()
    }
    let fixed_nodes : Array[Int32] = []
    for nid, _ in fixed_set {
      fixed_nodes.push(nid)
    }
    if fixed_nodes.is_empty() {
      raise FeaError("case '\{name}' has no fixed nodes")
    }
    let nodal_forces : Map[Int32, Vec3] = Map([])
    match obj.get("loads") {
      Some(Array(loads)) =>
        for load_json in loads {
          let lobj = json_as_object(load_json)
          let region = json_field(lobj, "region")
          let selected = select_nodes(nodes, region) catch {
            FeaError(msg) => raise FeaError("load region error: \{msg}")
          }
          let kind = json_opt_string(lobj, "kind", "")
          let distributed = if kind == "force" {
            let f = json_as_vec3(json_field(lobj, "force_n"))
            distribute_force(selected, f) catch {
              FeaError(msg) => raise FeaError("load region error: \{msg}")
            }
          } else if kind == "torque" {
            let origin = json_as_vec3(json_field(lobj, "origin_mm"))
            let axis = json_as_vec3(json_field(lobj, "axis"))
            let torque = json_as_double(json_field(lobj, "torque_nm"))
            torque_forces(nodes, selected, origin, axis, torque) catch {
              FeaError(msg) => raise FeaError("load region error: \{msg}")
            }
          } else if kind == "pressure" {
            let p = json_as_double(json_field(lobj, "pressure_mpa"))
            pressure_forces(nodes, selected, region, p) catch {
              FeaError(msg) => raise FeaError("load region error: \{msg}")
            }
          } else {
            raise FeaError("unknown load kind '\{kind}'")
          }
          for nid, f in distributed {
            let prev = match nodal_forces.get(nid) {
              Some(v) => v
              None => (0.0, 0.0, 0.0)
            }
            nodal_forces[nid] = (prev.0 + f.0, prev.1 + f.1, prev.2 + f.2)
          }
        }
      _ => ()
    }
    if nodal_forces.is_empty() {
      raise FeaError("case '\{name}' has no loads")
    }
    let deck = build_inp(case_json, nodes, elements, fixed_nodes, nodal_forces)
    let job_inp = path_join(workdir, "job.inp")
    @fs.write_file(job_inp, deck, create_mode=@fs.CreateMode::CreateOrTruncate) catch {
      err => raise FeaError("cannot write \{job_inp}: \{err}")
    }
    let frd_path = run_ccx(workdir)
    let frd_text = @fs.read_file(frd_path).text() catch {
      err => raise FeaError("cannot read \{frd_path}: \{err}")
    }
    let parsed = parse_frd(frd_text)
    if parsed.stress.is_empty() || parsed.disp.is_empty() {
      raise FeaError("CalculiX output is missing DISP or STRESS results")
    }
    let mut max_disp = 0.0
    for _, u in parsed.disp {
      let mag = norm(u)
      if mag > max_disp {
        max_disp = mag
      }
    }
    let print_axis : Vec3 = match obj.get("print_z_axis") {
      Some(v) => json_as_vec3(v)
      None => (0.0, 0.0, 1.0)
    }
    let mut max_vm = 0.0
    let mut max_tension = 0.0
    for _, s in parsed.stress {
      let eq = von_mises(s)
      if eq > max_vm {
        max_vm = eq
      }
      let n_stress = project_stress(s, print_axis)
      if n_stress > max_tension {
        max_tension = n_stress
      }
    }
    let target = json_opt_double(obj, "safety_factor_target", 2.0)
    let mat = match obj.get("material") {
      Some(m) => m
      None => Json::object(Map([]))
    }
    let strength = assess_strength(max_vm, max_tension, mat, target)
    Ok({
      name,
      part_number,
      max_disp_mm: max_disp,
      safety_factor_target: target,
      node_count: nodes.length(),
      element_count: elements.length(),
      fixed_node_count: fixed_nodes.length(),
      mesh_size_mm: mesh_size,
      strength,
    })
  } catch {
    err => Err(err)
  }
  if keep_tmp {
    println("kept temporary files in \{workdir}")
  } else {
    @fs.rmdir(workdir, recursive=true, allow_missing=true) catch {
      _ => ()
    }
  }
  match result {
    Ok(r) => r
    Err(err) => raise err
  }
}

///|
fn pad_left(s : String, width : Int32) -> String {
  if s.length() >= width {
    s
  } else {
    " ".repeat(width - s.length()) + s
  }
}

///|
fn pad_right(s : String, width : Int32) -> String {
  if s.length() >= width {
    s
  } else {
    s + " ".repeat(width - s.length())
  }
}

///|
fn truncate_str(s : String, max_len : Int32) -> String {
  if s.length() <= max_len {
    s
  } else {
    s[:max_len].to_owned()
  }
}

///|
fn fmt_fixed(v : Double, decimals : Int32) -> String {
  if v.is_inf() {
    return if v < 0.0 { "-inf" } else { "inf" }
  }
  if v.is_nan() {
    return "nan"
  }
  let neg = v < 0.0
  let abs_v = v.abs()
  let mut factor = 1.0
  for _ in 0..<decimals {
    factor *= 10.0
  }
  let scaled = (abs_v * factor).round().to_int64()
  let factor_i = factor.to_int64()
  let whole = scaled / factor_i
  let frac = scaled % factor_i
  let frac_str = frac.to_string()
  let padded_frac = if frac_str.length() < decimals {
    "0".repeat(decimals - frac_str.length()) + frac_str
  } else {
    frac_str
  }
  let sign = if neg { "-" } else { "" }
  "\{sign}\{whole}.\{padded_frac}"
}

///|
fn print_summary(results : Array[CaseResult]) -> Unit {
  let header = pad_right("case", 20) +
    " " +
    pad_right("part", 16) +
    " " +
    pad_left("nodes", 7) +
    " " +
    pad_left("max_vm", 10) +
    " " +
    pad_left("max_szz", 10) +
    " " +
    pad_left("max_disp", 10) +
    " " +
    pad_left("sf_xy", 7) +
    " " +
    pad_left("sf_z", 7) +
    " status"
  println(header)
  println("-".repeat(header.length()))
  for r in results {
    let sf_xy_text = if r.strength.sf_xy.is_inf() {
      "inf"
    } else {
      fmt_fixed(r.strength.sf_xy, 2)
    }
    let sf_z_text = if r.strength.sf_z.is_inf() {
      "inf"
    } else {
      fmt_fixed(r.strength.sf_z, 2)
    }
    let line = pad_right(truncate_str(r.name, 20), 20) +
      " " +
      pad_right(truncate_str(r.part_number, 16), 16) +
      " " +
      pad_left(r.node_count.to_string(), 7) +
      " " +
      pad_left(fmt_fixed(r.strength.max_von_mises_mpa, 3), 10) +
      " " +
      pad_left(fmt_fixed(r.strength.max_interlayer_tension_mpa, 3), 10) +
      " " +
      pad_left(fmt_fixed(r.max_disp_mm, 4), 10) +
      " " +
      pad_left(sf_xy_text, 7) +
      " " +
      pad_left(sf_z_text, 7) +
      " " +
      r.strength.status
    println(line)
  }
}

///|
fn finite_json(v : Double) -> Json {
  if v.is_inf() || v.is_nan() {
    Json::null()
  } else {
    Json::number(v)
  }
}

///|
async fn write_report(
  path : String,
  results : Array[CaseResult],
) -> Unit raise FeaError {
  let rows : Array[Json] = []
  for r in results {
    let row : Map[String, Json] = {
      "max_von_mises_mpa": finite_json(r.strength.max_von_mises_mpa),
      "max_interlayer_tension_mpa": finite_json(
        r.strength.max_interlayer_tension_mpa,
      ),
      "sf_xy": finite_json(r.strength.sf_xy),
      "sf_z": finite_json(r.strength.sf_z),
      "min_safety_factor": finite_json(r.strength.min_safety_factor),
      "status": Json::string(r.strength.status),
      "name": Json::string(r.name),
      "part_number": Json::string(r.part_number),
      "max_disp_mm": finite_json(r.max_disp_mm),
      "safety_factor_target": finite_json(r.safety_factor_target),
      "node_count": Json::number(r.node_count.to_double()),
      "element_count": Json::number(r.element_count.to_double()),
      "fixed_node_count": Json::number(r.fixed_node_count.to_double()),
      "mesh_size_mm": finite_json(r.mesh_size_mm),
    }
    rows.push(Json::object(row))
  }
  let units : Map[String, Json] = {
    "length": Json::string("mm"),
    "force": Json::string("N"),
    "stress": Json::string("MPa"),
    "torque": Json::string("N*m"),
  }
  let doc : Map[String, Json] = {
    "schema": Json::string(report_schema),
    "units": Json::object(units),
    "results": Json::array(rows),
  }
  let content = Json::object(doc).stringify(indent=2) + "\n"
  @fs.write_file(path, content, create_mode=@fs.CreateMode::CreateOrTruncate) catch {
    err => raise FeaError("cannot write report \{path}: \{err}")
  }
}

///|
fn print_usage() -> Unit {
  println(
    "usage: moon run scripts/fea_check -- <package-dir-or-load-cases.json> [--part PART] [--case CASE] [--mesh-size MM] [--json-out FILE] [--keep-tmp]",
  )
  println("")
  println(
    "Opt-in structural FEA check for a build package's fea/load-cases.json using Gmsh and CalculiX.",
  )
}

///|
struct CliArgs {
  input : String
  part : String?
  case_name : String?
  mesh_size : Double?
  json_out : String?
  keep_tmp : Bool
  show_help : Bool
}

///|
fn parse_cli_args(argv : Array[String]) -> CliArgs raise FeaError {
  let mut input = ""
  let mut part : String? = None
  let mut case_name : String? = None
  let mut mesh_size : Double? = None
  let mut json_out : String? = None
  let mut keep_tmp = false
  let mut show_help = false
  let mut i = 0
  while i < argv.length() {
    let arg = argv[i]
    if arg == "-h" || arg == "--help" {
      show_help = true
      i += 1
    } else if arg == "--part" {
      if i + 1 >= argv.length() {
        raise FeaError("missing value for --part")
      }
      part = Some(argv[i + 1])
      i += 2
    } else if arg.has_prefix("--part=") {
      part = Some(arg[7:].to_owned())
      i += 1
    } else if arg == "--case" {
      if i + 1 >= argv.length() {
        raise FeaError("missing value for --case")
      }
      case_name = Some(argv[i + 1])
      i += 2
    } else if arg.has_prefix("--case=") {
      case_name = Some(arg[7:].to_owned())
      i += 1
    } else if arg == "--mesh-size" {
      if i + 1 >= argv.length() {
        raise FeaError("missing value for --mesh-size")
      }
      let v = @string.parse_double(argv[i + 1]) catch {
        _ => raise FeaError("invalid --mesh-size value: \{argv[i + 1]}")
      }
      mesh_size = Some(v)
      i += 2
    } else if arg.has_prefix("--mesh-size=") {
      let raw = arg[12:].to_owned()
      let v = @string.parse_double(raw) catch {
        _ => raise FeaError("invalid --mesh-size value: \{raw}")
      }
      mesh_size = Some(v)
      i += 1
    } else if arg == "--json-out" {
      if i + 1 >= argv.length() {
        raise FeaError("missing value for --json-out")
      }
      json_out = Some(argv[i + 1])
      i += 2
    } else if arg.has_prefix("--json-out=") {
      json_out = Some(arg[11:].to_owned())
      i += 1
    } else if arg == "--keep-tmp" {
      keep_tmp = true
      i += 1
    } else if arg.has_prefix("-") {
      raise FeaError("unknown option: \{arg}")
    } else if input == "" {
      input = arg
      i += 1
    } else {
      raise FeaError("unexpected positional argument: \{arg}")
    }
  }
  if !show_help && input == "" {
    raise FeaError(
      "missing required argument: <package-dir-or-load-cases.json>",
    )
  }
  { input, part, case_name, mesh_size, json_out, keep_tmp, show_help, }
}

///|
async fn run_main(argv : Array[String]) -> Int32 {
  let cli = parse_cli_args(argv) catch {
    FeaError(msg) => {
      eprintln("error: \{msg}")
      return 2
    }
  }
  if cli.show_help {
    print_usage()
    return 0
  }
  let missing : Array[String] = []
  for tool in ["gmsh", "ccx"] {
    match which_tool(tool) {
      None => missing.push(tool)
      Some(_) => ()
    }
  }
  if !missing.is_empty() {
    print_install_hints(missing)
    return 2
  }
  try {
    let (package_dir, load_cases_path) = resolve_inputs(cli.input)
    let cases = load_cases(load_cases_path)
    let selected = filter_cases(cases, cli.part, cli.case_name)
    if selected.is_empty() {
      raise FeaError("no load cases matched the requested --part/--case filter")
    }
    let results : Array[CaseResult] = []
    for c in selected {
      results.push(run_case(c, package_dir, cli.mesh_size, cli.keep_tmp))
    }
    print_summary(results)
    match cli.json_out {
      Some(out_path) => write_report(out_path, results)
      None => ()
    }
    let mut failed = false
    for r in results {
      if r.strength.status == "FAIL" {
        failed = true
      }
    }
    if failed {
      1
    } else {
      0
    }
  } catch {
    FeaError(msg) => {
      eprintln("error: \{msg}")
      1
    }
  }
}

///|
async fn main {
  let raw = @env.args()
  let argv : Array[String] = []
  for i in 1..<raw.length() {
    argv.push(raw[i])
  }
  let code = run_main(argv)
  if code != 0 {
    @env.exit(code)
  }
}
