///|
/// Validate a URDF file for structural and physical correctness.
///
/// Checks:
///   * `xml_syntax`: well-formed XML with a `<robot name="...">` root.
///   * `links`: unique names; valid origins, geometries, materials, and
///     inertial properties (positive mass and principal moments, triangle
///     inequalities).
///   * `joints`: unique names; valid type, parent/child links, axis, limits,
///     and mimic targets.
///   * `topology`: exactly one root link, one parent joint per non-root link,
///     no cycles, and every link reachable from the root.
///   * `meshes` (with `--check-meshes`): every referenced mesh file exists.
///
/// Usage:
///   moon run scripts/validate_urdf -- <robot.urdf> [--check-meshes] [--package-root DIR]

///|
struct Check {
  name : String
  ok : Bool
  detail : String
}

///|
struct ValidationResult {
  checks : Array[Check]
}

///|
fn ValidationResult::is_ok(self : ValidationResult) -> Bool {
  for check in self.checks {
    if !check.ok {
      return false
    }
  }
  true
}

///|
fn usage() -> Unit {
  println(
    "usage: moon run scripts/validate_urdf -- [--check-meshes] [--package-root DIR] <robot.urdf>",
  )
  println("")
  println("Validate a URDF file for structural and physical correctness.")
}

///|
fn attr_get(node : @urdf.RawXmlNode, key : String) -> String? {
  for pair in node.attrs {
    if pair.0 == key {
      return Some(pair.1)
    }
  }
  None
}

///|
fn child_find(node : @urdf.RawXmlNode, tag : String) -> @urdf.RawXmlNode? {
  for child in node.children {
    if child.tag == tag {
      return Some(child)
    }
  }
  None
}

///|
fn children_find_all(
  node : @urdf.RawXmlNode,
  tag : String,
) -> Array[@urdf.RawXmlNode] {
  node.children.filter(fn(child) { child.tag == tag })
}

///|
fn collect_descendants(
  node : @urdf.RawXmlNode,
  tag : String,
  out : Array[@urdf.RawXmlNode],
) -> Unit {
  if node.tag == tag {
    out.push(node)
  }
  for child in node.children {
    collect_descendants(child, tag, out)
  }
}

///|
fn split_ws(s : String) -> Array[String] {
  let parts : Array[String] = []
  let buf = StringBuilder()
  for ch in s {
    if ch == ' ' || ch == '\t' || ch == '\r' || ch == '\n' {
      let word = buf.to_string()
      if word != "" {
        parts.push(word)
        buf.reset()
      }
    } else {
      buf.write_char(ch)
    }
  }
  let last = buf.to_string()
  if last != "" {
    parts.push(last)
  }
  parts
}

///|
fn is_finite(v : Double) -> Bool {
  !v.is_nan() && !v.is_inf()
}

///|
fn parse_double_strict(raw : String) -> Double? {
  let trimmed = raw.trim().to_owned()
  if trimmed == "" {
    return None
  }
  let v = @string.parse_double(trimmed) catch { _ => return None }
  Some(v)
}

///|
fn parse_floats(value : String, count : Int32) -> Result[Array[Double], String] {
  let parts = split_ws(value)
  if parts.length() != count {
    return Err("expected \{count} numbers, got \{parts.length()}")
  }
  let out : Array[Double] = []
  for part in parts {
    match parse_double_strict(part) {
      Some(v) => out.push(v)
      None => return Err("could not convert string to float: '\{part}'")
    }
  }
  Ok(out)
}

///|
fn check_origin(
  element : @urdf.RawXmlNode,
  where_str : String,
) -> Array[String] {
  let problems : Array[String] = []
  let origin = match child_find(element, "origin") {
    Some(el) => el
    None => return problems
  }
  for attr in ["xyz", "rpy"] {
    match attr_get(origin, attr) {
      None => ()
      Some(raw) =>
        match parse_floats(raw, 3) {
          Err(_) => problems.push("\{where_str}: invalid \{attr}='\{raw}'")
          Ok(values) => {
            let mut non_finite = false
            for v in values {
              if !is_finite(v) {
                non_finite = true
              }
            }
            if non_finite {
              problems.push("\{where_str}: non-finite \{attr}='\{raw}'")
            }
          }
        }
    }
  }
  problems
}

///|
fn is_geometry_tag(tag : String) -> Bool {
  tag == "box" || tag == "cylinder" || tag == "sphere" || tag == "mesh"
}

