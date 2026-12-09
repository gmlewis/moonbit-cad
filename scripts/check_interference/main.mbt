///|
/// Headless exact solid-solid interference check for one STEP assembly.
///
/// The component collision package uses conservative oriented bounding boxes.
/// This tool asks SolidCraft's SMLib kernel which solids actually share
/// positive volume. It imports the assembly with `file.insert_step` (flattened
/// to one body per solid) and runs `inspect.interference`, then filters the
/// result by volume and an optional body-name pattern for intentional contacts
/// (fastener-in-hole, welded inserts, print-in-place gear cartridges).
///
/// Usage:
///   moon run scripts/check_interference -- <assembly.step> [--min-volume V]
///     [--exclude-pattern REGEX] [--json OUT.json] [--budget-s S] [--timeout S]
///
/// Exit status: 0 when no unexpected overlap exceeds `--min-volume`, 1 when it
/// does, 2 for a missing file, missing tool, invalid pattern, or kernel error.

///|
fn usage() -> Unit {
  println(
    "usage: moon run scripts/check_interference -- <step> [--min-volume V] [--exclude-pattern REGEX] [--json PATH] [--budget-s S] [--timeout S]",
  )
  println("")
  println("Headless exact solid-solid interference check for a STEP assembly.")
}

///|
enum CharMatcher {
  Any
  Lit(Char)
  Digit(Bool)
  Word(Bool)
  Space(Bool)
  Class(Bool, Array[(Char, Char)])
}

///|
enum ReNode {
  Empty
  AnchorStart
  AnchorEnd
  Atom(CharMatcher)
  Seq(Array[ReNode])
  Alt(Array[ReNode])
  Rep(ReNode, Int32, Int32?)
}

///|
struct Regex {
  root : ReNode
}

///|
struct ReParser {
  chars : Array[Char]
  mut pos : Int32
}

///|
fn to_lower_ascii(ch : Char) -> Char {
  if ch >= 'A' && ch <= 'Z' {
    Int32::unsafe_to_char(ch.to_int() + 32)
  } else {
    ch
  }
}

///|
fn is_digit_char(ch : Char) -> Bool {
  ch >= '0' && ch <= '9'
}

///|
fn is_word_char(ch : Char) -> Bool {
  (ch >= 'a' && ch <= 'z') ||
  (ch >= 'A' && ch <= 'Z') ||
  (ch >= '0' && ch <= '9') ||
  ch == '_'
}

///|
fn is_space_char(ch : Char) -> Bool {
  ch == ' ' || ch == '\t' || ch == '\n' || ch == '\r'
}

///|
fn CharMatcher::matches(self : CharMatcher, ch : Char) -> Bool {
  let lc = to_lower_ascii(ch)
  match self {
    Any => ch != '\n'
    Lit(target) => lc == target
    Digit(neg) => is_digit_char(ch) != neg
    Word(neg) => is_word_char(ch) != neg
    Space(neg) => is_space_char(ch) != neg
    Class(neg, ranges) => {
      let mut found = false
      for pair in ranges {
        if lc >= pair.0 && lc <= pair.1 {
          found = true
          break
        }
      }
      found != neg
    }
  }
}

///|
fn ReParser::peek(self : ReParser) -> Char? {
  if self.pos < self.chars.length() {
    Some(self.chars[self.pos])
  } else {
    None
  }
}

///|
fn ReParser::parse_escape(self : ReParser) -> Result[CharMatcher, String] {
  self.pos += 1
  match self.peek() {
    None => Err("bad escape (end of pattern)")
    Some(ch) => {
      self.pos += 1
      match ch {
        'd' => Ok(Digit(false))
        'D' => Ok(Digit(true))
        'w' => Ok(Word(false))
        'W' => Ok(Word(true))
        's' => Ok(Space(false))
        'S' => Ok(Space(true))
        'n' => Ok(Lit('\n'))
        'r' => Ok(Lit('\r'))
        't' => Ok(Lit('\t'))
        _ => Ok(Lit(to_lower_ascii(ch)))
      }
    }
  }
}

