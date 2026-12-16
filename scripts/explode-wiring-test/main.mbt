///|
async fn main {
  let runner = @support.TestRunner::new()
  let output = @support.read_text("examples/common/output.mbt")
  runner.check_contains(
    output, "\"check-explode\"", "shared CLI declares check-explode",
  )
  runner.check_contains(
    output, "scripts/check-explode", "shared CLI names the checker",
  )
  let build_part = @support.read_text("build-part.sh")
  runner.check_contains(
    build_part, "scripts/check-explode", "build-part runs the checker",
  )
  runner.check_contains(
    build_part, "explode-plan.json", "build-part names the plan",
  )
  runner.check_contains(
    output, "explode-plan.json", "output keeps the plan sidecar",
  )
  runner.check(
    !output.contains("explode-plan.md"),
    "generated prose should stay out of the package",
  )
  runner.check(
    !output.contains("embed_explode_plan_section"),
    "embed helper should not exist",
  )
  runner.check(
    !output.contains("## Exploded view"),
    "generated prose heading should not exist",
  )
  let agents = @support.read_text("AGENTS.md")
  runner.check_contains(agents, "explode-plan", "AGENTS documents explode-plan")
  runner.check_contains(
    agents, "scripts/check-explode", "AGENTS documents the checker",
  )
  let test_all = @support.read_text("test-all.sh")
  runner.check_contains(
    test_all, "check-explode-test", "test-all runs the explode tool tests",
  )
  runner.check_contains(test_all, "check-docs", "test-all runs check-docs")
  runner.check_contains(
    test_all, "scripts/check-explode -- --all", "test-all runs the checker on all examples",
  )
  // Generated-artifact tests skip cleanly when there is no build/ tree.
  let tmp = @support.temp_dir("cad-explode-wiring-skip-")
  let extra : Map[String, String] = Map([])
  extra.set("CAD_REPO_ROOT", tmp)
  let (code, out, err) = @support.run_capture_env(
    "moon",
    ["run", "--quiet", "scripts/plan-files-test"],
    extra,
  )
  @support.remove_tree(tmp)
  runner.check(code == 0, "plan-files-test should skip cleanly: \{out}\{err}")
  runner.check(
    (out + err).to_lower().contains("skipped"),
    "plan-files-test should report skipped on a clean tree",
  )
  runner.finish("explode_wiring_test")
}