///|
fn format_string_list(items : Array[String]) -> String {
  let quoted = items.map(fn(s) { "'\{s}'" })
  "[" + quoted.join(", ") + "]"
}

///|
fn check_geometry(
  geometry : @urdf.RawXmlNode,
  where_str : String,
) -> Array[String] {
  let problems : Array[String] = []
  let shapes = geometry.children.filter(fn(child) { is_geometry_tag(child.tag) })
  let unknown = geometry.children
    .filter(fn(child) { !is_geometry_tag(child.tag) })
    .map(fn(child) { child.tag })
  if unknown.length() > 0 {
    problems.push(
      "\{where_str}: unknown geometry tags \{format_string_list(unknown)}",
    )
  }
  if shapes.length() != 1 {
    problems.push("\{where_str}: expected exactly one geometry shape")
    return problems
  }
  let shape = shapes[0]
  if shape.tag == "box" {
    let raw = attr_get(shape, "size").unwrap_or("")
    match parse_floats(raw, 3) {
      Err(err) => problems.push("\{where_str}: invalid box attributes (\{err})")
      Ok(size) => {
        let mut bad = false
        for v in size {
          if v <= 0.0 {
            bad = true
          }
        }
        if bad {
          problems.push("\{where_str}: box size must be positive")
        }
      }
    }
  } else if shape.tag == "cylinder" {
    let r_raw = attr_get(shape, "radius").unwrap_or("0")
    let l_raw = attr_get(shape, "length").unwrap_or("0")
    match (parse_double_strict(r_raw), parse_double_strict(l_raw)) {
      (Some(radius), Some(length)) =>
        if radius <= 0.0 || length <= 0.0 {
          problems.push("\{where_str}: cylinder dimensions must be positive")
        }
      _ =>
        problems.push(
          "\{where_str}: invalid cylinder attributes (invalid float)",
        )
    }
  } else if shape.tag == "sphere" {
    let r_raw = attr_get(shape, "radius").unwrap_or("0")
    match parse_double_strict(r_raw) {
      Some(radius) =>
        if radius <= 0.0 {
          problems.push("\{where_str}: sphere radius must be positive")
        }
      None =>
        problems.push("\{where_str}: invalid sphere attributes (invalid float)")
    }
  } else if shape.tag == "mesh" {
    let filename = attr_get(shape, "filename").unwrap_or("")
    if filename == "" {
      problems.push("\{where_str}: mesh filename is empty")
    }
    match attr_get(shape, "scale") {
      None => ()
      Some(scale) =>
        match parse_floats(scale, 3) {
          Ok(_) => ()
          Err(err) =>
            problems.push("\{where_str}: invalid mesh attributes (\{err})")
        }
    }
  }
  problems
}

///|
fn check_material(
  material : @urdf.RawXmlNode,
  where_str : String,
) -> Array[String] {
  let problems : Array[String] = []
  let name = attr_get(material, "name").unwrap_or("")
  if name == "" {
    problems.push("\{where_str}: material has no name")
  }
  match child_find(material, "color") {
    None => ()
    Some(color) =>
      match attr_get(color, "rgba") {
        None => problems.push("\{where_str}: <color> has no rgba attribute")
        Some(raw) =>
          match parse_floats(raw, 4) {
            Err(_) => problems.push("\{where_str}: invalid rgba='\{raw}'")
            Ok(values) => {
              let mut bad = false
              for v in values {
                if v < 0.0 || v > 1.0 {
                  bad = true
                }
              }
              if bad {
                problems.push("\{where_str}: rgba components must be in [0, 1]")
              }
            }
          }
      }
  }
  problems
}

///|
fn check_inertial(link : @urdf.RawXmlNode, where_str : String) -> Array[String] {
  let problems : Array[String] = []
  let inertial = match child_find(link, "inertial") {
    Some(el) => el
    None => return problems
  }
  match child_find(inertial, "mass") {
    None => problems.push("\{where_str}: <inertial> has no <mass>")
    Some(mass_el) => {
      let raw = attr_get(mass_el, "value").unwrap_or("0")
      match parse_double_strict(raw) {
        None => problems.push("\{where_str}: invalid mass value")
        Some(mass) =>
          if mass <= 0.0 {
            problems.push("\{where_str}: mass must be positive")
          }
      }
    }
  }
  match child_find(inertial, "inertia") {
    None => problems.push("\{where_str}: <inertial> has no <inertia>")
    Some(inertia) => {
      let ixx_opt = parse_double_strict(attr_get(inertia, "ixx").unwrap_or("0"))
      let iyy_opt = parse_double_strict(attr_get(inertia, "iyy").unwrap_or("0"))
      let izz_opt = parse_double_strict(attr_get(inertia, "izz").unwrap_or("0"))
      match (ixx_opt, iyy_opt, izz_opt) {
        (Some(ixx), Some(iyy), Some(izz)) =>
          if ixx <= 0.0 || iyy <= 0.0 || izz <= 0.0 {
            problems.push("\{where_str}: principal moments must be positive")
          } else if ixx + iyy < izz - 1.0e-12 ||
            ixx + izz < iyy - 1.0e-12 ||
            iyy + izz < ixx - 1.0e-12 {
            problems.push("\{where_str}: inertia triangle inequality violated")
          }
        _ => problems.push("\{where_str}: invalid inertia diagonal")
      }
    }
  }
  problems
}

