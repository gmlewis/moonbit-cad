///|
fn error_lines(stderr : String) -> Array[String] {
  let lines : Array[String] = []
  for line in stderr.split("\n") {
    let owned = line.to_owned()
    if owned.has_prefix("error: ") {
      lines.push(owned)
    }
  }
  lines
}

///|
fn nonblank_lines(text : String) -> Array[String] {
  let lines : Array[String] = []
  for line in text.split("\n") {
    let owned = line.to_owned().trim().to_owned()
    if owned != "" {
      lines.push(owned)
    }
  }
  lines
}

///|
async fn run_example(args : Array[String]) -> (Int32, String, String) {
  let cmd_args : Array[String] = ["run", "examples/02-planetary-actuator", "--"]
  for arg in args {
    cmd_args.push(arg)
  }
  @support.run_capture("moon", cmd_args)
}

///|
async fn run_example_path(
  example : String,
  args : Array[String],
) -> (Int32, String, String) {
  let cmd_args : Array[String] = ["run", example, "--"]
  for arg in args {
    cmd_args.push(arg)
  }
  @support.run_capture("moon", cmd_args)
}

///|
async fn run_wrapper(args : Array[String]) -> (Int32, String, String) {
  let cmd_args : Array[String] = ["examples/run-example.sh"]
  for arg in args {
    cmd_args.push(arg)
  }
  @support.run_capture("bash", cmd_args)
}

