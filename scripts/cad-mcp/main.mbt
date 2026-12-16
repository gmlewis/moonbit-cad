///|
const INSPECT_SCHEMA : String = "gmlewis/cad/inspect@1"

///|
fn jstr(value : String) -> @json.Json {
  @json.Json::string(value)
}

///|
fn jnum(value : Double) -> @json.Json {
  @json.Json::number(value)
}

///|
fn jobj(entries : Array[(String, @json.Json)]) -> @json.Json {
  let map : Map[String, @json.Json] = Map([])
  for entry in entries {
    let (key, value) = entry
    map.set(key, value)
  }
  @json.Json::object(map)
}

///|
fn jarr(items : Array[@json.Json]) -> @json.Json {
  @json.Json::array(items)
}

///|
fn jobj_get(json : @json.Json, key : String) -> @json.Json? {
  match json {
    @json.Json::Object(map) => map.get(key)
    _ => None
  }
}

///|
fn jobj_str(json : @json.Json, key : String) -> String? {
  match jobj_get(json, key) {
    Some(@json.Json::String(value)) => Some(value)
    _ => None
  }
}

///|
fn jobj_num(json : @json.Json, key : String) -> Double? {
  match jobj_get(json, key) {
    Some(@json.Json::Number(value, ..)) => Some(value)
    _ => None
  }
}

///|
fn jobj_set(json : @json.Json, key : String, value : @json.Json) -> @json.Json {
  match json {
    @json.Json::Object(map) => {
      let out : Map[String, @json.Json] = Map([])
      map.each(fn(k, v) { out.set(k, if k == key { value } else { v }) })
      if map.get(key) is None {
        out.set(key, value)
      }
      @json.Json::object(out)
    }
    _ => json
  }
}

///|
fn json_parse_opt(text : String) -> @json.Json? {
  let value = @json.parse(text) catch { _ => return None }
  Some(value)
}

///|
fn json_parse_result(text : String) -> Result[@json.Json, String] {
  let value = @json.parse(text) catch { err => return Err("\{err}") }
  Ok(value)
}

///|
async fn path_exists(path : String) -> Bool {
  @fs.exists(path) catch {
    _ => false
  }
}

///|
async fn is_file(path : String) -> Bool {
  let kind = @fs.kind(path) catch { _ => @fs.FileKind::Regular }
  kind == @fs.FileKind::Regular
}

///|
async fn support_is_dir(path : String) -> Bool {
  let kind = @fs.kind(path) catch { _ => @fs.FileKind::Regular }
  kind == @fs.FileKind::Directory
}

///|
async fn find_repo_root() -> String {
  let start = match @env.current_dir() {
    Some(dir) => dir
    None => "."
  }
  let mut dir = start
  while true {
    let has_mod = path_exists(dir + "/moon.mod")
    let has_launcher = path_exists(dir + "/run-example.sh")
    if has_mod && has_launcher {
      return dir
    }
    match dir.rev_find("/") {
      Some(index) =>
        if index == 0 {
          return start
        } else {
          dir = dir[:index].to_owned()
        }
      None => return start
    }
  }
  start
}

///|
fn expand_home(value : String) -> String {
  let home = match @env.get_env_var("HOME") {
    Some(path) => path
    None => ""
  }
  if value == "~" {
    return home
  }
  if value.has_prefix("~/") {
    return home + value[1:].to_owned()
  }
  value
}

///|
fn resolve_path(repo_root : String, value : String) -> String {
  let expanded = expand_home(value)
  if expanded.has_prefix("/") {
    expanded
  } else {
    repo_root + "/" + expanded
  }
}

///|
async fn find_executable(name : String) -> String? {
  let home = match @env.get_env_var("HOME") {
    Some(path) => path
    None => ""
  }
  if home != "" {
    let candidate = home + "/tools/bin/" + name
    let file_ok = is_file(candidate)
    let exec_ok = @fs.can_execute(candidate) catch { _ => false }
    if file_ok && exec_ok {
      return Some(candidate)
    }
  }
  match @env.get_env_var("PATH") {
    Some(path) =>
      for dir in path.split(":") {
        let part = dir.to_owned()
        if part != "" {
          let candidate = part + "/" + name
          let file_ok = is_file(candidate)
          let exec_ok = @fs.can_execute(candidate) catch { _ => false }
          if file_ok && exec_ok {
            return Some(candidate)
          }
        }
      }
    None => ()
  }
  None
}

