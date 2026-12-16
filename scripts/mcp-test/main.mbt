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
  @support.json_object(entries)
}

///|
fn json_parse_opt(text : String) -> @json.Json? {
  let value = @json.parse(text) catch { _ => return None }
  Some(value)
}

///|
async fn server_binary() -> String {
  let (code, out, err) = @support.run_capture("moon", [
    "build", "scripts/cad-mcp",
  ])
  if code != 0 {
    fail("moon build scripts/cad-mcp failed: \{out}\{err}")
  }
  let dir = "_build/native/debug/build/gmlewis/cad/scripts/cad-mcp"
  if @support.exists(dir) {
    for path in @support.list_files_recursive(dir) {
      let name = match path.rev_find("/") {
        Some(index) => path[index + 1:].to_owned()
        None => path
      }
      if name.has_suffix(".exe") || name == "cad-mcp" {
        let root = match @env.current_dir() {
          Some(value) => value
          None => "."
        }
        return root + "/" + path
      }
    }
  }
  fail("cannot find cad-mcp executable under \{dir}")
}

///|
fn request_message(
  id : Int32,
  method_name : String,
  params : @json.Json?,
) -> @json.Json {
  let entries : Array[(String, @json.Json)] = [
    ("jsonrpc", jstr("2.0")),
    ("id", jnum(id.to_double())),
    ("method", jstr(method_name)),
  ]
  match params {
    Some(value) => entries.push(("params", value))
    None => ()
  }
  jobj(entries)
}

///|
async fn send_message(
  writer : @process.WriteToProcess,
  message : @json.Json,
) -> Unit {
  writer.write(message.stringify() + "\n") catch {
    err => fail("cannot write to MCP server: \{err}")
  }
}

///|
async fn read_reply(
  reader : @process.ReadFromProcess,
  want_id : Int32,
) -> @json.Json {
  while true {
    let line = match reader.read_until("\n") {
      Some(value) => value
      None => fail("MCP server closed stdout before replying to \{want_id}")
    }
    let stripped = line.trim().to_owned()
    if stripped != "" {
      match json_parse_opt(stripped) {
        Some(message) =>
          match @support.json_num(message, "id") {
            Some(id) => if id.to_int() == want_id { return message }
            None => ()
          }
        None => ()
      }
    }
  }
  fail("unreachable")
}

///|
async fn initialize_server(
  writer : @process.WriteToProcess,
  reader : @process.ReadFromProcess,
  next_id : Int32,
) -> @json.Json {
  let params = jobj([
    ("protocolVersion", jstr("2025-06-18")),
    ("capabilities", jobj([])),
    (
      "clientInfo",
      jobj([("name", jstr("cad-mcp-test")), ("version", jstr("1.0"))]),
    ),
  ])
  send_message(writer, request_message(next_id, "initialize", Some(params)))
  let reply = read_reply(reader, next_id)
  let notification = jobj([
    ("jsonrpc", jstr("2.0")),
    ("method", jstr("notifications/initialized")),
  ])
  send_message(writer, notification)
  reply
}

///|
fn content_text(result : @json.Json) -> String {
  let parts : Array[String] = []
  match @support.json_arr(result, "content") {
    Some(blocks) =>
      for block in blocks {
        if @support.json_str(block, "type") == Some("text") {
          match @support.json_str(block, "text") {
            Some(text) => parts.push(text)
            None => ()
          }
        }
      }
    None => ()
  }
  parts.join("")
}

