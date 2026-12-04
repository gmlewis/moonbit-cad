// docs_lint.mbt — lint committed Markdown: preserve the machine-owned Status
// block, reject drifty claims and agent-only instructions, keep example
// READMEs linked to the root status section.

///|
async fn kind_of(path : String) -> @fs.FileKind {
  @fs.kind(path) catch {
    _ => @fs.FileKind::Unknown
  }
}

///|
let status_heading : String = "## Project status"

///|
let version_marker : String = "$ moon version --all"

///|
let status_link : String = "project-status"

///|
let grandiose_phrases : Array[String] = [
  "exact reproduction", "exactly reproduces", "reproduce the source within", "measured geometry",
  "validated against hardware", "precision and exactness",
]

///|
let journaling_phrases : Array[String] = [
  "note that", "not been built yet", "purely theoretical at this point", "has been updated to support",
  "still vendored", "currently in preview", "will support", "vendored:",
]

///|
let agent_only_phrases : Array[String] = [
  "--headless", "agent-cheatsheet", "agents must", "agent must", "raise the solidcraft window",
  "osascript", "open -a solidcraft",
]

///|
let numeric_unit_pattern : String = "\\b[0-9]+(\\.[0-9]+)?[[:space:]]*([mM][mM]3|[mM][mM]³|[mM][mM]|[kK][gG]|[nN]·[mM]|[kK][vV]|:1)\\b"

///|
fn numeric_unit_regex() -> @str.Regex {
  @str.Regex(numeric_unit_pattern) catch {
    err => abort("invalid built-in regex: \{err}")
  }
}

///|
/// Which role a document plays in the link/status rules.
pub(all) enum DocRole {
  /// The root README.md.
  Root
  /// examples/<name>/README.md; must point at the root status section.
  Example
  /// Anything else under docs/ or .github/.
  Other
}

///|
/// One file with its problems.
pub struct LintFinding {
  /// Repo-relative path of the offending file.
  file : String
  /// Human-readable problem descriptions.
  problems : Array[String]
}

///|
/// True when the line opens a Markdown code fence (indented or not).
fn is_fence(line : String) -> Bool {
  line.trim().to_owned().has_prefix("```")
}

///|
/// Blank out fenced code blocks, preserving line count for index math.
fn strip_code_fences(text : String) -> String {
  let out : Array[String] = []
  let mut inside = false
  for line in text.split("\n") {
    let line = line.to_owned()
    if is_fence(line) {
      inside = !inside
      out.push("")
      continue
    }
    out.push(if inside { "" } else { line })
  }

  //
  out.join("\n")
}

///|
/// The line span of the machine-owned Status block, as (first, last) line
/// indices into the file's lines (inclusive), if the marker is present.
fn version_block_span(lines : Array[String]) -> (Int32, Int32)? {
  let mut marker = -1
  for i, line in lines {
    if line.contains(version_marker) {
      marker = i
      break
    }
  }
  if marker < 0 {
    return None
  }
  let mut first = marker
  for i in 0..<marker {
    if lines[i].contains(status_heading) {
      first = i
      // keep scanning: the last occurrence before the marker wins
    }
  }
  // The closing fence is the first ``` at or after the marker line.
  let mut last = lines.length() - 1
  for i in marker..<lines.length() {
    if lines[i].trim().to_owned().has_prefix("```") {
      last = i
      break
    }
  }

  //
  Some((first, last))
}

///|
/// Check one Markdown document. `role` selects the per-role rules.
pub fn check_readme(text : String, role : DocRole) -> Array[String] {
  let problems : Array[String] = []
  let prose = strip_code_fences(text)

  match role {
    Root => {
      if !text.contains(status_heading) {
        problems.push(
          "missing '## Project status' theoretical-design statement",
        )
      }
      if !text.contains(version_marker) {
        problems.push("missing '$ moon version --all' compiler-version block")
      }
    }
    Example =>
      if !text.contains(status_link) {
        problems.push("missing pointer to the root '## Project status'")
      }
    Other => ()
  }

  let raw_lines = text.split("\n").map(fn(l) { l.to_owned() }).collect()
  let lines = prose.split("\n").map(fn(l) { l.to_owned() }).collect()
  match version_block_span(raw_lines) {
    Some((first, last)) =>
      for i in first..<=last {
        if i < lines.length() {
          lines[i] = ""
        }
      }
    None => ()
  }
  let checkable = lines.join("\n")
  let lowered = checkable.to_lower()

  for phrase in grandiose_phrases {
    if lowered.contains(phrase) {
      problems.push("grandiose precision claim: '\{phrase}'")
    }
  }
  for phrase in journaling_phrases {
    if lowered.contains(phrase) {
      problems.push("journaling phrase: '\{phrase}'")
    }
  }
  for phrase in agent_only_phrases {
    if lowered.contains(phrase) {
      problems.push("agent-only instruction in user docs: '\{phrase}'")
    }
  }
  let re = numeric_unit_regex()
  for m in re.find(checkable) {
    problems.push(
      "numeric physical value outside a code fence: '\{m.content().to_owned()}'",
    )
  }

  //
  problems
}

