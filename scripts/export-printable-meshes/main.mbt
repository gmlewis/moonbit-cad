///|
/// Convert printable STEP files to slicer-ready 3MF (with provenance) and STL.
///
/// Each `printable/*.step` (or a single `.step` file) is imported into a
/// headless SolidCraft session and exported next to it with `file.export_3mf`
/// and/or `file.export_stl` (`lay_on_print_faces: true`, `quality: fine`).
/// Large/cartridge STEP files (`CARTRIDGE` in filename or > 20 MB) are routed
/// through `moon run --release scripts/step-to-3mf -- --deflection 0.05`.
///
/// Every generated `.3mf` archive is enriched with:
///   * Standard 3MF `<metadata>` tags inside `3D/3dmodel.model`
///   * `Metadata/provenance.json`
///   * Multi-body `<components>` assembly wrapping for pre-assembled slicing
///
/// Usage:
///   moon run scripts/export-printable-meshes -- build/08
///   moon run scripts/export-printable-meshes -- build/08 --formats 3mf
///   moon run scripts/export-printable-meshes -- build/08 --fast
///   moon run scripts/export-printable-meshes -- path/to/part.step --command "moon run ..."
///   moon run scripts/export-printable-meshes -- --inspect path/to/part.3mf
///
/// Exit status: 0 when every requested conversion succeeds, 1 when any fails,
/// 2 for a missing input or invalid arguments.

///|
const FAST_MAX_BYTES : Int64 = 20971520L

///|
const OCCT_CARTRIDGE_DEFLECTION_MM : String = "0.05"

///|
const PROVENANCE_MEMBER : String = "Metadata/provenance.json"

///|
fn usage() -> Unit {
  println(
    "Usage: export_printable_meshes [--inspect] [--command TEXT] [--formats 3mf,stl] [--quality standard|fine|finest] [--fast] [--timeout SEC] [--jobs N] <target>",
  )
}

///|
async fn eprintln(msg : String) -> Unit {
  @stdio.stderr.write(msg + "\n") catch {
    _ => ()
  }
}

///|
fn xml_escape(s : String) -> String {
  let sb = StringBuilder()
  for ch in s {
    match ch {
      '&' => sb.write_string("&amp;")
      '<' => sb.write_string("&lt;")
      '>' => sb.write_string("&gt;")
      '"' => sb.write_string("&quot;")
      _ => sb.write_char(ch)
    }
  }
  sb.to_string()
}

///|
fn json_escape_str(s : String) -> String {
  let sb = StringBuilder()
  sb.write_char('"')
  for ch in s {
    match ch {
      '\\' => sb.write_string("\\\\")
      '"' => sb.write_string("\\\"")
      '\n' => sb.write_string("\\n")
      '\r' => sb.write_string("\\r")
      '\t' => sb.write_string("\\t")
      _ => sb.write_char(ch)
    }
  }
  sb.write_char('"')
  sb.to_string()
}

///|
fn write_indent(sb : StringBuilder, spaces : Int32) -> Unit {
  for _ in 0..<spaces {
    sb.write_char(' ')
  }
}

///|
fn format_json_sorted_inner(
  val : @json.Json,
  sb : StringBuilder,
  indent : Int32,
  depth : Int32,
) -> Unit {
  match val {
    Null => sb.write_string("null")
    True => sb.write_string("true")
    False => sb.write_string("false")
    Number(n, repr~) =>
      match repr {
        Some(r) => sb.write_string(r)
        None => {
          let i = n.to_int64()
          if i.to_double() == n {
            sb.write_string(i.to_string())
          } else {
            sb.write_string(n.to_string())
          }
        }
      }
    String(s) => sb.write_string(json_escape_str(s))
    Array(arr) =>
      if arr.is_empty() {
        sb.write_string("[]")
      } else if indent == 0 {
        sb.write_char('[')
        for idx in 0..<arr.length() {
          if idx > 0 {
            sb.write_string(", ")
          }
          format_json_sorted_inner(arr[idx], sb, 0, depth + 1)
        }
        sb.write_char(']')
      } else {
        sb.write_string("[\n")
        for idx in 0..<arr.length() {
          write_indent(sb, (depth + 1) * indent)
          format_json_sorted_inner(arr[idx], sb, indent, depth + 1)
          if idx + 1 < arr.length() {
            sb.write_char(',')
          }
          sb.write_char('\n')
        }
        write_indent(sb, depth * indent)
        sb.write_char(']')
      }
    Object(obj) =>
      if obj.is_empty() {
        sb.write_string("{}")
      } else {
        let keys : Array[String] = []
        obj.each(fn(k, _v) { keys.push(k) })
        keys.sort()
        if indent == 0 {
          sb.write_char('{')
          for idx in 0..<keys.length() {
            if idx > 0 {
              sb.write_string(", ")
            }
            let k = keys[idx]
            sb.write_string(json_escape_str(k))
            sb.write_string(": ")
            match obj.get(k) {
              Some(v) => format_json_sorted_inner(v, sb, 0, depth + 1)
              None => sb.write_string("null")
            }
          }
          sb.write_char('}')
        } else {
          sb.write_string("{\n")
          for idx in 0..<keys.length() {
            let k = keys[idx]
            write_indent(sb, (depth + 1) * indent)
            sb.write_string(json_escape_str(k))
            sb.write_string(": ")
            match obj.get(k) {
              Some(v) => format_json_sorted_inner(v, sb, indent, depth + 1)
              None => sb.write_string("null")
            }
            if idx + 1 < keys.length() {
              sb.write_char(',')
            }
            sb.write_char('\n')
          }
          write_indent(sb, depth * indent)
          sb.write_char('}')
        }
      }
  }
}

///|
fn format_json_sorted(val : @json.Json, indent : Int32) -> String {
  let sb = StringBuilder()
  format_json_sorted_inner(val, sb, indent, 0)
  sb.to_string()
}

///|
fn fmt_fixed1(v : Double) -> String {
  let neg = v < 0.0
  let abs_v = if neg { -v } else { v }
  let scaled = (abs_v * 10.0 + 0.5).to_int64()
  let int_part = scaled / 10L
  let frac_part = scaled % 10L
  let prefix = if neg && scaled != 0L { "-" } else { "" }
  "\{prefix}\{int_part}.\{frac_part}"
}

///|
fn path_basename(path : String) -> String {
  let mut last_slash = -1
  let mut i = 0
  for ch in path {
    if ch == '/' {
      last_slash = i
    }
    i += 1
  }
  if last_slash >= 0 {
    path.unsafe_substring(start=last_slash + 1, end=path.length())
  } else {
    path
  }
}

///|
fn path_parent(path : String) -> String {
  let mut last_slash = -1
  let mut i = 0
  for ch in path {
    if ch == '/' {
      last_slash = i
    }
    i += 1
  }
  if last_slash < 0 {
    "."
  } else if last_slash == 0 {
    "/"
  } else {
    path.unsafe_substring(start=0, end=last_slash)
  }
}