///|
fn tail_2000(text : String) -> String {
  let cleaned = text.trim().to_owned()
  if cleaned.length() > 2000 {
    cleaned[cleaned.length() - 2000:].to_owned()
  } else {
    cleaned
  }
}

///|
fn tmp_root() -> String {
  let tmp = match @env.get_env_var("TMPDIR") {
    Some(value) => value
    None => "/tmp"
  }
  if tmp.length() > 1 && tmp.has_suffix("/") {
    tmp[:tmp.length() - 1].to_owned()
  } else {
    tmp
  }
}

///|
fn tool_result(
  text : String,
  structured : @json.Json?,
  is_error : Bool,
) -> @json.Json {
  let content = jarr([jobj([("type", jstr("text")), ("text", jstr(text))])])
  let entries : Array[(String, @json.Json)] = [
    ("content", content),
    ("isError", @json.Json::boolean(is_error)),
  ]
  match structured {
    Some(document) => entries.push(("structuredContent", document))
    None => ()
  }
  jobj(entries)
}

///|
fn tool_error(message : String) -> @json.Json {
  tool_result(message, None, true)
}

///|
fn json_from_output(stdout : String) -> @json.Json? {
  let text = stdout.trim().to_owned()
  match json_parse_opt(text) {
    Some(value) => Some(value)
    None => {
      let start = match text.find("[") {
        Some(index) => Some(index)
        None => text.find("{")
      }
      match start {
        Some(index) => json_parse_opt(text[index:].to_owned())
        None => None
      }
    }
  }
}

///|
async fn run_command(
  repo_root : String,
  program : String,
  args : Array[String],
) -> (Int32, String, String)? {
  let (code, stdout, stderr) = @process.collect_output(
    program,
    args,
    cwd=repo_root,
  ) catch {
    _ => return None
  }
  let out_text = stdout.text() catch { _ => "" }
  let err_text = stderr.text() catch { _ => "" }
  Some((code, out_text, err_text))
}

///|
fn tools_text() -> String {
  let text =
    #|[
    #|  {
    #|    "name": "inspect",
    #|    "description": "Return a gmlewis/cad inspect@1 document. Pass 'package' to read inspect.json from an existing build package, or 'example' to run that example's CLI with --inspect-json.",
    #|    "inputSchema": {
    #|      "type": "object",
    #|      "properties": {
    #|        "package": {"type": "string", "description": "Build package directory, or its inspect.json path."},
    #|        "example": {"type": "string", "description": "Example name or number passed to run-example.sh."}
    #|      },
    #|      "anyOf": [{"required": ["package"]}, {"required": ["example"]}]
    #|    }
    #|  },
    #|  {
    #|    "name": "export_step",
    #|    "description": "Export an example's default-detail STEP file with run-example.sh --headless -o <path>. Pass --assembly-detail through 'assembly_detail' to coarsen very large assemblies.",
    #|    "inputSchema": {
    #|      "type": "object",
    #|      "properties": {
    #|        "example": {"type": "string"},
    #|        "out": {"type": "string", "description": "Output STEP path (default: /tmp/cad-mcp-<example>.step)."},
    #|        "detail": {"type": "string", "enum": ["simplified", "detailed", "fully-modeled"]},
    #|        "assembly_detail": {"type": "string", "enum": ["simplified", "detailed", "fully-modeled"]}
    #|      },
    #|      "required": ["example"]
    #|    }
    #|  },
    #|  {
    #|    "name": "measure",
    #|    "description": "Measure a STEP file's overall bounding box in millimeters with SolidCraft. Returns gmlewis/cad/measure@1 JSON; degrades to a tool error when SolidCraft is absent.",
    #|    "inputSchema": {
    #|      "type": "object",
    #|      "properties": {
    #|        "step": {"type": "string", "description": "Path to a STEP file."}
    #|      },
    #|      "required": ["step"]
    #|    }
    #|  },
    #|  {
    #|    "name": "validate",
    #|    "description": "Validate a STEP file with scripts/validate-step --no-mesh --json. Returns the validator's JSON result; a failing check is a reported result, not a protocol error.",
    #|    "inputSchema": {
    #|      "type": "object",
    #|      "properties": {
    #|        "step": {"type": "string", "description": "Path to a STEP file."}
    #|      },
    #|      "required": ["step"]
    #|    }
    #|  },
    #|  {
    #|    "name": "snapshot",
    #|    "description": "Render a PNG snapshot of a STEP file with solidcraft-cli. Degrades to a tool error when SolidCraft is absent.",
    #|    "inputSchema": {
    #|      "type": "object",
    #|      "properties": {
    #|        "step": {"type": "string", "description": "Path to a STEP file."},
    #|        "out": {"type": "string", "description": "Output PNG path (default: /tmp/cad-mcp-snapshot.png)."},
    #|        "view": {"type": "string", "enum": ["iso", "front", "left", "top", "right"], "description": "Camera view (default: iso)."},
    #|        "width": {"type": "integer", "minimum": 16},
    #|        "height": {"type": "integer", "minimum": 16}
    #|      },
    #|      "required": ["step"]
    #|    }
    #|  }
    #|]
  text
}