///|
fn push_all(dst : Array[String], src : Array[String]) -> Unit {
  for item in src {
    dst.push(item)
  }
}

///|
fn check_links(root : @urdf.RawXmlNode) -> Array[String] {
  let problems : Array[String] = []
  let links = children_find_all(root, "link")
  if links.length() == 0 {
    problems.push("robot has no links")
  }
  let counts : Map[String, Int32] = Map([])
  let seen_order : Array[String] = []
  let mut missing_name = false
  for link in links {
    let name = attr_get(link, "name").unwrap_or("")
    if name == "" {
      missing_name = true
    } else {
      match counts.get(name) {
        None => {
          counts.set(name, 1)
          seen_order.push(name)
        }
        Some(c) => counts.set(name, c + 1)
      }
    }
  }
  if missing_name {
    problems.push("every link needs a name")
  }
  for name in seen_order {
    if counts.get(name).unwrap_or(0) > 1 {
      problems.push("duplicate link name: \{name}")
    }
  }
  for link in links {
    let raw_name = attr_get(link, "name").unwrap_or("")
    let name = if raw_name == "" { "<unnamed>" } else { raw_name }
    let where_str = "link \{name}"
    push_all(problems, check_origin(link, where_str))
    push_all(problems, check_inertial(link, where_str))
    for visual in children_find_all(link, "visual") {
      let vwhere = "\{where_str} visual"
      push_all(problems, check_origin(visual, vwhere))
      match child_find(visual, "geometry") {
        None => problems.push("\{vwhere}: missing <geometry>")
        Some(geometry) => push_all(problems, check_geometry(geometry, vwhere))
      }
      match child_find(visual, "material") {
        None => ()
        Some(material) => push_all(problems, check_material(material, vwhere))
      }
    }
    for collision in children_find_all(link, "collision") {
      let cwhere = "\{where_str} collision"
      push_all(problems, check_origin(collision, cwhere))
      match child_find(collision, "geometry") {
        None => problems.push("\{cwhere}: missing <geometry>")
        Some(geometry) => push_all(problems, check_geometry(geometry, cwhere))
      }
    }
  }
  for material in children_find_all(root, "material") {
    push_all(problems, check_material(material, "robot material"))
  }
  problems
}

///|
fn is_joint_type(t : String) -> Bool {
  t == "revolute" ||
  t == "continuous" ||
  t == "prismatic" ||
  t == "fixed" ||
  t == "floating" ||
  t == "planar"
}

///|
fn is_axis_type(t : String) -> Bool {
  t == "revolute" || t == "continuous" || t == "prismatic" || t == "planar"
}

///|
fn is_limit_type(t : String) -> Bool {
  t == "revolute" || t == "prismatic"
}

