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
async fn eprintln(message : String) -> Unit {
  @stdio.stderr.write(message + "\n") catch {
    _ => ()
  }
}

///|
fn basename(path : String) -> String {
  match path.rev_find("/") {
    Some(index) => path[index + 1:].to_owned()
    None => path
  }
}

///|
fn dirname(path : String) -> String {
  match path.rev_find("/") {
    Some(index) => if index == 0 { "/" } else { path[:index].to_owned() }
    None => "."
  }
}

///|
fn stem(path : String) -> String {
  let name = basename(path)
  match name.rev_find(".") {
    Some(index) => if index > 0 { name[:index].to_owned() } else { name }
    None => name
  }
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
async fn is_dir(path : String) -> Bool {
  let kind = @fs.kind(path) catch { _ => @fs.FileKind::Regular }
  kind == @fs.FileKind::Directory
}

///|
async fn run_capture_opt(
  program : String,
  args : Array[String],
) -> (Int32, String, String)? {
  let (code, stdout, stderr) = @process.collect_output(program, args) catch {
    _ => return None
  }
  let out_text = stdout.text() catch { _ => "" }
  let err_text = stderr.text() catch { _ => "" }
  Some((code, out_text, err_text))
}

///|
async fn run_capture_in_opt(
  cwd : String,
  program : String,
  args : Array[String],
) -> (Int32, String, String)? {
  let (code, stdout, stderr) = @process.collect_output(program, args, cwd~) catch {
    _ => return None
  }
  let out_text = stdout.text() catch { _ => "" }
  let err_text = stderr.text() catch { _ => "" }
  Some((code, out_text, err_text))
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
fn resolve_path(value : String) -> String {
  let expanded = expand_home(value)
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
async fn find_in_path(name : String) -> String? {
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
fn usage() -> Unit {
  println(
    "Usage: run_solidcraft_live <script.json> [--verbose] [--headless] [--out-step <path>] [--out-3mf <path>] [--timeout <seconds>]",
  )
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
async fn stamp_provenance(
  repo_root : String,
  out_step : String,
  out_3mf : String,
) -> Unit {
  let version = repo_version(repo_root)
  let command = match @env.get_env_var("MOONBIT_STEP_COMMAND") {
    Some(value) => if value == "" { @env.args().join(" ") } else { value }
    None => @env.args().join(" ")
  }
  if out_step != "" && is_file(out_step) {
    let text = @fs.read_file(out_step).text() catch { _ => "" }
    let marker = "CAD version: \{version}"
    if text.contains("HEADER;") && !text.contains(marker) {
      let block = "/*\n  Generated by the gmlewis/cad MoonBit CAD library.\n  CAD version: \{version}\n  Repository: https://github.com/gmlewis/moonbit-19-cad\n  Command:    \{command}\n*/\n"
      match text.find("HEADER;") {
        Some(index) => {
          let updated = text[:index + 7].to_owned() +
            "\n" +
            block +
            text[index + 7:].to_owned()
          @fs.write_file(out_step, updated) catch {
            _ => ()
          }
        }
        None => ()
      }
    }
  }
  if out_3mf != "" && is_file(out_3mf) {
    let prov = jobj([
      ("schema", jstr("gmlewis/cad/mesh-provenance@1")),
      ("version", jstr(version)),
      ("command", jstr(command)),
      (
        "source_step",
        jstr(if out_step != "" { basename(out_step) } else { "(none)" }),
      ),
      (
        "mesh_export",
        jobj([("tool", jstr("solidcraft-cli")), ("quality", jstr("fine"))]),
      ),
    ])
    let tmp = @fs.tmpdir(prefix="sc-3mf-") catch { _ => "" }
    if tmp != "" {
      let unzip_code = match
        run_capture_opt("unzip", ["-q", "-o", out_3mf, "-d", tmp]) {
        Some((code, _, _)) => code
        None => -1
      }
      if unzip_code == 0 {
        @fs.mkdir(tmp + "/Metadata", recursive=true, allow_exist=true) catch {
          _ => ()
        }
        @fs.remove(tmp + "/Metadata/provenance.json", allow_missing=true) catch {
          _ => ()
        }
        @fs.write_file(
          tmp + "/Metadata/provenance.json",
          prov.stringify(indent=2) + "\n",
        ) catch {
          _ => ()
        }
        @fs.remove(out_3mf, allow_missing=true) catch {
          _ => ()
        }
        let zip_code = match
          run_capture_in_opt(tmp, "zip", ["-1", "-q", "-r", out_3mf, "."]) {
          Some((code, _, _)) => code
          None => -1
        }
        if zip_code != 0 {
          eprintln("Warning: could not rewrite \{out_3mf} provenance")
        }
      }
      @fs.rmdir(tmp, recursive=true, allow_missing=true) catch {
        _ => ()
      }
    }
  }
}

///|
async fn run_headless(
  repo_root : String,
  cli : String,
  commands : Array[@json.Json],
  out_step_value : String,
  out_3mf_value : String,
) -> Int32 {
  let out_step = if out_step_value != "" {
    resolve_path(out_step_value)
  } else {
    ""
  }
  let out_3mf = if out_3mf_value != "" {
    resolve_path(out_3mf_value)
  } else {
    ""
  }
  let run_cmds : Array[@json.Json] = []
  for cmd in commands {
    if jobj_str(cmd, "command") != Some("file.new") {
      run_cmds.push(cmd)
    }
  }
  if out_step != "" {
    mkdir_parent(out_step)
    run_cmds.push(
      jobj([
        ("command", jstr("file.export_step")),
        ("params", jobj([("path", jstr(out_step))])),
      ]),
    )
  }
  if out_3mf != "" {
    mkdir_parent(out_3mf)
    run_cmds.push(
      jobj([
        ("command", jstr("file.export_3mf")),
        (
          "params",
          jobj([
            ("path", jstr(out_3mf)),
            ("lay_on_print_faces", @json.Json::boolean(false)),
            ("quality", jstr("fine")),
          ]),
        ),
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
  let outcome = match
    run_capture_opt(cli, ["run", script_path, "--validation", "off", "--quiet"]) {
    None => {
      eprintln("Error: solidcraft-cli failed")
      @fs.rmdir(tmp, recursive=true, allow_missing=true) catch {
        _ => ()
      }
      return 1
    }
    Some(value) => value
  }
  let (code, out_text, err_text) = outcome
  @fs.rmdir(tmp, recursive=true, allow_missing=true) catch {
    _ => ()
  }
  if code != 0 {
    let detail = if err_text.trim() != "" { err_text } else { out_text }
    eprintln("Error: solidcraft-cli failed:\n\{detail}")
    return code
  }
  stamp_provenance(repo_root, out_step, out_3mf)
  0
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
    if is_dir(dir) {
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
      match find_in_path(name) {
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
    match find_in_path("osascript") {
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
  if code == 0 && is_file(sc_path) {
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
  let script_dir = dirname(script_path)
  if is_dir(script_dir) {
    seen.set(script_dir, true)
    dirs.push(script_dir)
  }
  for step in commands {
    match jobj_get(step, "params") {
      Some(@json.Json::Object(params)) =>
        match params.get("path") {
          Some(@json.Json::String(value)) => {
            let resolved = resolve_path(value)
            let parent = dirname(resolved)
            if !seen.contains(parent) && is_dir(parent) {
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
  let mut title = stem(script_path)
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
async fn main {
  let args = @env.args()[1:]
  let mut script = ""
  let mut headless = false
  let mut verbose = false
  let mut out_step = ""
  let mut out_3mf = ""
  let mut index = 0
  while index < args.length() {
    let arg = args[index]
    index += 1
    if arg == "--help" || arg == "-h" {
      usage()
      return
    } else if arg == "--verbose" {
      verbose = true
    } else if arg == "--headless" {
      headless = true
    } else if arg == "--out-step" && index < args.length() {
      out_step = args[index]
      index += 1
    } else if arg == "--out-3mf" && index < args.length() {
      out_3mf = args[index]
      index += 1
    } else if arg == "--timeout" && index < args.length() {
      index += 1
    } else if arg.has_prefix("-") {
      eprintln("error: unknown option: \{arg}")
      @env.exit(2)
    } else if script == "" {
      script = arg
    } else {
      eprintln("error: unexpected argument: \{arg}")
      @env.exit(2)
    }
  }
  if script == "" {
    usage()
    @env.exit(2)
  }
  let repo_root = find_repo_root()
  let cli = match find_in_path("solidcraft-cli") {
    Some(path) => path
    None => {
      eprintln(
        "Error: solidcraft-cli not found (checked ~/tools/bin and PATH).",
      )
      @env.exit(1)
    }
  }
  let script_path = resolve_path(script)
  let commands = read_commands(script_path)
  if commands.is_empty() && !is_file(script_path) {
    @env.exit(1)
  }
  let code = if headless || out_step != "" || out_3mf != "" {
    run_headless(repo_root, cli, commands, out_step, out_3mf)
  } else {
    run_live(cli, script_path, commands, verbose~)
  }
  if code != 0 {
    @env.exit(code)
  }
}