///|
fn path_stem(path : String) -> String {
  let base = path_basename(path)
  let mut last_dot = -1
  let mut i = 0
  for ch in base {
    if ch == '.' {
      last_dot = i
    }
    i += 1
  }
  if last_dot > 0 {
    base.unsafe_substring(start=0, end=last_dot)
  } else {
    base
  }
}

///|
fn path_suffix_lower(path : String) -> String {
  let base = path_basename(path)
  let mut last_dot = -1
  let mut i = 0
  for ch in base {
    if ch == '.' {
      last_dot = i
    }
    i += 1
  }
  if last_dot > 0 {
    base.unsafe_substring(start=last_dot, end=base.length()).to_lower()
  } else {
    ""
  }
}

///|
fn with_suffix(path : String, suffix : String) -> String {
  let mut last_slash = -1
  let mut last_dot = -1
  let mut i = 0
  for ch in path {
    if ch == '/' {
      last_slash = i
    } else if ch == '.' {
      last_dot = i
    }
    i += 1
  }
  if last_dot > last_slash + 1 {
    path.unsafe_substring(start=0, end=last_dot) + suffix
  } else {
    path + suffix
  }
}

///|
async fn is_regular_file(path : String) -> Bool {
  if !@fs.exists(path) {
    return false
  }
  let kind = @fs.kind(path) catch { _ => return false }
  kind == @fs.FileKind::Regular
}

///|
async fn is_directory(path : String) -> Bool {
  if !@fs.exists(path) {
    return false
  }
  let kind = @fs.kind(path) catch { _ => return false }
  kind == @fs.FileKind::Directory
}

///|
async fn resolve_abs_path(p : String) -> String {
  if p.has_prefix("/") {
    return p
  }
  let (code, stdout) = @process.collect_stdout("pwd", []) catch {
    _ => return p
  }
  if code == 0 {
    let cwd = (stdout.text() catch { _ => "" }).trim().to_owned()
    if cwd != "" {
      return cwd + "/" + p
    }
  }
  p
}

///|
async fn find_solidcraft() -> String? {
  let home = @env.get_env_vars().get("HOME").unwrap_or("")
  if home != "" {
    let cand = home + "/tools/bin/solidcraft-cli"
    if is_regular_file(cand) && (@fs.can_execute(cand) catch { _ => false }) {
      return Some(cand)
    }
  }
  let (code, stdout) = @process.collect_stdout("which", ["solidcraft-cli"]) catch {
    _ => return None
  }
  if code == 0 {
    let found = (stdout.text() catch { _ => "" }).trim().to_owned()
    if found != "" {
      return Some(found)
    }
  }
  None
}

///|
async fn detect_cpu_count() -> Int32 {
  let (c1, out1) = @process.collect_stdout("sysctl", ["-n", "hw.ncpu"]) catch {
    _ => (1, "")
  }
  if c1 == 0 {
    let s = (out1.text() catch { _ => "" }).trim().to_owned()
    let n = @string.parse_int(s) catch { _ => 0 }
    if n > 0 {
      return n
    }
  }
  let (c2, out2) = @process.collect_stdout("nproc", []) catch { _ => (1, "") }
  if c2 == 0 {
    let s = (out2.text() catch { _ => "" }).trim().to_owned()
    let n = @string.parse_int(s) catch { _ => 0 }
    if n > 0 {
      return n
    }
  }
  1
}

///|
fn extract_quoted_value(line : String, prefix : String) -> String? {
  if !line.has_prefix(prefix) {
    return None
  }
  let rest = line.unsafe_substring(start=prefix.length(), end=line.length())
  let trimmed = rest.trim().to_owned()
  if !trimmed.has_prefix("=") {
    return None
  }
  let after_eq = trimmed
    .unsafe_substring(start=1, end=trimmed.length())
    .trim()
    .to_owned()
  if !after_eq.has_prefix("\"") {
    return None
  }
  let inner = after_eq.unsafe_substring(start=1, end=after_eq.length())
  match inner.find("\"") {
    Some(end_idx) => Some(inner.unsafe_substring(start=0, end=end_idx))
    None => None
  }
}

///|
fn parse_version_mbt(text : String) -> String? {
  for raw in text.split("\n") {
    let line = raw.to_owned()
    match extract_quoted_value(line, "let version") {
      Some(v) => if v != "" { return Some(v) }
      None => ()
    }
  }
  None
}

///|
fn parse_moon_mod_version(text : String) -> String? {
  for raw in text.split("\n") {
    let line = raw.to_owned()
    match extract_quoted_value(line, "version") {
      Some(v) => if v != "" { return Some(v) }
      None => ()
    }
  }
  None
}

///|
async fn find_repo_root() -> String {
  let cwd = resolve_abs_path(".")
  let mut cur = cwd
  for _ in 0..<8 {
    if is_regular_file(cur + "/moon.mod") {
      return cur
    }
    let par = path_parent(cur)
    if par == cur {
      break
    }
    cur = par
  }
  cwd
}

///|
async fn repo_version(repo_root : String) -> String {
  let vmbt = repo_root + "/version.mbt"
  if is_regular_file(vmbt) {
    let text = @fs.read_file(vmbt).text() catch { _ => "" }
    match parse_version_mbt(text) {
      Some(v) => return v
      None => ()
    }
  }
  let mmod = repo_root + "/moon.mod"
  if is_regular_file(mmod) {
    let text = @fs.read_file(mmod).text() catch { _ => "" }
    match parse_moon_mod_version(text) {
      Some(v) => return v
      None => ()
    }
  }
  "unknown"
}

///|
async fn run_git_cmd(cwd : String, args : Array[String]) -> String {
  let res = @async.with_timeout_opt(5000, async fn() {
    @process.collect_stdout("git", args, cwd~)
  }) catch {
    _ => return ""
  }
  match res {
    Some((code, stdout)) =>
      if code == 0 {
        (stdout.text() catch { _ => "" }).trim().to_owned()
      } else {
        ""
      }
    None => ""
  }
}

///|
async fn git_info(cwd : String) -> Map[String, @json.Json] {
  let info : Map[String, @json.Json] = Map([])
  let commit = run_git_cmd(cwd, ["rev-parse", "HEAD"])
  if commit != "" {
    info.set("commit", @json.Json::string(commit))
    let short_len = if commit.length() < 12 { commit.length() } else { 12 }
    info.set(
      "short_commit",
      @json.Json::string(commit.unsafe_substring(start=0, end=short_len)),
    )
  }
  let branch = run_git_cmd(cwd, ["rev-parse", "--abbrev-ref", "HEAD"])
  if branch != "" {
    info.set("branch", @json.Json::string(branch))
  }
  let status = run_git_cmd(cwd, ["status", "--porcelain"])
  if commit != "" {
    info.set("dirty", @json.Json::boolean(status != ""))
  }
  info
}

