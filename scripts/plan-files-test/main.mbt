///|
fn repo_root() -> String {
  match @env.get_env_vars().get("CAD_REPO_ROOT") {
    Some(root) => if root == "" { "." } else { root }
    None => "."
  }
}

///|
async fn main {
  let root = repo_root()
  let plan_path = root + "/build/14/explode-plan.json"
  if !@support.exists(plan_path) {
    println(
      "skipped: generated build/14 artifacts absent; run ./build-part.sh 14 to exercise these",
    )
    return
  }
  let runner = @support.TestRunner::new()
  let text = @support.read_text(plan_path)
  let plan = @support.json_parse(text)
  runner.check_contains(text, "gmlewis/cad/explode-plan@1", "plan text schema")
  runner.check(
    @support.json_str(plan, "schema") == Some("gmlewis/cad/explode-plan@1"),
    "plan schema",
  )
  runner.check(@support.json_str(plan, "example") == Some("14"), "plan example")
  runner.check(@support.json_str(plan, "axis") == Some("z"), "plan axis")
  let layers = match @support.json_arr(plan, "layers") {
    Some(values) => values
    None => {
      runner.check(false, "plan layers missing")
      []
    }
  }
  runner.check(layers.length() >= 20, "plan should have at least 20 layers")
  for
    key in [
      "unmatched", "empty_layers", "host_violations", "overlapped_layers", "out_of_order",
      "slide_undeclared",
    ] {
    match @support.json_arr(plan, key) {
      Some(values) => runner.check(values.is_empty(), "\{key} should be empty")
      None => runner.check(false, "\{key} should be an array")
    }
  }
  let mut all_labeled = true
  let mut all_reasoned = true
  let mut host_count = 0
  let mut slide_count = 0
  let mut controller_label = ""
  let mut controller_slide_y = 0.0
  for layer in layers {
    match @support.json_str(layer, "label") {
      Some(label) => if label == "" { all_labeled = false }
      None => all_labeled = false
    }
    match @support.json_str(layer, "reason") {
      Some(reason) => if reason == "" { all_reasoned = false }
      None => all_reasoned = false
    }
    match @support.json_str(layer, "host") {
      Some(host) => if host != "" { host_count += 1 }
      None => ()
    }
    match @support.json_arr(layer, "slide_mm") {
      Some(slide) => {
        let mut nonzero = false
        for value in slide {
          match value {
            @json.Json::Number(n, ..) => if n.abs() > 1.0e-9 { nonzero = true }
            _ => ()
          }
        }
        if nonzero {
          slide_count += 1
          controller_label = @support.json_str(layer, "label").unwrap_or("")
          if slide.length() > 1 {
            match slide[1] {
              @json.Json::Number(n, ..) => controller_slide_y = n
              _ => ()
            }
          }
        }
      }
      None => ()
    }
  }
  runner.check(all_labeled, "every layer should have a label")
  runner.check(all_reasoned, "every layer should have a reason")
  runner.check(
    host_count >= 6,
    "plan should have at least 6 host assertions, got \{host_count}",
  )
  runner.check(slide_count == 1, "plan should have exactly one sliding layer")
  runner.check(
    controller_label == "controller",
    "sliding layer should be the controller, got '\{controller_label}'",
  )
  runner.check(
    controller_slide_y < 0.0,
    "controller slide Y should be negative",
  )
  let plan_dir = root + "/build/14"
  let (check_code, check_out, check_err) = @support.run_capture("moon", [
    "run", "--quiet", "scripts/check-explode", "--", plan_dir,
  ])
  runner.check(
    check_code == 0,
    "check-explode rejected the real plan: \{check_out}\{check_err}",
  )
  let (strip_code, strip_out, strip_err) = @support.run_capture("moon", [
    "run", "--quiet", "scripts/explode-strip", plan_dir,
  ])
  runner.check(
    strip_code == 0,
    "explode-strip rejected the real plan: \{strip_out}\{strip_err}",
  )
  runner.finish("plan_files_test")
}
