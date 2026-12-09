///|
/// Validate a generated `ros2_control` YAML (and optional pin map CSV) against
/// a URDF.
///
/// Checks:
///   * every non-fixed, non-mimic URDF joint has a controller entry and a
///     hardware binding, and every binding names an existing commandable joint;
///   * bindings have an actuator, channel, valid direction and positive gear
///     ratio;
///   * soft limits lie inside the URDF joint limits;
///   * the optional pin map matches the YAML bindings (joints, channel, pins,
///     direction, gear ratio);
///   * sensor entries have a model, interface, and positive voltage.
///
/// Usage:
///   moon run scripts/validate_control -- <control.yaml> <robot.urdf> [--pins <pins.csv>]

///|
struct Check {
  name : String
  mut ok : Bool
  details : Array[String]
}

///|
fn Check::new(name : String) -> Check {
  { name, ok: true, details: [], }
}

///|
fn Check::fail(self : Check, message : String) -> Unit {
  self.ok = false
  self.details.push(message)
}

///|
fn Check::format(self : Check) -> String {
  let status = if self.ok { "PASS" } else { "FAIL" }
  if self.details.length() > 0 {
    let detail = self.details.join("; ")
    "  [\{status}] \{self.name}: \{detail}"
  } else {
    "  [\{status}] \{self.name}"
  }
}

///|
struct JointInfo {
  joint_type : String
  mimic : Bool
  lower : Double?
  upper : Double?
}

///|
enum YamlValue {
  Null
  Scalar(String)
  Seq(Array[YamlValue])
  Map(Map[String, YamlValue])
}

///|
fn usage() -> Unit {
  println(
    "usage: moon run scripts/validate_control -- <control.yaml> <robot.urdf> [--pins <pins.csv>]",
  )
  println("")
  println("Validate a generated ros2_control YAML against a URDF.")
}

///|
fn is_commandable(joint_type : String) -> Bool {
  joint_type == "revolute" ||
  joint_type == "continuous" ||
  joint_type == "prismatic"
}

