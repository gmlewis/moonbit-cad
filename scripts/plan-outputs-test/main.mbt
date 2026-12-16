///|
async fn main {
  let runner = @support.TestRunner::new()
  let build_part = @support.read_text("build-part.sh")
  runner.check_contains(build_part, "explode-plan", "build-part.sh plan wiring")
  runner.check_contains(
    build_part, "explode-plan.json", "build-part.sh plan extension",
  )
  let output = @support.read_text("examples/common/output.mbt")
  runner.check_contains(
    output, "derive_explode_plan", "shared writer emits the plan",
  )
  runner.check_contains(
    output, "scripts/check-explode", "shared writer names the checker",
  )
  runner.check_contains(
    output, "explode-offsets.json", "shared writer names the offsets sidecar",
  )
  let checker = @support.read_text("scripts/check-explode/main.mbt")
  runner.check_contains(checker, "layout", "checker selects rules by layout")
  runner.check(
    !checker.contains("derived"),
    "checker should not mention derived",
  )
  let plan_source = @support.read_text("explode-plan.mbt")
  runner.check(
    !plan_source.contains("exploded.step"),
    "plan should not be reconstructed from exploded.step",
  )
  runner.check(
    !plan_source.contains("explode.json"),
    "plan should not be reconstructed from explode.json",
  )
  let plan_files : Array[String] = []
  let exploded_files : Array[String] = []
  if @support.exists("build") {
    for entry in @support.readdir("build") {
      let dir = "build/" + entry
      if @support.exists(dir + "/explode-plan.json") {
        plan_files.push(dir + "/explode-plan.json")
      }
      if @support.exists(dir + "/exploded.step") {
        exploded_files.push(dir + "/exploded.step")
      }
    }
  }
  let missing : Array[String] = []
  for exploded in exploded_files {
    let dir = match exploded.rev_find("/") {
      Some(idx) => exploded[:idx].to_owned()
      None => "."
    }
    if !@support.exists(dir + "/explode-plan.json") {
      missing.push(exploded)
    }
  }
  runner.check(
    plan_files.length() == exploded_files.length() && missing.is_empty(),
    "every exploded.step should have a plan (plans=\{plan_files.length()}, exploded=\{exploded_files.length()}, missing=\{missing.join(", ")})",
  )
  for plan_path in plan_files {
    let plan = @support.json_parse(@support.read_text(plan_path))
    runner.check(
      @support.json_str(plan, "schema") == Some("gmlewis/cad/explode-plan@1"),
      "\{plan_path}: schema",
    )
    match @support.json_str(plan, "layout") {
      Some(layout) =>
        runner.check(
          layout == "coaxial" || layout == "freeform",
          "\{plan_path}: layout '\{layout}'",
        )
      None => runner.check(false, "\{plan_path}: missing layout")
    }
    runner.check(
      @support.json_get(plan, "derived") is None,
      "\{plan_path}: should not contain derived",
    )
    let dir = match plan_path.rev_find("/") {
      Some(idx) => plan_path[:idx].to_owned()
      None => "."
    }
    let (code, out, err) = @support.run_capture("moon", [
      "run", "--quiet", "scripts/check-explode", "--", dir,
    ])
    runner.check(code == 0, "\{plan_path}: checker failed \{out}\{err}")
  }
  runner.finish("plan_outputs_test")
}
