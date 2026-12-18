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
fn json_parse_opt(text : String) -> @json.Json? {
  let value = @json.parse(text) catch { _ => return None }
  Some(value)
}

///|
fn resolve_path(value : String) -> String {
  let expanded = expand_tilde(value)
  if expanded.has_prefix("/") {
    expanded
  } else {
    let cwd = match @env.current_dir() {
      Some(dir) => dir
      None => "."
    }
    cwd + "/" + expanded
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
async fn read_commands(script_path : String) -> Array[@json.Json] {
  let text = @fs.read_file(script_path).text() catch {
    err => {
      eprintln("Error: cannot read \{script_path}: \{err}")
      return []
    }
  }
  match json_parse_opt(text) {
    Some(@json.Json::Array(commands)) => commands
    Some(_) => {
      eprintln("Error: \{script_path} must contain a JSON array")
      []
    }
    None => {
      eprintln("Error: \{script_path} is not valid JSON")
      []
    }
  }
}

///|
async fn mkdir_parent(path : String) -> Unit {
  match path.rev_find("/") {
    Some(index) =>
      if index > 0 {
        @fs.mkdir(path[:index].to_owned(), recursive=true, allow_exist=true) catch {
          _ => ()
        }
      }
    None => ()
  }
}

///|
async fn port_open(port : Int32) -> Bool {
  let result = @async.with_timeout_opt(400, async fn() {
    let tcp = @socket.Tcp::connect_to_host("127.0.0.1", port~) catch {
      _ => return None
    }
    Some(tcp)
  }) catch {
    _ => None
  }
  match result {
    Some(Some(tcp)) => {
      tcp.close()
      true
    }
    _ => false
  }
}

///|
fn control_dirs() -> Array[String] {
  let home = match @env.get_env_var("HOME") {
    Some(value) => value
    None => ""
  }
  if home == "" {
    return []
  }
  [
    home + "/Library/Application Support/SolidCraft/control",
    home + "/.config/SolidCraft/control",
    home + "/.local/share/SolidCraft/control",
  ]
}

///|
async fn discover_control_port() -> Int32? {
  for dir in control_dirs() {
    if is_directory(dir) {
      let entries = @fs.readdir(dir, sort=true) catch { _ => [] }
      for name in entries {
        match name.strip_suffix(".token") {
          Some(stem_view) => {
            let port : Int32 = @string.parse_int(stem_view.to_owned()) catch {
              _ => continue
            }
            if port_open(port) {
              return Some(port)
            }
          }
          None => ()
        }
      }
    }
  }
  None
}

///|
async fn launch_solidcraft_gui() -> Unit {
  let system_name = match run_capture_opt("uname", ["-s"]) {
    Some((code, out, _)) => if code == 0 { out.trim().to_owned() } else { "" }
    None => ""
  }
  if system_name == "Darwin" {
    let _ = run_capture_opt("open", ["-a", "SolidCraft"])
  } else {
    for name in ["solidcraft", "SolidCraft"] {
      match find_executable([name]) {
        Some(exe) => {
          let _ = run_capture_opt("bash", [
            "-c", "nohup \"$1\" >/dev/null 2>&1 &", "bash", exe,
          ])
          return
        }
        None => ()
      }
    }
  }
}

///|
async fn activate_solidcraft_gui() -> Unit {
  let system_name = match run_capture_opt("uname", ["-s"]) {
    Some((code, out, _)) => if code == 0 { out.trim().to_owned() } else { "" }
    None => ""
  }
  if system_name == "Darwin" {
    match find_executable(["osascript"]) {
      Some(osascript) => {
        let _ = run_capture_opt(osascript, [
          "-e", "tell application \"SolidCraft\" to activate",
        ])
      }
      None => ()
    }
  }
}

///|
fn sanitize_title(title : String) -> String {
  let sb = StringBuilder()
  for ch in title {
    let ok = (ch >= 'a' && ch <= 'z') ||
      (ch >= 'A' && ch <= 'Z') ||
      (ch >= '0' && ch <= '9') ||
      ch == '-' ||
      ch == '_'
    sb.write_char(if ok { ch } else { '_' })
  }
  let text = sb.to_string()
  let chars = text.to_array()
  let mut start = 0
  let mut end = chars.length()
  while start < end && chars[start] == '_' {
    start += 1
  }
  while end > start && chars[end - 1] == '_' {
    end -= 1
  }
  if start >= end {
    "design"
  } else {
    text[start:end].to_owned()
  }
}

///|
async fn create_empty_sc_file(cli : String, title : String) -> String? {
  let safe = sanitize_title(title)
  let stamp = (@env.now() % 1000000UL).to_string()
  let sc_path = tmp_root() + "/\{safe}-\{stamp}.sc"
  let tmp = @fs.tmpdir(prefix="sc-empty-") catch { _ => "" }
  if tmp == "" {
    return None
  }
  let sp = tmp + "/new.json"
  @fs.write_file(
    sp,
    jarr([
      jobj([
        ("command", jstr("file.save_as")),
        ("params", jobj([("path", jstr(sc_path))])),
      ]),
    ]).stringify(),
  ) catch {
    _ => ()
  }
  let code = match
    run_capture_opt(cli, ["run", sp, "--validation", "off", "--quiet"]) {
    Some((code, _, _)) => code
    None => -1
  }
  @fs.rmdir(tmp, recursive=true, allow_missing=true) catch {
    _ => ()
  }
  if code == 0 && is_regular_file(sc_path) {
    Some(sc_path)
  } else {
    None
  }
}

///|
async fn collect_allow_paths(
  script_path : String,
  commands : Array[@json.Json],
) -> Array[String] {
  let dirs : Array[String] = []
  let seen : Map[String, Bool] = Map([])
  let script_dir = path_dirname(script_path)
  if is_directory(script_dir) {
    seen.set(script_dir, true)
    dirs.push(script_dir)
  }
  for step in commands {
    match jobj_get(step, "params") {
      Some(@json.Json::Object(params)) =>
        match params.get("path") {
          Some(@json.Json::String(value)) => {
            let resolved = resolve_path(value)
            let parent = path_dirname(resolved)
            if !seen.contains(parent) && is_directory(parent) {
              seen.set(parent, true)
              dirs.push(parent)
            }
          }
          _ => ()
        }
      _ => ()
    }
  }
  dirs
}

///|
async fn send_message(
  writer : @process.WriteToProcess,
  message : @json.Json,
) -> Unit {
  writer.write(message.stringify() + "\n") catch {
    err => fail("cannot write to solidcraft-cli: \{err}")
  }
}

///|
async fn read_reply(
  reader : @process.ReadFromProcess,
  want_id : Int32,
) -> @json.Json? {
  while true {
    let line = match reader.read_until("\n") {
      Some(value) => value
      None => return None
    }
    let stripped = line.trim().to_owned()
    if stripped != "" {
      match json_parse_opt(stripped) {
        Some(message) =>
          match jobj_get(message, "id") {
            Some(@json.Json::Number(id, ..)) =>
              if id.to_int() == want_id {
                return Some(message)
              }
            _ => ()
          }
        None => ()
      }
    }
  }
  None
}

///|
async fn rpc_call(
  writer : @process.WriteToProcess,
  reader : @process.ReadFromProcess,
  id : Int32,
  method_name : String,
  params : @json.Json?,
) -> Result[@json.Json, String] {
  let entries : Array[(String, @json.Json)] = [
    ("jsonrpc", jstr("2.0")),
    ("id", jnum(id.to_double())),
    ("method", jstr(method_name)),
  ]
  match params {
    Some(value) => entries.push(("params", value))
    None => ()
  }
  send_message(writer, jobj(entries))
  match read_reply(reader, id) {
    None => Err("timed out waiting for MCP response \{id}")
    Some(reply) =>
      match jobj_get(reply, "error") {
        Some(error_obj) => Err("MCP error: \{error_obj.stringify()}")
        None => Ok(jobj_get(reply, "result").unwrap_or(jobj([])))
      }
  }
}

///|
fn content_text(result : @json.Json) -> String {
  let parts : Array[String] = []
  match jobj_get(result, "content") {
    Some(@json.Json::Array(blocks)) =>
      for block in blocks {
        if jobj_str(block, "type") == Some("text") {
          match jobj_str(block, "text") {
            Some(text) => parts.push(text)
            None => ()
          }
        }
      }
    _ => ()
  }
  parts.join("")
}

///|
async fn execute_tool(
  writer : @process.WriteToProcess,
  reader : @process.ReadFromProcess,
  id : Int32,
  command : String,
  params : @json.Json,
) -> Result[@json.Json, String] {
  let arguments = jobj([("command", jstr(command)), ("params", params)])
  let tool_params = jobj([("name", jstr("execute")), ("arguments", arguments)])
  match rpc_call(writer, reader, id, "tools/call", Some(tool_params)) {
    Err(message) => Err(message)
    Ok(result) =>
      match jobj_get(result, "isError") {
        Some(@json.Json::True) => {
          let text = content_text(result)
          if text == "" {
            Err("\{command}: \{result.stringify()}")
          } else {
            Err("\{command}: \{text}")
          }
        }
        _ => Ok(result)
      }
  }
}

///|
async fn run_live(
  cli : String,
  script_path : String,
  commands : Array[@json.Json],
  verbose~ : Bool,
) -> Int32 {
  let mut port = discover_control_port()
  match port {
    None => {
      if verbose {
        eprintln("Launching SolidCraft...")
      }
      launch_solidcraft_gui()
      let mut tries = 0
      while tries < 30 && port is None {
        @async.sleep(400)
        port = discover_control_port()
        tries += 1
      }
    }
    Some(_) => ()
  }
  let port_value = match port {
    Some(value) => value
    None => {
      eprintln("Error: SolidCraft GUI control port did not become ready.")
      return 1
    }
  }
  activate_solidcraft_gui()
  let stream_cmds : Array[@json.Json] = []
  let mut title = path_stem(script_path)
  let mut skip_first = false
  if !commands.is_empty() &&
    jobj_str(commands[0], "command") == Some("file.new") {
    match jobj_get(commands[0], "params") {
      Some(@json.Json::Object(params)) =>
        match params.get("name") {
          Some(@json.Json::String(name)) => if name != "" { title = name }
          _ => ()
        }
      _ => ()
    }
    skip_first = true
  }
  let mut idx = 0
  for cmd in commands {
    if idx == 0 && skip_first {
      idx += 1
      continue
    }
    stream_cmds.push(cmd)
    idx += 1
  }
  let fresh_sc = create_empty_sc_file(cli, title)
  let open_cmd = match fresh_sc {
    Some(path) =>
      jobj([
        ("command", jstr("doc.open")),
        ("params", jobj([("path", jstr(path))])),
      ])
    None =>
      jobj([
        ("command", jstr("file.new")),
        ("params", jobj([("name", jstr(title))])),
      ])
  }
  let stream_with_open : Array[@json.Json] = [open_cmd]
  for cmd in stream_cmds {
    stream_with_open.push(cmd)
  }
  let allow_paths = collect_allow_paths(script_path, stream_with_open)
  let total = stream_with_open.length()
  if verbose {
    eprintln(
      "Streaming \{total} commands live into SolidCraft (port \{port_value})...",
    )
  }
  let cli_args : Array[String] = ["mcp", "--connect", "127.0.0.1:\{port_value}"]
  for path in allow_paths {
    cli_args.push("--allow-path")
    cli_args.push(path)
  }
  let result_code = @async.with_task_group(group => {
    let (child_in, parent_write) = @process.write_to_process() catch {
      err => {
        eprintln("Error: cannot create pipe: \{err}")
        return 1
      }
    }
    let (parent_read, child_out) = @process.read_from_process() catch {
      err => {
        eprintln("Error: cannot create pipe: \{err}")
        return 1
      }
    }
    // The MCP proxy prints an allow-path banner (and slow-call notices) on
    // stderr; keep those out of the CLI output. Failures still surface as
    // `Error: ...` from our own error handling.
    let proc = @process.spawn(
      group,
      cli,
      cli_args,
      stdin=child_in,
      stdout=child_out,
      stderr=@process.redirect_to_file("/dev/null"),
    )
    let init_params = jobj([
      ("protocolVersion", jstr("2025-06-18")),
      ("capabilities", jobj([])),
      (
        "clientInfo",
        jobj([
          ("name", jstr("moonbit-solidcraft-live")),
          ("version", jstr("1.0")),
        ]),
      ),
    ])
    let init_result = rpc_call(
      parent_write,
      parent_read,
      1,
      "initialize",
      Some(init_params),
    )
    match init_result {
      Err(message) => {
        eprintln("Error: \{message}")
        parent_write.close()
        let _ = proc.wait()
        return 1
      }
      Ok(_) => ()
    }
    let notify = jobj([
      ("jsonrpc", jstr("2.0")),
      ("method", jstr("notifications/initialized")),
    ])
    send_message(parent_write, notify)
    let mut next_id = 2
    let diag_result = execute_tool(
      parent_write,
      parent_read,
      next_id,
      "diagnostics.validation",
      jobj([("mode", jstr("off"))]),
    )
    next_id += 1
    let mut prev_validation : String? = None
    match diag_result {
      Ok(result) => {
        let text = content_text(result)
        if text != "" {
          match json_parse_opt(text) {
            Some(data) =>
              match jobj_str(data, "previous") {
                Some(previous) => prev_validation = Some(previous)
                None => ()
              }
            None => ()
          }
        }
      }
      Err(_) => ()
    }
    let mut failed = false
    let mut command_index = 0
    for step in stream_with_open {
      command_index += 1
      if failed {
        continue
      }
      let command = jobj_str(step, "command").unwrap_or("")
      let params = match jobj_get(step, "params") {
        Some(value) => value
        None => jobj([])
      }
      let label = match jobj_str(params, "name") {
        Some(value) => value
        None =>
          match jobj_str(params, "body_name") {
            Some(value) => value
            None =>
              match jobj_str(params, "target") {
                Some(value) => value
                None => ""
              }
          }
      }
      if verbose {
        let suffix = if label != "" { " (\{label})" } else { "" }
        eprintln("  [\{command_index}/\{total}] \{command}\{suffix}")
      }
      match execute_tool(parent_write, parent_read, next_id, command, params) {
        Ok(_) => ()
        Err(message) => {
          eprintln("Error: \{message}")
          failed = true
        }
      }
      next_id += 1
    }
    match prev_validation {
      Some(previous) =>
        match
          execute_tool(
            parent_write,
            parent_read,
            next_id,
            "diagnostics.validation",
            jobj([("mode", jstr(previous))]),
          ) {
          Ok(_) => ()
          Err(_) => ()
        }
      None => ()
    }
    parent_write.close()
    let _ = proc.wait()
    if failed {
      1
    } else {
      if verbose {
        eprintln("Live SolidCraft build complete.")
      }
      0
    }
  })
  result_code
}

///|
/// True when `shape` needs a CAD kernel to evaluate a boolean join, boolean
/// cut, or edge trim anywhere in its tree.
fn shape_needs_kernel(shape : @step_cad.Shape) -> Bool {
  match shape {
    @step_cad.Shape::Union(u) =>
      u.nodes.length() > 1 ||
      u.nodes.any(fn(child) { shape_needs_kernel(child.shape) })
    @step_cad.Shape::Difference(d) =>
      !d.cutters.is_empty() ||
      shape_needs_kernel(d.base.shape) ||
      d.cutters.any(fn(cutter) { shape_needs_kernel(cutter.shape) })
    @step_cad.Shape::Fillet(_) | @step_cad.Shape::Chamfer(_) => true
    _ => false
  }
}

///|
/// True when any body in `design` needs a CAD kernel to evaluate booleans or
/// edge trims.
fn design_needs_kernel(design : @step_cad.Design) -> Bool {
  for node in design.nodes() {
    if shape_needs_kernel(node.shape) {
      return true
    }
  }

  //
  false
}

///|
/// True when `shape` needs a baked and tessellated mesh for glTF or Blender
/// export (booleans, fillets, chamfers, imported STEP solids, or smooth
/// B-spline sweeps and bevel gears).
fn shape_needs_baked_mesh(shape : @step_cad.Shape) -> Bool {
  match shape {
    @step_cad.Shape::Difference(_)
    | @step_cad.Shape::Union(_)
    | @step_cad.Shape::Fillet(_)
    | @step_cad.Shape::Chamfer(_)
    | @step_cad.Shape::ImportedStep(_) => true
    @step_cad.Shape::SweptProfile(swept) =>
      swept.smooth_sides || swept.smooth_helix || swept.smooth_profile
    @step_cad.Shape::BevelGearBody(body) => body.smooth
    _ => false
  }
}

///|
/// True when any node in `design` (recursively) needs a baked and tessellated
/// mesh for glTF or Blender export (booleans, fillets, chamfers, imported STEP
/// solids, or smooth B-spline sweeps and bevel gears).
pub fn design_needs_baked_mesh(design : @step_cad.Design) -> Bool {
  for node in design.nodes() {
    if shape_needs_baked_mesh(node.shape) {
      return true
    }
  }

  //
  false
}

///|
/// Base path shared by the `--view` STEP, SolidCraft script, and leaf
/// directory: `foo.step`/`foo.stp` become `foo`, any other path is as-is.
fn view_base_path(path : String) -> String {
  if path.has_suffix(".step") {
    path[:path.length() - 5].to_owned()
  } else if path.has_suffix(".stp") {
    path[:path.length() - 4].to_owned()
  } else {
    path
  }
}

///|
/// Writes the two-mode `--view` artifact for `design`.
///
/// A boolean-free design writes a flat STEP at `path` and returns `false` so
/// the caller opens it directly. A design containing kernel operations writes
/// a SolidCraft command script at `<base>.json` plus its STEP leaves under
/// `<base>.leaves/` and returns `true` so the caller streams it live.
async fn write_view_artifact(design : @step_cad.Design, path : String) -> Bool {
  if path == "-" {
    cli_fail("--view cannot write to stdout")
  }
  ensure_parent_dir(path)
  let base = view_base_path(path)
  let script_path = base + ".json"
  let leaves_dir = absolute_path(base + ".leaves")
  @fs.rmdir(leaves_dir, recursive=true, allow_missing=true) catch {
    _ => ()
  }
  if !design_needs_kernel(design) {
    @fs.remove(script_path, allow_missing=true) catch {
      _ => ()
    }
    let text = design.to_step_file()
    @fs.write_file(path, text, create_mode=CreateOrTruncate) catch {
      err => cli_fail("cannot write \{path}: \{err.to_string()}")
    }
    report_wrote(path)
    return false
  }
  @fs.remove(path, allow_missing=true) catch {
    _ => ()
  }
  design
  .with_timestamp("1970-01-01T00:00:00")
  .write_solidcraft_script(script_path, leaves_dir~) catch {
    err =>
      cli_fail(
        "cannot write SolidCraft script \{script_path}: \{err.to_string()}",
      )
  }
  eprintln("Wrote SolidCraft command script: " + script_path)
  true
}

///|
/// Opens `step_path` in SolidCraft, preferring the configured control-port
/// helper and falling back to macOS `open -a` plus `osascript` activation.
async fn open_in_solidcraft(step_path : String) -> Unit {
  if !is_regular_file(step_path) {
    cli_fail(
      "no view file was written at \{step_path}; cannot open it in SolidCraft.",
    )
  }
  let size = @fs.file_size(step_path) catch { _ => 0L }
  if size <= 0L {
    cli_fail(
      "no view file was written at \{step_path}; cannot open it in SolidCraft.",
    )
  }
  let helper = @env.get_env_var("SOLIDCRAFT_MCP_HELPER").unwrap_or("")
  if helper != "" && is_regular_file(helper) {
    let port_ok = match run_capture_opt("python3", ["-I", helper, "port"]) {
      Some((code, _, _)) => code == 0
      None => false
    }
    if port_ok {
      eprintln("Opening \{step_path} in SolidCraft")
      let args : Array[String] = [
        "-I",
        helper,
        "open",
        absolute_path(step_path),
      ]
      if !(step_path.has_suffix(".sc") || step_path.has_suffix(".solidcraft")) {
        args.push("--up")
        args.push("z")
      }
      match run_capture_opt("python3", args) {
        Some((code, out, err)) => {
          if code == 0 {
            let _ = run_capture_opt("osascript", [
              "-e", "tell application \"SolidCraft\" to activate",
            ])
            return
          }
          let combined = out + err
          if !combined.contains("outside the folders") {
            cli_fail(
              "SolidCraft could not open \{step_path}: \{combined.trim()}",
            )
          }
          eprintln(
            "Warning: \{step_path} is outside SolidCraft's allowed folders; falling back to 'open -a'.",
          )
        }
        None => ()
      }
    }
  }
  match run_capture_opt("open", ["-a", "SolidCraft", step_path]) {
    Some((code, _, _)) =>
      if code != 0 {
        cli_fail(
          "could not open SolidCraft. Is the app installed? The view file is at: \{step_path}",
        )
      }
    None => cli_fail("the macOS 'open' command is unavailable.")
  }
  let _ = run_capture_opt("osascript", [
    "-e", "tell application \"SolidCraft\" to activate",
  ])
}

///|
/// Runs a SolidCraft command script headlessly, appending a final
/// `file.export_step` to `out_step`.
async fn run_solidcraft_headless(
  cli : String,
  commands : Array[@json.Json],
  out_step : String,
) -> Int32 {
  let run_cmds : Array[@json.Json] = []
  for cmd in commands {
    if jobj_str(cmd, "command") != Some("file.new") {
      run_cmds.push(cmd)
    }
  }
  if out_step != "" {
    let abs = resolve_path(out_step)
    mkdir_parent(abs)
    run_cmds.push(
      jobj([
        ("command", jstr("file.export_step")),
        ("params", jobj([("path", jstr(abs))])),
      ]),
    )
  }
  let tmp = @fs.tmpdir(prefix="sc-run-") catch { _ => "" }
  if tmp == "" {
    eprintln("Error: cannot create temporary directory")
    return 1
  }
  let script_path = tmp + "/script.json"
  @fs.write_file(script_path, jarr(run_cmds).stringify(indent=2)) catch {
    _ => ()
  }
  let code = match
    run_capture_opt(cli, ["run", script_path, "--validation", "off", "--quiet"]) {
    None => -1
    Some(value) => value.0
  }
  @fs.rmdir(tmp, recursive=true, allow_missing=true) catch {
    _ => ()
  }
  code
}

///|
/// Writes a flat, trimmed B-Rep STEP of `design` to `path` without printing a
/// progress line.
///
/// Boolean-free designs are written directly with the exact STEP writer.
/// Designs that contain kernel operations first try a headless
/// `solidcraft-cli` export and then fall back to `to_step_evaluated()`.
/// Kernel failures always fail loudly instead of writing nominal STEP.
async fn bake_design_to_path(
  design : @step_cad.Design,
  path : String,
  context~ : String = "--bake",
) -> Unit {
  ensure_parent_dir(path)
  if !design_needs_kernel(design) {
    let text = design.to_step_file()
    @fs.write_file(path, text, create_mode=CreateOrTruncate) catch {
      err => cli_fail("\{context} \{path}: \{err.to_string()}")
    }
    return
  }
  let baked_via_sc = match find_executable(["solidcraft-cli"]) {
    Some(cli) => {
      let tmp = @fs.tmpdir(prefix="cad-bake-") catch { _ => "" }
      if tmp == "" {
        false
      } else {
        let base = tmp + "/bake"
        let script = base + ".json"
        design
        .with_timestamp("1970-01-01T00:00:00")
        .write_solidcraft_script(script, leaves_dir=base + ".leaves") catch {
          _ => ()
        }
        let ok = if is_regular_file(script) {
          let commands = read_commands(script)
          let code = run_solidcraft_headless(cli, commands, path)
          code == 0 && is_regular_file(path)
        } else {
          false
        }
        @fs.rmdir(tmp, recursive=true, allow_missing=true) catch {
          _ => ()
        }
        ok
      }
    }
    None => false
  }
  if baked_via_sc {
    return
  }
  let text = design.to_step_evaluated() catch {
    err =>
      cli_fail(
        "\{context} \{path}: kernel bake failed (\{err.to_string()}); install solidcraft-cli or occt-draw/DRAWEXE to evaluate boolean/fillet/chamfer operations",
      )
  }
  @fs.write_file(path, text, create_mode=CreateOrTruncate) catch {
    err => cli_fail("\{context} \{path}: \{err.to_string()}")
  }
}

///|
/// Writes a flat, trimmed B-Rep STEP of `design` to `path` and reports the
/// written byte count on stderr.
async fn bake_design(design : @step_cad.Design, path : String) -> Unit {
  bake_design_to_path(design, path, context="--bake")
  report_wrote(path)
}

///|
/// Locates the Blender CLI: `$BLENDER`, `~/tools/bin/blender`, the standard
/// macOS application path, common install locations, then `PATH`.
async fn find_blender_cli() -> String? {
  match @env.get_env_var("BLENDER") {
    Some(path) if path != "" =>
      if is_regular_file(path) && (@fs.can_execute(path) catch { _ => false }) {
        return Some(path)
      }
    _ => ()
  }
  match find_executable(["blender"]) {
    Some(path) => return Some(path)
    None => ()
  }
  for
    path in [
      "/Applications/Blender.app/Contents/MacOS/Blender", "/usr/local/bin/blender",
      "/opt/homebrew/bin/blender",
    ] {
    if is_regular_file(path) && (@fs.can_execute(path) catch { _ => false }) {
      return Some(path)
    }
  }

  //
  None
}

///|
/// Returns the Blender CLI arguments for executing `script` and `expr` headless,
/// ensuring any Python exception exits with code 1.
fn blender_cli_args(script : String, expr : String) -> Array[String] {
  [
    "--background", "--factory-startup", "--python-exit-code", "1", "--python", script,
    "--python-expr", expr,
  ]
}

///|
/// Generates a Blender 4/5 Python script that imports a baked binary STL at
/// `stl_path`, applies smooth shading and a default material, and leaves the
/// imported mesh ready for rendering or saving as `.blend`.
fn baked_stl_blender_python(
  stl_path : String,
  name~ : String = "model",
) -> String {
  let abs_stl = absolute_path(stl_path)
  [
    "import bpy",
    "",
    "bpy.ops.wm.read_factory_settings(use_empty=True)",
    "",
    "stl_path = " + py_quote(abs_stl),
    "if hasattr(bpy.ops.wm, 'stl_import'):",
    "    bpy.ops.wm.stl_import(filepath=stl_path)",
    "else:",
    "    bpy.ops.import_mesh.stl(filepath=stl_path)",
    "",
    "mat = bpy.data.materials.new(name=" + py_quote(name + "_material") + ")",
    "mat.use_nodes = True",
    "for obj in bpy.context.selected_objects:",
    "    if obj.type == 'MESH':",
    "        obj.name = " + py_quote(name),
    "        obj.data.materials.append(mat)",
    "        try:",
    "            bpy.ops.object.shade_smooth()",
    "        except Exception:",
    "            pass",
    "",
  ].join("\n")
}

///|
/// Derives the sibling `.stl` path for a `--bpy <path>` script.
fn sibling_stl_path(bpy_path : String, name : String) -> String {
  if bpy_path == "-" {
    tmp_root() + "/" + sanitize_title(name) + ".stl"
  } else if bpy_path.has_suffix(".py") {
    bpy_path[:bpy_path.length() - 3].to_owned() + ".stl"
  } else {
    bpy_path + ".stl"
  }
}

///|
/// Writes `design` as a `.blend` file at `path` by running the Blender CLI
/// directly on its generated Python script. Designs that need a baked mesh are
/// baked to STEP, tessellated to a temporary STL, and imported via Blender's
/// STL importer.
async fn write_blend_file(
  design : @step_cad.Design,
  path : String,
  deflection_mm~ : Double = 0.01,
  deflection_explicit~ : Bool = false,
  name~ : String = "model",
) -> Unit {
  ensure_parent_dir(path)
  let blender = match find_blender_cli() {
    Some(bin) => bin
    None =>
      cli_fail(
        "Blender CLI not found (checked $BLENDER, ~/tools/bin/blender, PATH, and standard install locations).",
      )
  }
  let tmp = @fs.tmpdir(prefix="cad-blender-") catch {
    err => cli_fail("cannot create temporary directory: \{err}")
  }
  defer (@fs.rmdir(tmp, recursive=true, allow_missing=true) catch { _ => () })
  let bpy_code = if design_needs_baked_mesh(design) {
    let tmp_step = tmp + "/baked.step"
    let tmp_stl = tmp + "/baked.stl"
    bake_design_to_path(design, tmp_step, context="--blend")
    let _ = step_to_stl(tmp_step, tmp_stl, deflection_mm~, deflection_explicit~)
    baked_stl_blender_python(tmp_stl, name~)
  } else {
    design.to_blender_python()
  }
  let script = tmp + "/script.py"
  @fs.write_file(script, bpy_code, create_mode=CreateOrTruncate) catch {
    err => cli_fail("cannot write temporary Blender script: \{err}")
  }
  let expr = "import bpy; bpy.ops.wm.save_as_mainfile(filepath=" +
    py_quote(absolute_path(path)) +
    ")"
  let args = blender_cli_args(script, expr)
  let result = @process.collect_output_merged(blender, args) catch {
    err => cli_fail("failed to run Blender at \{blender}: \{err}")
  }
  let (code, output) = result
  if code != 0 {
    let message = output.text() catch { _ => "" }
    cli_fail(
      "failed to write '" +
      path +
      "': blender exited with status " +
      code.to_string() +
      ":\n" +
      message.trim().to_owned(),
    )
  }
}

///|
/// Streams a SolidCraft command script live into the SolidCraft GUI.
async fn stream_solidcraft_live(script_path : String, verbose~ : Bool) -> Int32 {
  let cli = match find_executable(["solidcraft-cli"]) {
    Some(path) => path
    None => {
      eprintln(
        "Error: solidcraft-cli not found (checked ~/tools/bin and PATH).",
      )
      return 1
    }
  }
  let abs = resolve_path(script_path)
  let commands = read_commands(abs)
  if commands.is_empty() && !is_regular_file(abs) {
    return 1
  }
  run_live(cli, abs, commands, verbose~)
}
