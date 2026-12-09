///|
/// Interactive parameter customizer for a gmlewis/cad example.
///
/// Serves a local web page with sliders built from the example's own `--help`
/// output. Moving a slider re-runs:
///   ./run-example.sh <example> --headless --release --package <dir>
/// and refreshes the 3D preview plus mass, CoM, torque-margin, and BOM metrics
/// read from the package's `inspect.json`.
///
/// Usage:
///   moon run scripts/customize -- <example> [--port PORT] [--no-build]
///       [--params-json] [--build-once] [--set NAME=VALUE]... [--no-open]

///|
let build_root : String = "/tmp/cad-customize"

///|
suberror CustomizeError {
  CustomizeError(String)
}

///|
enum ParamKind {
  Number(Double, Double, Double, Double, Bool) // default, min, max, step, integer
  Enum(String, Array[String]) // default, options
}

///|
struct Param {
  name : String
  help : String
  kind : ParamKind
}

///|
enum ParamValue {
  Num(Double)
  Str(String)
}

///|
fn is_skip_flag(name : String) -> Bool {
  match name {
    "help"
    | "out"
    | "assembly"
    | "assembly-instanced"
    | "eval"
    | "gltf"
    | "bpy"
    | "blender"
    | "blend"
    | "urdf"
    | "bundle"
    | "bom"
    | "plan"
    | "report"
    | "control"
    | "pins"
    | "package"
    | "posed-parts"
    | "print-parts"
    | "detail"
    | "threads"
    | "bedSize"
    | "validate"
    | "validate-meshes"
    | "check"
    | "analyze"
    | "collisions"
    | "inspect-json"
    | "explode" => true
    _ => false
  }
}

///|
fn is_ascii_digit(ch : Char) -> Bool {
  ch >= '0' && ch <= '9'
}

///|
fn is_ascii_alpha(ch : Char) -> Bool {
  (ch >= 'A' && ch <= 'Z') || (ch >= 'a' && ch <= 'z')
}

///|
fn is_word_char(ch : Char) -> Bool {
  is_ascii_alpha(ch) || is_ascii_digit(ch) || ch == '_'
}

///|
fn is_flag_char(ch : Char) -> Bool {
  is_ascii_alpha(ch) || is_ascii_digit(ch) || ch == '-'
}