///|
async fn utc_now_iso() -> String {
  let (code, stdout) = @process.collect_stdout("date", [
    "-u", "+%Y-%m-%dT%H:%M:%SZ",
  ]) catch {
    _ => return ""
  }
  if code == 0 {
    (stdout.text() catch { _ => "" }).trim().to_owned()
  } else {
    ""
  }
}

///|
async fn sha256_file(path : String) -> String {
  let (c1, out1) = @process.collect_stdout("shasum", ["-a", "256", path]) catch {
    _ => (1, "")
  }
  if c1 == 0 {
    let text = (out1.text() catch { _ => "" }).trim().to_owned()
    match text.find(" ") {
      Some(idx) => return text.unsafe_substring(start=0, end=idx)
      None => if text != "" { return text }
    }
  }
  let (c2, out2) = @process.collect_stdout("sha256sum", [path]) catch {
    _ => (1, "")
  }
  if c2 == 0 {
    let text = (out2.text() catch { _ => "" }).trim().to_owned()
    match text.find(" ") {
      Some(idx) => return text.unsafe_substring(start=0, end=idx)
      None => if text != "" { return text }
    }
  }
  ""
}

///|
struct StepHeaderMeta {
  fields : Map[String, String]
  parameters : Map[String, String]
  print_settings : Map[String, String]
  raw_lines : Array[String]
}

///|
fn extract_c_comments(text : String) -> Array[String] {
  let blocks : Array[String] = []
  let mut pos = 0
  let n = text.length()
  while pos < n {
    let slice = text.unsafe_substring(start=pos, end=n)
    match slice.find("/*") {
      None => break
      Some(rel_start) => {
        let start = pos + rel_start + 2
        let after = text.unsafe_substring(start~, end=n)
        match after.find("*/") {
          None => break
          Some(rel_end) => {
            blocks.push(text.unsafe_substring(start~, end=start + rel_end))
            pos = start + rel_end + 2
          }
        }
      }
    }
  }
  blocks
}

///|
fn split_once(s : String, sep : String) -> (String, String)? {
  match s.find(sep) {
    Some(idx) =>
      Some(
        (
          s.unsafe_substring(start=0, end=idx),
          s.unsafe_substring(start=idx + sep.length(), end=s.length()),
        ),
      )
    None => None
  }
}

///|
fn parse_step_header_text(head : String) -> StepHeaderMeta {
  let header_text = match head.find("ENDSEC;") {
    Some(idx) => head.unsafe_substring(start=0, end=idx)
    None => head
  }
  let comments = extract_c_comments(header_text)
  let fields : Map[String, String] = Map([])
  let parameters : Map[String, String] = Map([])
  let print_settings : Map[String, String] = Map([])
  let raw_lines : Array[String] = []
  let field_map : Map[String, String] = Map([
    ("repository", "repository"),
    ("example", "example"),
    ("command", "command"),
    ("version", "version"),
    ("cad version", "version"),
    ("component", "component"),
    ("standard", "standard"),
    ("family", "family"),
    ("size", "size"),
  ])
  for block in comments {
    let mut in_params = false
    for raw_view in block.split("\n") {
      let raw = raw_view.to_owned()
      let stripped = raw.trim().to_owned()
      if stripped == "" {
        continue
      }
      raw_lines.push(stripped)
      if stripped.has_prefix("maker=") {
        for part_view in stripped.split(";") {
          let kv = part_view.trim().to_owned()
          match split_once(kv, "=") {
            Some((k0, v0)) => {
              let k = k0.trim().to_owned()
              let v = v0.trim().to_owned()
              if k != "" && v != "" {
                print_settings.set(k, v)
                parameters.set(k, v)
              }
            }
            None => ()
          }
        }
        continue
      }
      if stripped == "Parameters:" {
        in_params = true
        continue
      }
      if in_params {
        if raw.has_prefix("    ") ||
          raw.has_prefix("\t") ||
          stripped.has_prefix("--") {
          match split_once(stripped, "=") {
            Some((k0, v0)) => {
              parameters.set(k0.trim().to_owned(), v0.trim().to_owned())
              continue
            }
            None => ()
          }
        }
        in_params = false
      }
      if !stripped.has_prefix("http://") && !stripped.has_prefix("https://") {
        match split_once(stripped, ":") {
          Some((k0, v0)) => {
            let norm = k0.trim().to_owned().to_lower()
            let val = v0.trim().to_owned()
            match field_map.get(norm) {
              Some(mapped) =>
                if val != "" {
                  fields.set(mapped, val)
                  continue
                }
              None => ()
            }
          }
          None => ()
        }
      }
      match split_once(stripped, "=") {
        Some((k0, v0)) =>
          if !k0.contains(" ") {
            let val = v0.trim().to_owned()
            if val != "" {
              parameters.set(k0.trim().to_owned(), val)
            }
          }
        None => ()
      }
    }
  }
  { fields, parameters, print_settings, raw_lines, }
}

///|
async fn parse_step_header(step_path : String) -> StepHeaderMeta {
  let empty : StepHeaderMeta = {
    fields: Map([]),
    parameters: Map([]),
    print_settings: Map([]),
    raw_lines: [],
  }
  let file = @fs.open(step_path, mode=@fs.Mode::ReadOnly) catch {
    _ => return empty
  }
  let chunk = file.read_some(max_len=65536) catch {
    _ => {
      file.close()
      return empty
    }
  }
  file.close()
  match chunk {
    None => empty
    Some(b) => {
      // Decode ASCII/UTF-8 bytes safely (header is ASCII)
      let sb = StringBuilder(capacity=b.length())
      for i in 0..<b.length() {
        let byte = b[i].to_int()
        if byte < 128 {
          sb.write_char(byte.unsafe_to_char())
        } else {
          sb.write_char('?')
        }
      }
      parse_step_header_text(sb.to_string())
    }
  }
}

///|
fn string_map_to_json(m : Map[String, String]) -> @json.Json {
  let obj : Map[String, @json.Json] = Map([])
  m.each(fn(k, v) { obj.set(k, @json.Json::string(v)) })
  @json.Json::object(obj)
}

///|
fn json_val_to_plain_string(v : @json.Json) -> String {
  match v {
    String(s) => s
    Number(n, repr~) =>
      match repr {
        Some(r) => r
        None => n.to_string()
      }
    True => "True"
    False => "False"
    Null => "None"
    _ => format_json_sorted(v, 0)
  }
}