///|
async fn tools_payload(repo_root : String) -> @json.Json {
  match json_parse_opt(tools_text()) {
    Some(@json.Json::Array(items)) => {
      let out : Array[@json.Json] = []
      for tool in items {
        let mut entry = tool
        if jobj_str(tool, "name") == Some("inspect") {
          let schema_path = repo_root + "/schemas/inspect.schema.json"
          if is_file(schema_path) {
            let schema_text = @fs.read_file(schema_path).text() catch {
              _ => ""
            }
            match json_parse_opt(schema_text) {
              Some(schema) => entry = jobj_set(tool, "outputSchema", schema)
              None => ()
            }
          }
        }
        out.push(entry)
      }
      jarr(out)
    }
    _ => jarr([])
  }
}

///|
fn response(message_id : @json.Json, result : @json.Json) -> @json.Json {
  jobj([("jsonrpc", jstr("2.0")), ("id", message_id), ("result", result)])
}

///|
fn error_response(
  message_id : @json.Json,
  code : Int32,
  message : String,
) -> @json.Json {
  jobj([
    ("jsonrpc", jstr("2.0")),
    ("id", message_id),
    (
      "error",
      jobj([("code", jnum(code.to_double())), ("message", jstr(message))]),
    ),
  ])
}

///|
async fn tool_inspect(repo_root : String, arguments : @json.Json) -> @json.Json {
  let package_value = match jobj_str(arguments, "package") {
    Some(value) => value
    None => ""
  }
  let example_value = match jobj_str(arguments, "example") {
    Some(value) => value
    None => ""
  }
  let mut text = ""
  if package_value != "" {
    let mut path = resolve_path(repo_root, package_value)
    if support_is_dir(path) {
      path = path + "/inspect.json"
    }
    if !is_file(path) {
      return tool_error(
        "inspect: \{path} does not exist; build the package with --package first",
      )
    }
    text = @fs.read_file(path).text() catch { _ => "" }
    if text == "" {
      return tool_error("inspect: cannot read \{path}")
    }
  } else if example_value != "" {
    let launcher = repo_root + "/run-example.sh"
    let outcome = run_command(repo_root, "bash", [
      launcher, example_value, "--headless", "--inspect-json",
    ])
    match outcome {
      None => return tool_error("inspect: cannot run \{launcher}")
      Some((code, out, err)) =>
        if code != 0 {
          let detail = if err.trim() != "" {
            tail_2000(err)
          } else {
            tail_2000(out)
          }
          return tool_error("inspect: run-example.sh exited \{code}: \{detail}")
        } else {
          text = out
        }
    }
  } else {
    return tool_error("inspect: pass either 'package' or 'example'")
  }
  let document = match json_parse_opt(text) {
    Some(value) => value
    None => return tool_error("inspect: output is not JSON")
  }
  match jobj_str(document, "schema") {
    Some(schema) =>
      if schema != INSPECT_SCHEMA {
        tool_error(
          "inspect: document does not declare schema '\{INSPECT_SCHEMA}'",
        )
      } else {
        tool_result(document.stringify(indent=2), Some(document), false)
      }
    None =>
      tool_error(
        "inspect: document does not declare schema '\{INSPECT_SCHEMA}'",
      )
  }
}