///|
async fn main {
  let runner = @support.TestRunner::new()
  let binary = server_binary()

  // --- initialize and tools/list ------------------------------------------
  @async.with_task_group(group => {
    let (child_in, parent_write) = @process.write_to_process() catch {
      err => fail("write pipe: \{err}")
    }
    let (parent_read, child_out) = @process.read_from_process() catch {
      err => fail("read pipe: \{err}")
    }
    let proc = @process.spawn(
      group,
      binary,
      [],
      stdin=child_in,
      stdout=child_out,
      stderr=@stdio.stderr,
    )
    let init = initialize_server(parent_write, parent_read, 1)
    let result = @support.json_get(init, "result").unwrap_or(jobj([]))
    let server_info = @support.json_get(result, "serverInfo").unwrap_or(
      jobj([]),
    )
    runner.check(
      @support.json_str(server_info, "name") == Some("cad-mcp"),
      "serverInfo name should be cad-mcp",
    )
    runner.check(
      @support.json_get(result, "capabilities") is Some(_),
      "capabilities should be present",
    )
    send_message(parent_write, request_message(2, "tools/list", None))
    let reply = read_reply(parent_read, 2)
    let tools_result = @support.json_get(reply, "result").unwrap_or(jobj([]))
    let tools = @support.json_arr(tools_result, "tools").unwrap_or([])
    let names : Array[String] = []
    let mut inspect_schema = ""
    for tool in tools {
      names.push(@support.json_str(tool, "name").unwrap_or(""))
      let input_schema = @support.json_get(tool, "inputSchema").unwrap_or(
        jobj([]),
      )
      runner.check(
        @support.json_str(input_schema, "type") == Some("object"),
        "tool inputSchema should be object",
      )
      runner.check(
        @support.json_str(tool, "description").unwrap_or("") != "",
        "tool description should be non-empty",
      )
      if @support.json_str(tool, "name") == Some("inspect") {
        let output = @support.json_get(tool, "outputSchema").unwrap_or(jobj([]))
        let props = @support.json_get(output, "properties").unwrap_or(jobj([]))
        let schema = @support.json_get(props, "schema").unwrap_or(jobj([]))
        inspect_schema = @support.json_str(schema, "const").unwrap_or("")
      }
    }
    names.sort_by(fn(a, b) { a.lexical_compare(b) })
    runner.check(
      names.join(",") == "export_step,inspect,measure,snapshot,validate",
      "tools list names: \{names.join(", ")}",
    )
    runner.check(
      inspect_schema == INSPECT_SCHEMA,
      "inspect tool outputSchema const should be \{INSPECT_SCHEMA}",
    )
    parent_write.close()
    let _ = proc.wait()
  })

  // --- inspect round trip -------------------------------------------------
  let pkg = @support.temp_dir("cad-mcp-pkg-")
  @support.copy_file("schemas/inspect.example.json", pkg + "/inspect.json")
  @async.with_task_group(group => {
    let (child_in, parent_write) = @process.write_to_process() catch {
      err => fail("write pipe: \{err}")
    }
    let (parent_read, child_out) = @process.read_from_process() catch {
      err => fail("read pipe: \{err}")
    }
    let proc = @process.spawn(
      group,
      binary,
      [],
      stdin=child_in,
      stdout=child_out,
      stderr=@stdio.stderr,
    )
    let _ = initialize_server(parent_write, parent_read, 1)
    let params = jobj([
      ("name", jstr("inspect")),
      ("arguments", jobj([("package", jstr(pkg))])),
    ])
    send_message(parent_write, request_message(2, "tools/call", Some(params)))
    let reply = read_reply(parent_read, 2)
    let result = @support.json_get(reply, "result").unwrap_or(jobj([]))
    runner.check(
      @support.json_bool(result, "isError") == Some(false) ||
      @support.json_bool(result, "isError") is None,
      "inspect tool should not be an error: \{result.stringify()}",
    )
    let structured = @support.json_get(result, "structuredContent").unwrap_or(
      jobj([]),
    )
    runner.check(
      @support.json_str(structured, "schema") == Some(INSPECT_SCHEMA),
      "inspect structured schema",
    )
    runner.check(
      @support.json_str(structured, "name") == Some("base"),
      "inspect structured name",
    )
    runner.check(
      content_text(result).contains("\"schema\""),
      "inspect text content should include schema",
    )
    send_message(parent_write, request_message(3, "no/such/method", None))
    let bad = read_reply(parent_read, 3)
    let error_obj = @support.json_get(bad, "error").unwrap_or(jobj([]))
    runner.check(
      @support.json_num(error_obj, "code") == Some(-32601.0),
      "unknown method should be JSON-RPC error -32601",
    )
    parent_write.close()
    let _ = proc.wait()
  })
  @support.remove_tree(pkg)

  // --- missing external tools degrade gracefully --------------------------
  let empty_root = @support.temp_dir("cad-mcp-empty-")
  @fs.mkdir(empty_root + "/bin", recursive=true) catch {
    _ => ()
  }
  @fs.mkdir(empty_root + "/home", recursive=true) catch {
    _ => ()
  }
  let dummy_step = empty_root + "/dummy.step"
  @support.write_text(dummy_step, "ISO-10303-21;\nEND-ISO-10303-21;\n")
  @async.with_task_group(group => {
    let (child_in, parent_write) = @process.write_to_process() catch {
      err => fail("write pipe: \{err}")
    }
    let (parent_read, child_out) = @process.read_from_process() catch {
      err => fail("read pipe: \{err}")
    }
    let env : Map[String, String] = Map([
      ("PATH", empty_root + "/bin"),
      ("HOME", empty_root + "/home"),
    ])
    let proc = @process.spawn(
      group,
      binary,
      [],
      extra_env=env,
      stdin=child_in,
      stdout=child_out,
      stderr=@stdio.stderr,
    )
    let _ = initialize_server(parent_write, parent_read, 1)
    let snapshot_params = jobj([
      ("name", jstr("snapshot")),
      (
        "arguments",
        jobj([
          ("step", jstr(dummy_step)),
          ("out", jstr(empty_root + "/shot.png")),
        ]),
      ),
    ])
    send_message(
      parent_write,
      request_message(2, "tools/call", Some(snapshot_params)),
    )
    let shot = read_reply(parent_read, 2)
    let shot_result = @support.json_get(shot, "result").unwrap_or(jobj([]))
    runner.check(
      @support.json_bool(shot_result, "isError") == Some(true),
      "snapshot without solidcraft should be a tool error",
    )
    runner.check(
      content_text(shot_result).to_lower().contains("solidcraft"),
      "snapshot error should mention solidcraft",
    )
    let validate_params = jobj([
      ("name", jstr("validate")),
      ("arguments", jobj([("step", jstr(dummy_step))])),
    ])
    send_message(
      parent_write,
      request_message(3, "tools/call", Some(validate_params)),
    )
    let validate = read_reply(parent_read, 3)
    let validate_result = @support.json_get(validate, "result").unwrap_or(
      jobj([]),
    )
    runner.check(
      @support.json_bool(validate_result, "isError") == Some(true),
      "validate without moon should be a tool error",
    )
    runner.check(
      content_text(validate_result).to_lower().contains("moon"),
      "validate error should mention moon",
    )
    send_message(parent_write, request_message(4, "ping", None))
    let ping = read_reply(parent_read, 4)
    let ping_result = @support.json_get(ping, "result").unwrap_or(jobj([]))
    runner.check(
      ping_result is @json.Json::Object(map) && map.length() == 0,
      "ping result should be an empty object",
    )
    parent_write.close()
    let _ = proc.wait()
  })
  @support.remove_tree(empty_root)
  runner.finish("mcp_test")
}