///|
fn is_ident_char(ch : Char) -> Bool {
  is_ascii_alpha(ch) || is_ascii_digit(ch) || ch == '_' || ch == '-'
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
/// Parse a single `--help` option line matching:
/// `^\s{2,}(?:-(\w),\s*)?--([A-Za-z0-9-]+)(?:\s+<([^>]+)>)?\s{2,}(.+?)\s*$`
fn match_option_line(line : String) -> (String, String?, String)? {
  let chars = line.to_array()
  let n = chars.length()
  let mut i = 0
  while i < n && (chars[i] == ' ' || chars[i] == '\t') {
    i += 1
  }
  if i < 2 {
    return None
  }
  // Optional -x,
  if i + 2 < n &&
    chars[i] == '-' &&
    is_word_char(chars[i + 1]) &&
    chars[i + 2] == ',' {
    i += 3
    while i < n && (chars[i] == ' ' || chars[i] == '\t') {
      i += 1
    }
  }
  // Must have --
  if i + 2 >= n || chars[i] != '-' || chars[i + 1] != '-' {
    return None
  }
  i += 2
  let name_start = i
  while i < n && is_flag_char(chars[i]) {
    i += 1
  }
  if i == name_start {
    return None
  }
  let name = line[name_start:i].to_owned()
  // Optional \s+<metavar>
  let mut metavar : String? = None
  let save = i
  let mut ws_before_meta = 0
  while i < n && (chars[i] == ' ' || chars[i] == '\t') {
    i += 1
    ws_before_meta += 1
  }
  if ws_before_meta >= 1 && i < n && chars[i] == '<' {
    i += 1
    let meta_start = i
    while i < n && chars[i] != '>' {
      i += 1
    }
    if i > meta_start && i < n && chars[i] == '>' {
      metavar = Some(line[meta_start:i].to_owned())
      i += 1
    } else {
      i = save
    }
  } else {
    i = save
  }
  // Require at least 2 whitespace chars before help text
  let mut ws_before_help = 0
  while i < n && (chars[i] == ' ' || chars[i] == '\t') {
    i += 1
    ws_before_help += 1
  }
  if ws_before_help < 2 || i >= n {
    return None
  }
  let help_text = line[i:].trim().to_owned()
  if help_text == "" {
    return None
  }
  Some((name, metavar, help_text))
}

///|
/// Extract `[default: ...]` from help text and return `(default_text?, cleaned_help)`.
fn extract_default(help_text : String) -> (String?, String) {
  let marker = "[default:"
  match help_text.find(marker) {
    None => (None, help_text.trim().to_owned())
    Some(start) => {
      let after = start + marker.length()
      let rest = help_text[after:].to_owned()
      match rest.find("]") {
        None => (None, help_text.trim().to_owned())
        Some(rel_end) => {
          let def_val = rest[:rel_end].trim().to_owned()
          let before_str = help_text[:start].to_owned()
          let after_str = rest[rel_end + 1:].to_owned()
          let cleaned = (before_str + after_str).trim().to_owned()
          (Some(def_val), cleaned)
        }
      }
    }
  }
}

///|
fn is_integer_name(name : String) -> Bool {
  if name == "stages" || name == "segments" || name == "segs" {
    return true
  }
  if name.has_suffix("Teeth") || name.has_suffix("Count") {
    return true
  }
  if name.has_prefix("num") && name.length() >= 4 {
    let chars = name.to_array()
    return chars[3] >= 'A' && chars[3] <= 'Z'
  }
  false
}

///|
fn parse_number_at(chars : Array[Char], start : Int32) -> (Double, Int32)? {
  let n = chars.length()
  let mut i = start
  if i >= n {
    return None
  }
  if chars[i] == '-' {
    i += 1
  }
  let d_start = i
  while i < n && is_ascii_digit(chars[i]) {
    i += 1
  }
  if i == d_start {
    return None
  }
  if i + 1 < n && chars[i] == '.' && is_ascii_digit(chars[i + 1]) {
    i += 1
    while i < n && is_ascii_digit(chars[i]) {
      i += 1
    }
  }
  let buf = StringBuilder()
  for k in start..<i {
    buf.write_char(chars[k])
  }
  let val = @string.parse_double(buf.to_string()) catch { _ => return None }
  Some((val, i))
}

///|
/// Search for `\(\s*(-?\d+(?:\.\d+)?)\s*\.\.\s*(-?\d+(?:\.\d+)?)` in text.
fn find_range_hint(text : String) -> (Double, Double)? {
  let chars = text.to_array()
  let n = chars.length()
  for idx in 0..<n {
    if chars[idx] != '(' {
      continue
    }
    let mut i = idx + 1
    while i < n && chars[i] == ' ' {
      i += 1
    }
    match parse_number_at(chars, i) {
      None => continue
      Some((lo, next_i)) => {
        let mut j = next_i
        while j < n && chars[j] == ' ' {
          j += 1
        }
        if j + 1 < n && chars[j] == '.' && chars[j + 1] == '.' {
          j += 2
          while j < n && chars[j] == ' ' {
            j += 1
          }
          match parse_number_at(chars, j) {
            Some((hi, _)) => return Some((lo, hi))
            None => ()
          }
        }
      }
    }
  }
  None
}

///|
/// Search for `=\s*(\d+(?:\.\d+)?)\s*\*` in text.
fn find_reference_hint(text : String) -> Double? {
  let chars = text.to_array()
  let n = chars.length()
  for idx in 0..<n {
    if chars[idx] != '=' {
      continue
    }
    let mut i = idx + 1
    while i < n && chars[i] == ' ' {
      i += 1
    }
    if i < n && is_ascii_digit(chars[i]) {
      match parse_number_at(chars, i) {
        Some((val, next_i)) => {
          let mut j = next_i
          while j < n && chars[j] == ' ' {
            j += 1
          }
          if j < n && chars[j] == '*' {
            return Some(val)
          }
        }
        None => ()
      }
    }
  }
  None
}

///|
fn find_all_numbers(text : String) -> Array[Double] {
  let chars = text.to_array()
  let n = chars.length()
  let out : Array[Double] = []
  let mut i = 0
  while i < n {
    match parse_number_at(chars, i) {
      Some((val, next_i)) => {
        out.push(val)
        i = next_i
      }
      None => i += 1
    }
  }
  out
}

///|
fn numeric_range(
  name : String,
  default : Double,
  integer : Bool,
  help_text : String,
) -> (Double, Double, Double) {
  let (low, high) = if name == "scale" {
    (0.65, 2.0)
  } else if name == "tolerance" {
    (0.02, 0.5)
  } else {
    match find_range_hint(help_text) {
      Some((lo, hi)) => (lo, hi)
      None =>
        if name.to_lower().has_suffix("deg") {
          (0.0, 360.0)
        } else {
          let hi = match find_reference_hint(help_text) {
            Some(r) if default == 0.0 => r * 2.5
            _ =>
              if default > 0.0 {
                if default > 1.0 {
                  default * 2.0
                } else {
                  let d4 = default * 4.0
                  if d4 > 1.0 {
                    d4
                  } else {
                    1.0
                  }
                }
              } else {
                let nums = find_all_numbers(help_text)
                if nums.is_empty() {
                  1.0
                } else {
                  let mut mx = nums[0]
                  for v in nums {
                    if v > mx {
                      mx = v
                    }
                  }
                  mx * 2.5
                }
              }
          }
          (0.0, hi)
        }
    }
  }
  if integer {
    return (low.floor(), high.ceil(), 1.0)
  }
  let span = high - low
  let mut step = if span >= 100.0 {
    1.0
  } else if span >= 10.0 {
    0.5
  } else if span >= 2.0 {
    0.05
  } else {
    0.001
  }
  if name == "scale" {
    step = 0.01
  }
  (low, high, step)
}

///|
fn is_valid_enum_token(token : String) -> Bool {
  if token == "" {
    return false
  }
  let chars = token.to_array()
  if !is_ascii_alpha(chars[0]) {
    return false
  }
  for i in 1..<chars.length() {
    if !is_ident_char(chars[i]) {
      return false
    }
  }
  true
}

///|
fn split_enum_parts(tail : String) -> Array[String] {
  let comma_parts : Array[String] = []
  for p in tail.split(",") {
    let s = p.trim().to_owned()
    if s != "" {
      let stripped = if s.has_prefix("or ") {
        s[3:].trim().to_owned()
      } else {
        s
      }
      if stripped != "" {
        comma_parts.push(stripped)
      }
    }
  }
  let out : Array[String] = []
  for part in comma_parts {
    for sub in part.split(" or ") {
      let s = sub.trim().to_owned()
      if s != "" {
        out.push(s)
      }
    }
  }
  out
}

///|
fn enum_options(help_text : String) -> Array[String] {
  let after_colon = match help_text.find(":") {
    Some(idx) => help_text[idx + 1:].to_owned()
    None => help_text
  }
  let tail = match after_colon.find(";") {
    Some(idx) => after_colon[:idx].to_owned()
    None => after_colon
  }
  let parts = split_enum_parts(tail)
  let options : Array[String] = []
  for part in parts {
    let no_def = part.replace_all(old="(default)", new="")
    let before_paren = match no_def.find(" (") {
      Some(idx) => no_def[:idx].to_owned()
      None => no_def
    }
    let mut token = before_paren.trim().to_owned()
    while token.has_suffix(".") {
      token = token[:token.length() - 1].to_owned()
    }
    if !is_valid_enum_token(token) {
      return []
    }
    options.push(token)
  }
  if options.length() >= 2 {
    options
  } else {
    []
  }
}

///|
fn parse_help(text : String) -> Array[Param] {
  let params : Array[Param] = []
  for line in split_lines(text) {
    match match_option_line(line) {
      None => continue
      Some((name, metavar, help_text)) => {
        if is_skip_flag(name) {
          continue
        }
        let (default_text, help_clean) = extract_default(help_text)
        let number : Double? = match default_text {
          Some(dt) => Some(@string.parse_double(dt)) catch { _ => None }
          None => None
        }
        match (number, metavar) {
          (Some(num), Some(_)) => {
            if num <= -900.0 {
              continue
            }
            let integer = is_integer_name(name)
            let (low, high, step) = numeric_range(
              name, num, integer, help_clean,
            )
            params.push({
              name,
              help: help_clean,
              kind: Number(num, low, high, step, integer),
            })
          }
          _ => {
            let options = enum_options(help_clean)
            if !options.is_empty() {
              let def_val = match default_text {
                Some(dt) => dt
                None => options[0]
              }
              params.push({
                name,
                help: help_clean,
                kind: Enum(def_val, options),
              })
            }
          }
        }
      }
    }
  }
  params
}

///|
fn param_to_json(p : Param) -> Json {
  match p.kind {
    Number(def_val, lo, hi, step, integer) =>
      Json::object({
        "name": Json::string(p.name),
        "help": Json::string(p.help),
        "kind": Json::string("number"),
        "default": Json::number(def_val),
        "min": Json::number(lo),
        "max": Json::number(hi),
        "step": Json::number(step),
        "integer": Json::boolean(integer),
      })
    Enum(def_val, options) =>
      Json::object({
        "name": Json::string(p.name),
        "help": Json::string(p.help),
        "kind": Json::string("enum"),
        "default": Json::string(def_val),
        "options": Json::array(options.map(fn(o) { Json::string(o) })),
      })
  }
}

///|
fn params_to_json(params : Array[Param]) -> Json {
  Json::array(params.map(param_to_json))
}

///|
fn format_number(value : Double) -> String {
  if !value.is_nan() && !value.is_inf() && value.floor() == value {
    return value.to_int64().to_string()
  }
  value.to_string()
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
fn is_all_digits(s : String) -> Bool {
  if s == "" {
    return false
  }
  for ch in s {
    if !is_ascii_digit(ch) {
      return false
    }
  }
  true
}

///|
async fn discover_example(
  root : String,
  argument : String,
) -> (String, String) raise CustomizeError {
  let examples_dir = path_join(root, "examples")
  if is_all_digits(argument) {
    let n = @string.parse_int(argument) catch {
      _ => raise CustomizeError("invalid example number: \{argument}")
    }
    let padded = if n < 10 { "0" + n.to_string() } else { n.to_string() }
    let entries = @fs.readdir(examples_dir, sort=true) catch {
      err => raise CustomizeError("cannot read \{examples_dir}: \{err}")
    }
    let dash_matches : Array[String] = []
    let under_matches : Array[String] = []
    for name in entries {
      if name.has_prefix(padded + "-") {
        dash_matches.push(name)
      } else if name.has_prefix(padded + "_") {
        under_matches.push(name)
      }
    }
    if !dash_matches.is_empty() {
      let name = dash_matches[0]
      return (path_join(examples_dir, name), name)
    }
    if !under_matches.is_empty() {
      let name = under_matches[0]
      return (path_join(examples_dir, name), name)
    }
    raise CustomizeError("no example numbered \{padded}")
  }
  let candidate = path_join(examples_dir, argument)
  let is_dir = (@fs.kind(candidate) catch { _ => @fs.FileKind::Unknown }) ==
    @fs.FileKind::Directory
  if is_dir {
    return (candidate, argument)
  }
  raise CustomizeError("example not found: \{argument}")
}

///|
async fn example_help(
  root : String,
  example_name : String,
) -> String raise CustomizeError {
  let run_example = path_join(root, "run-example.sh")
  let (code, stdout_data, stderr_data) = @process.collect_output(
    run_example,
    [example_name, "--", "--help"],
    cwd=root,
  ) catch {
    err => raise CustomizeError("could not run \{run_example}: \{err}")
  }
  if code != 0 {
    let err_text = stderr_data.text() catch { _ => "" }
    raise CustomizeError(
      "could not read --help for \{example_name}:\n\{err_text.trim()}",
    )
  }
  stdout_data.text() catch {
    err => raise CustomizeError("cannot decode --help output: \{err}")
  }
}

///|
fn build_command(
  run_example : String,
  example_name : String,
  params : Array[Param],
  values : Map[String, ParamValue],
  build_dir : String,
) -> Array[String] raise CustomizeError {
  let command : Array[String] = [
    run_example, example_name, "--headless", "--release", "--package", build_dir,
  ]
  for param in params {
    match param.kind {
      Number(def_val, lo, hi, _step, integer) => {
        let number = match values.get(param.name) {
          Some(Num(v)) => v
          Some(Str(s)) =>
            @string.parse_double(s) catch {
              _ =>
                raise CustomizeError(
                  "--\{param.name}=\{s} is not a valid number",
                )
            }
          None => def_val
        }
        if number < lo || number > hi {
          raise CustomizeError(
            "--\{param.name}=\{format_number(number)} is outside [\{format_number(lo)}, \{format_number(hi)}]",
          )
        }
        let val_str = if integer {
          number.round().to_int64().to_string()
        } else {
          format_number(number)
        }
        command.push("--" + param.name)
        command.push(val_str)
      }
      Enum(def_val, options) => {
        let val_str = match values.get(param.name) {
          Some(Str(s)) => s
          Some(Num(v)) => format_number(v)
          None => def_val
        }
        if !options.contains(val_str) {
          let opts = options.join(", ")
          raise CustomizeError("--\{param.name} must be one of [\{opts}]")
        }
        command.push("--" + param.name)
        command.push(val_str)
      }
    }
  }
  command
}

///|
async fn read_metrics(build_dir : String) -> Json noraise {
  let path = path_join(build_dir, "inspect.json")
  let is_file = (@fs.kind(path) catch { _ => @fs.FileKind::Unknown }) ==
    @fs.FileKind::Regular
  if !is_file {
    return Json::object(Map([]))
  }
  let text = @fs.read_file(path).text() catch {
    _ => return Json::object(Map([]))
  }
  @json.parse(text) catch {
    _ => Json::object(Map([]))
  }
}

///|
async fn run_build(
  root : String,
  example_name : String,
  params : Array[Param],
  values : Map[String, ParamValue],
) -> (Bool, Json) noraise {
  let build_dir = path_join(build_root, example_name)
  @fs.mkdir(build_dir, permission=0o755, recursive=true, allow_exist=true) catch {
    _ => ()
  }
  let run_example = path_join(root, "run-example.sh")
  let command = build_command(
    run_example, example_name, params, values, build_dir,
  ) catch {
    CustomizeError(msg) =>
      return (
        false,
        Json::object({ "ok": Json::boolean(false), "error": Json::string(msg) }),
      )
  }
  let cmd_args : Array[String] = []
  for i in 1..<command.length() {
    cmd_args.push(command[i])
  }
  let started = @async.now()
  let (code, stdout_data, stderr_data) = @process.collect_output(
    command[0],
    cmd_args,
    cwd=root,
  ) catch {
    err =>
      return (
        false,
        Json::object({
          "ok": Json::boolean(false),
          "error": Json::string(err.to_string()),
        }),
      )
  }
  let elapsed_ms = @async.now() - started
  let elapsed_s = (elapsed_ms.to_double() / 100.0).round() / 10.0
  if code != 0 {
    let err_text = stderr_data.text() catch { _ => "" }
    let out_text = stdout_data.text() catch { _ => "" }
    let raw = if err_text.trim() != "" { err_text } else { out_text }
    let all_lines = split_lines(raw.trim().to_owned())
    let start = if all_lines.length() > 12 {
      all_lines.length() - 12
    } else {
      0
    }
    let tail : Array[String] = []
    for i in start..<all_lines.length() {
      tail.push(all_lines[i])
    }
    let detail = tail.join("\n")
    let err_msg = if detail == "" { "build failed" } else { detail }
    return (
      false,
      Json::object({
        "ok": Json::boolean(false),
        "error": Json::string(err_msg),
        "command": Json::array(command.map(fn(s) { Json::string(s) })),
      }),
    )
  }
  let metrics = read_metrics(build_dir)
  let ts = @async.now()
  (
    true,
    Json::object({
      "ok": Json::boolean(true),
      "elapsed_s": Json::number(elapsed_s),
      "metrics": metrics,
      "view": Json::string("/artifacts/preview.html?v=\{ts}"),
    }),
  )
}

///|
fn esc_text(text : String) -> String {
  text
  .replace_all(old="&", new="&amp;")
  .replace_all(old="<", new="&lt;")
  .replace_all(old=">", new="&gt;")
  .replace_all(old="\"", new="&quot;")
}

///|
fn control_html(param : Param) -> String {
  let name = param.name
  let help_html = "<div class=\"help\">\{esc_text(param.help)}</div>"
  match param.kind {
    Enum(def_val, options) => {
      let label = "<span class=\"name\">--\{name}</span><span data-out=\"\{name}\">\{esc_text(def_val)}</span>"
      let buf = StringBuilder()
      for opt in options {
        let sel = if opt == def_val { " selected" } else { "" }
        buf.write_string("<option value=\"\{opt}\"\{sel}>\{opt}</option>")
      }
      "<div class=\"control\"><label>\{label}</label><select data-name=\"\{name}\">\{buf.to_string()}</select>\{help_html}</div>"
    }
    Number(def_val, lo, hi, step, _integer) => {
      let low_s = format_number(lo)
      let high_s = format_number(hi)
      let step_s = format_number(step)
      let val_s = format_number(def_val)
      let label = "<span class=\"name\">--\{name}</span><span data-out=\"\{name}\">\{esc_text(val_s)}</span>"
      "<div class=\"control\"><label>\{label}</label><input type=\"range\" data-name=\"\{name}\" min=\"\{low_s}\" max=\"\{high_s}\" step=\"\{step_s}\" value=\"\{val_s}\"><input type=\"number\" data-name=\"\{name}\" min=\"\{low_s}\" max=\"\{high_s}\" step=\"\{step_s}\" value=\"\{val_s}\">\{help_html}</div>"
    }
  }
}

///|
let page_template : String =
  #|<!doctype html>
  #|<html lang="en">
  #|<head>
  #|<meta charset="utf-8">
  #|<meta name="viewport" content="width=device-width, initial-scale=1">
  #|<title>__TITLE__</title>
  #|<style>
  #|:root { color-scheme: light dark; --bg:#fbfbfd; --fg:#1d1d1f; --muted:#6e6e73; --accent:#0066cc; --soft:#e8f0fb; --border:#d2d2d7; --card:#ffffff; }
  #|@media (prefers-color-scheme: dark) { :root { --bg:#111113; --fg:#e8e8ed; --muted:#a1a1a6; --accent:#7ab8ff; --soft:#1a2a3d; --border:#38383d; --card:#1a1a1d; } }
  #|* { box-sizing: border-box; }
  #|body { margin:0; background:var(--bg); color:var(--fg); font-family:-apple-system,BlinkMacSystemFont,"Segoe UI",Roboto,Arial,sans-serif; font-size:15px; }
  #|header { padding:1rem 1.25rem; border-bottom:1px solid var(--border); display:flex; align-items:baseline; gap:1rem; flex-wrap:wrap; }
  #|header h1 { margin:0; font-size:1.15rem; }
  #|header p { margin:0; color:var(--muted); font-size:0.85rem; }
  #|main { display:grid; grid-template-columns:320px minmax(0,1fr); gap:1rem; padding:1rem 1.25rem 2rem; align-items:start; }
  #|.controls { border:1px solid var(--border); border-radius:10px; background:var(--card); padding:0.9rem; max-height:calc(100vh - 7rem); overflow:auto; }
  #|.control { margin:0 0 0.9rem; }
  #|.control label { display:flex; justify-content:space-between; gap:0.5rem; font-size:0.82rem; color:var(--muted); margin-bottom:0.2rem; }
  #|.control .name { color:var(--fg); font-weight:600; font-family:ui-monospace,SFMono-Regular,Menlo,monospace; }
  #|.control input[type=range] { width:100%; accent-color:var(--accent); }
  #|.control input[type=number], .control select { width:100%; padding:0.3rem 0.4rem; border:1px solid var(--border); border-radius:6px; background:var(--bg); color:var(--fg); }
  #|.control .help { color:var(--muted); font-size:0.75rem; margin-top:0.2rem; }
  #|button { width:100%; padding:0.5rem; border:0; border-radius:8px; background:var(--accent); color:#fff; font-weight:600; cursor:pointer; }
  #|button:disabled { opacity:0.55; cursor:default; }
  #|.preview { border:1px solid var(--border); border-radius:10px; overflow:hidden; background:var(--card); }
  #|.preview iframe { display:block; width:100%; height:min(62vh,560px); border:0; background:var(--bg); }
  #|.metrics { display:grid; grid-template-columns:repeat(auto-fit,minmax(130px,1fr)); gap:0.6rem; padding:0.75rem; border-top:1px solid var(--border); }
  #|.metric { background:var(--soft); border-radius:8px; padding:0.5rem 0.6rem; }
  #|.metric .k { color:var(--muted); font-size:0.72rem; text-transform:uppercase; letter-spacing:0.04em; }
  #|.metric .v { font-size:1rem; font-weight:650; margin-top:0.1rem; }
  #|table { width:100%; border-collapse:collapse; font-size:0.78rem; margin-top:0.6rem; }
  #|th, td { text-align:left; padding:0.25rem 0.35rem; border-bottom:1px solid var(--border); }
  #|th { color:var(--muted); font-weight:600; }
  #|.bad { color:#c0392b; font-weight:600; }
  #|.good { color:#1e8449; }
  #|#status { padding:0.4rem 0.75rem; border-top:1px solid var(--border); color:var(--muted); font-size:0.8rem; min-height:1.6rem; }
  #|@media (max-width: 820px) { main { grid-template-columns:1fr; } .controls { max-height:none; } }
  #|</style>
  #|</head>
  #|<body>
  #|<header><h1>__TITLE__</h1><p>Move a control to rebuild the package and refresh the metrics.</p></header>
  #|<main>
  #|<section class="controls">
  #|__CONTROLS__
  #|<button id="rebuild">Rebuild</button>
  #|</section>
  #|<section class="preview">
  #|<iframe id="preview" src="/artifacts/preview.html" title="Interactive 3D preview"></iframe>
  #|<div class="metrics" id="metrics"></div>
  #|<div id="status">Ready.</div>
  #|</section>
  #|</main>
  #|<script>
  #|const params = __PARAMS__;
  #|const initialMetrics = __METRICS__;
  #|const metricsEl = document.getElementById("metrics");
  #|const statusEl = document.getElementById("status");
  #|const previewEl = document.getElementById("preview");
  #|const buttonEl = document.getElementById("rebuild");
  #|let busy = false;
  #|let timer = null;
  #|function esc(text) { const div = document.createElement("div"); div.textContent = String(text ?? ""); return div.innerHTML; }
  #|function collect() {
  #|  const values = {};
  #|  for (const p of params) {
  #|    const input = document.querySelector(`[data-name="${p.name}"]`);
  #|    values[p.name] = p.kind === "number" ? Number(input.value) : input.value;
  #|  }
  #|  return values;
  #|}
  #|function syncNumber(input) {
  #|  const name = input.dataset.name;
  #|  document.querySelectorAll(`[data-name="${name}"]`).forEach((peer) => { peer.value = input.value; });
  #|}
  #|function metric(label, value) { return `<div class="metric"><div class="k">${esc(label)}</div><div class="v">${esc(value)}</div></div>`; }
  #|function renderMetrics(m) {
  #|  if (!m || !m.total_mass_kg) { metricsEl.innerHTML = ""; return; }
  #|  const com = (m.com_m || []).map((v) => Number(v).toFixed(3)).join(", ");
  #|  const inertia = m.inertia_kgm2 || {};
  #|  const bom = m.bom || {};
  #|  const interference = m.interference_summary || {};
  #|  let html = "";
  #|  html += metric("Mass", Number(m.total_mass_kg).toFixed(3) + " kg");
  #|  html += metric("CoM", "(" + com + ") m");
  #|  html += metric("Iyy", Number(inertia.iyy || 0).toFixed(4) + " kg m²");
  #|  html += metric("BOM", (bom.lines ?? 0) + " lines · $" + Number(bom.estimated_cost_usd || 0).toFixed(2));
  #|  html += metric("Collisions", interference.collisions ?? 0);
  #|  const margins = m.torque_margins || [];
  #|  if (margins.length) {
  #|    html += `<table><thead><tr><th>Joint</th><th>Static Nm</th><th>Rated Nm</th><th>Safety</th><th></th></tr></thead><tbody>`;
  #|    for (const row of margins) {
  #|      if (row.joint.endsWith("_rotor_joint")) continue;
  #|      html += `<tr><td>${esc(row.joint)}</td><td>${Number(row.tau_static_nm).toFixed(2)}</td><td>${Number(row.tau_rated_nm).toFixed(1)}</td><td>${Number(row.safety_factor).toFixed(1)}</td><td class="${row.ok ? "good" : "bad"}">${row.ok ? "OK" : "LOW"}</td></tr>`;
  #|    }
  #|    html += "</tbody></table>";
  #|  }
  #|  metricsEl.innerHTML = html;
  #|}
  #|async function build() {
  #|  if (busy) return;
  #|  busy = true;
  #|  buttonEl.disabled = true;
  #|  statusEl.textContent = "Building…";
  #|  try {
  #|    const response = await fetch("/api/build", {
  #|      method: "POST",
  #|      headers: { "Content-Type": "application/json" },
  #|      body: JSON.stringify(collect()),
  #|    });
  #|    const data = await response.json();
  #|    if (data.ok) {
  #|      renderMetrics(data.metrics);
  #|      previewEl.src = data.view;
  #|      statusEl.textContent = "Built in " + data.elapsed_s + " s.";
  #|    } else {
  #|      statusEl.textContent = "Build failed: " + data.error;
  #|    }
  #|  } catch (error) {
  #|    statusEl.textContent = "Build failed: " + error;
  #|  } finally {
  #|    busy = false;
  #|    buttonEl.disabled = false;
  #|  }
  #|}
  #|function queueBuild() { clearTimeout(timer); timer = setTimeout(build, 300); }
  #|document.querySelectorAll(".control input[type=range], .control input[type=number], .control select").forEach((input) => {
  #|  input.addEventListener("input", () => {
  #|    syncNumber(input);
  #|    const out = document.querySelector(`[data-out="${input.dataset.name}"]`);
  #|    if (out) out.textContent = input.value;
  #|  });
  #|  input.addEventListener("change", queueBuild);
  #|});
  #|buttonEl.addEventListener("click", build);
  #|renderMetrics(initialMetrics);
  #|</script>
  #|</body>
  #|</html>
  #|

///|
fn page_html(
  example_name : String,
  params : Array[Param],
  metrics : Json,
) -> String {
  let controls = params.map(control_html).join("\n")
  page_template
  .replace_all(old="__TITLE__", new="Customize " + example_name)
  .replace_all(old="__CONTROLS__", new=controls)
  .replace_all(old="__PARAMS__", new=params_to_json(params).stringify())
  .replace_all(old="__METRICS__", new=metrics.stringify())
}

///|
fn content_type_for(path : String) -> String {
  let lower = path.to_lower()
  if lower.has_suffix(".html") || lower.has_suffix(".htm") {
    "text/html; charset=utf-8"
  } else if lower.has_suffix(".js") {
    "application/javascript; charset=utf-8"
  } else if lower.has_suffix(".css") {
    "text/css; charset=utf-8"
  } else if lower.has_suffix(".json") {
    "application/json; charset=utf-8"
  } else if lower.has_suffix(".png") {
    "image/png"
  } else if lower.has_suffix(".jpg") || lower.has_suffix(".jpeg") {
    "image/jpeg"
  } else if lower.has_suffix(".svg") {
    "image/svg+xml"
  } else if lower.has_suffix(".glb") {
    "model/gltf-binary"
  } else if lower.has_suffix(".gltf") {
    "model/gltf+json"
  } else if lower.has_suffix(".txt") ||
    lower.has_suffix(".md") ||
    lower.has_suffix(".csv") {
    "text/plain; charset=utf-8"
  } else {
    "application/octet-stream"
  }
}

///|
fn strip_query(path : String) -> String {
  match path.find("?") {
    Some(idx) => path[:idx].to_owned()
    None => path
  }
}

///|
fn json_to_param_values(j : Json) -> Map[String, ParamValue] {
  let out : Map[String, ParamValue] = Map([])
  match j {
    Object(m) =>
      for k, v in m {
        match v {
          Number(n, ..) => out[k] = Num(n)
          String(s) => out[k] = Str(s)
          _ => ()
        }
      }
    _ => ()
  }
  out
}

///|
async fn eprintln(msg : String) -> Unit noraise {
  @stdio.stderr.write(msg + "\n") catch {
    _ => ()
  }
}

///|
async fn open_browser_later(url : String) -> Unit noraise {
  @async.sleep(600)
  let _ = @process.run("open", [url]) catch {
    _ => @process.run("xdg-open", [url]) catch { _ => 0 }
  }
}

///|
struct CliArgs {
  example : String
  port : Int32
  no_build : Bool
  params_json : Bool
  build_once : Bool
  sets : Array[String]
  no_open : Bool
  show_help : Bool
}

///|
fn print_usage() -> Unit {
  println(
    "usage: moon run scripts/customize -- <example> [--port PORT] [--no-build] [--params-json] [--build-once] [--set NAME=VALUE]... [--no-open]",
  )
  println("")
  println("Local web customizer for a gmlewis/cad example.")
}

///|
fn parse_cli_args(argv : Array[String]) -> CliArgs raise CustomizeError {
  let mut example = ""
  let mut port = 8765
  let mut no_build = false
  let mut params_json = false
  let mut build_once = false
  let sets : Array[String] = []
  let mut no_open = false
  let mut show_help = false
  let mut i = 0
  while i < argv.length() {
    let arg = argv[i]
    if arg == "-h" || arg == "--help" {
      show_help = true
      i += 1
    } else if arg == "--port" {
      if i + 1 >= argv.length() {
        raise CustomizeError("missing value for --port")
      }
      port = @string.parse_int(argv[i + 1]) catch {
        _ => raise CustomizeError("invalid --port value: \{argv[i + 1]}")
      }
      i += 2
    } else if arg.has_prefix("--port=") {
      let raw = arg[7:].to_owned()
      port = @string.parse_int(raw) catch {
        _ => raise CustomizeError("invalid --port value: \{raw}")
      }
      i += 1
    } else if arg == "--no-build" {
      no_build = true
      i += 1
    } else if arg == "--params-json" {
      params_json = true
      i += 1
    } else if arg == "--build-once" {
      build_once = true
      i += 1
    } else if arg == "--set" {
      if i + 1 >= argv.length() {
        raise CustomizeError("missing value for --set")
      }
      sets.push(argv[i + 1])
      i += 2
    } else if arg.has_prefix("--set=") {
      sets.push(arg[6:].to_owned())
      i += 1
    } else if arg == "--no-open" {
      no_open = true
      i += 1
    } else if arg.has_prefix("-") {
      raise CustomizeError("unknown option: \{arg}")
    } else if example == "" {
      example = arg
      i += 1
    } else {
      raise CustomizeError("unexpected positional argument: \{arg}")
    }
  }
  if !show_help && example == "" {
    raise CustomizeError("missing required argument: <example>")
  }
  {
    example,
    port,
    no_build,
    params_json,
    build_once,
    sets,
    no_open,
    show_help,
  }
}

///|
fn default_values(params : Array[Param]) -> Map[String, ParamValue] {
  let values : Map[String, ParamValue] = Map([])
  for p in params {
    match p.kind {
      Number(def_val, _, _, _, _) => values[p.name] = Num(def_val)
      Enum(def_val, _) => values[p.name] = Str(def_val)
    }
  }
  values
}

///|
fn apply_sets(
  params : Array[Param],
  values : Map[String, ParamValue],
  sets : Array[String],
) -> Unit raise CustomizeError {
  for assignment in sets {
    let (name, raw) = match assignment.find("=") {
      Some(idx) =>
        (assignment[:idx].to_owned(), assignment[idx + 1:].to_owned())
      None => (assignment, "")
    }
    let mut found : Param? = None
    for p in params {
      if p.name == name {
        found = Some(p)
        break
      }
    }
    match found {
      None => raise CustomizeError("unknown parameter: \{name}")
      Some(p) =>
        match p.kind {
          Enum(_, _) => values[name] = Str(raw)
          Number(_, _, _, _, _) => {
            let num = @string.parse_double(raw) catch {
              _ =>
                raise CustomizeError(
                  "invalid numeric value for \{name}: \{raw}",
                )
            }
            values[name] = Num(num)
          }
        }
    }
  }
}

///|
async fn serve_request(
  req : @http.Request,
  body : &@io.Reader,
  conn : @http.ServerConnection,
  root : String,
  example_name : String,
  build_dir : String,
  params : Array[Param],
  html_doc : String,
  lock : @async.Mutex,
) -> Unit {
  let clean_path = strip_query(req.path)
  match req.meth {
    @http.RequestMethod::Get => {
      if clean_path == "/" || clean_path == "/index.html" {
        let headers : Map[@http.CaseInsensitiveString, String] = Map([
          (
            @http.CaseInsensitiveString("Content-Type"),
            "text/html; charset=utf-8",
          ),
        ])
        conn.send_response(200, "OK", extra_headers=headers)
        conn.write_string(html_doc)
        conn.end_response()
        return
      }
      let rel = if clean_path.has_prefix("/artifacts/") {
        clean_path[11:].to_owned()
      } else if clean_path.has_prefix("/") {
        clean_path[1:].to_owned()
      } else {
        clean_path
      }
      if rel == "" || rel.contains("..") {
        conn.send_response(404, "Not Found")
        conn.end_response()
        return
      }
      let file_path = path_join(build_dir, rel)
      let is_file = (@fs.kind(file_path) catch { _ => @fs.FileKind::Unknown }) ==
        @fs.FileKind::Regular
      if !is_file {
        conn.send_response(404, "Not Found")
        conn.end_response()
        return
      }
      let data = @fs.read_file(file_path)
      let headers : Map[@http.CaseInsensitiveString, String] = Map([
        (
          @http.CaseInsensitiveString("Content-Type"),
          content_type_for(file_path),
        ),
      ])
      conn.send_response(200, "OK", extra_headers=headers)
      conn.write(data)
      conn.end_response()
    }
    @http.RequestMethod::Post => {
      if clean_path != "/api/build" {
        conn.send_response(404, "Not Found")
        conn.end_response()
        return
      }
      let raw_body = body.read_all().text() catch { _ => "{}" }
      let parsed = @json.parse(raw_body) catch { _ => Json::object(Map([])) }
      let vals = json_to_param_values(parsed)
      lock.acquire()
      let (_, res_json) = run_build(root, example_name, params, vals)
      lock.release()
      let headers : Map[@http.CaseInsensitiveString, String] = Map([
        (@http.CaseInsensitiveString("Content-Type"), "application/json"),
      ])
      conn.send_response(200, "OK", extra_headers=headers)
      conn.write_string(res_json.stringify())
      conn.end_response()
    }
    _ => {
      conn.send_response(405, "Method Not Allowed")
      conn.end_response()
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
  let cli = parse_cli_args(argv) catch {
    CustomizeError(msg) => {
      eprintln("error: \{msg}")
      @env.exit(2)
      return
    }
  }
  if cli.show_help {
    print_usage()
    return
  }
  let root = @fs.realpath(".") catch { _ => "." }
  let (_, example_name) = discover_example(root, cli.example) catch {
    CustomizeError(msg) => {
      eprintln("error: \{msg}")
      @env.exit(1)
      return
    }
  }
  let help_text = example_help(root, example_name) catch {
    CustomizeError(msg) => {
      eprintln("error: \{msg}")
      @env.exit(1)
      return
    }
  }
  let params = parse_help(help_text)
  let build_dir = path_join(build_root, example_name)
  if cli.params_json {
    println(params_to_json(params).stringify(indent=2))
    return
  }
  let values = default_values(params)
  apply_sets(params, values, cli.sets) catch {
    CustomizeError(msg) => {
      eprintln("error: \{msg}")
      @env.exit(1)
      return
    }
  }
  if cli.build_once {
    let (ok, res_json) = run_build(root, example_name, params, values)
    println(res_json.stringify(indent=2))
    if !ok {
      @env.exit(1)
    }
    return
  }
  let metrics = if !cli.no_build {
    eprintln("customize: building \{example_name} …")
    let (ok, res_json) = run_build(root, example_name, params, values)
    if ok {
      match res_json {
        Object(m) =>
          match m.get("metrics") {
            Some(met) => met
            None => Json::object(Map([]))
          }
        _ => Json::object(Map([]))
      }
    } else {
      let err_msg = match res_json {
        Object(m) =>
          match m.get("error") {
            Some(String(s)) => s
            _ => "unknown error"
          }
        _ => "unknown error"
      }
      eprintln("customize: initial build failed: \{err_msg}")
      Json::object(Map([]))
    }
  } else {
    read_metrics(build_dir)
  }
  let html_doc = page_html(example_name, params, metrics)
  @fs.mkdir(build_dir, permission=0o755, recursive=true, allow_exist=true) catch {
    _ => ()
  }
  let addr = @socket.Addr::parse("127.0.0.1:\{cli.port}") catch {
    err => {
      eprintln("error: invalid listen address: \{err}")
      @env.exit(1)
      return
    }
  }
  let server = @http.Server::Server(addr, reuse_addr=true) catch {
    err => {
      eprintln("error: cannot bind HTTP server on port \{cli.port}: \{err}")
      @env.exit(1)
      return
    }
  }
  let bound_port = server.addr.port()
  let url = "http://127.0.0.1:\{bound_port}/"
  eprintln("Customizing \{example_name} at \{url}")
  eprintln("Press Ctrl-C to stop.")
  let lock = @async.Mutex::Mutex()
  @async.with_task_group(async fn(group) {
    if !cli.no_open {
      group.spawn_bg(async fn() { open_browser_later(url) }, no_wait=true)
    }
    server.run_forever(
      async fn(req, body, conn) {
        serve_request(
          req, body, conn, root, example_name, build_dir, params, html_doc, lock,
        )
      },
      allow_failure=true,
    )
  }) catch {
    _ => ()
  }
}