///|
fn check_joints(root : @urdf.RawXmlNode) -> Array[String] {
  let problems : Array[String] = []
  let joints = children_find_all(root, "joint")
  let link_names : Map[String, Bool] = Map([])
  for link in children_find_all(root, "link") {
    match attr_get(link, "name") {
      Some(name) => if name != "" { link_names.set(name, true) }
      None => ()
    }
  }
  let joint_counts : Map[String, Int32] = Map([])
  let joint_order : Array[String] = []
  let mut missing_name = false
  for joint in joints {
    let name = attr_get(joint, "name").unwrap_or("")
    if name == "" {
      missing_name = true
    } else {
      match joint_counts.get(name) {
        None => {
          joint_counts.set(name, 1)
          joint_order.push(name)
        }
        Some(c) => joint_counts.set(name, c + 1)
      }
    }
  }
  if missing_name {
    problems.push("every joint needs a name")
  }
  for name in joint_order {
    if joint_counts.get(name).unwrap_or(0) > 1 {
      problems.push("duplicate joint name: \{name}")
    }
  }
  let mimic_map : Map[String, String] = Map([])
  let mimic_starts : Array[String] = []
  for joint in joints {
    let raw_name = attr_get(joint, "name").unwrap_or("")
    let name = if raw_name == "" { "<unnamed>" } else { raw_name }
    let where_str = "joint \{name}"
    let joint_type = attr_get(joint, "type").unwrap_or("")
    if !is_joint_type(joint_type) {
      problems.push("\{where_str}: invalid type '\{joint_type}'")
    }
    let parent_name = match child_find(joint, "parent") {
      Some(el) => attr_get(el, "link")
      None => None
    }
    let child_name = match child_find(joint, "child") {
      Some(el) => attr_get(el, "link")
      None => None
    }
    match parent_name {
      None => problems.push("\{where_str}: missing <parent link>")
      Some(pname) =>
        if !link_names.contains(pname) {
          problems.push("\{where_str}: unknown parent link '\{pname}'")
        }
    }
    match child_name {
      None => problems.push("\{where_str}: missing <child link>")
      Some(cname) =>
        if !link_names.contains(cname) {
          problems.push("\{where_str}: unknown child link '\{cname}'")
        }
    }
    match (parent_name, child_name) {
      (Some(pname), Some(cname)) =>
        if pname == cname {
          problems.push("\{where_str}: parent and child are the same link")
        }
      _ => ()
    }
    push_all(problems, check_origin(joint, where_str))
    if is_axis_type(joint_type) {
      let raw_axis = match child_find(joint, "axis") {
        Some(el) => attr_get(el, "xyz")
        None => None
      }
      match raw_axis {
        None => problems.push("\{where_str}: missing <axis xyz>")
        Some(raw) =>
          match parse_floats(raw, 3) {
            Err(_) => problems.push("\{where_str}: invalid axis '\{raw}'")
            Ok(values) => {
              let norm = (values[0] * values[0] +
              values[1] * values[1] +
              values[2] * values[2]).sqrt()
              if norm < 1.0e-12 {
                problems.push("\{where_str}: zero-length axis")
              }
            }
          }
      }
    }
    let limit = child_find(joint, "limit")
    if is_limit_type(joint_type) && limit is None {
      problems.push("\{where_str}: missing <limit>")
    }
    match limit {
      None => ()
      Some(lim) => {
        let effort_opt = parse_double_strict(
          attr_get(lim, "effort").unwrap_or("0"),
        )
        let velocity_opt = parse_double_strict(
          attr_get(lim, "velocity").unwrap_or("0"),
        )
        let lower_attr = attr_get(lim, "lower")
        let upper_attr = attr_get(lim, "upper")
        match (effort_opt, velocity_opt) {
          (Some(effort), Some(velocity)) => {
            if effort < 0.0 {
              problems.push("\{where_str}: negative effort")
            }
            if velocity < 0.0 {
              problems.push("\{where_str}: negative velocity")
            }
            match (lower_attr, upper_attr) {
              (Some(l_raw), Some(u_raw)) =>
                match (parse_double_strict(l_raw), parse_double_strict(u_raw)) {
                  (Some(lower), Some(upper)) =>
                    if lower > upper {
                      problems.push("\{where_str}: lower exceeds upper")
                    }
                  _ => problems.push("\{where_str}: invalid <limit> values")
                }
              _ => ()
            }
          }
          _ => problems.push("\{where_str}: invalid <limit> values")
        }
      }
    }
    match child_find(joint, "mimic") {
      None => ()
      Some(mimic) => {
        let target = attr_get(mimic, "joint").unwrap_or("")
        if target == "" {
          problems.push("\{where_str}: <mimic> has no joint attribute")
        } else {
          if !joint_counts.contains(target) {
            problems.push("\{where_str}: mimic target '\{target}' not found")
          }
          if raw_name != "" {
            if !mimic_map.contains(raw_name) {
              mimic_starts.push(raw_name)
            }
            mimic_map.set(raw_name, target)
          }
        }
      }
    }
  }
  for start in mimic_starts {
    let seen : Map[String, Bool] = Map([])
    let mut current = start
    while mimic_map.contains(current) {
      if seen.contains(current) {
        problems.push("joint \{start}: mimic cycle")
        break
      }
      seen.set(current, true)
      current = mimic_map.get(current).unwrap_or("")
    }
  }
  problems
}