///|
async fn tool_export_step(
  repo_root : String,
  arguments : @json.Json,
) -> @json.Json {
  let example = match jobj_str(arguments, "example") {
    Some(value) => value
    None => ""
  }
  if example == "" {
    return tool_error("export_step: 'example' is required")
  }
  let out = match jobj_str(arguments, "out") {
    Some(value) =>
      if value != "" {
        resolve_path(repo_root, value)
      } else {
        tmp_root() + "/cad-mcp-\{example}.step"
      }
    None => tmp_root() + "/cad-mcp-\{example}.step"
  }
  match out.rev_find("/") {
    Some(index) =>
      @fs.mkdir(out[:index].to_owned(), recursive=true, allow_exist=true) catch {
        _ => ()
      }
    None => ()
  }
  let launcher = repo_root + "/run-example.sh"
  let cmd : Array[String] = [launcher, example, "--headless", "-o", out]
  match jobj_str(arguments, "detail") {
    Some(value) =>
      if value != "" {
        cmd.push("--detail")
        cmd.push(value)
      }
    None => ()
  }
  match jobj_str(arguments, "assembly_detail") {
    Some(value) =>
      if value != "" {
        cmd.push("--assembly-detail")
        cmd.push(value)
      }
    None => ()
  }
  match run_command(repo_root, "bash", cmd) {
    None => tool_error("export_step: cannot run run-example.sh")
    Some((code, stdout, stderr)) =>
      if code != 0 {
        let detail = if stderr.trim() != "" {
          tail_2000(stderr)
        } else {
          tail_2000(stdout)
        }
        tool_error("export_step: run-example.sh exited \{code}: \{detail}")
      } else if !is_file(out) {
        tool_error("export_step: run-example.sh did not write \{out}")
      } else {
        let bytes = @fs.file_size(out) catch { _ => 0L }
        let document = jobj([
          ("schema", jstr("gmlewis/cad/export@1")),
          ("example", jstr(example)),
          ("path", jstr(out)),
          ("bytes", jnum(bytes.to_double())),
        ])
        tool_result(document.stringify(indent=2), Some(document), false)
      }
  }
}