///|
fn ReParser::parse_class(self : ReParser) -> Result[CharMatcher, String] {
  self.pos += 1
  let neg = match self.peek() {
    Some('^') => {
      self.pos += 1
      true
    }
    _ => false
  }
  let ranges : Array[(Char, Char)] = []
  let mut first = true
  while self.pos < self.chars.length() {
    let ch = self.chars[self.pos]
    if ch == ']' && !first {
      self.pos += 1
      return Ok(Class(neg, ranges))
    }
    first = false
    let start_ch = if ch == '\\' {
      self.pos += 1
      if self.pos >= self.chars.length() {
        return Err("unterminated character set")
      }
      let esc = self.chars[self.pos]
      self.pos += 1
      to_lower_ascii(esc)
    } else {
      self.pos += 1
      to_lower_ascii(ch)
    }
    if self.pos + 1 < self.chars.length() &&
      self.chars[self.pos] == '-' &&
      self.chars[self.pos + 1] != ']' {
      self.pos += 1
      let end_raw = self.chars[self.pos]
      let end_ch = if end_raw == '\\' {
        self.pos += 1
        if self.pos >= self.chars.length() {
          return Err("unterminated character set")
        }
        let esc = self.chars[self.pos]
        self.pos += 1
        to_lower_ascii(esc)
      } else {
        self.pos += 1
        to_lower_ascii(end_raw)
      }
      if start_ch > end_ch {
        return Err("bad character range")
      }
      ranges.push((start_ch, end_ch))
    } else {
      ranges.push((start_ch, start_ch))
    }
  }
  Err("unterminated character set")
}

///|
fn ReParser::parse_atom(self : ReParser) -> Result[ReNode, String] {
  match self.peek() {
    None => Err("unexpected end of pattern")
    Some('(') => {
      self.pos += 1
      if self.pos + 1 < self.chars.length() &&
        self.chars[self.pos] == '?' &&
        self.chars[self.pos + 1] == ':' {
        self.pos += 2
      }
      let inner = match self.parse_alt() {
        Ok(n) => n
        Err(e) => return Err(e)
      }
      match self.peek() {
        Some(')') => {
          self.pos += 1
          Ok(inner)
        }
        _ => Err("missing ), unterminated subpattern")
      }
    }
    Some('[') =>
      match self.parse_class() {
        Ok(m) => Ok(Atom(m))
        Err(e) => Err(e)
      }
    Some('\\') =>
      match self.parse_escape() {
        Ok(m) => Ok(Atom(m))
        Err(e) => Err(e)
      }
    Some('.') => {
      self.pos += 1
      Ok(Atom(Any))
    }
    Some('^') => {
      self.pos += 1
      Ok(AnchorStart)
    }
    Some('$') => {
      self.pos += 1
      Ok(AnchorEnd)
    }
    Some('*') | Some('+') | Some('?') => Err("nothing to repeat")
    Some(ch) => {
      self.pos += 1
      Ok(Atom(Lit(to_lower_ascii(ch))))
    }
  }
}

///|
fn ReParser::parse_quantified(self : ReParser) -> Result[ReNode, String] {
  let atom = match self.parse_atom() {
    Ok(n) => n
    Err(e) => return Err(e)
  }
  match self.peek() {
    Some('*') => {
      self.pos += 1
      if self.peek() == Some('?') {
        self.pos += 1
      }
      Ok(Rep(atom, 0, None))
    }
    Some('+') => {
      self.pos += 1
      if self.peek() == Some('?') {
        self.pos += 1
      }
      Ok(Rep(atom, 1, None))
    }
    Some('?') => {
      self.pos += 1
      if self.peek() == Some('?') {
        self.pos += 1
      }
      Ok(Rep(atom, 0, Some(1)))
    }
    _ => Ok(atom)
  }
}

