///|
/// Shared helpers for the `gmlewis/cad/cli` program runtime.

///|
/// User-facing CLI failure carrying one clean message (and optional error code).
#derive(Debug)
suberror CliError {
  CliError(String)
}

///|
/// Raises a `CliError` with `message`.
fn[T] cli_fail(message : String) -> T raise CliError {
  raise CliError(message)
}

///|
/// True when `path` exists and is a regular file.
async fn is_regular_file(path : String) -> Bool {
  if !(@fs.exists(path) catch { _ => false }) {
    return false
  }
  let kind = @fs.kind(path) catch { _ => @fs.FileKind::Unknown }
  match kind {
    @fs.FileKind::Regular => true
    _ => false
  }
}

///|
/// True when `path` exists and is a directory.
async fn is_directory(path : String) -> Bool {
  if !(@fs.exists(path) catch { _ => false }) {
    return false
  }
  let kind = @fs.kind(path) catch { _ => @fs.FileKind::Unknown }
  match kind {
    @fs.FileKind::Directory => true
    _ => false
  }
}

///|
/// Returns the final path component of `path`.
fn path_basename(path : String) -> String {
  match path.rev_find("/") {
    Some(index) => path[index + 1:].to_owned()
    None => path
  }
}

///|
/// Returns the parent directory of `path`.
fn path_dirname(path : String) -> String {
  match path.rev_find("/") {
    Some(index) => if index == 0 { "/" } else { path[:index].to_owned() }
    None => "."
  }
}

///|
/// Returns the final path component of `path` without its extension.
fn path_stem(path : String) -> String {
  let name = path_basename(path)
  match name.rev_find(".") {
    Some(index) => if index > 0 { name[:index].to_owned() } else { name }
    None => name
  }
}

///|
/// Expands a leading `~` or `~/` against `$HOME`.
fn expand_tilde(value : String) -> String {
  match @env.get_env_var("HOME") {
    Some(home) if home != "" =>
      if value == "~" {
        home
      } else if value.has_prefix("~/") {
        home + value[1:].to_owned()
      } else {
        value
      }
    _ => value
  }
}

///|
/// Locates the first executable from `names` in `~/tools/bin` or on `PATH`.
async fn find_executable(names : Array[String]) -> String? {
  let home = @env.get_env_var("HOME").unwrap_or("")
  for name in names {
    if home != "" {
      let candidate = home + "/tools/bin/" + name
      if is_regular_file(candidate) &&
        (@fs.can_execute(candidate) catch { _ => false }) {
        return Some(candidate)
      }
    }
    match @env.get_env_var("PATH") {
      Some(path) =>
        for dir in path.split(":") {
          let part = dir.to_owned()
          if part != "" {
            let candidate = part + "/" + name
            if is_regular_file(candidate) &&
              (@fs.can_execute(candidate) catch { _ => false }) {
              return Some(candidate)
            }
          }
        }
      None => ()
    }
  }

  //
  None
}

///|
/// Resolves `path` against the current working directory when relative.
fn absolute_path(path : String) -> String {
  if path.has_prefix("/") {
    path
  } else {
    match @env.current_dir() {
      Some(dir) => dir + "/" + path
      None => path
    }
  }
}

///|
/// Escapes XML special characters.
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
/// Escapes JSON string special characters (without surrounding quotes).
fn json_escape(s : String) -> String {
  let sb = StringBuilder()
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
  sb.to_string()
}

///|
/// Creates the parent directory of `path` when it is missing.
async fn ensure_parent_dir(path : String) -> Unit {
  match path.rev_find("/") {
    Some(index) if index > 0 => {
      let parent = path[:index].to_owned()
      @fs.mkdir(parent, recursive=true, allow_exist=true) catch {
        err => cli_fail("cannot create directory \{parent}: \{err}")
      }
    }
    _ => ()
  }
}

///|
/// Reports the exact written byte count for `path` on stderr.
async fn report_wrote(path : String) -> Unit {
  let size = @fs.file_size(path) catch { _ => 0L }
  eprintln("wrote " + path + ": " + size.to_string() + " bytes")
}

///|
/// Writes `text` to `path` (or stdout when `path` is `"-"`), reporting the
/// exact byte count for files.
async fn write_output_text(path : String, text : String) -> Unit {
  if path == "-" {
    @stdio.stdout.write(text)
    return
  }
  ensure_parent_dir(path)
  @fs.write_file(path, text, create_mode=CreateOrTruncate) catch {
    err => cli_fail("cannot write \{path}: \{err.to_string()}")
  }
  report_wrote(path)
}

///|
/// Runs `program` with `args` and captures stdout/stderr, or `None` when the
/// process could not be started.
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
/// Quotes a string as a single-quoted Python string literal.
fn py_quote(s : String) -> String {
  "'" +
  s.replace_all(old="\\", new="\\\\").replace_all(old="'", new="\\'") +
  "'"
}

///|
/// Builds the one-line `gmlewis/cad/error@1` JSON failure record.
fn error_line_json(code : String, message : String) -> String {
  let folded = message.replace(old="\n", new=" ").trim().to_owned()
  "{\"schema\":\"gmlewis/cad/error@1\",\"code\":" +
  "\"" +
  json_escape(code) +
  "\",\"message\":\"" +
  json_escape(folded) +
  "\"}"
}

///|
/// Prints a CLI failure on stderr (JSON when `json_errors` is set).
fn print_failure(
  json_errors : Bool,
  code~ : String = "cli_error",
  message : String,
) -> Unit {
  if json_errors {
    eprintln(error_line_json(code, message))
  } else {
    eprintln("error: " + message)
  }
}