///|
async fn tool_measure(repo_root : String, arguments : @json.Json) -> @json.Json {
  let step_value = match jobj_str(arguments, "step") {
    Some(value) => value
    None => ""
  }
  if step_value == "" {
    return tool_error("measure: 'step' is required")
  }
  let step = resolve_path(repo_root, step_value)
  if !is_file(step) {
    return tool_error("measure: STEP file not found: \{step}")
  }
  let solidcraft = match find_executable("solidcraft-cli") {
    Some(path) => path
    None =>
      return tool_error(
        "measure: solidcraft-cli is not installed; install SolidCraft to measure STEP files",
      )
  }
  let tmpdir = @fs.tmpdir(prefix="cad-mcp-eval-") catch { _ => "" }
  if tmpdir == "" {
    return tool_error("measure: cannot create temporary directory")
  }
  let result_path = tmpdir + "/eval.json"
  let outcome = run_command(repo_root, solidcraft, [
    "eval", "--in", step, "--json-out", result_path,
  ])
  let (code, stdout, stderr) = match outcome {
    None => {
      @fs.rmdir(tmpdir, recursive=true, allow_missing=true) catch {
        _ => ()
      }
      return tool_error("measure: cannot run solidcraft-cli")
    }
    Some(tuple) => tuple
  }
  let result_exists = is_file(result_path)
  if code != 0 || !result_exists {
    let detail = if stderr.trim() != "" {
      tail_2000(stderr)
    } else {
      tail_2000(stdout)
    }
    @fs.rmdir(tmpdir, recursive=true, allow_missing=true) catch {
      _ => ()
    }
    return tool_error(
      "measure: solidcraft-cli eval failed (exit \{code}): \{detail}",
    )
  }
  let result_text = @fs.read_file(result_path).text() catch { _ => "" }
  @fs.rmdir(tmpdir, recursive=true, allow_missing=true) catch {
    _ => ()
  }
  let data = match json_parse_opt(result_text) {
    Some(value) => value
    None => return tool_error("measure: cannot parse solidcraft-cli eval JSON")
  }
  let bodies = match jobj_get(data, "bodies") {
    Some(@json.Json::Array(values)) => values
    _ => return tool_error("measure: no bodies found in \{step}")
  }
  if bodies.is_empty() {
    return tool_error("measure: no bodies found in \{step}")
  }
  let lows : Array[(Double, Double, Double)] = []
  let highs : Array[(Double, Double, Double)] = []
  for body in bodies {
    let bbox = match jobj_get(body, "bbox") {
      Some(value) => value
      None => continue
    }
    match jobj_get(bbox, "min") {
      Some(@json.Json::Array(values)) =>
        if values.length() >= 3 {
          match (values[0], values[1], values[2]) {
            (
              @json.Json::Number(x, ..),
              @json.Json::Number(y, ..),
              @json.Json::Number(z, ..),
            ) => lows.push((x, y, z))
            _ => ()
          }
        }
      _ => ()
    }
    match jobj_get(bbox, "max") {
      Some(@json.Json::Array(values)) =>
        if values.length() >= 3 {
          match (values[0], values[1], values[2]) {
            (
              @json.Json::Number(x, ..),
              @json.Json::Number(y, ..),
              @json.Json::Number(z, ..),
            ) => highs.push((x, y, z))
            _ => ()
          }
        }
      _ => ()
    }
  }
  if lows.is_empty() || highs.is_empty() {
    return tool_error("measure: no body bounding boxes found in \{step}")
  }
  let mut min_x = lows[0].0
  let mut min_y = lows[0].1
  let mut min_z = lows[0].2
  for point in lows {
    if point.0 < min_x {
      min_x = point.0
    }
    if point.1 < min_y {
      min_y = point.1
    }
    if point.2 < min_z {
      min_z = point.2
    }
  }
  let mut max_x = highs[0].0
  let mut max_y = highs[0].1
  let mut max_z = highs[0].2
  for point in highs {
    if point.0 > max_x {
      max_x = point.0
    }
    if point.1 > max_y {
      max_y = point.1
    }
    if point.2 > max_z {
      max_z = point.2
    }
  }
  let round6 = fn(value : Double) -> Double {
    (value * 1000000.0).round() / 1000000.0
  }
  let document = jobj([
    ("schema", jstr("gmlewis/cad/measure@1")),
    ("units", jstr("mm")),
    ("step", jstr(step)),
    (
      "bbox_mm",
      jobj([
        ("min", jarr([jnum(min_x), jnum(min_y), jnum(min_z)])),
        ("max", jarr([jnum(max_x), jnum(max_y), jnum(max_z)])),
      ]),
    ),
    (
      "size_mm",
      jarr([
        jnum(round6(max_x - min_x)),
        jnum(round6(max_y - min_y)),
        jnum(round6(max_z - min_z)),
      ]),
    ),
    ("bodies", jnum(bodies.length().to_double())),
  ])
  tool_result(document.stringify(indent=2), Some(document), false)
}