///|
async fn walk_md(
  dir : String,
  wanted : (String) -> DocRole?,
  out : Array[(String, DocRole)],
) -> Unit {
  let entries = @fs.readdir(dir) catch { _ => return }

  //
  for name in entries {
    let path = if dir == "" || dir == "." { name } else { "\{dir}/\{name}" }
    let kind = kind_of(path)
    match kind {
      @fs.FileKind::Directory => walk_md(path, wanted, out)
      _ =>
        match wanted(path) {
          Some(role) => out.push((path, role))
          None => ()
        }
    }
  }
}

///|
/// Collect the documents to check: the root README, every example README,
/// every `docs/*.md`, and every README.md under `.github/`.
pub async fn collect_targets(root : String) -> Array[(String, DocRole)] {
  let targets : Array[(String, DocRole)] = []
  let readme = if root == "" || root == "." {
    "README.md"
  } else {
    root + "/README.md"
  }
  if @fs.exists(readme) {
    targets.push((readme, Root))
  }
  // Every example README, in sorted order.
  let examples_dir = if root == "" || root == "." {
    "examples"
  } else {
    root + "/examples"
  }
  let example_readmes : Array[(String, DocRole)] = []
  match kind_of(examples_dir) {
    @fs.FileKind::Directory => {
      let names = @fs.readdir(examples_dir, sort=true) catch { _ => [] }
      for name in names {
        let dir = "\{examples_dir}/\{name}"
        match kind_of(dir) {
          @fs.FileKind::Directory => {
            let candidate = "\{dir}/README.md"
            if @fs.exists(candidate) {
              example_readmes.push((candidate, Example))
            }
          }
          _ => ()
        }
      }
    }
    _ => ()
  }
  for t in example_readmes {
    targets.push(t)
  }
  // docs/*.md, sorted.
  let docs_dir = if root == "" || root == "." { "docs" } else { root + "/docs" }
  let docs : Array[(String, DocRole)] = []
  match kind_of(docs_dir) {
    @fs.FileKind::Directory => {
      let names = @fs.readdir(docs_dir, sort=true) catch { _ => [] }
      for name in names {
        if name.has_suffix(".md") {
          docs.push(("\{docs_dir}/\{name}", Other))
        }
      }
    }
    _ => ()
  }
  for t in docs {
    targets.push(t)
  }
  // .github/**/README.md, sorted by full path.
  let github_dir = if root == "" || root == "." {
    ".github"
  } else {
    root + "/.github"
  }
  let gh : Array[(String, DocRole)] = []
  if kind_of(github_dir) is @fs.FileKind::Directory {
    walk_md(
      github_dir,
      fn(path) { if path.has_suffix("README.md") { Some(Other) } else { None } },
      gh,
    )
  }
  gh.sort_by(fn(a, b) { if a.0 < b.0 { -1 } else if a.0 > b.0 { 1 } else { 0 } })
  for t in gh {
    targets.push(t)
  }

  //
  targets
}

///|
/// Run the linter over `root`. Returns the process exit code:
/// 0 = clean, 1 = findings, 2 = usage error.
pub async fn docs_main(root : String, json_output : Bool) -> Int32 {
  let targets = collect_targets(root)
  let findings : Array[LintFinding] = []
  for (path, role) in targets {
    let text = @fs.read_file(path).text() catch { _ => continue }
    let problems = check_readme(text, role)
    if !problems.is_empty() {
      findings.push({ file: path, problems, })
    }
  }
  if json_output {
    let entries : Array[@json.Json] = findings.map(fn(f) {
      let map : Map[String, @json.Json] = Map([])
      map["file"] = @json.Json::string(f.file)
      map["problems"] = @json.Json::array(
        f.problems.map(fn(p) { @json.Json::string(p) }),
      )
      @json.Json::object(map)
    })
    let doc : Map[String, @json.Json] = Map([])
    doc["ok"] = @json.Json::boolean(findings.is_empty())
    doc["findings"] = @json.Json::array(entries)
    println(@json.Json::object(doc).stringify(indent=2))
    return if findings.is_empty() { 0 } else { 1 }
  }
  for f in findings {
    println("=== \{f.file} ===")
    for problem in f.problems {
      println("  ERROR: \{problem}")
    }
  }

  //
  if !findings.is_empty() {
    let mut count = 0
    for f in findings {
      count += f.problems.length()
    }
    println("FAILED: \{count} documentation problem(s)")
    1
  } else {
    println("OK: committed Markdown is minimal and user-facing")
    0
  }
}

///|
/// Command-line entrypoint.
pub async fn cli(args : Array[String]) -> Int32 {
  let mut root = "."
  let mut json_output = false
  let mut i = 0
  while i < args.length() {
    let arg = args[i]
    if arg == "--root" {
      if i + 1 >= args.length() {
        println("error: --root requires a directory argument")
        return 2
      }
      root = args[i + 1]
      i += 2
      continue
    } else if arg == "--json" {
      json_output = true
      i += 1
      continue
    } else if arg == "-h" || arg == "--help" {
      println("usage: check_docs.mbtx [--root DIR] [--json]")
      return 0
    } else {
      println("error: unknown argument '\{arg}'")
      return 2
    }
  }

  //
  docs_main(root, json_output)
}