///|
fn ReParser::parse_seq(self : ReParser) -> Result[ReNode, String] {
  let parts : Array[ReNode] = []
  while self.pos < self.chars.length() {
    match self.peek() {
      Some('|') | Some(')') | None => break
      _ =>
        match self.parse_quantified() {
          Ok(node) => parts.push(node)
          Err(e) => return Err(e)
        }
    }
  }
  if parts.length() == 0 {
    Ok(Empty)
  } else if parts.length() == 1 {
    Ok(parts[0])
  } else {
    Ok(Seq(parts))
  }
}

///|
fn ReParser::parse_alt(self : ReParser) -> Result[ReNode, String] {
  let branches : Array[ReNode] = []
  match self.parse_seq() {
    Ok(first) => branches.push(first)
    Err(e) => return Err(e)
  }
  while self.peek() == Some('|') {
    self.pos += 1
    match self.parse_seq() {
      Ok(branch) => branches.push(branch)
      Err(e) => return Err(e)
    }
  }
  if branches.length() == 1 {
    Ok(branches[0])
  } else {
    Ok(Alt(branches))
  }
}

///|
fn compile_regex(pattern : String) -> Result[Regex, String] {
  let parser : ReParser = { chars: pattern.to_array(), pos: 0, }
  let root = match parser.parse_alt() {
    Ok(node) => node
    Err(e) => return Err(e)
  }
  if parser.pos < parser.chars.length() {
    return Err("unbalanced parenthesis")
  }
  Ok({ root, })
}

///|
fn add_pos(positions : Array[Int32], pos : Int32) -> Unit {
  for existing in positions {
    if existing == pos {
      return
    }
  }
  positions.push(pos)
}

///|
fn match_node(node : ReNode, chars : Array[Char], pos : Int32) -> Array[Int32] {
  match node {
    Empty => [pos]
    AnchorStart => if pos == 0 { [pos] } else { [] }
    AnchorEnd => if pos == chars.length() { [pos] } else { [] }
    Atom(matcher) =>
      if pos < chars.length() && matcher.matches(chars[pos]) {
        [pos + 1]
      } else {
        []
      }
    Seq(parts) => {
      let mut current : Array[Int32] = [pos]
      for part in parts {
        let next : Array[Int32] = []
        for p in current {
          for np in match_node(part, chars, p) {
            add_pos(next, np)
          }
        }
        current = next
        if current.length() == 0 {
          break
        }
      }
      current
    }
    Alt(branches) => {
      let out : Array[Int32] = []
      for branch in branches {
        for np in match_node(branch, chars, pos) {
          add_pos(out, np)
        }
      }
      out
    }
    Rep(inner, min_count, max_count) => {
      let results : Array[Int32] = []
      let mut frontier : Array[Int32] = [pos]
      let mut count = 0
      while frontier.length() > 0 {
        if count >= min_count {
          for p in frontier {
            add_pos(results, p)
          }
        }
        match max_count {
          Some(limit) => if count >= limit { break }
          None => ()
        }
        let next : Array[Int32] = []
        for p in frontier {
          for np in match_node(inner, chars, p) {
            if np > p {
              add_pos(next, np)
            }
          }
        }
        frontier = next
        count += 1
      }
      results
    }
  }
}

///|
fn Regex::search(self : Regex, text : String) -> Bool {
  let chars = text.to_array()
  for start in 0..<=chars.length() {
    if match_node(self.root, chars, start).length() > 0 {
      return true
    }
  }
  false
}

///|
fn json_field(val : @json.Json, key : String) -> @json.Json? {
  match val {
    Object(obj) => obj.get(key)
    _ => None
  }
}

///|
fn json_num(val : @json.Json?, default : Double) -> Double {
  match val {
    Some(Number(n, ..)) => n
    _ => default
  }
}

///|
fn json_int(val : @json.Json?, default : Int32) -> Int32 {
  match val {
    Some(Number(n, ..)) => n.to_int()
    _ => default
  }
}

///|
fn json_bool(val : @json.Json?, default : Bool) -> Bool {
  match val {
    Some(True) => true
    Some(False) => false
    _ => default
  }
}

///|
fn json_str(val : @json.Json?, default : String) -> String {
  match val {
    Some(String(s)) => s
    _ => default
  }
}