///|
async fn build_provenance(
  step_path : String,
  quality : String,
  repo_root : String,
  build_dir : String?,
  command_override : String?,
) -> Map[String, @json.Json] {
  let prov : Map[String, @json.Json] = Map([])
  prov.set("schema", @json.Json::string("gmlewis/cad/mesh-provenance@1"))
  prov.set("schema_version", @json.Json::number(1.0))
  prov.set("created_utc", @json.Json::string(utc_now_iso()))
  prov.set("source_step", @json.Json::string(path_basename(step_path)))
  prov.set("source_step_sha256", @json.Json::string(sha256_file(step_path)))
  let mesh_export : Map[String, @json.Json] = Map([
    ("tool", @json.Json::string("solidcraft-cli")),
    ("quality", @json.Json::string(quality)),
    ("lay_on_print_faces", @json.Json::boolean(true)),
  ])
  prov.set("mesh_export", @json.Json::object(mesh_export))

  let merged_params : Map[String, String] = Map([])
  let step_meta = parse_step_header(step_path)
  step_meta.parameters.each(fn(k, v) { merged_params.set(k, v) })
  step_meta.fields.each(fn(k, v) {
    if v != "" {
      prov.set(k, @json.Json::string(v))
    }
  })
  if !step_meta.raw_lines.is_empty() {
    let arr = step_meta.raw_lines.map(fn(s) { @json.Json::string(s) })
    prov.set("step_header_lines", @json.Json::array(arr))
  }
  if !step_meta.print_settings.is_empty() {
    prov.set("print_settings", string_map_to_json(step_meta.print_settings))
  }

  let candidates : Array[String] = []
  match build_dir {
    Some(bd) => candidates.push(bd + "/provenance.json")
    None => ()
  }
  let p1 = path_parent(step_path)
  candidates.push(p1 + "/provenance.json")
  candidates.push(path_parent(p1) + "/provenance.json")
  for cand in candidates {
    if is_regular_file(cand) {
      let text = @fs.read_file(cand).text() catch { _ => continue }
      let parsed = @json.parse(text) catch { _ => continue }
      match parsed {
        Object(loaded) => {
          for
            k in [
              "component", "command", "version", "argv", "elephant_foot_chamfer_mm",
            ] {
            match loaded.get(k) {
              Some(Null) | None => ()
              Some(String("")) => ()
              Some(v) => prov.set(k, v)
            }
          }
          match loaded.get("parameters") {
            Some(Object(pobj)) =>
              pobj.each(fn(pk, pv) {
                merged_params.set(pk, json_val_to_plain_string(pv))
              })
            _ => ()
          }
          break
        }
        _ => ()
      }
    }
  }

  if !merged_params.is_empty() {
    prov.set("parameters", string_map_to_json(merged_params))
  }

  match command_override {
    Some(cmd) => if cmd != "" { prov.set("command", @json.Json::string(cmd)) }
    None => ()
  }

  let has_version = match prov.get("version") {
    Some(String(s)) => s != ""
    _ => false
  }
  if !has_version {
    prov.set("version", @json.Json::string(repo_version(repo_root)))
  }
  let has_command = match prov.get("command") {
    Some(String(s)) => s != ""
    _ => false
  }
  if !has_command {
    prov.set("command", @json.Json::string(@env.args().join(" ")))
  }
  let ginfo = git_info(repo_root)
  if !ginfo.is_empty() {
    prov.set("git", @json.Json::object(ginfo))
  }
  prov
}

///|
fn find_tag_range(
  s : String,
  tag_prefix : String,
  start_pos : Int32,
  end_pos : Int32,
) -> (Int32, Int32)? {
  let limit = if end_pos < s.length() { end_pos } else { s.length() }
  let mut pos = start_pos
  while pos < limit {
    let slice = s.unsafe_substring(start=pos, end=limit)
    match slice.find(tag_prefix) {
      None => return None
      Some(rel) => {
        let abs = pos + rel
        let after_idx = abs + tag_prefix.length()
        if after_idx < limit {
          let next_ch = s[after_idx].to_int().unsafe_to_char()
          let is_boundary = next_ch == ' ' ||
            next_ch == '\t' ||
            next_ch == '\n' ||
            next_ch == '\r' ||
            next_ch == '>' ||
            next_ch == '/'
          if !is_boundary {
            pos = after_idx
            continue
          }
        }
        let rest = s.unsafe_substring(start=after_idx, end=limit)
        match rest.find(">") {
          None => return None
          Some(gt_rel) => return Some((abs, after_idx + gt_rel + 1))
        }
      }
    }
  }
  None
}

///|
fn parse_xml_attrs(tag_body : String) -> Map[String, String] {
  let attrs : Map[String, String] = Map([])
  let chars = tag_body.to_array()
  let n = chars.length()
  let mut i = 0
  while i < n {
    while i < n &&
          (
            chars[i] == ' ' ||
            chars[i] == '\t' ||
            chars[i] == '\n' ||
            chars[i] == '\r' ||
            chars[i] == '/'
          ) {
      i += 1
    }
    let name_start = i
    while i < n &&
          chars[i] != '=' &&
          chars[i] != ' ' &&
          chars[i] != '\t' &&
          chars[i] != '>' &&
          chars[i] != '/' {
      i += 1
    }
    if i >= n || chars[i] != '=' {
      i += 1
      continue
    }
    let name = tag_body.unsafe_substring(start=name_start, end=i)
    i += 1
    if i < n && chars[i] == '"' {
      i += 1
      let val_start = i
      while i < n && chars[i] != '"' {
        i += 1
      }
      let val = tag_body.unsafe_substring(start=val_start, end=i)
      if name != "" {
        attrs.set(name, val)
      }
      if i < n {
        i += 1
      }
    }
  }
  attrs
}

///|
fn strip_managed_metadata(
  header_slice : String,
  managed_names : Map[String, Bool],
) -> String {
  let sb = StringBuilder()
  let n = header_slice.length()
  let mut pos = 0
  while pos < n {
    let slice = header_slice.unsafe_substring(start=pos, end=n)
    match slice.find("<metadata") {
      None => {
        sb.write_string(slice)
        break
      }
      Some(rel_open) => {
        let open_abs = pos + rel_open
        let after_open = header_slice.unsafe_substring(start=open_abs, end=n)
        match after_open.find("</metadata>") {
          None => {
            sb.write_string(slice)
            break
          }
          Some(rel_close) => {
            let close_end = open_abs + rel_close + "</metadata>".length()
            let tag_end_rel = after_open.find(">").unwrap_or(0)
            let open_tag = after_open.unsafe_substring(
              start="<metadata".length(),
              end=tag_end_rel,
            )
            let attrs = parse_xml_attrs(open_tag)
            let should_strip = match attrs.get("name") {
              Some(name) => managed_names.contains(name)
              None => false
            }
            if should_strip {
              // Trim preceding whitespace on the same line/gap before `<metadata`
              let mut prefix_end = open_abs
              while prefix_end > pos {
                let c = header_slice[prefix_end - 1].to_int().unsafe_to_char()
                if c == ' ' || c == '\t' || c == '\n' || c == '\r' {
                  prefix_end -= 1
                } else {
                  break
                }
              }
              sb.write_string(
                header_slice.unsafe_substring(start=pos, end=prefix_end),
              )
            } else {
              sb.write_string(
                header_slice.unsafe_substring(start=pos, end=close_end),
              )
            }
            pos = close_end
          }
        }
      }
    }
  }
  sb.to_string()
}

