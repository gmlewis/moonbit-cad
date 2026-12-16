///|
/// Small assertion and process helpers shared by the MoonBit test harnesses
/// under `scripts/`.
pub struct TestRunner {
  priv failures : Array[String]
  priv mut passed : Int32
}

///|
/// Creates an empty test runner.
pub fn TestRunner::new() -> TestRunner {
  { failures: [], passed: 0, }
}

///|
/// Records a check; a false condition appends a readable failure message.
pub fn TestRunner::check(
  self : TestRunner,
  condition : Bool,
  message : String,
) -> Unit {
  if condition {
    self.passed += 1
  } else {
    self.failures.push(message)
  }
}

///|
/// Records a string equality check.
pub fn TestRunner::check_eq(
  self : TestRunner,
  actual : String,
  expected : String,
  message : String,
) -> Unit {
  self.check(
    actual == expected,
    "\{message}: expected \{expected}, got \{actual}",
  )
}

///|
/// Records a substring check.
pub fn TestRunner::check_contains(
  self : TestRunner,
  text : String,
  needle : String,
  message : String,
) -> Unit {
  self.check(text.contains(needle), "\{message}: missing '\{needle}'")
}

///|
/// Number of failed checks recorded so far.
pub fn TestRunner::failure_count(self : TestRunner) -> Int32 {
  self.failures.length()
}

///|
/// Prints the outcome and fails the process when any check failed.
pub fn TestRunner::finish(self : TestRunner, suite : String) -> Unit raise {
  if self.failures.is_empty() {
    println("OK: \{suite} (\{self.passed} checks)")
  } else {
    for failure in self.failures {
      println("FAIL: \{failure}")
    }
    fail("\{suite}: \{self.failures.length()} failure(s)")
  }
}

///|
/// Runs `program` with `args` in the current directory and captures stdout
/// and stderr as text. Raises with a readable message when spawning fails.
pub async fn run_capture(
  program : String,
  args : Array[String],
) -> (Int32, String, String) {
  let (code, stdout, stderr) = @process.collect_output(program, args) catch {
    err => fail("cannot run \{program}: \{err}")
  }
  let out_text = stdout.text() catch { err => fail("stdout decode: \{err}") }
  let err_text = stderr.text() catch { err => fail("stderr decode: \{err}") }
  (code, out_text, err_text)
}

///|
/// Runs `program` with `args` in `cwd` and captures stdout and stderr.
pub async fn run_capture_in(
  cwd : String,
  program : String,
  args : Array[String],
) -> (Int32, String, String) {
  let (code, stdout, stderr) = @process.collect_output(program, args, cwd~) catch {
    err => fail("cannot run \{program} in \{cwd}: \{err}")
  }
  let out_text = stdout.text() catch { err => fail("stdout decode: \{err}") }
  let err_text = stderr.text() catch { err => fail("stderr decode: \{err}") }
  (code, out_text, err_text)
}

///|
/// Runs `program` with `args` and extra environment variables, capturing
/// stdout and stderr.
pub async fn run_capture_env(
  program : String,
  args : Array[String],
  extra_env : Map[String, String],
) -> (Int32, String, String) {
  let (code, stdout, stderr) = @process.collect_output(
    program,
    args,
    extra_env~,
  ) catch {
    err => fail("cannot run \{program}: \{err}")
  }
  let out_text = stdout.text() catch { err => fail("stdout decode: \{err}") }
  let err_text = stderr.text() catch { err => fail("stderr decode: \{err}") }
  (code, out_text, err_text)
}

///|
/// Reads a UTF-8 text file, failing with the path on an IO or decode error.
pub async fn read_text(path : String) -> String {
  @fs.read_file(path).text() catch {
    err => fail("cannot read \{path}: \{err}")
  }
}

///|
/// Writes a UTF-8 text file, failing with the path on an IO error.
pub async fn write_text(path : String, text : String) -> Unit {
  @fs.write_file(path, text) catch {
    err => fail("cannot write \{path}: \{err}")
  }
}

///|
/// True when `path` exists.
pub async fn exists(path : String) -> Bool {
  @fs.exists(path) catch {
    _ => false
  }
}