///|
async fn tool_validate(
  repo_root : String,
  arguments : @json.Json,
) -> @json.Json {
  let step_value = match jobj_str(arguments, "step") {
    Some(value) => value
    None => ""
  }
  if step_value == "" {
    return tool_error("validate: 'step' is required")
  }
  let step = resolve_path(repo_root, step_value)
  if !is_file(step) {
    return tool_error("validate: STEP file not found: \{step}")
  }
  let moon = match find_executable("moon") {
    Some(path) => path
    None =>
      return tool_error(
        "validate: moon is not installed; install MoonBit to run scripts/validate-step",
      )
  }
  let outcome = run_command(repo_root, moon, [
    "run", "--quiet", "scripts/validate-step", "--", "--no-mesh", "--json", step,
  ])
  let (code, stdout, stderr) = match outcome {
    None => return tool_error("validate: cannot run moon")
    Some(tuple) => tuple
  }
  let parsed = match json_from_output(stdout) {
    Some(value) => value
    None => {
      let detail = if stderr.trim() != "" {
        tail_2000(stderr)
      } else {
        tail_2000(stdout)
      }
      return tool_error(
        "validate: validate-step produced no JSON (exit \{code}): \{detail}",
      )
    }
  }
  match parsed {
    @json.Json::Array(items) =>
      if items.is_empty() {
        tool_error("validate: validate-step returned an empty result")
      } else {
        let document = items[0]
        tool_result(document.stringify(indent=2), Some(document), false)
      }
    _ => tool_error("validate: validate-step returned an empty result")
  }
}

///|
async fn tool_snapshot(
  repo_root : String,
  arguments : @json.Json,
) -> @json.Json {
  let step_value = match jobj_str(arguments, "step") {
    Some(value) => value
    None => ""
  }
  if step_value == "" {
    return tool_error("snapshot: 'step' is required")
  }
  let step = resolve_path(repo_root, step_value)
  if !is_file(step) {
    return tool_error("snapshot: STEP file not found: \{step}")
  }
  let solidcraft = match find_executable("solidcraft-cli") {
    Some(path) => path
    None =>
      return tool_error(
        "snapshot: solidcraft-cli is not installed; install SolidCraft to render STEP snapshots",
      )
  }
  let out = match jobj_str(arguments, "out") {
    Some(value) =>
      if value != "" {
        resolve_path(repo_root, value)
      } else {
        tmp_root() + "/cad-mcp-snapshot.png"
      }
    None => tmp_root() + "/cad-mcp-snapshot.png"
  }
  match out.rev_find("/") {
    Some(index) =>
      @fs.mkdir(out[:index].to_owned(), recursive=true, allow_exist=true) catch {
        _ => ()
      }
    None => ()
  }
  let view = match jobj_str(arguments, "view") {
    Some(value) => if value == "" { "iso" } else { value }
    None => "iso"
  }
  let cmd : Array[String] = [
    solidcraft, "snapshot", "--in", step, "--out", out, "--view", view, "--no-grid",
    "--no-axes",
  ]
  match jobj_num(arguments, "width") {
    Some(width) =>
      if width >= 16.0 && width == width.floor() {
        cmd.push("--width")
        cmd.push(width.to_int().to_string())
      }
    None => ()
  }
  match jobj_num(arguments, "height") {
    Some(height) =>
      if height >= 16.0 && height == height.floor() {
        cmd.push("--height")
        cmd.push(height.to_int().to_string())
      }
    None => ()
  }
  match run_command(repo_root, solidcraft, cmd) {
    None => tool_error("snapshot: cannot run solidcraft-cli")
    Some((code, stdout, stderr)) =>
      if code != 0 || !is_file(out) {
        let detail = if stderr.trim() != "" {
          tail_2000(stderr)
        } else {
          tail_2000(stdout)
        }
        tool_error(
          "snapshot: solidcraft-cli snapshot failed (exit \{code}): \{detail}",
        )
      } else {
        let bytes = @fs.file_size(out) catch { _ => 0L }
        let document = jobj([
          ("schema", jstr("gmlewis/cad/snapshot@1")),
          ("step", jstr(step)),
          ("path", jstr(out)),
          ("view", jstr(view)),
          ("bytes", jnum(bytes.to_double())),
        ])
        tool_result(document.stringify(indent=2), Some(document), false)
      }
  }
}