///|
fn check_topology(root : @urdf.RawXmlNode) -> Array[String] {
  let problems : Array[String] = []
  let links : Array[String] = []
  let link_names : Map[String, Bool] = Map([])
  for link in children_find_all(root, "link") {
    let name = attr_get(link, "name").unwrap_or("")
    if name != "" {
      links.push(name)
      link_names.set(name, true)
    }
  }
  let parent_of : Map[String, String] = Map([])
  let child_counts : Map[String, Int32] = Map([])
  let child_order : Array[String] = []
  for joint in children_find_all(root, "joint") {
    let parent_name = match child_find(joint, "parent") {
      Some(el) => attr_get(el, "link").unwrap_or("")
      None => ""
    }
    let child_name = match child_find(joint, "child") {
      Some(el) => attr_get(el, "link").unwrap_or("")
      None => ""
    }
    if parent_name == "" || child_name == "" {
      continue
    }
    if !link_names.contains(parent_name) || !link_names.contains(child_name) {
      continue
    }
    match child_counts.get(child_name) {
      None => {
        child_counts.set(child_name, 1)
        child_order.push(child_name)
      }
      Some(c) => child_counts.set(child_name, c + 1)
    }
    if !parent_of.contains(child_name) {
      parent_of.set(child_name, parent_name)
    }
  }
  for name in child_order {
    if child_counts.get(name).unwrap_or(0) > 1 {
      problems.push("link \{name}: multiple parent joints")
    }
  }
  let roots : Array[String] = []
  for name in links {
    if !parent_of.contains(name) {
      roots.push(name)
    }
  }
  if roots.length() != 1 {
    problems.push(
      "expected exactly one root link, found \{roots.length()}: \{format_string_list(roots)}",
    )
  }
  for name in links {
    let seen : Map[String, Bool] = Map([])
    let mut current = name
    for _ in 0..<(links.length() + 1) {
      if seen.contains(current) {
        problems.push("kinematic cycle involving link \{name}")
        break
      }
      seen.set(current, true)
      match parent_of.get(current) {
        None => break
        Some(parent) => current = parent
      }
    }
  }
  if roots.length() == 1 {
    let children_map : Map[String, Array[String]] = Map([])
    for child, parent in parent_of {
      match children_map.get(parent) {
        None => children_map.set(parent, [child])
        Some(list) => list.push(child)
      }
    }
    let reachable : Map[String, Bool] = Map([])
    let stack : Array[String] = [roots[0]]
    while stack.length() > 0 {
      let link = stack.pop().unwrap_or("")
      if reachable.contains(link) {
        continue
      }
      reachable.set(link, true)
      match children_map.get(link) {
        None => ()
        Some(kids) =>
          for kid in kids {
            stack.push(kid)
          }
      }
    }
    let missing : Array[String] = []
    for name, _ in link_names {
      if !reachable.contains(name) {
        missing.push(name)
      }
    }
    missing.sort()
    if missing.length() > 0 {
      problems.push(
        "links not reachable from root: \{format_string_list(missing)}",
      )
    }
  }
  problems
}

///|
fn path_parent(path : String) -> String {
  let chars = path.to_array()
  let mut end = chars.length()
  while end > 1 && chars[end - 1] == '/' {
    end -= 1
  }
  let mut slash = -1
  for i in 0..<end {
    if chars[i] == '/' {
      slash = i
    }
  }
  if slash < 0 {
    "."
  } else if slash == 0 {
    "/"
  } else {
    let buf = StringBuilder()
    for i in 0..<slash {
      buf.write_char(chars[i])
    }
    buf.to_string()
  }
}

///|
fn path_join(base : String, rel : String) -> String {
  if rel == "" {
    return base
  }
  if rel.has_prefix("/") {
    return rel
  }
  if base == "" || base == "." {
    rel
  } else if base.has_suffix("/") {
    base + rel
  } else {
    base + "/" + rel
  }
}

///|
fn resolve_mesh(
  filename : String,
  urdf_dir : String,
  package_root : String?,
) -> String {
  if filename.has_prefix("package://") {
    let rest = filename[10:].to_owned()
    let rel = match rest.find("/") {
      Some(idx) => rest[idx + 1:].to_owned()
      None => ""
    }
    let base = match package_root {
      Some(root) => root
      None => path_parent(urdf_dir)
    }
    return path_join(base, rel)
  }
  if filename.has_prefix("/") {
    return filename
  }
  path_join(urdf_dir, filename)
}