///|
fn json_array(val : @json.Json?) -> Array[@json.Json] {
  match val {
    Some(Array(a)) => a
    _ => []
  }
}

///|
fn filter_hits(
  result : @json.Json,
  min_volume : Double,
  pattern : Regex?,
) -> (Array[@json.Json], Int32) {
  let hits : Array[@json.Json] = []
  let mut excluded = 0
  for hit in json_array(json_field(result, "interferences")) {
    let volume = json_num(json_field(hit, "volume_mm3"), 0.0)
    if volume <= min_volume {
      continue
    }
    let name_a = json_str(json_field(hit, "a"), "")
    let name_b = json_str(json_field(hit, "b"), "")
    match pattern {
      Some(re) =>
        if re.search(name_a) || re.search(name_b) {
          excluded += 1
          continue
        }
      None => ()
    }
    hits.push(hit)
  }
  hits.sort_by(fn(a, b) {
    let va = json_num(json_field(a, "volume_mm3"), 0.0)
    let vb = json_num(json_field(b, "volume_mm3"), 0.0)
    if va > vb {
      -1
    } else if va < vb {
      1
    } else {
      0
    }
  })
  (hits, excluded)
}

///|
fn format_fixed(value : Double, decimals : Int32) -> String {
  let neg = value < 0.0
  let abs_val = value.abs()
  let mut scale = 1.0
  for _ in 0..<decimals {
    scale = scale * 10.0
  }
  let scaled = (abs_val * scale + 0.5).floor().to_int64()
  let scale_i = scale.to_int64()
  let whole = scaled / scale_i
  let frac = scaled % scale_i
  let frac_str = frac.to_string()
  let pad = decimals - frac_str.length()
  let buf = StringBuilder()
  if neg && scaled != 0L {
    buf.write_char('-')
  }
  buf.write_string(whole.to_string())
  if decimals > 0 {
    buf.write_char('.')
    for _ in 0..<pad {
      buf.write_char('0')
    }
    buf.write_string(frac_str)
  }
  buf.to_string()
}

///|
fn format_g(value : Double) -> String {
  if value == value.trunc() && value.abs() < 1.0e15 {
    value.to_int64().to_string()
  } else {
    value.to_string()
  }
}

///|
fn pad_right_trunc(s : String, width : Int32) -> String {
  let chars = s.to_array()
  let buf = StringBuilder()
  let limit = if chars.length() < width { chars.length() } else { width }
  for i in 0..<limit {
    buf.write_char(chars[i])
  }
  for _ in limit..<width {
    buf.write_char(' ')
  }
  buf.to_string()
}

///|
fn pad_left(s : String, width : Int32) -> String {
  let len = s.length()
  if len >= width {
    return s
  }
  let buf = StringBuilder()
  for _ in len..<width {
    buf.write_char(' ')
  }
  buf.write_string(s)
  buf.to_string()
}

///|
fn format_center(center : @json.Json?) -> String {
  let coords = json_array(center)
  if coords.length() != 3 {
    return "(?, ?, ?)"
  }
  let x = format_fixed(json_num(Some(coords[0]), 0.0), 2)
  let y = format_fixed(json_num(Some(coords[1]), 0.0), 2)
  let z = format_fixed(json_num(Some(coords[2]), 0.0), 2)
  "(\{x}, \{y}, \{z})"
}

///|
fn repeat_char(ch : Char, count : Int32) -> String {
  let buf = StringBuilder()
  for _ in 0..<count {
    buf.write_char(ch)
  }
  buf.to_string()
}