///|
async fn main {
  let runner = @support.TestRunner::new()
  let check = fn(condition : Bool, message : String) -> Unit {
    runner.check(condition, message)
  }

  // --- Tooling tests -------------------------------------------------------
  // Checker output names the layout.
  for layout in ["freeform", "coaxial"] {
    let dir = @support.temp_dir("cad-dev-ux-checker-")
    @support.write_text(dir + "/explode-plan.json", plan_json_text(layout))
    let (code, out, err) = @support.run_capture("moon", [
      "run", "scripts/check-explode", "--", dir,
    ])
    @support.remove_tree(dir)
    check(code == 0, "checker failed for \{layout}: \{out}\{err}")
    check(
      out.contains(layout),
      "checker output should name layout \{layout}: \{out}",
    )
  }
  let test_all = @support.read_text("test-all.sh")
  check(test_all.contains("moon check"), "test-all.sh runs moon check")
  check(test_all.contains("moon doc"), "test-all.sh runs moon doc")
  check(
    before_status(@support.read_text("README.md")) ==
    before_status(@support.read_text("README.mbt.md")),
    "README.md and README.mbt.md differ before ## Status",
  )
  let output_mbt = @support.read_text("examples/common/output.mbt")
  check(
    output_mbt.contains("no-check-explode"),
    "output.mbt declares no-check-explode",
  )
  check(
    output_mbt.contains("check_explode: !args.flag(\"no-check-explode\")"),
    "output.mbt checks explode plans by default",
  )
  // Build packages when present share one schema.
  let stack_plans = ["build/02/explode-plan.json", "build/05/explode-plan.json"]
  let mut have_plans = true
  for path in stack_plans {
    if !@support.exists(path) {
      have_plans = false
    }
  }
  if have_plans {
    for path in stack_plans {
      let plan = @support.json_parse(@support.read_text(path))
      check(
        @support.json_str(plan, "schema") == Some("gmlewis/cad/explode-plan@1"),
        "\{path}: schema",
      )
      check(
        @support.json_str(plan, "source") == Some("declared"),
        "\{path}: source",
      )
      let layers = @support.json_arr(plan, "layers").unwrap_or([])
      check(!layers.is_empty(), "\{path}: layers nonempty")
      let mut any_label = false
      for layer in layers {
        for key in ["label", "reason", "host", "declared_gap_mm"] {
          check(
            @support.json_get(layer, key) is Some(_),
            "\{path}: layer missing \{key}",
          )
        }
        match @support.json_str(layer, "label") {
          Some(label) => if label != "" { any_label = true }
          None => ()
        }
      }
      check(any_label, "\{path}: expected a nonempty layer label")
    }
  } else {
    println("skipped: build packages are not generated on a clean checkout")
  }
  let plan14 = "build/14/explode-plan.json"
  if @support.exists(plan14) {
    let plan = @support.json_parse(@support.read_text(plan14))
    let layers = @support.json_arr(plan, "layers").unwrap_or([])
    let mut hosted = 0
    for layer in layers {
      match @support.json_str(layer, "host") {
        Some(host) => if host != "" { hosted += 1 }
        None => ()
      }
      for
        key in [
          "label", "reason", "matched_names", "offset_mm", "assembled_span_mm", "final_span_mm",
          "slide_mm",
        ] {
        check(
          @support.json_get(layer, key) is Some(_),
          "build/14 layer missing \{key}",
        )
      }
    }
    check(hosted > 0, "build/14 expected at least one host assertion")
  } else {
    println("skipped: build/14 not generated; run ./build-part.sh 14")
  }
  check(
    output_mbt.contains("explode-diagnostics.json"),
    "shared writer emits explode-diagnostics.json",
  )
  check(
    output_mbt.contains("diag.to_json()"),
    "shared writer serializes diagnostics",
  )
  check(
    output_mbt.contains("explode_role_color"),
    "declared offsets carry viewer role colors",
  )
  // Exposed types document every field in the sibling repositories.
  let targets : Array[(String, String)] = [
    ("../moonbit-17-step/cad/cad.mbt", "pub struct Design {"),
    ("../moonbit-17-step/cad/types.mbt", "pub struct Rgb {"),
    ("../moonbit-17-step/cad/types.mbt", "pub struct Cylinder {"),
    ("../moonbit-17-step/cad/types.mbt", "pub struct SceneNode {"),
    ("../moonbit-17-step/cad/transform.mbt", "pub(all) struct Transform {"),
    ("../moonbit-18-urdf/types.mbt", "pub(all) struct Robot {"),
    ("../moonbit-18-urdf/transform.mbt", "pub(all) struct Transform {"),
  ]
  let field_re = compile("^[[:space:]]+[a-z_][a-z0-9_]*[[:space:]]*:")
  for entry in targets {
    let (rel, header) = entry
    let lines = @support.read_text(rel).split("\n").collect()
    let mut start = -1
    for i in 0..<lines.length() {
      if lines[i].to_owned().trim().to_owned() == header {
        start = i
        break
      }
    }
    let mut end = -1
    if start >= 0 {
      let mut i = start + 1
      while i < lines.length() {
        if lines[i].to_owned().trim().to_owned() == "}" {
          end = i
          break
        }
        i += 1
      }
    }
    if start < 0 || end < 0 {
      check(false, "\{rel}: cannot find struct \{header}")
      continue
    }
    for k in (start + 1)..<end {
      let line = lines[k].to_owned()
      if field_re.execute(line, last_index=0) is Some(_) {
        let mut j = k - 1
        while j >= 0 && lines[j].to_owned().trim() == "" {
          j -= 1
        }
        if j < 0 || !trim_start_spaces(lines[j].to_owned()).has_prefix("///") {
          check(false, "\{rel}:\{k + 1}: \{line.trim()} has no doc comment")
        }
      }
    }
  }
  let siblings = ["../moonbit-17-step", "../moonbit-18-urdf", "."]
  for repo in siblings {
    let text = @support.read_text(repo + "/test-all.sh")
    check(text.contains("moon check"), "\{repo}: test-all runs moon check")
    check(text.contains("moon doc"), "\{repo}: test-all runs moon doc")
    check(
      @support.exists(repo + "/scripts/check-doc-coverage/main.mbt"),
      "\{repo}: missing check-doc-coverage tool",
    )
    check(
      text.contains("check-doc-coverage"),
      "\{repo}: test-all wires doc coverage",
    )
    let mut line_ok = false
    for line in text.split("\n") {
      let owned = line.to_owned()
      if owned.contains("check-doc-coverage") && owned.contains("--all") {
        line_ok = true
      }
    }
    check(line_ok, "\{repo}: check-doc-coverage line lacks --all")
  }

  // --- Headless contract ---------------------------------------------------
  let headless_gltf = "/tmp/cad-dev-ux-headless.gltf"
  @fs.remove(headless_gltf, allow_missing=true) catch {
    _ => ()
  }
  let (code, out, err) = run_wrapper(["02", "--headless", "-o", headless_gltf])
  check(code == 0, "--headless -o gltf failed: \{out}\{err}")
  check(@support.exists(headless_gltf), "headless gltf was not written")
  let (code, out, err) = run_wrapper(["02", "--headless", "--view"])
  check(code == 1, "--headless --view should exit 1")
  check(
    err.contains("--headless") && err.contains("--view"),
    "--headless --view stderr should mention both flags",
  )
  check(!err.contains("Opening"), "--headless --view must not open GUI")
  check(!out.contains("Generated"), "--headless --view must not generate")

  // --- Inspect JSON contract ----------------------------------------------
  let inspect_pkg = "/tmp/cad-dev-ux-inspect-package"
  @support.remove_tree(inspect_pkg)
  let (code, out, err) = run_example([
    "--inspect-json", "--package", inspect_pkg,
  ])
  check(code == 0, "--inspect-json --package failed: \{out}\{err}")
  let json_lines : Array[String] = []
  for line in out.split("\n") {
    if line.to_owned().has_prefix("{") {
      json_lines.push(line.to_owned())
    }
  }
  check(!json_lines.is_empty(), "--inspect-json stdout has no JSON object")
  if !json_lines.is_empty() {
    let doc = @support.json_parse(json_lines[json_lines.length() - 1])
    check(
      @support.json_get(doc, "name") is Some(_),
      "inspect JSON should have a name",
    )
    check(
      @support.exists(inspect_pkg + "/inspect.json"),
      "package mode should write inspect.json",
    )
    if @support.exists(inspect_pkg + "/inspect.json") {
      let file_doc = @support.json_parse(
        @support.read_text(inspect_pkg + "/inspect.json"),
      )
      check(
        doc.stringify() == file_doc.stringify(),
        "inspect.json should equal stdout JSON",
      )
    }
  }

  // --- Validate contract ---------------------------------------------------
  let validate_step = "/tmp/cad-dev-ux-validate.step"
  let (code, out, err) = run_example(["--validate", "-o", validate_step])
  check(code == 0, "--validate failed: \{out}\{err}")
  check(!err.contains("PanicError"), "--validate must not panic")
  check(!err.contains("validate_step.py"), "--validate must not call Python")
  check(
    err.contains("scripts/validate-step"),
    "--validate should name validator",
  )
  let corrupt = "/tmp/cad-dev-ux-corrupt.step"
  @support.write_text(
    corrupt, "ISO-10303-21;\nHEADER;\nENDSEC;\nDATA;\n#1=BOGUS(.);\nENDSEC;\nEND-ISO-10303-21;\n",
  )
  let (code, out, err) = @support.run_capture("moon", [
    "run", "scripts/validate-step", "--", "--no-mesh", corrupt,
  ])
  check(code != 0, "validate-step should reject a corrupt STEP")
  check(!err.contains("Traceback (most recent call last)"), "no traceback")
  check(
    out.contains("FAIL") || (out + err).contains("error"),
    "corrupt STEP should report FAIL or error",
  )
  check(
    !output_mbt.contains("validate_step.py"),
    "output.mbt should not shell out to Python",
  )
  check(
    output_mbt.contains(
      "\"run\", \"scripts/validate-step\", \"--\", \"--no-mesh\"",
    ),
    "output.mbt should invoke scripts/validate-step",
  )
  match output_mbt.find("let step_code") {
    Some(start) =>
      match output_mbt[start:].to_owned().find("let mut temp_urdf") {
        Some(offset) => {
          let step_branch = output_mbt[start:start + offset].to_owned()
          check(
            step_branch.contains("\"step_validation_failed\""),
            "validate branch reports step_validation_failed",
          )
          check(
            step_branch.contains("report_failure("),
            "validate branch uses report_failure",
          )
          check(
            !step_branch.contains("abort("),
            "validate branch must not abort",
          )
        }
        None => check(false, "validate branch marker not found")
      }
    None => check(false, "let step_code not found")
  }

  // --- Error contract ------------------------------------------------------
  let error_schema = "gmlewis/cad/error@1"
  let (code, _out, err) = run_example(["--no-such-flag"])
  check(code == 2, "unknown flag should exit 2")
  check(!err.contains("PanicError"), "unknown flag must not panic")
  check(!err.contains("Traceback"), "unknown flag must not traceback")
  let lines = error_lines(err)
  check(lines.length() == 1, "unknown flag should emit one error line: \{err}")
  if !lines.is_empty() {
    check(
      lines[0].contains("--no-such-flag"),
      "unknown flag error should name the flag",
    )
  }
  let (code, _out, err) = run_example(["--detail", "chunky"])
  check(code == 2, "bad --detail should exit 2")
  check(!err.contains("PanicError"), "bad --detail must not panic")
  check(
    error_lines(err).length() == 1,
    "bad --detail should emit one error line",
  )
  let (code, _out, err) = run_example(["--rl-task"])
  check(code == 1, "--rl-task should exit 1")
  check(!err.contains("PanicError"), "--rl-task must not panic")
  check(!err.contains("Traceback"), "--rl-task must not traceback")
  check(error_lines(err).length() == 1, "--rl-task should emit one error line")
  let (code, _out, err) = run_example(["--rl-task", "--json-errors"])
  check(code == 1, "--rl-task --json-errors should exit 1")
  let records = nonblank_lines(err)
  check(records.length() == 1, "--json-errors should emit one line: \{err}")
  if records.length() == 1 {
    let record = @support.json_parse(records[0])
    check(
      @support.json_str(record, "schema") == Some(error_schema),
      "error JSON schema",
    )
    check(
      @support.json_str(record, "code") == Some("no_rl_task"),
      "error JSON code no_rl_task",
    )
    let message = @support.json_str(record, "message").unwrap_or("")
    check(message != "" && !message.contains("\n"), "error JSON message")
  }
  let (code, _out, err) = run_example(["--no-such-flag", "--json-errors"])
  check(code == 2, "unknown flag --json-errors should exit 2")
  let records = nonblank_lines(err)
  check(records.length() == 1, "json error one line")
  if records.length() == 1 {
    let record = @support.json_parse(records[0])
    check(
      @support.json_str(record, "schema") == Some(error_schema),
      "usage error JSON schema",
    )
    check(
      @support.json_str(record, "code") == Some("unknown_flag"),
      "usage error JSON code unknown_flag",
    )
  }
  let tmp = @support.temp_dir("cad-error-contract-")
  let target = tmp + "/missing/x.step"
  let (code, _out, err) = run_example(["-o", target])
  check(code == 1, "bad -o path should exit 1")
  check(!err.contains("OSError"), "bad -o path must not raise OSError")
  check(!err.contains("PanicError"), "bad -o path must not panic")
  check(!err.contains("Traceback"), "bad -o path must not traceback")
  let errors = error_lines(err)
  check(errors.length() == 1, "bad -o path one error line")
  if !errors.is_empty() {
    check(errors[0].contains(target), "bad -o error should name target")
  }
  let (code, _out, err) = run_example(["-o", target, "--json-errors"])
  check(code == 1, "bad -o --json-errors exit 1")
  let records = nonblank_lines(err)
  check(records.length() == 1, "bad -o json one line")
  if records.length() == 1 {
    let record = @support.json_parse(records[0])
    check(
      @support.json_str(record, "schema") == Some(error_schema),
      "bad -o JSON schema",
    )
    check(
      @support.json_str(record, "code") == Some("bad_output_path"),
      "bad -o JSON code",
    )
    check(
      @support.json_str(record, "message").unwrap_or("").contains(target),
      "bad -o JSON message should name target",
    )
  }
  let bom_target = tmp + "/missing/bom.csv"
  let (code, _out, err) = run_example(["--bom", bom_target])
  check(code == 1, "bad --bom exit 1")
  check(!err.contains("OSError"), "bad --bom no OSError")
  check(!err.contains("PanicError"), "bad --bom no panic")
  check(error_lines(err).length() == 1, "bad --bom one error line")
  check(
    error_lines(err).length() == 1 && error_lines(err)[0].contains(bom_target),
    "bad --bom error should name target",
  )
  let (code, _out, err) = run_example(["--bom", bom_target, "--json-errors"])
  check(code == 1, "bad --bom json exit 1")
  let records = nonblank_lines(err)
  check(records.length() == 1, "bad --bom json one line")
  if records.length() == 1 {
    let record = @support.json_parse(records[0])
    check(
      @support.json_str(record, "code") == Some("bad_output_path"),
      "bad --bom JSON code",
    )
  }
  let blocker = tmp + "/not-a-dir"
  @support.write_text(blocker, "x")
  let (code, _out, err) = run_example(["--package", blocker])
  check(code == 1, "package over regular file exit 1")
  check(!err.contains("OSError"), "package blocker no OSError")
  check(!err.contains("PanicError"), "package blocker no panic")
  check(error_lines(err).length() == 1, "package blocker one error line")
  if error_lines(err).length() == 1 {
    check(
      error_lines(err)[0].contains(blocker),
      "package blocker error should name path",
    )
  }
  let bpy_target = tmp + "/x.py"
  let (code, _out, err) = run_example(["--bpy", bpy_target])
  check(code == 1, "--bpy imported step exit 1")
  check(!err.contains("PanicError"), "--bpy no panic")
  check(!err.contains("Traceback"), "--bpy no traceback")
  let errors = error_lines(err)
  check(errors.length() == 1, "--bpy one error line")
  if !errors.is_empty() {
    check(
      errors[0].contains("imported STEP"),
      "--bpy error should mention imported STEP",
    )
    check(
      errors[0].contains("export the STEP"),
      "--bpy error should mention exporting STEP",
    )
  }
  check(!@support.exists(bpy_target), "--bpy refusal must not write script")
  let (code, _out, err) = run_example(["--bpy", bpy_target, "--json-errors"])
  check(code == 1, "--bpy json exit 1")
  let records = nonblank_lines(err)
  check(records.length() == 1, "--bpy json one line")
  if records.length() == 1 {
    let record = @support.json_parse(records[0])
    check(
      @support.json_str(record, "schema") == Some(error_schema),
      "--bpy JSON schema",
    )
    check(
      @support.json_str(record, "code") == Some("bad_export"),
      "--bpy JSON code",
    )
    check(
      @support.json_str(record, "message")
      .unwrap_or("")
      .contains("imported STEP"),
      "--bpy JSON message",
    )
  }
  let exposed_py = tmp + "/exposed.py"
  let (code, out, err) = run_example(["--motor", "exposed", "--bpy", exposed_py])
  check(code == 0, "--bpy exposed failed: \{out}\{err}")
  check(@support.exists(exposed_py), "--bpy should write script")
  let (code, _out, err) = @support.run_capture("moon", [
    "run", "scripts/validate-step", "--", "--no-mesh", corrupt,
  ])
  check(code != 0, "validate-step corrupt exit nonzero")
  check(!err.contains("PanicError"), "validate-step corrupt no panic")
  check(
    !err.contains("Traceback (most recent call last)"),
    "validate-step corrupt no traceback",
  )
  check(!output_mbt.contains("abort("), "shared CLI must not call abort(")
  for
    code_name in [
      "design_check_failed", "step_validation_failed", "no_rl_task", "bad_output_path",
    ] {
    check(
      output_mbt.contains("\"" + code_name + "\""),
      "output.mbt missing code \{code_name}",
    )
  }
  @support.remove_tree(tmp)

  // --- Abort site scan -----------------------------------------------------
  let allow = abort_allowlist()
  let used : Map[String, Bool] = Map([])
  let files = @support.list_files_recursive("examples")
  for path in files {
    if !path.has_suffix(".mbt") {
      continue
    }
    let text = @support.read_text(path)
    let mut number = 0
    for line_view in text.split("\n") {
      number += 1
      let line = line_view.to_owned()
      if has_abort_call(line) {
        let code = line.trim().to_owned()
        let key = path + "##" + code
        if allow.contains(key) {
          used.set(key, true)
        } else {
          check(
            false,
            "\{path}:\{number}: \{code} is a panic; report it through @common.report_failure (see AGENTS.md, 'Error and exit-code contract') or add it to ABORT_ALLOWLIST with a reason",
          )
        }
      }
    }
  }
  allow.each(fn(key, reason) {
    if used.get(key) is None {
      check(
        false,
        "\{key}: allow-list entry is stale; no such abort( is left, so drop it (\{reason})",
      )
    }
  })

  // --- Converted failure modes --------------------------------------------
  let (code, _out, err) = run_example(["--motor", "stepper"])
  check(code == 2, "unknown motor exit 2")
  check(!err.contains("PanicError"), "unknown motor no panic")
  let errors = error_lines(err)
  check(errors.length() == 1, "unknown motor one error line")
  if !errors.is_empty() {
    check(errors[0].contains("--motor"), "unknown motor error names --motor")
  }
  let (code, _out, err) = run_example([
    "--motor", "exposed", "--preset", "no_such_motor", "--json-errors",
  ])
  check(code == 2, "unknown preset exit 2")
  check(!err.contains("PanicError"), "unknown preset no panic")
  let records = nonblank_lines(err)
  check(records.length() == 1, "unknown preset one json line")
  if records.length() == 1 {
    let record = @support.json_parse(records[0])
    check(
      @support.json_str(record, "schema") == Some(error_schema),
      "unknown preset schema",
    )
    check(
      @support.json_str(record, "code") == Some("invalid_value"),
      "unknown preset code",
    )
    check(
      @support.json_str(record, "message")
      .unwrap_or("")
      .contains("no_such_motor"),
      "unknown preset message",
    )
  }
  for args in [["--numStages", "0"], ["--stageTypes", "bogus"]] {
    let (code, _out, err) = run_example_path(
      "examples/01-motorized-wheel/cmd", args,
    )
    check(code == 2, "gearbox flag should exit 2: \{args.join(" ")}")
    check(!err.contains("PanicError"), "gearbox flag no panic")
    check(error_lines(err).length() == 1, "gearbox flag one error line")
  }

  // --- Shared flag coverage -----------------------------------------------
  let shared = declared_output_flags()
  check(shared.length() >= 30, "expected at least 30 shared flags")
  let available = cli_long_flags("examples/02-planetary-actuator")
  let missing_shared : Array[String] = []
  for flag in shared {
    if !available.contains(flag) {
      missing_shared.push(flag)
    }
  }
  check(
    missing_shared.is_empty(),
    "declared by with_output_args but missing from example help: \{missing_shared.join(", ")}",
  )
  let corpus = read_test_corpus()
  let present = flags_present(corpus)
  let exemptions = shared_flag_exemptions()
  let uncovered : Array[String] = []
  let exempted : Array[String] = []
  for flag in shared {
    if present.contains(flag) {
      // exercised
    } else if exemptions.contains(flag[2:].to_owned()) {
      exempted.push(flag)
    } else {
      uncovered.push(flag)
    }
  }
  let stale : Array[String] = []
  exemptions.each(fn(name, _reason) {
    if !exempted.contains("--" + name) {
      stale.push(name)
    }
  })
  if !uncovered.is_empty() {
    check(
      false,
      "shared flags no test names; add a test that exercises the flag, or an exemption with a reason:\n  \{uncovered.join("\n  ")}",
    )
  }
  if !stale.is_empty() {
    check(false, "stale shared-flag exemptions: \{stale.join(", ")}")
  }
  // Shared writer flags write their files from one build.
  let writers = "/tmp/cad-dev-ux-writers"
  @support.remove_tree(writers)
  @fs.mkdir(writers, recursive=true) catch {
    err => fail("mkdir writers: \{err}")
  }
  let targets : Array[(String, String)] = [
    ("--assembly", "assembly.step"),
    ("--assembly-instanced", "assembly-instanced.step"),
    ("--bom", "bom.csv"),
    ("--control", "control.yaml"),
    ("--gltf", "assembly.gltf"),
    ("--pins", "pins.csv"),
    ("--plan", "plan.csv"),
    ("--report", "report.txt"),
    ("--urdf", "robot.urdf"),
  ]
  let writer_args : Array[String] = ["--analyze", "--collisions"]
  for entry in targets {
    let (flag, name) = entry
    writer_args.push(flag)
    writer_args.push(writers + "/" + name)
  }
  let (code, out, err) = run_example(writer_args)
  check(code == 0, "writer flags failed: \{out}\{err}")
  check(out.contains("Robot analysis:"), "writer flags should print analysis")
  let missing_files : Array[String] = []
  for entry in targets {
    let (_, name) = entry
    if !@support.exists(writers + "/" + name) {
      missing_files.push(name)
    }
  }
  check(
    missing_files.is_empty(),
    "writer flags wrote nothing: \{missing_files.join(", ")}",
  )
  // Docs and CLI agree on shared flags.
  let documented = documented_shared_flags()
  check(
    documented.length() >= 15,
    "documented shared-flag sections missing or too short",
  )
  let doc_missing : Array[String] = []
  documented.each(fn(flag, _) {
    if !available.contains(flag) {
      doc_missing.push(flag)
    }
  })
  check(
    doc_missing.is_empty(),
    "documented but missing from example help: \{doc_missing.join(", ")}",
  )
  let readme = @support.read_text("README.md")
  check(readme.contains("## Platforms"), "README missing ## Platforms")
  let platforms = markdown_section(readme, "## Platforms").to_lower()
  check(
    platforms.contains("moonbit native target"),
    "Platforms missing moonbit native target",
  )
  check(
    platforms.contains("linux or macos"),
    "Platforms missing linux or macos",
  )
  check(platforms.contains("bash"), "Platforms missing bash")
  check(!platforms.contains("windows"), "Platforms must not claim Windows")
  runner.finish("dev_ux_test")
}