///|
fn rfind_str(
  s : String,
  needle : String,
  start_pos : Int32,
  end_pos : Int32,
) -> Int32? {
  let mut pos = start_pos
  let mut last : Int32? = None
  while pos < end_pos {
    let slice = s.unsafe_substring(start=pos, end=end_pos)
    match slice.find(needle) {
      None => break
      Some(rel) => {
        let abs = pos + rel
        last = Some(abs)
        pos = abs + 1
      }
    }
  }
  last
}

///|
fn find_max_object_id(body : String) -> Int32 {
  let mut max_id = 0
  let n = body.length()
  let mut pos = 0
  while pos < n {
    let slice = body.unsafe_substring(start=pos, end=n)
    match slice.find("<object") {
      None => break
      Some(rel) => {
        let abs = pos + rel
        let after = abs + "<object".length()
        if after < n {
          let ch = body[after].to_int().unsafe_to_char()
          if ch == ' ' || ch == '\t' || ch == '\n' || ch == '\r' {
            let rest = body.unsafe_substring(start=after, end=n)
            match rest.find(">") {
              Some(gt) => {
                let attrs = parse_xml_attrs(
                  rest.unsafe_substring(start=0, end=gt),
                )
                match attrs.get("id") {
                  Some(id_str) => {
                    let oid = @string.parse_int(id_str) catch { _ => 0 }
                    if oid > max_id {
                      max_id = oid
                    }
                  }
                  None => ()
                }
                pos = after + gt + 1
                continue
              }
              None => break
            }
          }
        }
        pos = after
      }
    }
  }
  max_id
}

///|
fn extract_build_items(build_inner : String) -> Array[Map[String, String]] {
  let items : Array[Map[String, String]] = []
  let n = build_inner.length()
  let mut pos = 0
  while pos < n {
    let slice = build_inner.unsafe_substring(start=pos, end=n)
    match slice.find("<item") {
      None => break
      Some(rel) => {
        let abs = pos + rel
        let after = abs + "<item".length()
        if after < n {
          let ch = build_inner[after].to_int().unsafe_to_char()
          if ch == ' ' || ch == '\t' || ch == '\n' || ch == '\r' || ch == '>' {
            let rest = build_inner.unsafe_substring(start=after, end=n)
            match rest.find(">") {
              Some(gt) => {
                let attrs = parse_xml_attrs(
                  rest.unsafe_substring(start=0, end=gt),
                )
                if attrs.contains("objectid") {
                  items.push(attrs)
                }
                pos = after + gt + 1
                continue
              }
              None => break
            }
          }
        }
        pos = after
      }
    }
  }
  items
}

///|
fn prov_str(prov : Map[String, @json.Json], key : String) -> String {
  match prov.get(key) {
    Some(String(s)) => s
    Some(Number(n, repr~)) =>
      match repr {
        Some(r) => r
        None => n.to_string()
      }
    _ => ""
  }
}

///|
fn splice_3dmodel_xml(
  data : String,
  prov : Map[String, @json.Json],
  assembly_name : String,
) -> String {
  let model_range = match find_tag_range(data, "<model", 0, 16384) {
    Some(r) => r
    None => return data
  }
  let model_end = model_range.1
  let header_end = match find_tag_range(data, "<resources", model_end, 65536) {
    Some((res_start, _)) => res_start
    None => model_end
  }
  let header_slice = data.unsafe_substring(start=model_end, end=header_end)

  let ver_raw = prov_str(prov, "version")
  let version = if ver_raw != "" { ver_raw } else { "unknown" }
  let desc_parts : Array[String] = ["Version: \{version}"]
  let cmd_str = prov_str(prov, "command")
  if cmd_str != "" {
    desc_parts.push("Command: \{cmd_str}")
  }
  let git_obj = match prov.get("git") {
    Some(Object(g)) => Some(g)
    _ => None
  }
  match git_obj {
    Some(g) => {
      let short_c = prov_str(g, "short_commit")
      if short_c != "" {
        let dirty = match g.get("dirty") {
          Some(True) => " (dirty)"
          _ => ""
        }
        desc_parts.push("Git: \{short_c}\{dirty}")
      }
    }
    None => ()
  }
  match prov.get("elephant_foot_chamfer_mm") {
    Some(Null) | None => ()
    Some(v) =>
      desc_parts.push("BottomChamferMM: \{json_val_to_plain_string(v)}")
  }

  let title_val = {
    let s = prov_str(prov, "source_step")
    if s != "" {
      s
    } else {
      assembly_name
    }
  }
  let raw_entries : Array[(String, String)] = [
    ("Title", title_val),
    ("Application", "gmlewis/cad \{version} / solidcraft-cli"),
    ("CreationDate", prov_str(prov, "created_utc")),
    ("Description", desc_parts.join(" | ")),
    ("MoonBit:Version", version),
  ]
  if cmd_str != "" {
    raw_entries.push(("MoonBit:Command", cmd_str))
  }
  let comp_str = prov_str(prov, "component")
  if comp_str != "" {
    raw_entries.push(("MoonBit:Component", comp_str))
  }
  match prov.get("parameters") {
    Some(Object(pobj)) =>
      if !pobj.is_empty() {
        raw_entries.push(
          (
            "MoonBit:Parameters",
            format_json_sorted(@json.Json::object(pobj), 0),
          ),
        )
      }
    _ => ()
  }
  match prov.get("print_settings") {
    Some(Object(settings)) =>
      if !settings.is_empty() {
        let cad_map = [
          ("maker", "CadMaker"),
          ("layer_height_mm", "CadLayerHeightMm"),
          ("infill_pct", "CadInfillPct"),
          ("support", "CadSupport"),
          ("nozzle_mm", "CadNozzleMm"),
        ]
        for pair in cad_map {
          let val = prov_str(settings, pair.0)
          if val != "" {
            raw_entries.push((pair.1, val))
          }
        }
      }
    _ => ()
  }
  match git_obj {
    Some(g) => {
      let full_c = prov_str(g, "commit")
      if full_c != "" {
        let dirty = match g.get("dirty") {
          Some(True) => " (dirty)"
          _ => ""
        }
        raw_entries.push(("MoonBit:GitCommit", "\{full_c}\{dirty}"))
      }
    }
    None => ()
  }
  let sha_str = prov_str(prov, "source_step_sha256")
  if sha_str != "" {
    raw_entries.push(("MoonBit:SourceStepSHA256", sha_str))
  }

  let entries = raw_entries.filter(fn(pair) { pair.1 != "" })
  let managed_names : Map[String, Bool] = Map([])
  for pair in entries {
    managed_names.set(pair.0, true)
  }

  let cleaned_header = strip_managed_metadata(header_slice, managed_names)
  let meta_sb = StringBuilder()
  for pair in entries {
    meta_sb.write_string(
      "\n  <metadata name=\"\{xml_escape(pair.0)}\">\{xml_escape(pair.1)}</metadata>",
    )
  }
  let prefix = data.unsafe_substring(start=0, end=model_end) +
    meta_sb.to_string() +
    cleaned_header
  let body_and_tail = data.unsafe_substring(start=header_end, end=data.length())

  let tail_scan_start = if body_and_tail.length() > 131072 {
    body_and_tail.length() - 131072
  } else {
    0
  }
  let build_open = match
    find_tag_range(
      body_and_tail,
      "<build",
      tail_scan_start,
      body_and_tail.length(),
    ) {
    Some(r) => r
    None => return prefix + body_and_tail
  }
  let after_build_open = body_and_tail.unsafe_substring(
    start=build_open.1,
    end=body_and_tail.length(),
  )
  let build_close_rel = match after_build_open.find("</build>") {
    Some(r) => r
    None => return prefix + body_and_tail
  }
  let build_inner = after_build_open.unsafe_substring(
    start=0,
    end=build_close_rel,
  )
  let build_end = build_open.1 + build_close_rel + "</build>".length()

  let items = extract_build_items(build_inner)
  if items.length() <= 1 {
    return prefix + body_and_tail
  }

  let res_close = match
    rfind_str(body_and_tail, "</resources>", tail_scan_start, build_open.0) {
    Some(idx) => idx
    None =>
      match rfind_str(body_and_tail, "</resources>", 0, build_open.0) {
        Some(idx) => idx
        None => return prefix + body_and_tail
      }
  }

  let max_id = find_max_object_id(body_and_tail)
  let assembly_id = (max_id + 1).to_string()
  let comp_lines : Array[String] = []
  for it in items {
    let oid = it.get("objectid").unwrap_or("")
    let extra = match it.get("transform") {
      Some(tr) => " transform=\"\{xml_escape(tr)}\""
      None => ""
    }
    comp_lines.push(
      "      <component objectid=\"\{xml_escape(oid)}\"\{extra}/>",
    )
  }
  let asm_xml = "\n  <object id=\"\{assembly_id}\" type=\"model\" name=\"\{xml_escape(assembly_name)}\">\n    <components>\n" +
    comp_lines.join("\n") +
    "\n    </components>\n  </object>\n"
  let new_build = "<build>\n    <item objectid=\"\{assembly_id}\"/>\n  </build>"

  prefix +
  body_and_tail.unsafe_substring(start=0, end=res_close) +
  asm_xml +
  body_and_tail.unsafe_substring(start=res_close, end=build_open.0) +
  new_build +
  body_and_tail.unsafe_substring(start=build_end, end=body_and_tail.length())
}

