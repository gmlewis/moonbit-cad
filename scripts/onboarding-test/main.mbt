///|
fn basename(path : String) -> String {
  match path.rev_find("/") {
    Some(index) => path[index + 1:].to_owned()
    None => path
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
fn quick_start_program(readme : String) -> String? {
  let section = markdown_section(readme, "## Quick start")
  let lines = section.split("\n").collect()
  let mut i = 0
  while i < lines.length() {
    let line = lines[i].to_owned().trim().to_owned()
    if line.has_prefix("```") {
      let info = line[3:].trim().to_owned()
      let is_program_fence = info == "mbt" ||
        info == "moonbit" ||
        info.has_prefix("mbt ") ||
        info.has_prefix("moonbit ")
      let body : Array[String] = []
      i += 1
      while i < lines.length() && !lines[i].to_owned().trim().has_prefix("```") {
        body.push(lines[i].to_owned())
        i += 1
      }
      i += 1
      if is_program_fence {
        let program = body.join("\n")
        if program.contains("fn main") {
          return Some(program)
        }
      }
    } else {
      i += 1
    }
  }
  None
}

///|
async fn latest_released_version() -> String? {
  let text = @support.read_text("CHANGELOG.md")
  for line_view in text.split("\n") {
    let line = line_view.to_owned()
    if line.has_prefix("## [v") {
      let rest = line[5:].to_owned()
      match rest.find("]") {
        Some(end) => return Some(rest[:end].to_owned())
        None => ()
      }
    }
  }
  None
}

///|
async fn template_pin_version() -> String? {
  let text = @support.read_text("templates/starter/moon.mod")
  match text.find("\"gmlewis/cad@") {
    Some(start) => {
      let rest = text[start + 13:].to_owned()
      match rest.find("\"") {
        Some(end) => Some(rest[:end].to_owned())
        None => None
      }
    }
    None => None
  }
}

///|
async fn sync_template_pin() -> String? {
  let released = latest_released_version()
  match released {
    Some(version) => {
      let path = "templates/starter/moon.mod"
      let text = @support.read_text(path)
      match text.find("\"gmlewis/cad@") {
        Some(start) => {
          let rest = text[start + 13:].to_owned()
          match rest.find("\"") {
            Some(end) => {
              let current = rest[:end].to_owned()
              if current != version {
                let updated = text[:start + 13].to_owned() +
                  version +
                  text[start + 13 + end:].to_owned()
                @support.write_text(path, updated)
                println(
                  "onboarding_test: pinned templates/starter/moon.mod to gmlewis/cad@\{version} (was \{current})",
                )
              }
            }
            None => ()
          }
        }
        None => ()
      }
      Some(version)
    }
    None => None
  }
}

///|
fn looks_offline(text : String) -> Bool {
  let lower = text.to_lower()
  let markers = [
    "failed to download", "failed to fetch", "could not resolve", "connection refused",
    "connection reset", "connect timeout", "connection timed out", "network is unreachable",
    "no such host", "temporary failure in name resolution", "certificate", "tls handshake",
    "offline",
  ]
  let mut found = false
  for marker in markers {
    if lower.contains(marker) {
      found = true
    }
  }
  found
}

///|
fn env_set(name : String) -> Bool {
  match @env.get_env_vars().get(name) {
    Some(value) => value != ""
    None => false
  }
}

///|
fn reported_bytes(text : String) -> Int32? {
  match text.find(" bytes") {
    Some(index) => {
      let prefix = text[:index].to_owned()
      let chars = prefix.to_array()
      let mut start = chars.length()
      while start > 0 {
        let ch = chars[start - 1]
        if ch >= '0' && ch <= '9' {
          start -= 1
        } else {
          break
        }
      }
      if start == chars.length() {
        return None
      }
      let digits = prefix[start:].to_owned()
      let value : Int32 = @string.parse_int(digits) catch { _ => return None }
      Some(value)
    }
    None => None
  }
}

///|
fn should_skip_template_copy(name : String, is_directory : Bool) -> Bool {
  if is_directory {
    return name == "_build" || name == ".mooncakes"
  }
  name == "pkg.generated.mbti" || name.has_suffix(".step")
}

///|
async fn copy_template(src : String, dst : String) -> Unit {
  @fs.mkdir(dst, recursive=true) catch {
    err => fail("cannot create \{dst}: \{err}")
  }
  for name in @support.readdir(src) {
    let source = src + "/" + name
    let target = dst + "/" + name
    let is_directory = @support.is_dir(source)
    if should_skip_template_copy(name, is_directory) {
      continue
    }
    if is_directory {
      copy_template(source, target)
    } else {
      @support.copy_file(source, target)
    }
  }
}

///|
async fn find_binary(project : String) -> String? {
  let files = @support.list_files_recursive(project + "/_build")
  for pattern in ["src.exe", "*.exe", "src"] {
    let matches : Array[String] = []
    for path in files {
      if path.contains(".dSYM") {
        continue
      }
      let name = basename(path)
      let ok = if pattern == "*.exe" {
        name.has_suffix(".exe")
      } else {
        name == pattern
      }
      if ok {
        matches.push(path)
      }
    }
    matches.sort()
    if !matches.is_empty() {
      return Some(matches[0])
    }
  }
  None
}

///|
async fn run_binary(
  project : String,
  binary_path : String,
  args : Array[String],
) -> (Int32, String, String) {
  @support.run_capture_in(project, binary_path, args)
}

///|
async fn main {
  let runner = @support.TestRunner::new()
  let readme = @support.read_text("README.md")
  let quick = markdown_section(readme, "## Quick start")
  runner.check(quick != "", "README.md has no '## Quick start' section")
  runner.check_contains(
    quick, "moon add gmlewis/cad", "Quick start must show moon add",
  )
  runner.check_contains(
    quick, "moon run src", "Quick start must show moon run src",
  )
  let program = quick_start_program(readme)
  match program {
    Some(code) => {
      runner.check(
        code.contains("Component::new"),
        "program uses Component::new",
      )
      runner.check(
        code.contains("BodyPart::box_mm"),
        "program uses BodyPart::box_mm",
      )
      runner.check(
        code.contains("to_step_file()"),
        "program calls to_step_file()",
      )
      let mut nonblank = 0
      for line in code.split("\n") {
        if line.to_owned().trim() != "" {
          nonblank += 1
        }
      }
      runner.check(
        nonblank <= 12,
        "the Quick start program should stay a short snippet (\{nonblank} lines)",
      )
    }
    None => runner.check(false, "Quick start has no moonbit program fence")
  }

  let offline = env_set("MOONBIT_OFFLINE")
  let moon_ok = match @support.run_capture("moon", ["--version"]) {
    (code, _, _) => code == 0
  }
  if offline {
    println(
      "skipped: MOONBIT_OFFLINE is set; the onboarding module needs the gmlewis/cad registry entry",
    )
  } else if !moon_ok {
    println("skipped: moon is not on PATH")
  } else {
    let tmpdir = @support.temp_dir("cad-onboarding-")
    @support.write_text(
      tmpdir + "/moon.mod",
      "name = \"audit/onboarding\"\n\npreferred_target = \"native\"\n",
    )
    @fs.mkdir(tmpdir + "/src", recursive=true) catch {
      err => fail("mkdir src: \{err}")
    }
    @support.write_text(
      tmpdir + "/src/moon.pkg",
      "import {\n  \"gmlewis/cad\",\n}\n\npkgtype(kind: \"executable\")\n",
    )
    @support.write_text(tmpdir + "/src/main.mbt", program.unwrap_or(""))
    let (add_code, add_out, add_err) = @support.run_capture_in(tmpdir, "moon", [
      "add", "gmlewis/cad",
    ])
    if add_code != 0 && looks_offline(add_out + add_err) {
      println(
        "skipped: gmlewis/cad registry entry is unreachable: \{add_err.trim()}",
      )
    } else {
      runner.check(
        add_code == 0,
        "moon add gmlewis/cad failed:\n\{add_out}\{add_err}",
      )
      let manifest = @support.read_text(tmpdir + "/moon.mod")
      runner.check(
        manifest.contains("gmlewis/cad"),
        "moon add should record gmlewis/cad in moon.mod",
      )
      let (run_code, run_out, run_err) = @support.run_capture_in(
        tmpdir,
        "moon",
        ["run", "src"],
      )
      runner.check(run_code == 0, "moon run src failed:\n\{run_out}\{run_err}")
      runner.check(
        run_out.has_prefix("ISO-10303-21"),
        "Quick start program must stream a STEP document",
      )
      @support.write_text(tmpdir + "/bracket.step", run_out)
      let step_text = @support.read_text(tmpdir + "/bracket.step")
      runner.check(
        step_text.has_prefix("ISO-10303-21"),
        "STEP output must begin with ISO-10303-21",
      )
      match reported_bytes(run_err) {
        Some(size) => {
          runner.check(
            (size - step_text.length()).abs() <= 1,
            "reported \{size} bytes for a \{step_text.length()}-byte document",
          )
          runner.check(size > 1000, "STEP document should exceed 1000 bytes")
        }
        None => runner.check(false, "moon run should report exported bytes")
      }
    }
    @support.remove_tree(tmpdir)
  }

  match sync_template_pin() {
    Some(released) =>
      runner.check(
        template_pin_version() == Some(released),
        "templates/starter/moon.mod must pin \"gmlewis/cad@\{released}\", the latest release in CHANGELOG.md",
      )
    None =>
      runner.check(
        false, "CHANGELOG.md has no '## [v<version>]' release heading",
      )
  }
  let template_offenders : Array[String] = []
  for path in @support.list_files_recursive("templates/starter") {
    let name = basename(path)
    if path.contains("/_build/") || path.contains("/.mooncakes/") {
      continue
    }
    if name.has_suffix(".mbt") ||
      name.has_suffix(".pkg") ||
      name.has_suffix(".mod") {
      let text = @support.read_text(path)
      if text.contains("examples/common") {
        template_offenders.push(path)
      }
    }
  }
  runner.check(
    template_offenders.is_empty(),
    "the starter template imports this repository's example harness: \{template_offenders.join(", ")}",
  )
  let template_readme = @support.read_text("templates/starter/README.md")
  for
    token in [
      "cp -r templates/starter", "moon update", "moon run . -- -o", "moon run . > bracket.step",
      "theoretical design",
    ] {
    runner.check_contains(
      template_readme, token, "templates/starter/README.md missing token",
    )
  }

  if offline {
    println(
      "skipped: MOONBIT_OFFLINE is set; building the starter template needs the gmlewis/cad registry entry",
    )
  } else if !moon_ok {
    println("skipped: moon is not on PATH")
  } else {
    let tmpdir = @support.temp_dir("cad-starter-")
    let project = tmpdir + "/cad-starter"
    copy_template("templates/starter", project)
    let (update_code, update_out, update_err) = @support.run_capture_in(
      project,
      "moon",
      ["update"],
    )
    let mut skip_build = false
    if update_code != 0 && looks_offline(update_out + update_err) {
      println(
        "skipped: gmlewis/cad registry entry is unreachable: \{update_err.trim()}",
      )
      skip_build = true
    }
    let mut build_code = -1
    let mut build_out = ""
    let mut build_err = ""
    if !skip_build {
      let (code, out, err) = @support.run_capture_in(project, "moon", ["build"])
      build_code = code
      build_out = out
      build_err = err
      if build_code != 0 && looks_offline(build_out + build_err) {
        println(
          "skipped: gmlewis/cad registry entry is unreachable: \{build_err.trim()}",
        )
        skip_build = true
      }
    }
    if !skip_build {
      runner.check(
        build_code == 0,
        "moon build failed in the copied template:\n\{build_out}\{build_err}",
      )
      match find_binary(project) {
        None => runner.check(false, "moon build left no executable")
        Some(binary) => {
          let (code, out, err) = run_binary(project, binary, [])
          runner.check(code == 0, "starter binary failed: \{out}\{err}")
          runner.check(
            out.has_prefix("ISO-10303-21;"),
            "the template must stream a STEP document",
          )
          runner.check_contains(
            out, "END-ISO-10303-21;", "template stdout STEP terminator",
          )

          let step_path = tmpdir + "/starter.step"
          let (code, out, err) = run_binary(project, binary, ["-o", step_path])
          runner.check(code == 0, "starter -o failed: \{out}\{err}")
          let step_text = @support.read_text(step_path)
          runner.check(
            step_text.has_prefix("ISO-10303-21;"),
            "STEP output must begin with ISO-10303-21;",
          )
          runner.check_contains(
            step_text, "END-ISO-10303-21;", "STEP terminator",
          )
          runner.check(
            step_text.length() > 1000,
            "STEP output should exceed 1000 bytes",
          )
          match reported_bytes(err) {
            Some(size) =>
              runner.check(
                size == step_text.length(),
                "reported \{size} bytes for a \{step_text.length()}-byte file",
              )
            None => runner.check(false, "-o should report exported bytes")
          }

          let (code, out, err) = run_binary(project, binary, [
            "--name", "starter-test", "--inspect-json",
          ])
          runner.check(code == 0, "starter --inspect-json failed: \{out}\{err}")
          runner.check(
            out.has_prefix("{"),
            "inspect-json output should be JSON",
          )
          let doc = @support.json_parse(out)
          runner.check(
            @support.json_str(doc, "schema") == Some("gmlewis/cad/inspect@1"),
            "starter inspect schema",
          )
          runner.check(
            @support.json_str(doc, "name") == Some("starter-test"),
            "starter inspect name",
          )
          let links = @support.json_arr(doc, "links").unwrap_or([])
          let link_names : Array[String] = []
          for link in links {
            link_names.push(@support.json_str(link, "name").unwrap_or(""))
          }
          runner.check(
            link_names.join(",") == "starter-test,spacer",
            "starter links should be starter-test and spacer",
          )
          let joints = @support.json_arr(doc, "joints").unwrap_or([])
          let joint_pairs : Array[String] = []
          for joint in joints {
            joint_pairs.push(
              @support.json_str(joint, "name").unwrap_or("") +
              ":" +
              @support.json_str(joint, "type").unwrap_or(""),
            )
          }
          runner.check(
            joint_pairs.join(",") == "spacer_seat:fixed",
            "starter joints should be spacer_seat fixed",
          )

          let (code, out, err) = run_binary(project, binary, ["--help"])
          runner.check(code == 0, "starter --help failed: \{out}\{err}")
          for option in ["--name", "-o", "--inspect-json", "--help"] {
            runner.check_contains(out, option, "starter --help option")
          }
          let (code, _out, err) = run_binary(project, binary, [
            "--not-an-option",
          ])
          runner.check(code == 2, "unknown option should exit 2")
          runner.check_contains(
            err, "--not-an-option", "unknown option diagnostic",
          )
        }
      }
    }
    @support.remove_tree(tmpdir)
  }
  runner.finish("onboarding_test")
}
