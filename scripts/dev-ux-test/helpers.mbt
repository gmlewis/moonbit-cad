///|
fn compile(pattern : String) -> @string.Regex raise {
  @support.compile_regex(pattern)
}

///|
fn before_status(text : String) -> String {
  match text.split_once("## Status\n") {
    Some((before, _)) => before.to_owned()
    None => text
  }
}

///|
fn markdown_section(text : String, heading : String) -> String {
  let lines = text.split("\n").collect()
  let mut start = -1
  for i in 0..<lines.length() {
    if lines[i].to_owned().trim().to_owned() == heading {
      start = i
      break
    }
  }
  if start < 0 {
    return ""
  }
  let body : Array[String] = []
  let mut i = start + 1
  while i < lines.length() {
    let line = lines[i].to_owned()
    if line.has_prefix("## ") {
      break
    }
    body.push(line)
    i += 1
  }
  body.join("\n")
}

///|
fn is_ident_char(ch : Char) -> Bool {
  (ch >= 'a' && ch <= 'z') ||
  (ch >= 'A' && ch <= 'Z') ||
  (ch >= '0' && ch <= '9') ||
  ch == '_' ||
  ch == '-'
}

///|
fn long_flags(text : String) -> Array[String] {
  let found : Map[String, Bool] = Map([])
  let chars = text.to_array()
  let n = chars.length()
  let mut i = 0
  while i + 2 < n {
    if chars[i] == '-' &&
      chars[i + 1] == '-' &&
      (
        (chars[i + 2] >= 'a' && chars[i + 2] <= 'z') ||
        (chars[i + 2] >= 'A' && chars[i + 2] <= 'Z')
      ) {
      let ok_before = i == 0 || !is_ident_char(chars[i - 1])
      let sb = StringBuilder()
      sb.write_char('-')
      sb.write_char('-')
      let mut j = i + 2
      while j < n && is_ident_char(chars[j]) {
        sb.write_char(chars[j])
        j += 1
      }
      if ok_before {
        found.set(sb.to_string(), true)
      }
      i = j
    } else {
      i += 1
    }
  }
  let result : Array[String] = []
  found.each(fn(flag, _) { result.push(flag) })
  result.sort()
  result
}

///|
fn flags_present(text : String) -> Map[String, Bool] {
  let found : Map[String, Bool] = Map([])
  let chars = text.to_array()
  let n = chars.length()
  let mut i = 0
  while i + 2 < n {
    if chars[i] == '-' &&
      chars[i + 1] == '-' &&
      (
        (chars[i + 2] >= 'a' && chars[i + 2] <= 'z') ||
        (chars[i + 2] >= 'A' && chars[i + 2] <= 'Z')
      ) {
      let ok_before = i == 0 || !is_ident_char(chars[i - 1])
      let sb = StringBuilder()
      sb.write_char('-')
      sb.write_char('-')
      let mut j = i + 2
      while j < n && is_ident_char(chars[j]) {
        sb.write_char(chars[j])
        j += 1
      }
      if ok_before {
        found.set(sb.to_string(), true)
      }
      i = j
    } else {
      i += 1
    }
  }
  found
}

///|
fn strip_exemptions(text : String) -> String raise {
  let out = StringBuilder()
  let mut skipping = false
  let mut found_begin = false
  for line_view in text.split("\n") {
    let line = line_view.to_owned()
    let marker = line.trim().to_owned()
    if marker.has_prefix("// >>> shared-flag exemptions") ||
      marker.has_prefix("# >>> shared-flag exemptions") {
      skipping = true
      found_begin = true
    } else if marker.has_prefix("// <<< shared-flag exemptions") ||
      marker.has_prefix("# <<< shared-flag exemptions") {
      skipping = false
    } else if !skipping {
      out.write_string(line)
      out.write_string("\n")
    }
  }
  if skipping && found_begin {
    fail("unterminated shared-flag exemption block")
  }
  out.to_string()
}