///|
fn parse_double_opt(raw : String?) -> Double? {
  match raw {
    None => None
    Some(text) => {
      let trimmed = text.trim().to_owned()
      if trimmed == "" {
        return None
      }
      let v = @string.parse_double(trimmed) catch { _ => return None }
      Some(v)
    }
  }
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
fn parse_urdf_text(text : String) -> Result[Map[String, JointInfo], String] {
  let root = @urdf.parse_xml_node(text) catch {
    @urdf.UrdfParseError(info) =>
      return Err(@urdf.format_urdf_parse_error(info))
  }
  let joints : Map[String, JointInfo] = Map([])
  for child in root.children {
    if child.tag != "joint" {
      continue
    }
    let name = attr_get(child, "name").unwrap_or("")
    if name == "" {
      continue
    }
    let limit = child_find(child, "limit")
    let lower = match limit {
      Some(lim) => parse_double_opt(attr_get(lim, "lower"))
      None => None
    }
    let upper = match limit {
      Some(lim) => parse_double_opt(attr_get(lim, "upper"))
      None => None
    }
    joints.set(name, {
      joint_type: attr_get(child, "type").unwrap_or(""),
      mimic: child_find(child, "mimic") is Some(_),
      lower,
      upper,
    })
  }
  Ok(joints)
}

///|
struct YamlLine {
  line_no : Int32
  indent : Int32
  content : String
}

///|
fn strip_yaml_comment(raw : String) -> String {
  let chars = raw.to_array()
  let n = chars.length()
  let mut in_single = false
  let mut in_double = false
  let mut escaped = false
  let buf = StringBuilder()
  for i in 0..<n {
    let ch = chars[i]
    if in_double {
      buf.write_char(ch)
      if escaped {
        escaped = false
      } else if ch == '\\' {
        escaped = true
      } else if ch == '"' {
        in_double = false
      }
    } else if in_single {
      buf.write_char(ch)
      if ch == '\'' {
        if i + 1 < n && chars[i + 1] == '\'' {
          ()
        } else {
          in_single = false
        }
      }
    } else if ch == '"' {
      in_double = true
      buf.write_char(ch)
    } else if ch == '\'' {
      in_single = true
      buf.write_char(ch)
    } else if ch == '#' {
      if i == 0 || chars[i - 1] == ' ' || chars[i - 1] == '\t' {
        break
      }
      buf.write_char(ch)
    } else {
      buf.write_char(ch)
    }
  }
  buf.to_string().trim_end().to_owned()
}

///|
fn tokenize_yaml_lines(text : String) -> Result[Array[YamlLine], String] {
  let out : Array[YamlLine] = []
  let raw_lines = text.split("\n").map(fn(v) { v.to_owned() }).collect()
  for idx, raw_line in raw_lines {
    let line = if raw_line.has_suffix("\r") {
      raw_line[0:raw_line.length() - 1].to_owned()
    } else {
      raw_line
    }
    let chars = line.to_array()
    let mut indent = 0
    while indent < chars.length() && chars[indent] == ' ' {
      indent += 1
    }
    if indent < chars.length() && chars[indent] == '\t' {
      return Err(
        "line \{idx + 1}: tab character cannot be used for indentation",
      )
    }
    let rest = line[indent:].to_owned()
    let cleaned = strip_yaml_comment(rest)
    if cleaned == "" || cleaned == "---" || cleaned == "..." {
      continue
    }
    out.push({ line_no: idx + 1, indent, content: cleaned, })
  }
  Ok(out)
}

///|
fn unquote_double(s : String, line_no : Int32) -> Result[String, String] {
  let chars = s.to_array()
  let n = chars.length()
  if n < 2 || chars[0] != '"' || chars[n - 1] != '"' {
    return Err("line \{line_no}: unterminated double-quoted string")
  }
  let buf = StringBuilder()
  let mut i = 1
  while i < n - 1 {
    let ch = chars[i]
    if ch == '\\' && i + 1 < n - 1 {
      let next = chars[i + 1]
      if next == 'n' {
        buf.write_char('\n')
      } else if next == 'r' {
        buf.write_char('\r')
      } else if next == 't' {
        buf.write_char('\t')
      } else if next == '\\' {
        buf.write_char('\\')
      } else if next == '"' {
        buf.write_char('"')
      } else {
        buf.write_char(next)
      }
      i += 2
    } else {
      buf.write_char(ch)
      i += 1
    }
  }
  Ok(buf.to_string())
}

///|
fn unquote_single(s : String, line_no : Int32) -> Result[String, String] {
  let chars = s.to_array()
  let n = chars.length()
  if n < 2 || chars[0] != '\'' || chars[n - 1] != '\'' {
    return Err("line \{line_no}: unterminated single-quoted string")
  }
  let buf = StringBuilder()
  let mut i = 1
  while i < n - 1 {
    let ch = chars[i]
    if ch == '\'' && i + 1 < n - 1 && chars[i + 1] == '\'' {
      buf.write_char('\'')
      i += 2
    } else {
      buf.write_char(ch)
      i += 1
    }
  }
  Ok(buf.to_string())
}

///|
fn split_flow_items(inner : String) -> Array[String] {
  let items : Array[String] = []
  let chars = inner.to_array()
  let buf = StringBuilder()
  let mut depth = 0
  let mut in_single = false
  let mut in_double = false
  let mut escaped = false
  for ch in chars {
    if in_double {
      buf.write_char(ch)
      if escaped {
        escaped = false
      } else if ch == '\\' {
        escaped = true
      } else if ch == '"' {
        in_double = false
      }
    } else if in_single {
      buf.write_char(ch)
      if ch == '\'' {
        in_single = false
      }
    } else if ch == '"' {
      in_double = true
      buf.write_char(ch)
    } else if ch == '\'' {
      in_single = true
      buf.write_char(ch)
    } else if ch == '[' || ch == '{' {
      depth += 1
      buf.write_char(ch)
    } else if ch == ']' || ch == '}' {
      depth -= 1
      buf.write_char(ch)
    } else if ch == ',' && depth == 0 {
      let item = buf.to_string().trim().to_owned()
      if item != "" {
        items.push(item)
      }
      buf.reset()
    } else {
      buf.write_char(ch)
    }
  }
  let last = buf.to_string().trim().to_owned()
  if last != "" {
    items.push(last)
  }
  items
}

///|
fn find_mapping_colon(s : String) -> Int32? {
  let chars = s.to_array()
  let n = chars.length()
  let mut in_single = false
  let mut in_double = false
  let mut escaped = false
  for i in 0..<n {
    let ch = chars[i]
    if in_double {
      if escaped {
        escaped = false
      } else if ch == '\\' {
        escaped = true
      } else if ch == '"' {
        in_double = false
      }
    } else if in_single {
      if ch == '\'' {
        if i + 1 < n && chars[i + 1] == '\'' {
          ()
        } else {
          in_single = false
        }
      }
    } else if ch == '"' {
      in_double = true
    } else if ch == '\'' {
      in_single = true
    } else if ch == ':' {
      if i + 1 == n || chars[i + 1] == ' ' || chars[i + 1] == '\t' {
        return Some(i)
      }
    }
  }
  None
}

///|
fn parse_yaml_scalar(
  raw : String,
  line_no : Int32,
) -> Result[YamlValue, String] {
  let s = raw.trim().to_owned()
  if s == "" || s == "null" || s == "~" || s == "Null" || s == "NULL" {
    return Ok(Null)
  }
  if s.has_prefix("\"") {
    return match unquote_double(s, line_no) {
      Ok(v) => Ok(Scalar(v))
      Err(e) => Err(e)
    }
  }
  if s.has_prefix("'") {
    return match unquote_single(s, line_no) {
      Ok(v) => Ok(Scalar(v))
      Err(e) => Err(e)
    }
  }
  if s.has_prefix("[") && s.has_suffix("]") {
    let inner = s[1:s.length() - 1].to_owned().trim().to_owned()
    let items : Array[YamlValue] = []
    if inner != "" {
      for part in split_flow_items(inner) {
        match parse_yaml_scalar(part, line_no) {
          Ok(v) => items.push(v)
          Err(e) => return Err(e)
        }
      }
    }
    return Ok(Seq(items))
  }
  if s.has_prefix("{") && s.has_suffix("}") {
    let inner = s[1:s.length() - 1].to_owned().trim().to_owned()
    let m : Map[String, YamlValue] = Map([])
    if inner != "" {
      for part in split_flow_items(inner) {
        match find_mapping_colon(part) {
          None => return Err("line \{line_no}: expected ':' in flow mapping")
          Some(colon) => {
            let k_raw = part[0:colon].to_owned().trim().to_owned()
            let v_raw = part[colon + 1:].to_owned().trim().to_owned()
            let key = match parse_yaml_key(k_raw, line_no) {
              Ok(k) => k
              Err(e) => return Err(e)
            }
            let val = match parse_yaml_scalar(v_raw, line_no) {
              Ok(v) => v
              Err(e) => return Err(e)
            }
            m.set(key, val)
          }
        }
      }
    }
    return Ok(Map(m))
  }
  Ok(Scalar(s))
}

///|
fn parse_yaml_key(raw : String, line_no : Int32) -> Result[String, String] {
  let s = raw.trim().to_owned()
  if s.has_prefix("\"") {
    return unquote_double(s, line_no)
  }
  if s.has_prefix("'") {
    return unquote_single(s, line_no)
  }
  Ok(s)
}

///|
fn parse_yaml_block(
  lines : Array[YamlLine],
  idx : Int32,
  min_indent : Int32,
) -> Result[(YamlValue, Int32), String] {
  if idx >= lines.length() || lines[idx].indent < min_indent {
    return Ok((Null, idx))
  }
  let base_indent = lines[idx].indent
  let first = lines[idx].content
  if first == "-" || first.has_prefix("- ") {
    return parse_yaml_seq(lines, idx, base_indent)
  }
  if (first.has_prefix("[") && first.has_suffix("]")) ||
    (first.has_prefix("{") && first.has_suffix("}")) {
    return match parse_yaml_scalar(first, lines[idx].line_no) {
      Ok(v) => Ok((v, idx + 1))
      Err(e) => Err(e)
    }
  }
  if find_mapping_colon(first) is Some(_) {
    return parse_yaml_map(lines, idx, base_indent)
  }
  match parse_yaml_scalar(first, lines[idx].line_no) {
    Ok(v) => Ok((v, idx + 1))
    Err(e) => Err(e)
  }
}

///|
fn parse_yaml_seq(
  lines : Array[YamlLine],
  start : Int32,
  base_indent : Int32,
) -> Result[(YamlValue, Int32), String] {
  let items : Array[YamlValue] = []
  let mut idx = start
  while idx < lines.length() {
    let line = lines[idx]
    if line.indent < base_indent {
      break
    }
    if line.indent > base_indent {
      return Err("line \{line.line_no}: unexpected indentation in sequence")
    }
    if !(line.content == "-" || line.content.has_prefix("- ")) {
      break
    }
    let rest = if line.content == "-" {
      ""
    } else {
      line.content[2:].to_owned().trim().to_owned()
    }
    if rest == "" {
      if idx + 1 < lines.length() && lines[idx + 1].indent > base_indent {
        match parse_yaml_block(lines, idx + 1, base_indent + 1) {
          Ok((v, next_idx)) => {
            items.push(v)
            idx = next_idx
          }
          Err(e) => return Err(e)
        }
      } else {
        items.push(Null)
        idx += 1
      }
    } else {
      match parse_yaml_scalar(rest, line.line_no) {
        Ok(v) => {
          items.push(v)
          idx += 1
        }
        Err(e) => return Err(e)
      }
    }
  }
  Ok((Seq(items), idx))
}

///|
fn parse_yaml_map(
  lines : Array[YamlLine],
  start : Int32,
  base_indent : Int32,
) -> Result[(YamlValue, Int32), String] {
  let out : Map[String, YamlValue] = Map([])
  let mut idx = start
  while idx < lines.length() {
    let line = lines[idx]
    if line.indent < base_indent {
      break
    }
    if line.indent > base_indent {
      return Err("line \{line.line_no}: unexpected indentation in mapping")
    }
    if line.content == "-" || line.content.has_prefix("- ") {
      break
    }
    let colon = match find_mapping_colon(line.content) {
      Some(pos) => pos
      None => return Err("line \{line.line_no}: expected ':' in mapping")
    }
    let key_raw = line.content[0:colon].to_owned()
    let val_raw = line.content[colon + 1:].to_owned().trim().to_owned()
    let key = match parse_yaml_key(key_raw, line.line_no) {
      Ok(k) => k
      Err(e) => return Err(e)
    }
    if val_raw != "" {
      match parse_yaml_scalar(val_raw, line.line_no) {
        Ok(v) => {
          out.set(key, v)
          idx += 1
        }
        Err(e) => return Err(e)
      }
    } else if idx + 1 < lines.length() && lines[idx + 1].indent > base_indent {
      match parse_yaml_block(lines, idx + 1, base_indent + 1) {
        Ok((v, next_idx)) => {
          out.set(key, v)
          idx = next_idx
        }
        Err(e) => return Err(e)
      }
    } else {
      out.set(key, Null)
      idx += 1
    }
  }
  Ok((Map(out), idx))
}

///|
fn parse_yaml_text(text : String) -> Result[Map[String, YamlValue], String] {
  let lines = match tokenize_yaml_lines(text) {
    Ok(l) => l
    Err(e) => return Err(e)
  }
  if lines.length() == 0 {
    return Ok(Map([]))
  }
  match parse_yaml_block(lines, 0, 0) {
    Ok((Map(m), _)) => Ok(m)
    Ok((Null, _)) => Ok(Map([]))
    Ok(_) => Err("top-level YAML document must be a mapping")
    Err(e) => Err(e)
  }
}

///|
fn yaml_as_map(val : YamlValue?) -> Map[String, YamlValue] {
  match val {
    Some(Map(m)) => m
    _ => Map([])
  }
}

///|
fn yaml_as_string(val : YamlValue?) -> String {
  match val {
    Some(Scalar(s)) => s
    _ => ""
  }
}

///|
fn yaml_as_string_list(val : YamlValue?) -> Array[String] {
  match val {
    Some(Seq(items)) => {
      let out : Array[String] = []
      for item in items {
        match item {
          Scalar(s) => out.push(s)
          _ => ()
        }
      }
      out
    }
    _ => []
  }
}

///|
fn yaml_as_float(val : YamlValue?) -> Double? {
  match val {
    Some(Scalar(s)) => parse_double_opt(Some(s))
    _ => None
  }
}

///|
fn find_controller(
  data : Map[String, YamlValue],
) -> (String?, Map[String, YamlValue]) {
  let cm = yaml_as_map(data.get("controller_manager"))
  let manager = yaml_as_map(cm.get("ros__parameters"))
  for name, entry in manager {
    match entry {
      Map(m) => {
        let type_name = yaml_as_string(m.get("type"))
        if type_name.contains("JointTrajectoryController") {
          let ctrl = yaml_as_map(data.get(name))
          return (Some(name), yaml_as_map(ctrl.get("ros__parameters")))
        }
      }
      _ => ()
    }
  }
  (None, Map([]))
}

///|
fn csv_rows(text : String) -> Array[Array[String]] {
  let rows : Array[Array[String]] = []
  let fields : Array[String] = []
  let field = StringBuilder()
  let mut quoted = false
  let chars = text.to_array()
  let n = chars.length()
  let mut i = 0
  while i < n {
    let ch = chars[i]
    if quoted {
      if ch == '"' {
        if i + 1 < n && chars[i + 1] == '"' {
          field.write_char('"')
          i += 1
        } else {
          quoted = false
        }
      } else {
        field.write_char(ch)
      }
    } else if ch == '"' && field.is_empty() {
      quoted = true
    } else if ch == ',' {
      fields.push(field.to_string())
      field.reset()
    } else if ch == '\n' {
      fields.push(field.to_string())
      if fields.length() > 1 || fields[0] != "" {
        rows.push([..fields])
      }
      fields.clear()
      field.reset()
    } else if ch != '\r' {
      field.write_char(ch)
    }
    i += 1
  }
  if !field.is_empty() || fields.length() > 0 {
    fields.push(field.to_string())
    if fields.length() > 1 || fields[0] != "" {
      rows.push([..fields])
    }
  }
  rows
}

///|
fn parse_pins_csv(text : String) -> Map[String, Map[String, String]] {
  let rows = csv_rows(text)
  let out : Map[String, Map[String, String]] = Map([])
  if rows.length() == 0 {
    return out
  }
  let header = rows[0]
  for r in 1..<rows.length() {
    let row = rows[r]
    let record : Map[String, String] = Map([])
    for i, name in header {
      record.set(name, if i < row.length() { row[i] } else { "" })
    }
    let joint = record.get("joint").unwrap_or("")
    out.set(joint, record)
  }
  out
}

///|
fn format_string_list(items : Array[String]) -> String {
  let quoted = items.map(fn(s) { "'\{s}'" })
  "[" + quoted.join(", ") + "]"
}

///|
fn sorted_keys_str(m : Map[String, Map[String, YamlValue]]) -> Array[String] {
  let keys : Array[String] = []
  for k, _ in m {
    keys.push(k)
  }
  keys.sort()
  keys
}

///|
fn sorted_keys_csv(m : Map[String, Map[String, String]]) -> Array[String] {
  let keys : Array[String] = []
  for k, _ in m {
    keys.push(k)
  }
  keys.sort()
  keys
}

///|
fn sorted_keys_yaml(m : Map[String, YamlValue]) -> Array[String] {
  let keys : Array[String] = []
  for k, _ in m {
    keys.push(k)
  }
  keys.sort()
  keys
}

///|
fn is_close_rel(a : Double, b : Double, rel_tol : Double) -> Bool {
  let diff = (a - b).abs()
  let max_ab = if a.abs() > b.abs() { a.abs() } else { b.abs() }
  diff <= rel_tol * max_ab
}

///|
struct ControlOutcome {
  checks : Array[Check]
  none_declared : Bool
  ok : Bool
}

///|
fn validate_control_texts(
  yaml_text : String,
  urdf_text : String,
  urdf_label : String,
  pins_text : String?,
) -> ControlOutcome {
  let checks : Array[Check] = []
  let urdf_check = Check::new("urdf")
  let joints = match parse_urdf_text(urdf_text) {
    Ok(j) => j
    Err(err) => {
      urdf_check.fail(err)
      Map([])
    }
  }
  if joints.length() == 0 {
    urdf_check.fail("no joints found in \{urdf_label}")
  }
  checks.push(urdf_check)

  let yaml_check = Check::new("yaml")
  let data = match parse_yaml_text(yaml_text) {
    Ok(d) => d
    Err(err) => {
      yaml_check.fail(err)
      Map([])
    }
  }
  let (controller_name, controller_params) = find_controller(data)
  let hw_root = yaml_as_map(data.get("moonbit_robot_hardware"))
  let hardware = yaml_as_map(hw_root.get("ros__parameters"))
  if controller_name is None {
    yaml_check.fail("no JointTrajectoryController in controller_manager")
  }
  checks.push(yaml_check)

  let controller_joints = yaml_as_string_list(controller_params.get("joints"))
  let hardware_joints = yaml_as_string_list(hardware.get("joints"))
  let bindings : Map[String, Map[String, YamlValue]] = Map([])
  for name, entry in hardware {
    if name != "joints" && name != "sensors" {
      match entry {
        Map(m) => bindings.set(name, m)
        _ => ()
      }
    }
  }

  if controller_joints.length() == 0 && bindings.length() == 0 {
    let all_ok = urdf_check.ok && yaml_check.ok
    return { checks, none_declared: all_ok, ok: all_ok, }
  }

  let commandable : Map[String, Bool] = Map([])
  for name, info in joints {
    if is_commandable(info.joint_type) && !info.mimic {
      commandable.set(name, true)
    }
  }
  let ctrl_set : Map[String, Bool] = Map([])
  for j in controller_joints {
    ctrl_set.set(j, true)
  }

  let mapping = Check::new("joints")
  let missing_controller : Array[String] = []
  let missing_hardware : Array[String] = []
  for name, _ in commandable {
    if !ctrl_set.contains(name) {
      missing_controller.push(name)
    }
    if !bindings.contains(name) {
      missing_hardware.push(name)
    }
  }
  missing_controller.sort()
  missing_hardware.sort()
  let extra_controller : Array[String] = []
  for name, _ in ctrl_set {
    if !commandable.contains(name) {
      extra_controller.push(name)
    }
  }
  extra_controller.sort()
  let extra_hardware : Array[String] = []
  for name, _ in bindings {
    if !commandable.contains(name) {
      extra_hardware.push(name)
    }
  }
  extra_hardware.sort()

  if missing_controller.length() > 0 {
    mapping.fail("controller missing \{format_string_list(missing_controller)}")
  }
  if missing_hardware.length() > 0 {
    mapping.fail("hardware missing \{format_string_list(missing_hardware)}")
  }
  if extra_controller.length() > 0 {
    mapping.fail(
      "controller has non-commandable \{format_string_list(extra_controller)}",
    )
  }
  if extra_hardware.length() > 0 {
    mapping.fail(
      "hardware has non-commandable \{format_string_list(extra_hardware)}",
    )
  }
  let sorted_hw_joints = [..hardware_joints]
  sorted_hw_joints.sort()
  let sorted_binding_names = sorted_keys_str(bindings)
  if sorted_hw_joints != sorted_binding_names {
    mapping.fail("hardware joints list does not match the bindings")
  }
  checks.push(mapping)

  let fields = Check::new("bindings")
  for name in sorted_binding_names {
    let entry = bindings.get(name).unwrap()
    if yaml_as_string(entry.get("actuator")) == "" {
      fields.fail("\{name}: no actuator")
    }
    if yaml_as_string(entry.get("channel")) == "" {
      fields.fail("\{name}: no channel")
    }
    let direction = match entry.get("direction") {
      Some(Scalar(s)) => s
      _ => "normal"
    }
    if direction != "normal" && direction != "inverted" {
      fields.fail("\{name}: direction '\{direction}'")
    }
    let raw_gear = yaml_as_string(entry.get("gear_ratio"))
    let gear = yaml_as_float(entry.get("gear_ratio"))
    match gear {
      None => fields.fail("\{name}: gear_ratio '\{raw_gear}'")
      Some(g) =>
        if g <= 0.0 {
          fields.fail("\{name}: gear_ratio '\{raw_gear}'")
        }
    }
    let lower = yaml_as_float(entry.get("soft_lower"))
    let upper = yaml_as_float(entry.get("soft_upper"))
    match (lower, upper) {
      (Some(lo), Some(hi)) =>
        if lo > hi {
          fields.fail("\{name}: soft_lower > soft_upper")
        }
      _ => ()
    }
  }
  checks.push(fields)

  let limits = Check::new("limits")
  for name in sorted_binding_names {
    let info = match joints.get(name) {
      Some(i) => i
      None => continue
    }
    let entry = bindings.get(name).unwrap()
    let lower = yaml_as_float(entry.get("soft_lower"))
    let upper = yaml_as_float(entry.get("soft_upper"))
    match (lower, info.lower) {
      (Some(lo), Some(urdf_lo)) =>
        if lo < urdf_lo - 1.0e-6 {
          limits.fail("\{name}: soft_lower \{lo} below URDF \{urdf_lo}")
        }
      _ => ()
    }
    match (upper, info.upper) {
      (Some(hi), Some(urdf_hi)) =>
        if hi > urdf_hi + 1.0e-6 {
          limits.fail("\{name}: soft_upper \{hi} above URDF \{urdf_hi}")
        }
      _ => ()
    }
  }
  checks.push(limits)

  let sensor_check = Check::new("sensors")
  match hardware.get("sensors") {
    None | Some(Null) => ()
    Some(Map(sensors)) =>
      for name in sorted_keys_yaml(sensors) {
        match sensors.get(name) {
          Some(Map(entry)) => {
            if yaml_as_string(entry.get("model")) == "" {
              sensor_check.fail("\{name}: no model")
            }
            if yaml_as_string(entry.get("interface")) == "" {
              sensor_check.fail("\{name}: no interface")
            }
            match yaml_as_float(entry.get("voltage_v")) {
              None => sensor_check.fail("\{name}: invalid voltage")
              Some(v) =>
                if v <= 0.0 {
                  sensor_check.fail("\{name}: invalid voltage")
                }
            }
          }
          _ => sensor_check.fail("\{name}: not a mapping")
        }
      }
    _ => sensor_check.fail("sensors is not a mapping")
  }
  checks.push(sensor_check)

  match pins_text {
    None => ()
    Some(csv_body) => {
      let pins_check = Check::new("pin map")
      let rows = parse_pins_csv(csv_body)
      let sorted_row_names = sorted_keys_csv(rows)
      if sorted_row_names != sorted_binding_names {
        pins_check.fail("pin-map joints do not match the YAML bindings")
      }
      for name in sorted_binding_names {
        let row = match rows.get(name) {
          Some(r) => r
          None => continue
        }
        let entry = bindings.get(name).unwrap()
        if row.get("channel").unwrap_or("") !=
          yaml_as_string(entry.get("channel")) {
          pins_check.fail("\{name}: channel differs from the YAML")
        }
        if row.get("mcu_pins").unwrap_or("") !=
          yaml_as_string(entry.get("mcu_pins")) {
          pins_check.fail("\{name}: pins differ from the YAML")
        }
        let row_dir = match row.get("direction") {
          Some(d) => if d == "" { "normal" } else { d }
          None => "normal"
        }
        let yaml_dir = match entry.get("direction") {
          Some(Scalar(d)) => d
          _ => "normal"
        }
        if row_dir != yaml_dir {
          pins_check.fail("\{name}: direction differs from the YAML")
        }
        let pin_gear = parse_double_opt(row.get("gear_ratio"))
        let yaml_gear = yaml_as_float(entry.get("gear_ratio"))
        match (pin_gear, yaml_gear) {
          (Some(pg), Some(yg)) =>
            if !is_close_rel(pg, yg, 1.0e-6) {
              pins_check.fail("\{name}: gear ratio differs from the YAML")
            }
          _ => pins_check.fail("\{name}: gear ratio differs from the YAML")
        }
      }
      checks.push(pins_check)
    }
  }

  let mut all_ok = true
  for check in checks {
    if !check.ok {
      all_ok = false
    }
  }
  { checks, none_declared: false, ok: all_ok, }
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
  let mut control_path = ""
  let mut urdf_path = ""
  let mut pins_path : String? = None
  let mut i = 1
  while i < args.length() {
    let arg = args[i]
    if arg == "-h" || arg == "--help" {
      usage()
      return
    } else if arg == "--pins" {
      if i + 1 >= args.length() {
        eprintln("error: --pins requires a file path")
        @env.exit(2)
        return
      }
      pins_path = Some(args[i + 1])
      i += 2
      continue
    } else if arg.has_prefix("--pins=") {
      pins_path = Some(arg[7:].to_owned())
    } else if arg.has_prefix("-") {
      eprintln("error: unknown option '\{arg}'")
      @env.exit(2)
      return
    } else if control_path == "" {
      control_path = arg
    } else if urdf_path == "" {
      urdf_path = arg
    } else {
      eprintln("error: unexpected argument '\{arg}'")
      @env.exit(2)
      return
    }
    i += 1
  }
  if control_path == "" || urdf_path == "" {
    usage()
    @env.exit(2)
    return
  }

  let urdf_text = @fs.read_file(urdf_path).text() catch {
    err => {
      let c = Check::new("urdf")
      c.fail(err.to_string())
      println(c.format())
      @env.exit(1)
      return
    }
  }
  let yaml_text = @fs.read_file(control_path).text() catch {
    err => {
      let c = Check::new("yaml")
      c.fail(err.to_string())
      println(c.format())
      @env.exit(1)
      return
    }
  }
  let pins_text : String? = match pins_path {
    None => None
    Some(path) => {
      let body = @fs.read_file(path).text() catch {
        err => {
          let c = Check::new("pin map")
          c.fail(err.to_string())
          println(c.format())
          @env.exit(1)
          return
        }
      }
      Some(body)
    }
  }

  let outcome = validate_control_texts(
    yaml_text, urdf_text, urdf_path, pins_text,
  )
  for check in outcome.checks {
    println(check.format())
  }
  if outcome.none_declared {
    println("  [PASS] bindings: none declared (no control map)")
  }
  if !outcome.ok {
    @env.exit(1)
  }
}
