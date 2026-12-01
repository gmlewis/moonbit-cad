///|
/// Unit tests for the docs linter. Each test builds Markdown text directly;
/// filesystem traversal is covered separately.

///|
fn root_readme(body : String) -> String {
  "# Repo\n\n## Project status\n\nAll examples are theoretical designs with no physical prototype.\n\n## Status\n\nThe code has been updated to support compiler:\n\n```bash\n$ moon version --all\nmoon 0.1.20261126 (ccd306a 2026-11-26) ~/.moon/bin/moon\n\n```\n\n" +
  body
}

///|
test "clean root README passes" {
  assert_eq(check_readme(root_readme(""), Root), [])
}

///|
test "missing project status fails" {
  let text = "# Repo\n\n## Status\n\nThe code has been updated to support compiler:\n\n```bash\n$ moon version --all\n\n```\n"
  let problems = check_readme(text, Root)
  assert_true(problems.iter().any(fn(p) { p.contains("## Project status") }))
}

///|
test "missing version block fails" {
  let text = "# Repo\n\n## Project status\n\nAll examples are theoretical designs.\n"
  let problems = check_readme(text, Root)
  assert_true(problems.iter().any(fn(p) { p.contains("moon version") }))
}

///|
test "version block is not flagged as journaling" {
  assert_eq(check_readme(root_readme(""), Root), [])
}

///|
test "headless flag in user README fails" {
  let problems = check_readme(
    root_readme("Run `./run-example.sh 02 --headless` to build.\n"),
    Root,
  )
  assert_true(problems.iter().any(fn(p) { p.contains("--headless") }))
}

///|
test "agent instruction fails" {
  let problems = check_readme(
    root_readme("Agents must never raise the SolidCraft window.\n"),
    Root,
  )
  assert_true(problems.iter().any(fn(p) { p.to_lower().contains("agent") }))
}

///|
test "grandiose precision claim fails" {
  let problems = check_readme(
    root_readme("An exact reproduction of the source within 0.12 mm.\n"),
    Root,
  )
  assert_true(problems.length() > 0)
}

///|
test "numeric physical value outside a code fence fails" {
  let problems = check_readme(
    root_readme("The assembly volume is 527196.92 mm3.\n"),
    Root,
  )
  assert_true(problems.length() > 0)
}

///|
test "unit convention is allowed" {
  assert_eq(
    check_readme(
      root_readme("URDF inertia is in kg·m² and angles in radians.\n"),
      Root,
    ),
    [],
  )
}

///|
test "example README without status pointer fails" {
  let problems = check_readme("# 01 — Demo\n\nRun it.\n", Example)
  assert_true(problems.iter().any(fn(p) { p.contains("missing pointer") }))
}

///|
test "numeric units inside code fences are ignored" {
  let text = root_readme("```\n$ moon run main.mbtx  # 527196.92 mm3\n```\n")
  assert_eq(check_readme(text, Root), [])
}

///|
test "uppercase unit outside a code fence fails" {
  let problems = check_readme(root_readme("Total mass is 3.5 KG.\n"), Root)
  assert_true(problems.length() > 0)
}