///|
async fn repo_version(repo_root : String) -> String {
  let manifest = repo_root + "/moon.mod"
  if is_file(manifest) {
    let text = @fs.read_file(manifest).text() catch { _ => "" }
    for line_view in text.split("\n") {
      let line = line_view.to_owned().trim_start().to_owned()
      if line.has_prefix("version") {
        match line.find("\"") {
          Some(start) => {
            let rest = line[start + 1:].to_owned()
            match rest.find("\"") {
              Some(end) => return rest[:end].to_owned()
              None => ()
            }
          }
          None => ()
        }
      }
    }
  }
  "0.0.0"
}

///|
async fn handle(repo_root : String, message : @json.Json) -> @json.Json? {
  let id_value = match jobj_get(message, "id") {
    None => None
    Some(@json.Json::Null) => None
    Some(value) => Some(value)
  }
  let id = match id_value {
    None => return None
    Some(value) => value
  }
  let method_name = match jobj_str(message, "method") {
    Some(name) => name
    None => "null"
  }
  if method_name == "initialize" {
    let params = match jobj_get(message, "params") {
      Some(value) => value
      None => jobj([])
    }
    let requested = match jobj_str(params, "protocolVersion") {
      Some(value) => value
      None => ""
    }
    let supported = requested == "2024-11-05" ||
      requested == "2025-03-26" ||
      requested == "2025-06-18"
    let version = if supported { requested } else { "2025-06-18" }
    Some(
      response(
        id,
        jobj([
          ("protocolVersion", jstr(version)),
          (
            "capabilities",
            jobj([
              ("tools", jobj([("listChanged", @json.Json::boolean(false))])),
            ]),
          ),
          (
            "serverInfo",
            jobj([
              ("name", jstr("cad-mcp")),
              ("version", jstr(repo_version(repo_root))),
            ]),
          ),
        ]),
      ),
    )
  } else if method_name == "ping" {
    Some(response(id, jobj([])))
  } else if method_name == "tools/list" {
    Some(response(id, jobj([("tools", tools_payload(repo_root))])))
  } else if method_name == "tools/call" {
    let params = match jobj_get(message, "params") {
      Some(value) => value
      None => jobj([])
    }
    let name = match jobj_str(params, "name") {
      Some(value) => value
      None => "null"
    }
    let known = name == "inspect" ||
      name == "export_step" ||
      name == "measure" ||
      name == "validate" ||
      name == "snapshot"
    if !known {
      Some(error_response(id, -32602, "unknown tool: \{name}"))
    } else {
      let arguments = match jobj_get(params, "arguments") {
        Some(@json.Json::Object(_) as args) => args
        _ => jobj([])
      }
      let result = if name == "inspect" {
        tool_inspect(repo_root, arguments)
      } else if name == "export_step" {
        tool_export_step(repo_root, arguments)
      } else if name == "measure" {
        tool_measure(repo_root, arguments)
      } else if name == "validate" {
        tool_validate(repo_root, arguments)
      } else {
        tool_snapshot(repo_root, arguments)
      }
      Some(response(id, result))
    }
  } else {
    Some(error_response(id, -32601, "unknown method: \{method_name}"))
  }
}

///|
async fn write_reply(reply : @json.Json) -> Unit {
  @stdio.stdout.write(reply.stringify() + "\n") catch {
    _ => ()
  }
}

///|
async fn main {
  let repo_root = find_repo_root()
  while true {
    match @stdio.stdin.read_until("\n") {
      None => break
      Some(line) => {
        let stripped = line.trim().to_owned()
        if stripped != "" {
          let reply = match json_parse_result(stripped) {
            Ok(message) =>
              match message {
                @json.Json::Object(_) => handle(repo_root, message)
                _ =>
                  Some(
                    error_response(
                      @json.Json::null(),
                      -32600,
                      "invalid request",
                    ),
                  )
              }
            Err(text) =>
              Some(
                error_response(
                  @json.Json::null(),
                  -32700,
                  "parse error: \{text}",
                ),
              )
          }
          match reply {
            Some(response) => write_reply(response)
            None => ()
          }
        }
      }
    }
  }
}