///|
/// Sorted directory entries, failing with the path on an IO error.
pub async fn readdir(path : String) -> Array[String] {
  @fs.readdir(path, sort=true) catch {
    err => fail("cannot list \{path}: \{err}")
  }
}

///|
/// True when `path` is a directory.
pub async fn is_dir(path : String) -> Bool {
  let kind = @fs.kind(path, follow_symlink=false) catch {
    _ => @fs.FileKind::Regular
  }
  kind == @fs.FileKind::Directory
}

///|
async fn walk_files_into(dir : String, out : Array[String]) -> Unit {
  for name in readdir(dir) {
    let path = dir + "/" + name
    if is_dir(path) {
      walk_files_into(path, out)
    } else {
      out.push(path)
    }
  }
}

///|
/// Every file below `dir`, as full paths, sorted by directory traversal.
pub async fn list_files_recursive(dir : String) -> Array[String] {
  let out : Array[String] = []
  walk_files_into(dir, out)
  out
}

///|
/// Copies one file byte-for-byte, failing on an IO error.
pub async fn copy_file(src : String, dst : String) -> Unit {
  let data = @fs.read_file(src) catch {
    err => fail("cannot read \{src}: \{err}")
  }
  @fs.write_file(dst, data) catch {
    err => fail("cannot write \{dst}: \{err}")
  }
}

///|
/// Copies a file as UTF-8 text from `src` to `dst`.
pub async fn copy_text(src : String, dst : String) -> Unit {
  write_text(dst, read_text(src))
}

///|
/// Creates a temporary directory and returns its path.
pub async fn temp_dir(prefix : String) -> String {
  @fs.tmpdir(prefix~) catch {
    err => fail("cannot create temp directory: \{err}")
  }
}

///|
/// Removes a file or directory tree, ignoring an absent path.
pub async fn remove_tree(path : String) -> Unit {
  @fs.rmdir(path, recursive=true, allow_missing=true) catch {
    _ => ()
  }
}

///|
/// Builds a JSON object from ordered key/value entries.
pub fn json_object(entries : Array[(String, @json.Json)]) -> @json.Json {
  let map : Map[String, @json.Json] = Map([])
  for entry in entries {
    let (key, value) = entry
    map.set(key, value)
  }
  @json.Json::object(map)
}

///|
/// Looks up `key` in a JSON object.
pub fn json_get(json : @json.Json, key : String) -> @json.Json? {
  match json {
    @json.Json::Object(map) => map.get(key)
    _ => None
  }
}

///|
/// Returns the string value of `key` in a JSON object, if present.
pub fn json_str(json : @json.Json, key : String) -> String? {
  match json_get(json, key) {
    Some(@json.Json::String(value)) => Some(value)
    _ => None
  }
}

///|
/// Returns the numeric value of `key` in a JSON object, if present.
pub fn json_num(json : @json.Json, key : String) -> Double? {
  match json_get(json, key) {
    Some(@json.Json::Number(value, ..)) => Some(value)
    _ => None
  }
}

///|
/// Returns the array value of `key` in a JSON object, if present.
pub fn json_arr(json : @json.Json, key : String) -> Array[@json.Json]? {
  match json_get(json, key) {
    Some(@json.Json::Array(values)) => Some(values)
    _ => None
  }
}

///|
/// Returns the boolean value of `key` in a JSON object, if present.
pub fn json_bool(json : @json.Json, key : String) -> Bool? {
  match json_get(json, key) {
    Some(@json.Json::True) => Some(true)
    Some(@json.Json::False) => Some(false)
    _ => None
  }
}

///|
/// Returns a copy of a JSON object with `key` set to `value`.
pub fn json_set(
  json : @json.Json,
  key : String,
  value : @json.Json,
) -> @json.Json {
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
/// Returns the UTF-8 JSON text of a value, parsing it and failing when invalid.
pub fn json_parse(text : String) -> @json.Json raise {
  @json.parse(text) catch {
    err => fail("invalid JSON: \{err}")
  }
}

///|
/// Compiles a regular expression, failing with a readable message when invalid.
pub fn compile_regex(pattern : String) -> @string.Regex raise {
  @string.Regex::Regex(pattern) catch {
    err => fail("invalid regex '\{pattern}': \{err}")
  }
}