///|
fn is_test_file(path : String) -> Bool {
  if path.has_suffix("_test.py") ||
    path.has_suffix("_test.mbt") ||
    path.has_suffix("_wbtest.mbt") ||
    path.has_suffix("_test.mbtx") {
    return true
  }
  if path.has_prefix("scripts/") &&
    (path.contains("-test/") || path.has_prefix("scripts/test-support/")) &&
    (path.has_suffix(".mbt") || path.has_suffix(".mbtx")) {
    return true
  }
  false
}

///|
async fn read_test_corpus() -> String {
  let (code, out, err) = @support.run_capture("git", [
    "ls-files", "--cached", "--others", "--exclude-standard",
  ])
  if code != 0 {
    fail("git ls-files failed: \{err}")
  }
  let corpus = StringBuilder()
  let seen : Map[String, Bool] = Map([])
  for line in out.split("\n") {
    let path = line.to_owned().trim().to_owned()
    if path == "" || seen.contains(path) || !is_test_file(path) {
      continue
    }
    if !@support.exists(path) {
      continue
    }
    seen.set(path, true)
    let text = @support.read_text(path)
    corpus.write_string(strip_exemptions(text))
    corpus.write_string("\n")
  }
  corpus.to_string()
}

///|
async fn declared_output_flags() -> Array[String] {
  let text = @support.read_text("examples/common/output.mbt")
  let start = match text.find("pub fn with_output_args") {
    Some(index) => index
    None => fail("with_output_args not found")
  }
  let rest = text[start:].to_owned()
  let end = match rest.find("\n}\n") {
    Some(index) => index
    None => fail("with_output_args end not found")
  }
  let body = rest[:end].to_owned()
  let re = compile("spec\\.set\\([[:space:]]*\"([A-Za-z0-9_\\-]+)\"")
  let flags : Array[String] = []
  for m in re.find(body) {
    match m.group(1) {
      Some(name) => flags.push("--" + name.to_owned())
      None => ()
    }
  }
  flags.sort()
  flags
}

///|
async fn cli_long_flags(example : String) -> Array[String] {
  let (code, out, err) = @support.run_capture("moon", [
    "run", example, "--", "--help",
  ])
  if code != 0 {
    fail("moon run \{example} -- --help failed: \{err}")
  }
  long_flags(out)
}

///|
async fn documented_shared_flags() -> Map[String, Bool] {
  let readme = @support.read_text("README.md")
  let readme_flags = long_flags(
    markdown_section(readme, "## Shared output flags"),
  )
  let cheatsheet = @support.read_text("AGENT-CHEATSHEET.md")
  let table_lines : Array[String] = []
  for line in markdown_section(cheatsheet, "## Outputs and CLI").split("\n") {
    let trimmed = line.to_owned().trim_start().to_owned()
    if trimmed.has_prefix("|") {
      table_lines.push(line.to_owned())
    }
  }
  let table_flags = long_flags(table_lines.join("\n"))
  let all : Map[String, Bool] = Map([])
  for flag in readme_flags {
    all.set(flag, true)
  }
  for flag in table_flags {
    all.set(flag, true)
  }
  all
}

///|
fn plan_json_text(layout : String) -> String {
  let template =
    #|{
    #|  "schema": "gmlewis/cad/explode-plan@1",
    #|  "example": "demo",
    #|  "axis": "z",
    #|  "layout": "__LAYOUT__",
    #|  "source": "declared",
    #|  "gap_mm": 0.0,
    #|  "anchor_names": [],
    #|  "anchor_assembled_span_mm": [0.0, 0.0],
    #|  "layers": [
    #|    {
    #|      "index": 0, "side": 1, "label": "a", "reason": "test layer",
    #|      "matched_names": ["a"], "assembled_span_mm": [0.0, 1.0],
    #|      "final_span_mm": [10.0, 11.0], "offset_mm": [0.0, 0.0, 10.0],
    #|      "declared_gap_mm": 0.0, "host": null,
    #|      "slide_mm": [0.0, 0.0, 0.0], "color": null
    #|    }
    #|  ],
    #|  "unmatched": [], "empty_layers": [], "host_violations": [],
    #|  "overlapped_layers": [], "out_of_order": [], "slide_undeclared": []
    #|}
  template.replace(old="__LAYOUT__", new=layout)
}