///|
async fn inject_3mf_provenance(
  three_mf_path : String,
  prov : Map[String, @json.Json],
) -> Unit {
  let abs_3mf = resolve_abs_path(three_mf_path)
  let tmp_zip = abs_3mf + ".tmp"
  let tmpdir = @fs.tmpdir(prefix="sc-3mf-prov-") catch { _ => return }
  let (unzip_code, _u_out, _u_err) = @process.collect_output("unzip", [
    "-q", "-o", abs_3mf, "-d", tmpdir,
  ]) catch {
    _ => {
      @fs.rmdir(tmpdir, recursive=true, allow_missing=true) catch {
        _ => ()
      }
      return
    }
  }
  if unzip_code != 0 {
    @fs.rmdir(tmpdir, recursive=true, allow_missing=true) catch {
      _ => ()
    }
    return
  }

  // Locate 3D/3dmodel.model (standard path)
  let model_candidates = [
    tmpdir + "/3D/3dmodel.model",
    tmpdir + "/3d/3dmodel.model",
  ]
  for cand in model_candidates {
    if is_regular_file(cand) {
      let xml_text = @fs.read_file(cand).text() catch { _ => "" }
      if xml_text != "" {
        let spliced = splice_3dmodel_xml(
          xml_text,
          prov,
          path_stem(three_mf_path),
        )
        @fs.write_file(cand, spliced, create_mode=CreateOrTruncate) catch {
          _ => ()
        }
      }
      break
    }
  }

  @fs.mkdir(tmpdir + "/Metadata", recursive=true, allow_exist=true) catch {
    _ => ()
  }
  let prov_json = format_json_sorted(@json.Json::object(prov), 2) + "\n"
  @fs.write_file(
    tmpdir + "/" + PROVENANCE_MEMBER,
    prov_json,
    create_mode=CreateOrTruncate,
  ) catch {
    _ => ()
  }

  @fs.remove(tmp_zip, allow_missing=true) catch {
    _ => ()
  }
  let (zip_code, _z_out, _z_err) = @process.collect_output(
    "zip",
    ["-1", "-q", "-r", tmp_zip, "."],
    cwd=tmpdir,
  ) catch {
    _ => (1, "", "")
  }
  @fs.rmdir(tmpdir, recursive=true, allow_missing=true) catch {
    _ => ()
  }
  if zip_code == 0 && is_regular_file(tmp_zip) {
    @fs.rename(tmp_zip, abs_3mf, replace=true) catch {
      _ => ()
    }
  } else {
    @fs.remove(tmp_zip, allow_missing=true) catch {
      _ => ()
    }
  }
}

///|
async fn read_3mf_provenance(three_mf_path : String) -> @json.Json? {
  let (code, stdout, _stderr) = @process.collect_output("unzip", [
    "-p",
    three_mf_path,
    PROVENANCE_MEMBER,
  ]) catch {
    _ => return None
  }
  if code != 0 {
    return None
  }
  let text = (stdout.text() catch { _ => "" }).trim().to_owned()
  if text == "" {
    return None
  }
  let parsed = @json.parse(text) catch { _ => return None }
  Some(parsed)
}

///|
async fn is_large_or_cartridge(step_path : String) -> Bool {
  if path_basename(step_path).contains("CARTRIDGE") {
    return true
  }
  let size = @fs.file_size(step_path) catch { _ => 0L }
  size > FAST_MAX_BYTES
}

