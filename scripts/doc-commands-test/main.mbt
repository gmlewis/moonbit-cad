///|
fn compile_regex(pattern : String) -> @string.Regex raise {
  @string.Regex::Regex(pattern) catch {
    err => fail("invalid regex '\{pattern}': \{err}")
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
async fn is_symlink(path : String) -> Bool {
  let kind = @fs.kind(path, follow_symlink=false) catch {
    _ => @fs.FileKind::Regular
  }
  kind == @fs.FileKind::SymLink
}

///|
async fn git_paths(pattern : String, cwd : String) -> Array[String] {
  let (code, out, err) = @support.run_capture_in(cwd, "git", [
    "ls-files", "--cached", "--others", "--exclude-standard", pattern,
  ])
  if code != 0 {
    fail("git ls-files failed in \{cwd}: \{err}")
  }
  let seen : Map[String, Bool] = Map([])
  let paths : Array[String] = []
  for raw in out.split("\n") {
    let path = raw.to_owned().trim().to_owned()
    let full = if cwd == "." { path } else { cwd + "/" + path }
    if path != "" && !seen.contains(path) && @support.exists(full) {
      seen.set(path, true)
      paths.push(path)
    }
  }
  paths
}

///|
async fn markdown_files() -> Array[String] {
  git_paths("*.md", ".")
}

///|
async fn shell_files() -> Array[String] {
  let files : Array[String] = []
  for path in git_paths("*.sh", ".") {
    if !is_symlink(path) {
      files.push(path)
    }
  }
  files
}

///|
fn normalize_shell_token(token : String) -> String? {
  if token.has_prefix("/path/to/") {
    return None
  }
  let mut current = token
  while true {
    match current.find("/") {
      Some(slash) => {
        let prefix = current[:slash].to_owned()
        if prefix.length() == 0 {
          break
        }
        let first_ok = (prefix[0] >= 'A' && prefix[0] <= 'Z') ||
          prefix[0] == '_'
        let mut rest_ok = first_ok
        for ch in prefix {
          if !((ch >= 'A' && ch <= 'Z') || (ch >= '0' && ch <= '9') || ch == '_') {
            rest_ok = false
          }
        }
        if rest_ok {
          current = current[slash + 1:].to_owned()
        } else {
          break
        }
      }
      None => break
    }
  }
  Some(current)
}

///|
fn string_literals(line : String) -> Array[String] {
  let out : Array[String] = []
  let chars = line.to_array()
  let n = chars.length()
  let mut i = 0
  while i < n {
    if chars[i] == '"' {
      let sb = StringBuilder()
      i += 1
      while i < n && chars[i] != '"' {
        if chars[i] == '\\' && i + 1 < n {
          sb.write_char(chars[i])
          sb.write_char(chars[i + 1])
          i += 2
        } else {
          sb.write_char(chars[i])
          i += 1
        }
      }
      out.push(sb.to_string())
      i += 1
    } else {
      i += 1
    }
  }
  out
}

///|
fn quoted_commands(
  text : String,
  moon_re : @string.Regex,
  py_re : @string.Regex,
  sh_re : @string.Regex,
) -> Array[(Int32, String, String)] {
  let found : Array[(Int32, String, String)] = []
  let mut number = 0
  for line in text.split("\n") {
    number += 1
    for m in moon_re.find(line) {
      match m.group(1) {
        Some(token) => found.push((number, "moon", token.to_owned()))
        None => ()
      }
    }
    for m in py_re.find(line) {
      found.push((number, "file", m.content().to_owned()))
    }
    for m in sh_re.find(line) {
      found.push((number, "file", m.content().to_owned()))
    }
  }
  found
}

///|
async fn resolves(doc : String, kind : String, token : String) -> Bool {
  if kind == "moon" {
    if token.has_suffix(".mbtx") {
      return @support.exists(token)
    }
    return @support.exists(token + "/main.mbt") ||
      @support.exists(token + "/moon.pkg")
  }
  if token.has_prefix("/") {
    return @support.exists(token)
  }
  let path = if token.has_prefix("./") { token[2:].to_owned() } else { token }
  if @support.exists(path) {
    return true
  }
  @support.exists(dirname(doc) + "/" + path)
}

///|
fn allow_key(doc : String, token : String) -> (String, String) {
  let parts : Array[String] = []
  for part in doc.split("/") {
    parts.push(part.to_owned())
  }
  let skill = if parts.length() > 3 && parts[0] == ".claude" {
    parts[2]
  } else {
    doc
  }
  let clean_token = if token.has_prefix("./") {
    token[2:].to_owned()
  } else {
    token
  }
  (skill, clean_token)
}

///|
fn allowlisted(doc : String, token : String) -> Bool {
  let (skill, clean) = allow_key(doc, token)
  skill == "compare-golden" &&
  (
    clean == "compare-golden.sh" ||
    clean == "scripts/compare-golden.sh" ||
    clean == "scripts/measure_step_occt.py" ||
    clean == "scripts/measure_step_features.py" ||
    clean == "scripts/golden_matrix.py" ||
    clean == "scripts/compare_golden.py"
  )
}

///|
struct Patterns {
  moon : @string.Regex
  py : @string.Regex
  sh : @string.Regex
}

///|
fn patterns() -> Patterns raise {
  {
    moon: compile_regex(
      "moon[[:blank:]]+run[[:blank:]]+(scripts/[A-Za-z0-9][A-Za-z0-9_\\-]*(?:\\.[A-Za-z0-9]+)?)",
    ),
    py: compile_regex("[A-Za-z0-9_./\\-]*scripts/[A-Za-z0-9_./\\-]+\\.py"),
    sh: compile_regex(
      "(?:\\.{0,2}/)?(?:[A-Za-z0-9_.\\-]+/)*[A-Za-z0-9_\\-]+\\.sh",
    ),
  }
}

///|
async fn mismatches() -> (Array[String], Map[String, Bool]) {
  let pat = patterns()
  let problems : Array[String] = []
  let used : Map[String, Bool] = Map([])
  let sources : Array[(String, Int32, String)] = []
  for doc in markdown_files() {
    let text = @support.read_text(doc)
    for entry in quoted_commands(text, pat.moon, pat.py, pat.sh) {
      let (number, _, token) = entry
      sources.push((doc, number, token))
    }
  }
  let mut build_line = 0
  for raw_line in @support.read_text("build.mbt").split("\n") {
    build_line += 1
    for literal in string_literals(raw_line.to_owned()) {
      for entry in quoted_commands(literal, pat.moon, pat.py, pat.sh) {
        let (_, _, token) = entry
        sources.push(("build.mbt", build_line, token))
      }
    }
  }
  for script in shell_files() {
    let text = @support.read_text(script)
    for entry in quoted_commands(text, pat.moon, pat.py, pat.sh) {
      let (number, _, token) = entry
      match normalize_shell_token(token) {
        Some(normalized) => sources.push((script, number, normalized))
        None => ()
      }
    }
  }
  for entry in sources {
    let (doc, number, token) = entry
    let (skill, clean) = allow_key(doc, token)
    if allowlisted(doc, token) {
      used.set(skill + "##" + clean, true)
      continue
    }
    let kind = if token.has_prefix("scripts/") &&
      !token.has_suffix(".py") &&
      !token.has_suffix(".sh") {
      "moon"
    } else {
      "file"
    }
    if !resolves(doc, kind, token) {
      problems.push("\{doc}:\{number}: '\{token}' does not exist")
    }
  }
  let allowed : Array[(String, String)] = [
    ("compare-golden", "compare-golden.sh"),
    ("compare-golden", "scripts/compare-golden.sh"),
    ("compare-golden", "scripts/measure_step_occt.py"),
    ("compare-golden", "scripts/measure_step_features.py"),
    ("compare-golden", "scripts/golden_matrix.py"),
    ("compare-golden", "scripts/compare_golden.py"),
  ]
  for entry in allowed {
    let (doc, token) = entry
    if used.get(doc + "##" + token) is None {
      problems.push(
        "\{doc}: allow-list entry '\{token}' is stale; it is no longer quoted",
      )
    }
  }
  (problems, used)
}

///|
async fn moonbit_source_py_tokens() -> Array[(String, Int32, String)] {
  let py_re = compile_regex("[A-Za-z0-9_./\\-]*scripts/[A-Za-z0-9_./\\-]+\\.py")
  let found : Array[(String, Int32, String)] = []
  for path in git_paths("*.mbt", ".") {
    if path.has_prefix("scripts/build-gh-pages/") ||
      path.has_prefix("scripts/test-support/") ||
      (path.has_prefix("scripts/") && path.contains("-test/")) {
      continue
    }
    let text = @support.read_text(path)
    let mut number = 0
    for line in text.split("\n") {
      number += 1
      for m in py_re.find(line) {
        let mut token = m.content().to_owned()
        if token.has_prefix("/") {
          token = token[1:].to_owned()
        }
        found.push((path, number, token))
      }
    }
  }
  found
}

///|
fn markdown_links(text : String) -> Array[(Int32, String)] raise {
  let link_re = compile_regex(
    "!?\\[[^\\]]*\\]\\([[:space:]]*([^)[:space:]]+)(?:[[:space:]]+\"[^\"]*\")?[[:space:]]*\\)",
  )
  let found : Array[(Int32, String)] = []
  let mut number = 0
  for line in text.split("\n") {
    number += 1
    for m in link_re.find(line) {
      match m.group(1) {
        Some(target) => found.push((number, target.to_owned()))
        None => ()
      }
    }
  }
  found
}

///|
async fn link_resolves(doc : String, target : String) -> Bool {
  if target.has_prefix("http://") ||
    target.has_prefix("https://") ||
    target.has_prefix("mailto:") ||
    target.has_prefix("tel:") ||
    target.has_prefix("ftp://") ||
    target.has_prefix("#") {
    return true
  }
  let mut path = target
  match path.find("#") {
    Some(index) => path = path[:index].to_owned()
    None => ()
  }
  match path.find("?") {
    Some(index) => path = path[:index].to_owned()
    None => ()
  }
  if path == "" {
    return true
  }
  if path.has_prefix("/") {
    return @support.exists(path[1:].to_owned())
  }
  @support.exists(dirname(doc) + "/" + path)
}

///|
fn parse_semver(tag : String) -> (Int32, Int32, Int32)? {
  let clean = if tag.has_prefix("v") { tag[1:].to_owned() } else { tag }
  let parts : Array[String] = []
  for part in clean.split(".") {
    parts.push(part.to_owned())
  }
  if parts.length() != 3 {
    return None
  }
  let major : Int32 = @string.parse_int(parts[0]) catch { _ => return None }
  let minor : Int32 = @string.parse_int(parts[1]) catch { _ => return None }
  let patch : Int32 = @string.parse_int(parts[2]) catch { _ => return None }
  Some((major, minor, patch))
}

///|
fn semver_ge(a : (Int32, Int32, Int32), b : (Int32, Int32, Int32)) -> Bool {
  if a.0 != b.0 {
    return a.0 > b.0
  }
  if a.1 != b.1 {
    return a.1 > b.1
  }
  a.2 >= b.2
}

///|
async fn main {
  let runner = @support.TestRunner::new()
  let (problems, _) = mismatches()
  for problem in problems {
    runner.check(false, problem)
  }
  runner.check(problems.is_empty(), "quoted helper commands should exist")

  let converted : Array[(String, String)] = [
    ("validate_step", "validate-step"),
    ("check_explode", "check-explode"),
    ("render_views", "render-views"),
    ("build_gh_pages", "build-gh-pages"),
    ("export_printable_meshes", "export-printable-meshes"),
    ("render_solidcraft", "render-solidcraft"),
    ("check_supplier_links", "check-supplier-links"),
    ("cad_mcp", "cad-mcp"),
    ("schema_test", "schema-test"),
    ("onboarding_test", "onboarding-test"),
    ("doc_commands_test", "doc-commands-test"),
    ("check_explode_test", "check-explode-test"),
    ("explode_wiring_test", "explode-wiring-test"),
    ("plan_files_test", "plan-files-test"),
    ("plan_outputs_test", "plan-outputs-test"),
    ("dev_ux_test", "dev-ux-test"),
    ("mcp_test", "mcp-test"),
    ("cli_contract_test", "cli-contract-test"),
    ("run_solidcraft_live", "run-solidcraft-live"),
  ]
  for entry in converted {
    let (name, pkg_name) = entry
    runner.check(
      @support.exists("scripts/" + pkg_name + "/main.mbt") ||
      @support.exists("scripts/" + pkg_name + "/main.mbtx"),
      "scripts/\{pkg_name} is missing",
    )
    runner.check(
      !@support.exists("scripts/" + name + ".py"),
      "scripts/\{name}.py still exists",
    )
  }

  let roadmap = @support.read_text("ROADMAP.md")
  match roadmap.split_once("## Example inventory") {
    Some((_, rest)) => {
      let body = match rest.split_once("\n## ") {
        Some((section, _)) => section.to_owned()
        None => rest.to_owned()
      }
      let listed_re = compile_regex("`([0-9][0-9]-[a-z0-9\\-]+)`")
      let listed : Array[String] = []
      for m in listed_re.find(body) {
        match m.group(1) {
          Some(name) => listed.push(name.to_owned())
          None => ()
        }
      }
      listed.sort()
      let actual : Array[String] = []
      for entry in @support.readdir("examples") {
        if entry != "common" &&
          @support.exists("examples/" + entry + "/moon.pkg") {
          actual.push(entry)
        }
      }
      actual.sort()
      runner.check(
        listed.join(",") == actual.join(","),
        "ROADMAP example inventory does not match examples/",
      )
    }
    None => runner.check(false, "ROADMAP.md has no example inventory")
  }

  for entry in moonbit_source_py_tokens() {
    let (path, number, token) = entry
    if !resolves(path, "file", token) {
      runner.check(false, "\{path}:\{number}: '\{token}' does not exist")
    }
  }
  runner.check(true, "moonbit source py tokens")

  for doc in markdown_files() {
    let text = @support.read_text(doc)
    for entry in markdown_links(text) {
      let (number, target) = entry
      if !link_resolves(doc, target) {
        runner.check(false, "\{doc}:\{number}: '\{target}' does not resolve")
      }
    }
  }
  runner.check(true, "markdown links")

  let tmp = @support.temp_dir("cad-doc-links-")
  @support.write_text(tmp + "/README.md", "x\n")
  let doc = tmp + "/a/b.md"
  @fs.mkdir(tmp + "/a", recursive=true) catch {
    _ => ()
  }
  @support.write_text(
    doc, "[ok](../README.md) [dead](../missing.md) [web](https://x/y)\n",
  )
  let ok_link = link_resolves(doc, "../README.md")
  let dead_link = link_resolves(doc, "../missing.md")
  let web_link = link_resolves(doc, "https://x/y")
  runner.check(ok_link, "relative link should resolve")
  runner.check(!dead_link, "dead relative link should not resolve")
  runner.check(web_link, "web link should resolve")
  @support.remove_tree(tmp)

  let markdown = markdown_files()
  runner.check(markdown.contains("README.md"), "README.md should be scanned")
  for path in markdown {
    let bad = path.has_prefix("build/") ||
      path.has_prefix("target/") ||
      path.has_prefix("_site/") ||
      path.has_prefix("_build/")
    runner.check(!bad, "ignored tree entered the scan: \{path}")
  }
  let git_tmp = @support.temp_dir("cad-doc-git-")
  let _ = @support.run_capture_in(git_tmp, "git", ["init", "-q"])
  @support.write_text(git_tmp + "/.gitignore", "ignored/\n")
  @fs.mkdir(git_tmp + "/ignored", recursive=true) catch {
    _ => ()
  }
  @support.write_text(git_tmp + "/ignored/bad.md", "python3 scripts/gone.py\n")
  @support.write_text(git_tmp + "/fresh.md", "python3 scripts/gone.py\n")
  let scanned = git_paths("*.md", git_tmp)
  @support.remove_tree(git_tmp)
  runner.check(scanned.contains("fresh.md"), "untracked file should be scanned")
  runner.check(
    !scanned.contains("ignored/bad.md"),
    "ignored file should not be scanned",
  )

  let changelog = @support.read_text("CHANGELOG.md")
  let mut unreleased_count = 0
  for _segment in changelog.split("## [Unreleased]") {
    unreleased_count += 1
  }
  runner.check(
    unreleased_count == 2,
    "CHANGELOG.md must contain exactly one '## [Unreleased]' heading",
  )
  let heading_tags : Array[String] = []
  let mut line_index = 0
  let mut release_index = -1
  let mut unreleased_index = -1
  for line_view in changelog.split("\n") {
    let line = line_view.to_owned().trim().to_owned()
    if line == "## [Unreleased]" && unreleased_index < 0 {
      unreleased_index = line_index
    }
    if line.has_prefix("## [v") {
      let rest = line[4:].to_owned()
      let end = match rest.find("]") {
        Some(index) => index
        None => rest.length()
      }
      let candidate = rest[:end].to_owned()
      if parse_semver(candidate) is Some(_) {
        heading_tags.push(candidate)
        if release_index < 0 {
          release_index = line_index
        }
      }
    } else if line.has_prefix("## v") {
      let rest = line[3:].to_owned()
      let end = match rest.find(" ") {
        Some(index) => index
        None => rest.length()
      }
      let candidate = rest[:end].to_owned()
      if parse_semver(candidate) is Some(_) {
        heading_tags.push(candidate)
        if release_index < 0 {
          release_index = line_index
        }
      }
    }
    line_index += 1
  }
  let (tag_code, tag_out, _) = @support.run_capture("git", [
    "tag", "--list", "v0.2.*",
  ])
  let tags : Array[String] = []
  if tag_code == 0 {
    for raw in tag_out.split("\n") {
      let tag = raw.to_owned().trim().to_owned()
      if tag.has_prefix("v") && parse_semver(tag) is Some(_) {
        tags.push(tag)
      }
    }
  }
  runner.check(
    changelog.has_prefix("# Changelog"),
    "missing '# Changelog' title",
  )
  runner.check(
    changelog.contains("\n## [Unreleased]\n"),
    "missing '## [Unreleased]' section",
  )
  if unreleased_index >= 0 {
    runner.check(
      release_index < 0 || unreleased_index < release_index,
      "'## [Unreleased]' must come before release sections",
    )
  }
  if !tags.is_empty() && !heading_tags.is_empty() {
    let mut oldest = heading_tags[0]
    match parse_semver(oldest) {
      Some(oldest_v) =>
        for tag in heading_tags {
          match parse_semver(tag) {
            Some(tag_v) => if !semver_ge(tag_v, oldest_v) { oldest = tag }
            None => ()
          }
        }
      None => ()
    }
    let oldest_v = parse_semver(oldest).unwrap_or((0, 0, 0))
    let missing : Array[String] = []
    for tag in tags {
      match parse_semver(tag) {
        Some(tag_v) =>
          if semver_ge(tag_v, oldest_v) && !heading_tags.contains(tag) {
            missing.push(tag)
          }
        None => ()
      }
    }
    runner.check(
      missing.is_empty(),
      "CHANGELOG.md has no heading for \{missing.join(", ")}",
    )
  }

  runner.check_eq(
    normalize_shell_token("ROOT/scripts/x.py").unwrap_or(""),
    "scripts/x.py",
    "shell var prefix ROOT",
  )
  runner.check_eq(
    normalize_shell_token("SCRIPT_DIR/scripts/y.sh").unwrap_or(""),
    "scripts/y.sh",
    "shell var prefix SCRIPT_DIR",
  )
  runner.check_eq(
    normalize_shell_token("scripts/z.py").unwrap_or(""),
    "scripts/z.py",
    "no shell var prefix",
  )
  runner.check(
    normalize_shell_token("/path/to/repo/build.sh") is None,
    "placeholder path should normalize to none",
  )
  runner.finish("doc_commands_test")
}