///|
async fn check_meshes(
  root : @urdf.RawXmlNode,
  urdf_path : String,
  package_root : String?,
) -> Array[String] {
  let problems : Array[String] = []
  let urdf_dir = path_parent(urdf_path)
  let meshes : Array[@urdf.RawXmlNode] = []
  collect_descendants(root, "mesh", meshes)
  for mesh in meshes {
    let filename = attr_get(mesh, "filename").unwrap_or("")
    if filename == "" {
      continue
    }
    let resolved = resolve_mesh(filename, urdf_dir, package_root)
    if !@fs.exists(resolved) {
      problems.push("missing mesh: \{filename} (looked at \{resolved})")
    }
  }
  problems
}

///|
fn validate_text_sync(text : String) -> ValidationResult {
  let checks : Array[Check] = []
  let root = @urdf.parse_xml_node(text) catch {
    @urdf.UrdfParseError(info) => {
      checks.push({
        name: "xml_syntax",
        ok: false,
        detail: @urdf.format_urdf_parse_error(info),
      })
      return { checks, }
    }
  }
  if root.tag != "robot" {
    checks.push({
      name: "xml_syntax",
      ok: false,
      detail: "root element is <\{root.tag}>, expected <robot>",
    })
    return { checks, }
  }
  if attr_get(root, "name").unwrap_or("") == "" {
    checks.push({
      name: "xml_syntax",
      ok: false,
      detail: "<robot> is missing a name attribute",
    })
    return { checks, }
  }
  checks.push({ name: "xml_syntax", ok: true, detail: "", })
  let link_problems = check_links(root)
  checks.push({
    name: "links",
    ok: link_problems.length() == 0,
    detail: link_problems.join("; "),
  })
  let joint_problems = check_joints(root)
  checks.push({
    name: "joints",
    ok: joint_problems.length() == 0,
    detail: joint_problems.join("; "),
  })
  let topology_problems = check_topology(root)
  checks.push({
    name: "topology",
    ok: topology_problems.length() == 0,
    detail: topology_problems.join("; "),
  })
  { checks, }
}

///|
async fn validate_file(
  path : String,
  check_mesh_files~ : Bool = false,
  package_root~ : String? = None,
) -> ValidationResult {
  let text = @fs.read_file(path).text() catch {
    err =>
      return {
        checks: [{ name: "xml_syntax", ok: false, detail: err.to_string(), }],
      }
  }
  let result = validate_text_sync(text)
  if check_mesh_files && result.checks.length() > 0 && result.checks[0].ok {
    let root = @urdf.parse_xml_node(text) catch { _ => return result }
    let mesh_problems = check_meshes(root, path, package_root)
    result.checks.push({
      name: "meshes",
      ok: mesh_problems.length() == 0,
      detail: mesh_problems.join("; "),
    })
  }
  result
}

///|
async fn eprintln(msg : String) -> Unit {
  @stdio.stderr.write(msg + "\n") catch {
    _ => ()
  }
}

///|
async fn main {
  let args = @env.args()
  let mut urdf_path = ""
  let mut check_mesh_files = false
  let mut package_root : String? = None
  let mut i = 1
  while i < args.length() {
    let arg = args[i]
    if arg == "-h" || arg == "--help" {
      usage()
      return
    } else if arg == "--check-meshes" {
      check_mesh_files = true
    } else if arg == "--package-root" {
      if i + 1 >= args.length() {
        eprintln("error: --package-root requires a directory argument")
        @env.exit(2)
        return
      }
      package_root = Some(args[i + 1])
      i += 2
      continue
    } else if arg.has_prefix("--package-root=") {
      package_root = Some(arg[15:].to_owned())
    } else if arg.has_prefix("-") {
      eprintln("error: unknown option '\{arg}'")
      @env.exit(2)
      return
    } else if urdf_path == "" {
      urdf_path = arg
    } else {
      eprintln("error: unexpected argument '\{arg}'")
      @env.exit(2)
      return
    }
    i += 1
  }
  if urdf_path == "" {
    usage()
    @env.exit(2)
    return
  }
  let result = validate_file(urdf_path, check_mesh_files~, package_root~)
  for check in result.checks {
    let status = if check.ok { "PASS" } else { "FAIL" }
    let mut line = "[\{status}] \{check.name}"
    if !check.ok && check.detail != "" {
      line = line + ": " + check.detail
    }
    println(line)
  }
  println(if result.is_ok() { "OK" } else { "FAILED" })
  if !result.is_ok() {
    @env.exit(1)
  }
}