///|
async fn export_3mf_via_occt(
  step_path : String,
  out_path : String,
  timeout_sec : Double,
  repo_root : String,
  build_dir : String?,
  command_override : String?,
) -> (Bool, String) {
  @fs.remove(out_path, allow_missing=true) catch {
    _ => ()
  }
  let abs_step = resolve_abs_path(step_path)
  let abs_out = resolve_abs_path(out_path)
  let args : Array[String] = [
    "run",
    "--release",
    "scripts/step-to-3mf",
    "--",
    "--deflection",
    OCCT_CARTRIDGE_DEFLECTION_MM,
    abs_step,
    abs_out,
  ]
  match command_override {
    Some(cmd) =>
      if cmd != "" {
        args.push("--command")
        args.push(cmd)
      }
    None => ()
  }
  let timeout_ms = (timeout_sec * 1000.0).to_int()
  let res = @async.with_timeout_opt(timeout_ms, async fn() {
    @process.collect_output("moon", args, cwd=repo_root)
  }) catch {
    err => return (false, "scripts/step-to-3mf: \{err}")
  }
  let (code, stdout, stderr) = match res {
    Some(triple) => triple
    None =>
      return (false, "moonbit step-to-3mf timed out after \{timeout_sec} s")
  }
  let out_size = @fs.file_size(abs_out) catch { _ => 0L }
  if code != 0 || !is_regular_file(abs_out) || out_size == 0L {
    let err_s = (stderr.text() catch { _ => "" }).trim().to_owned()
    let out_s = (stdout.text() catch { _ => "" }).trim().to_owned()
    let detail = if err_s != "" { err_s } else { out_s }
    return (false, "scripts/step-to-3mf: \{detail}")
  }
  let qual = "deflection=\{OCCT_CARTRIDGE_DEFLECTION_MM}mm"
  let prov = build_provenance(
    step_path, qual, repo_root, build_dir, command_override,
  )
  let occt_export : Map[String, @json.Json] = Map([
    (
      "tool",
      @json.Json::string(
        "moonbit+occt (deflection=\{OCCT_CARTRIDGE_DEFLECTION_MM}mm)",
      ),
    ),
    ("quality", @json.Json::string(qual)),
    ("lay_on_print_faces", @json.Json::boolean(false)),
  ])
  prov.set("mesh_export", @json.Json::object(occt_export))
  inject_3mf_provenance(out_path, prov)
  (true, "")
}

///|
struct ExportOutcome {
  step : String
  written : Array[String]
  failed : Array[String]
  detail : String
}

///|
async fn export_one(
  tool : String,
  step_path : String,
  formats : Array[String],
  quality : String,
  timeout_sec : Double,
  repo_root : String,
  build_dir : String?,
  command_override : String?,
) -> ExportOutcome {
  let written : Array[String] = []
  let failed : Array[String] = []
  let remaining : Array[String] = []
  for f in formats {
    remaining.push(f)
  }

  if remaining.contains("3mf") && is_large_or_cartridge(step_path) {
    let out_3mf = with_suffix(step_path, ".3mf")
    let (ok, err) = export_3mf_via_occt(
      step_path, out_3mf, timeout_sec, repo_root, build_dir, command_override,
    )
    if ok {
      written.push(out_3mf)
      let next_rem = remaining.filter(fn(f) { f != "3mf" })
      if next_rem.is_empty() {
        return { step: step_path, written, failed, detail: "", }
      }
      remaining.clear()
      for f in next_rem {
        remaining.push(f)
      }
    } else {
      return { step: step_path, written, failed: [out_3mf], detail: err, }
    }
  }

  let script_items : Array[@json.Json] = []
  let insert_params : Map[String, @json.Json] = Map([
    ("path", @json.Json::string(step_path)),
    ("flatten", @json.Json::boolean(true)),
  ])
  script_items.push(
    @json.Json::object(
      Map([
        ("command", @json.Json::string("file.insert_step")),
        ("params", @json.Json::object(insert_params)),
      ]),
    ),
  )

  let outputs : Array[(String, String)] = []
  for fmt in remaining {
    let out = with_suffix(step_path, "." + fmt)
    outputs.push((fmt, out))
    @fs.remove(out, allow_missing=true) catch {
      _ => ()
    }
    let cmd_name = if fmt == "3mf" {
      "file.export_3mf"
    } else {
      "file.export_stl"
    }
    let exp_params : Map[String, @json.Json] = Map([
      ("path", @json.Json::string(out)),
      ("lay_on_print_faces", @json.Json::boolean(true)),
      ("quality", @json.Json::string(quality)),
    ])
    script_items.push(
      @json.Json::object(
        Map([
          ("command", @json.Json::string(cmd_name)),
          ("params", @json.Json::object(exp_params)),
        ]),
      ),
    )
  }

  let tmpdir = @fs.tmpdir(prefix="sc-mesh-export-") catch {
    err => {
      for item in outputs {
        failed.push(item.1)
      }
      return {
        step: step_path,
        written,
        failed,
        detail: "cannot create temp dir: \{err}",
      }
    }
  }
  let script_path = tmpdir + "/script.json"
  let results_path = tmpdir + "/results.json"
  let script_text = format_json_sorted(@json.Json::array(script_items), 2)
  @fs.write_file(script_path, script_text, create_mode=CreateOrTruncate) catch {
    err => {
      @fs.rmdir(tmpdir, recursive=true, allow_missing=true) catch {
        _ => ()
      }
      for item in outputs {
        failed.push(item.1)
      }
      return {
        step: step_path,
        written,
        failed,
        detail: "cannot write script.json: \{err}",
      }
    }
  }

  let timeout_ms = (timeout_sec * 1000.0).to_int()
  let proc_res = @async.with_timeout_opt(timeout_ms, async fn() {
    @process.collect_output(tool, [
      "run", script_path, "--validation", "off", "--quiet", "--results", "--json-out",
      results_path,
    ])
  }) catch {
    err => {
      @fs.rmdir(tmpdir, recursive=true, allow_missing=true) catch {
        _ => ()
      }
      for item in outputs {
        failed.push(item.1)
      }
      return {
        step: step_path,
        written,
        failed,
        detail: "solidcraft-cli: \{err}",
      }
    }
  }
  @fs.rmdir(tmpdir, recursive=true, allow_missing=true) catch {
    _ => ()
  }

  match proc_res {
    None => {
      for item in outputs {
        failed.push(item.1)
      }
      return {
        step: step_path,
        written,
        failed,
        detail: "timed out after \{timeout_sec} s",
      }
    }
    Some((code, stdout, stderr)) =>
      if code != 0 {
        let err_s = (stderr.text() catch { _ => "" }).trim().to_owned()
        let out_s = (stdout.text() catch { _ => "" }).trim().to_owned()
        let detail = if err_s != "" { err_s } else { out_s }
        for item in outputs {
          failed.push(item.1)
        }
        return {
          step: step_path,
          written,
          failed,
          detail: "solidcraft-cli: \{detail}",
        }
      }
  }

  for item in outputs {
    let (fmt, out) = item
    let size = @fs.file_size(out) catch { _ => 0L }
    if is_regular_file(out) && size > 0L {
      if fmt == "3mf" {
        let prov = build_provenance(
          step_path, quality, repo_root, build_dir, command_override,
        )
        inject_3mf_provenance(out, prov)
      }
      written.push(out)
    } else {
      failed.push(out)
    }
  }
  { step: step_path, written, failed, detail: "", }
}