///|
fn print_table(
  step : String,
  result : @json.Json,
  hits : Array[@json.Json],
  min_volume : Double,
) -> Unit {
  let checked = json_int(json_field(result, "checked"), 0)
  let noun = if checked == 1 { "body" } else { "bodies" }
  println("Interference check: \{step}")
  println(
    "  \{checked} solid \{noun} checked; \{hits.length()} unexpected overlap(s) above \{format_g(min_volume)} mm^3",
  )
  if hits.length() > 0 {
    println("")
    println(
      "  \{pad_right_trunc("BODY A", 26)} \{pad_right_trunc("BODY B", 26)} \{pad_left("OVERLAP mm^3", 14)}  CENTER (x, y, z)",
    )
    println("  " + repeat_char('-', 92))
    for hit in hits {
      let name_a = json_str(json_field(hit, "a"), "?")
      let name_b = json_str(json_field(hit, "b"), "?")
      let volume = json_num(json_field(hit, "volume_mm3"), 0.0)
      let vol_str = pad_left(format_fixed(volume, 3), 14)
      let center_str = format_center(json_field(hit, "center"))
      println(
        "  \{pad_right_trunc(name_a, 26)} \{pad_right_trunc(name_b, 26)} \{vol_str}  \{center_str}",
      )
    }
  }
  let unchecked = json_array(json_field(result, "unchecked"))
  if unchecked.length() > 0 {
    println("\n  warning: \{unchecked.length()} pair(s) could not be checked:")
    let limit = if unchecked.length() < 10 { unchecked.length() } else { 10 }
    for i in 0..<limit {
      let entry = unchecked[i]
      let a = json_str(json_field(entry, "a"), "")
      let b = json_str(json_field(entry, "b"), "")
      let reason = json_str(json_field(entry, "reason"), "")
      println("    - \{a} <-> \{b}: \{reason}")
    }
    if unchecked.length() > 10 {
      println("    ... \{unchecked.length() - 10} more")
    }
  }
  if json_bool(json_field(result, "truncated"), false) {
    let skipped = json_int(json_field(result, "skipped_pairs"), 0)
    println("\n  warning: \{skipped} pair(s) skipped at the pair limit")
  }
  if json_bool(json_field(result, "budget_exceeded"), false) {
    println("\n  warning: the time budget ran out; results are partial")
  }
}