///|
fn trim_start_spaces(text : String) -> String {
  let chars = text.to_array()
  let mut i = 0
  while i < chars.length() && (chars[i] == ' ' || chars[i] == '\t') {
    i += 1
  }
  text[i:].to_owned()
}

///|
fn has_abort_call(line : String) -> Bool {
  let chars = line.to_array()
  let needle = "abort(".to_array()
  if chars.length() < needle.length() {
    return false
  }
  for i in 0..<=(chars.length() - needle.length()) {
    let mut ok = true
    for j in 0..<needle.length() {
      if chars[i + j] != needle[j] {
        ok = false
      }
    }
    if ok {
      let prev_ok = if i == 0 {
        true
      } else {
        let prev = chars[i - 1]
        !((prev >= 'a' && prev <= 'z') ||
        (prev >= 'A' && prev <= 'Z') ||
        (prev >= '0' && prev <= '9') ||
        prev == '_' ||
        prev == '.')
      }
      if prev_ok {
        return true
      }
    }
  }
  false
}

///|
fn shared_flag_exemptions() -> Map[String, String] {
  // >>> shared-flag exemptions
  let map : Map[String, String] = Map([
    ("bundle", "./build-part.sh writes the ROS 2 bundle; its meshes need OCCT"),
    (
      "print-parts", "baking a part needs scripts/csg_eval.py and OCCT, so only ./build-part.sh runs it",
    ),
    (
      "posed-parts", "scripts/design-check generates posed parts for its interference pass",
    ),
    (
      "eval", "the OCCT boolean evaluation needs python3 + OCP; only the build matrix runs it",
    ),
    (
      "blender", "alias of the bpy writer, whose imported-STEP refusal is covered through --bpy",
    ),
    (
      "blend", "needs the Blender CLI, which the test environment does not provide",
    ),
    ("process", "./build-part.sh passes it for the printable package builds"),
    (
      "bedSize", "used by the bed-fit check inside a package build, which this harness does not run",
    ),
    (
      "threads", "the README pins the override; the threaded writer is covered by MoonBit gear tests",
    ),
    (
      "validate-meshes", "needs --bundle plus an OCCT mesh check, which scripts/validate-step owns",
    ),
    (
      "check-explode", "every generated package goes through it in ./build-part.sh",
    ),
    (
      "no-check-explode", "the default it clears is pinned by test_package_builds_validate_explode_plans_by_default",
    ),
    (
      "audit", "run by `moon run scripts/design-check`, the MoonBit front end for the check",
    ),
    (
      "audit-filter", "run by `moon run scripts/design-check`, the MoonBit front end for the check",
    ),
    (
      "holes", "run by `moon run scripts/design-check`, the MoonBit front end for the check",
    ),
    (
      "min-wall", "run by `moon run scripts/design-check`, the MoonBit front end for the check",
    ),
    (
      "fit", "run by `moon run scripts/design-check`, which shells out to scripts/check_interferences.py",
    ),
    (
      "fit-near", "run by `moon run scripts/design-check`, the MoonBit front end for the check",
    ),
    (
      "fit-radius", "run by `moon run scripts/design-check`, the MoonBit front end for the check",
    ),
  ])
  map
  // <<< shared-flag exemptions
}

///|
fn abort_allowlist() -> Map[String, String] {
  let entries : Array[(String, String, String)] = [
    (
      "examples/14-krc-actuator/main.mbt", "abort(", "asserts that the ISO 4762 screw component has exactly one body; the component name and length are literals in this file",
    ),
    (
      "examples/14-krc-actuator/main.mbt", "Err(_) => abort(\"error: invalid cycloidal disk parameters\")",
      "every cycloidal disk parameter is a literal in this file, so no flag can make the constructor reject them",
    ),
    (
      "examples/14-krc-actuator/main.mbt", "abort(\"error: unknown KRC screw group \" + name)",
      "fastener-schedule typo guard; every screw_group() call passes a literal name from this file",
    ),
  ]
  let map : Map[String, String] = Map([])
  for entry in entries {
    let (path, code, reason) = entry
    map.set(path + "##" + code, reason)
  }
  map
}