///|
async fn main {
  let args = @env.args()
  let mut target = ""
  let mut inspect = false
  let mut command_override : String? = None
  let mut formats_raw = "3mf,stl"
  let mut quality = "fine"
  let mut fast = false
  let mut timeout_sec = 1800.0
  let mut jobs_opt : Int32? = None
  let mut i = 1
  while i < args.length() {
    let arg = args[i]
    i += 1
    if arg == "-h" || arg == "--help" {
      usage()
      return
    } else if arg == "--inspect" {
      inspect = true
    } else if arg == "--fast" {
      fast = true
    } else if arg == "--command" && i < args.length() {
      command_override = Some(args[i])
      i += 1
    } else if arg == "--formats" && i < args.length() {
      formats_raw = args[i]
      i += 1
    } else if arg == "--quality" && i < args.length() {
      quality = args[i]
      i += 1
    } else if arg == "--timeout" && i < args.length() {
      let v = @string.parse_double(args[i]) catch {
        _ => {
          eprintln("error: invalid --timeout value: \{args[i]}")
          @env.exit(2)
          return
        }
      }
      timeout_sec = v
      i += 1
    } else if arg == "--jobs" && i < args.length() {
      let v = @string.parse_int(args[i]) catch {
        _ => {
          eprintln("error: invalid --jobs value: \{args[i]}")
          @env.exit(2)
          return
        }
      }
      jobs_opt = Some(v)
      i += 1
    } else if arg.has_prefix("-") {
      eprintln("error: unknown option: \{arg}")
      @env.exit(2)
      return
    } else if target == "" {
      target = arg
    } else {
      eprintln("error: unexpected argument: \{arg}")
      @env.exit(2)
      return
    }
  }

  if target == "" {
    usage()
    @env.exit(2)
    return
  }

  if inspect {
    if !is_regular_file(target) {
      eprintln("error: file not found: \{target}")
      @env.exit(2)
      return
    }
    match read_3mf_provenance(target) {
      None => {
        eprintln("no \{PROVENANCE_MEMBER} metadata found in \{target}")
        @env.exit(1)
        return
      }
      Some(prov) => {
        println(format_json_sorted(prov, 2))
        return
      }
    }
  }

  if quality != "standard" && quality != "fine" && quality != "finest" {
    eprintln("error: --quality must be one of standard, fine, finest")
    @env.exit(2)
    return
  }

  let formats : Array[String] = []
  for part in formats_raw.split(",") {
    let f = part.trim().to_owned().to_lower()
    if f != "" {
      formats.push(f)
    }
  }
  let mut bad_format = formats.is_empty()
  for f in formats {
    if f != "3mf" && f != "stl" {
      bad_format = true
    }
  }
  if bad_format {
    eprintln("error: --formats must be a comma-separated subset of 3mf, stl")
    @env.exit(2)
    return
  }

  let mut build_dir : String? = None
  let steps : Array[String] = []
  let target_suffix = path_suffix_lower(target)
  if is_regular_file(target) &&
    (target_suffix == ".step" || target_suffix == ".stp") {
    steps.push(target)
  } else if is_directory(target) {
    build_dir = Some(target)
    let printable = target + "/printable"
    if !is_directory(printable) {
      eprintln("error: no printable/ directory in \{target}")
      @env.exit(2)
      return
    }
    let entries = @fs.readdir(printable, sort=true) catch { _ => [] }
    for name in entries {
      if name.has_suffix(".step") {
        steps.push(printable + "/" + name)
      }
    }
    if steps.is_empty() {
      eprintln("error: no *.step files in \{printable}")
      @env.exit(2)
      return
    }
  } else {
    eprintln("error: build directory or STEP file not found: \{target}")
    @env.exit(2)
    return
  }

  let tool = match find_solidcraft() {
    Some(bin) => bin
    None => {
      eprintln("warning: solidcraft-cli is not on PATH; skipping mesh exports")
      return
    }
  }

  let todo : Array[String] = []
  let skipped : Array[String] = []
  for step in steps {
    if fast && is_large_or_cartridge(step) {
      skipped.push(step)
      continue
    }
    todo.push(step)
  }

  let repo_root = find_repo_root()
  let default_jobs = {
    let ncpu = detect_cpu_count()
    if ncpu < 4 {
      ncpu
    } else {
      4
    }
  }
  let jobs = match jobs_opt {
    Some(j) => if j < 1 { 1 } else { j }
    None => if default_jobs < 1 { 1 } else { default_jobs }
  }

  let start_ms = @async.now()
  let outcomes : Array[ExportOutcome] = if jobs == 1 || todo.length() <= 1 {
    let arr : Array[ExportOutcome] = []
    for step in todo {
      arr.push(
        export_one(
          tool, step, formats, quality, timeout_sec, repo_root, build_dir, command_override,
        ),
      )
    }
    arr
  } else {
    let tasks : Array[async () -> ExportOutcome] = todo.map(fn(step) {
      async fn() {
        export_one(
          tool, step, formats, quality, timeout_sec, repo_root, build_dir, command_override,
        )
      }
    })
    @async.all(tasks[:], max_concurrent=jobs) catch {
      err => {
        eprintln("error: parallel export failed: \{err}")
        @env.exit(1)
        return
      }
    }
  }
  let elapsed_sec = (@async.now() - start_ms).to_double() / 1000.0

  let results_map : Map[String, ExportOutcome] = Map([])
  for o in outcomes {
    results_map.set(o.step, o)
  }

  let written : Array[String] = []
  let failed : Array[String] = []
  for step in steps {
    match results_map.get(step) {
      None => continue
      Some(outcome) => {
        for p in outcome.written {
          written.push(p)
        }
        for p in outcome.failed {
          failed.push(p)
        }
        if outcome.detail != "" {
          eprintln("warning: \{path_basename(step)}: \{outcome.detail}")
        } else if !outcome.failed.is_empty() {
          let names = outcome.failed.map(fn(p) { path_basename(p) }).join(", ")
          eprintln("warning: \{path_basename(step)}: missing output (\{names})")
        }
      }
    }
  }

  for path in written {
    let sz = @fs.file_size(path) catch { _ => 0L }
    let size_kb = sz.to_double() / 1024.0
    println("  \{path} (\{fmt_fixed1(size_kb)} KiB)")
  }
  if !skipped.is_empty() {
    println("Skipped \{skipped.length()} file(s) with --fast.")
  }
  if !failed.is_empty() {
    let total = written.length() + failed.length()
    eprintln("error: \{failed.length()} of \{total} export(s) failed")
    @env.exit(1)
    return
  }
  println(
    "Exported \{written.length()} mesh file(s) from \{todo.length()} part(s) in \{fmt_fixed1(elapsed_sec)} s (\{jobs} worker(s)).",
  )
}