///|
fn build_summary_json(
  step : String,
  result : @json.Json,
  hits : Array[@json.Json],
  excluded : Int32,
  min_volume : Double,
  exclude_pattern : String,
) -> @json.Json {
  let obj : Map[String, @json.Json] = Map([
    ("step", @json.Json::string(step)),
    (
      "checked",
      @json.Json::number(json_int(json_field(result, "checked"), 0).to_double()),
    ),
    ("min_volume_mm3", @json.Json::number(min_volume)),
    ("exclude_pattern", @json.Json::string(exclude_pattern)),
    ("interferences", @json.Json::array(hits)),
    ("excluded_count", @json.Json::number(excluded.to_double())),
    (
      "unchecked",
      @json.Json::array(json_array(json_field(result, "unchecked"))),
    ),
    (
      "truncated",
      @json.Json::boolean(json_bool(json_field(result, "truncated"), false)),
    ),
    (
      "budget_exceeded",
      @json.Json::boolean(
        json_bool(json_field(result, "budget_exceeded"), false),
      ),
    ),
  ])
  @json.Json::object(obj)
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
    ""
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
async fn is_executable_file(path : String) -> Bool {
  if !@fs.exists(path) {
    return false
  }
  let kind = @fs.kind(path) catch { _ => return false }
  if kind != Regular {
    return false
  }
  @fs.can_execute(path) catch {
    _ => false
  }
}

///|
async fn find_solidcraft() -> String? {
  let env_vars = @env.get_env_vars()
  match env_vars.get("HOME") {
    Some(home) => {
      let candidate = home + "/tools/bin/solidcraft-cli"
      if is_executable_file(candidate) {
        return Some(candidate)
      }
    }
    None => ()
  }
  match env_vars.get("PATH") {
    Some(path_env) =>
      for dir_view in path_env.split(":") {
        let dir = dir_view.to_owned()
        if dir == "" {
          continue
        }
        let candidate = if dir.has_suffix("/") {
          dir + "solidcraft-cli"
        } else {
          dir + "/solidcraft-cli"
        }
        if is_executable_file(candidate) {
          return Some(candidate)
        }
      }
    None => ()
  }
  None
}

///|
enum InspectionResult {
  Inspected(@json.Json)
  TimedOut
  Failed(String)
}

///|
async fn run_inspection(
  tool : String,
  step : String,
  budget_s : Double,
  timeout : Double,
) -> InspectionResult {
  let script = @json.Json::array([
    @json.Json::object(
      Map([
        ("command", @json.Json::string("file.insert_step")),
        (
          "params",
          @json.Json::object(
            Map([
              ("path", @json.Json::string(step)),
              ("flatten", @json.Json::boolean(true)),
            ]),
          ),
        ),
      ]),
    ),
    @json.Json::object(
      Map([
        ("command", @json.Json::string("inspect.interference")),
        (
          "params",
          @json.Json::object(Map([("budget_s", @json.Json::number(budget_s))])),
        ),
      ]),
    ),
  ])
  let tmp = @fs.tmpdir(prefix="sc-interference-") catch {
    err => return Failed("could not create temp directory: \{err}")
  }
  let script_path = tmp + "/script.json"
  let results_path = tmp + "/results.json"
  @fs.write_file(
    script_path,
    script.stringify(indent=2),
    create_mode=CreateOrTruncate,
  ) catch {
    err => {
      @fs.rmdir(tmp, recursive=true, allow_missing=true) catch {
        _ => ()
      }
      return Failed("could not write script JSON: \{err}")
    }
  }
  let timeout_ms_f = timeout * 1000.0
  let timeout_ms = if timeout_ms_f <= 0.0 {
    1
  } else if timeout_ms_f > 2147483647.0 {
    2147483647
  } else {
    timeout_ms_f.to_int()
  }
  let proc_result = try {
    let res = @async.with_timeout(timeout_ms, async fn() {
      @process.collect_output(tool, [
        "run", script_path, "--validation", "off", "--quiet", "--results", "--json-out",
        results_path,
      ])
    })
    Ok(res)
  } catch {
    @async.TimeoutError => Err("timeout")
    err => Err(err.to_string())
  }
  let outcome = match proc_result {
    Err("timeout") => TimedOut
    Err(msg) => Failed("cannot run solidcraft-cli: \{msg}")
    Ok((code, stdout_data, stderr_data)) =>
      if code != 0 {
        let err_text = stderr_data.text()
        let out_text = stdout_data.text()
        let detail = if err_text.trim() != "" {
          err_text.trim().to_owned()
        } else {
          out_text.trim().to_owned()
        }
        Failed("solidcraft-cli failed (exit \{code}): \{detail}")
      } else if !@fs.exists(results_path) {
        Failed("solidcraft-cli wrote no results JSON")
      } else {
        let body = @fs.read_file(results_path).text() catch {
          err => return Failed("could not read results JSON: \{err}")
        }
        let parsed = @json.parse(body) catch {
          err => return Failed("invalid results JSON: \{err}")
        }
        let items = json_array(Some(parsed))
        let mut found : @json.Json? = None
        let mut idx = items.length() - 1
        while idx >= 0 {
          if json_field(items[idx], "interferences") is Some(_) {
            found = Some(items[idx])
            break
          }
          idx -= 1
        }
        match found {
          Some(res) => Inspected(res)
          None =>
            Failed("no inspect.interference result in solidcraft-cli output")
        }
      }
  }
  @fs.rmdir(tmp, recursive=true, allow_missing=true) catch {
    _ => ()
  }
  outcome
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
  let mut step = ""
  let mut min_volume = 1.0
  let mut exclude_pattern = ""
  let mut json_out : String? = None
  let mut budget_s = 120.0
  let mut timeout = 3600.0
  let mut i = 1
  while i < args.length() {
    let arg = args[i]
    if arg == "-h" || arg == "--help" {
      usage()
      return
    } else if arg == "--min-volume" ||
      arg == "--exclude-pattern" ||
      arg == "--json" ||
      arg == "--budget-s" ||
      arg == "--timeout" {
      if i + 1 >= args.length() {
        eprintln("error: \{arg} requires a value")
        @env.exit(2)
        return
      }
      let val = args[i + 1]
      if arg == "--min-volume" {
        min_volume = @string.parse_double(val) catch {
          _ => {
            eprintln("error: invalid --min-volume: \{val}")
            @env.exit(2)
            return
          }
        }
      } else if arg == "--exclude-pattern" {
        exclude_pattern = val
      } else if arg == "--json" {
        json_out = Some(val)
      } else if arg == "--budget-s" {
        budget_s = @string.parse_double(val) catch {
          _ => {
            eprintln("error: invalid --budget-s: \{val}")
            @env.exit(2)
            return
          }
        }
      } else {
        timeout = @string.parse_double(val) catch {
          _ => {
            eprintln("error: invalid --timeout: \{val}")
            @env.exit(2)
            return
          }
        }
      }
      i += 2
      continue
    } else if arg.has_prefix("--min-volume=") {
      let val = arg[13:].to_owned()
      min_volume = @string.parse_double(val) catch {
        _ => {
          eprintln("error: invalid --min-volume: \{val}")
          @env.exit(2)
          return
        }
      }
    } else if arg.has_prefix("--exclude-pattern=") {
      exclude_pattern = arg[18:].to_owned()
    } else if arg.has_prefix("--json=") {
      json_out = Some(arg[7:].to_owned())
    } else if arg.has_prefix("--budget-s=") {
      let val = arg[11:].to_owned()
      budget_s = @string.parse_double(val) catch {
        _ => {
          eprintln("error: invalid --budget-s: \{val}")
          @env.exit(2)
          return
        }
      }
    } else if arg.has_prefix("--timeout=") {
      let val = arg[10:].to_owned()
      timeout = @string.parse_double(val) catch {
        _ => {
          eprintln("error: invalid --timeout: \{val}")
          @env.exit(2)
          return
        }
      }
    } else if arg.has_prefix("-") {
      eprintln("error: unknown option '\{arg}'")
      @env.exit(2)
      return
    } else if step == "" {
      step = arg
    } else {
      eprintln("error: unexpected argument '\{arg}'")
      @env.exit(2)
      return
    }
    i += 1
  }
  if step == "" {
    usage()
    @env.exit(2)
    return
  }

  let step_exists = @fs.exists(step) &&
    (@fs.kind(step) catch { _ => Unknown }) == Regular
  if !step_exists {
    eprintln("error: STEP file not found: \{step}")
    @env.exit(2)
    return
  }

  let pattern : Regex? = if exclude_pattern != "" {
    match compile_regex(exclude_pattern) {
      Ok(re) => Some(re)
      Err(err) => {
        eprintln("error: invalid --exclude-pattern: \{err}")
        @env.exit(2)
        return
      }
    }
  } else {
    None
  }

  let tool = match find_solidcraft() {
    Some(t) => t
    None => {
      eprintln("error: solidcraft-cli is not on PATH")
      @env.exit(2)
      return
    }
  }

  let result = match run_inspection(tool, step, budget_s, timeout) {
    Inspected(r) => r
    TimedOut => {
      eprintln("error: solidcraft-cli timed out after \{format_g(timeout)} s")
      @env.exit(2)
      return
    }
    Failed(msg) => {
      eprintln("error: \{msg}")
      @env.exit(2)
      return
    }
  }

  let (hits, excluded) = filter_hits(result, min_volume, pattern)
  print_table(step, result, hits, min_volume)
  match json_out {
    None => ()
    Some(out_path) => {
      let parent = path_parent(out_path)
      if parent != "" {
        @fs.mkdir(parent, recursive=true, allow_exist=true) catch {
          err => {
            eprintln("error: could not create directory \{parent}: \{err}")
            @env.exit(2)
            return
          }
        }
      }
      let summary = build_summary_json(
        step, result, hits, excluded, min_volume, exclude_pattern,
      )
      @fs.write_file(
        out_path,
        summary.stringify(indent=2) + "\n",
        create_mode=CreateOrTruncate,
      ) catch {
        err => {
          eprintln("error: could not write \{out_path}: \{err}")
          @env.exit(2)
          return
        }
      }
      println("\n  summary written to \{out_path}")
    }
  }
  if hits.length() > 0 {
    @env.exit(1)
  }
}
