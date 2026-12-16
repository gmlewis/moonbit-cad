///|
fn json_object(entries : Array[(String, @json.Json)]) -> @json.Json {
  let map : Map[String, @json.Json] = Map([])
  for entry in entries {
    let (key, value) = entry
    map.set(key, value)
  }
  @json.Json::object(map)
}

///|
fn object_set(
  json : @json.Json,
  key : String,
  value : @json.Json,
) -> @json.Json {
  match json {
    @json.Json::Object(map) => {
      let out : Map[String, @json.Json] = Map([])
      map.each(fn(k, v) { out.set(k, if k == key { value } else { v }) })
      if map.get(key) is None {
        out.set(key, value)
      }
      @json.Json::object(out)
    }
    _ => json
  }
}

///|
fn layer_set(
  plan : @json.Json,
  index : Int32,
  key : String,
  value : @json.Json,
) -> @json.Json {
  match plan {
    @json.Json::Object(map) =>
      match map.get("layers") {
        Some(@json.Json::Array(layers)) => {
          let out : Array[@json.Json] = []
          for i in 0..<layers.length() {
            out.push(
              if i == index {
                object_set(layers[i], key, value)
              } else {
                layers[i]
              },
            )
          }
          object_set(plan, "layers", @json.Json::array(out))
        }
        _ => plan
      }
    _ => plan
  }
}

///|
fn good_plan_text() -> String {
  let text =
    #|{
    #|  "schema": "gmlewis/cad/explode-plan@1",
    #|  "example": "14-krc-actuator",
    #|  "axis": "z",
    #|  "gap_mm": 10.0,
    #|  "anchor_names": ["base"],
    #|  "anchor_assembled_span_mm": [0.0, 5.0],
    #|  "layers": [
    #|    {
    #|      "index": 0, "side": 1, "label": "bearing", "reason": "test layer",
    #|      "matched_names": ["part_0"], "assembled_span_mm": [15.0, 25.0],
    #|      "final_span_mm": [15.0, 25.0], "offset_mm": [0.0, 0.0, 0.0],
    #|      "declared_gap_mm": 10.0, "host": "base",
    #|      "slide_mm": [0.0, 0.0, 0.0], "color": null
    #|    },
    #|    {
    #|      "index": 1, "side": 1, "label": "screws", "reason": "test layer",
    #|      "matched_names": ["part_1"], "assembled_span_mm": [35.0, 45.0],
    #|      "final_span_mm": [35.0, 45.0], "offset_mm": [0.0, 0.0, 0.0],
    #|      "declared_gap_mm": 10.0, "host": "part_0",
    #|      "slide_mm": [0.0, 0.0, 0.0], "color": null
    #|    }
    #|  ],
    #|  "unmatched": [], "empty_layers": [], "host_violations": [],
    #|  "overlapped_layers": [], "out_of_order": [], "slide_undeclared": []
    #|}
  text
}

///|
fn good_plan() -> @json.Json raise {
  @json.parse(good_plan_text()) catch {
    err => fail("good plan JSON: \{err}")
  }
}

///|
async fn run_checker(
  plan : @json.Json,
  extra_args : Array[String],
) -> (Int32, String, String) {
  let dir = @support.temp_dir("cad-check-explode-")
  @support.write_text(dir + "/explode-plan.json", plan.stringify())
  let cmd_args : Array[String] = ["run", "scripts/check-explode", "--", dir]
  for arg in extra_args {
    cmd_args.push(arg)
  }
  let (code, out, err) = @support.run_capture("moon", cmd_args)
  @support.remove_tree(dir)
  (code, out, err)
}

///|
async fn main {
  let runner = @support.TestRunner::new()
  // A good plan passes.
  let (code, out, err) = run_checker(good_plan(), [])
  runner.check(code == 0, "good plan failed: \{out}\{err}")
  runner.check_contains(out, "OK", "good plan output")

  // An unmatched node fails.
  let plan = object_set(
    good_plan(),
    "unmatched",
    @json.Json::array([@json.Json::string("orphan_part")]),
  )
  let (code, out, err) = run_checker(plan, [])
  runner.check(code != 0, "unmatched node should fail")
  runner.check(
    (out + err).contains("orphan_part"),
    "unmatched output should name the orphan part",
  )

  // An empty layer fails.
  let plan = object_set(
    good_plan(),
    "empty_layers",
    @json.Json::array([
      json_object([
        ("index", @json.Json::number(1.0)),
        ("label", @json.Json::string("screws")),
      ]),
    ]),
  )
  let (code, out, err) = run_checker(plan, [])
  runner.check(code != 0, "empty layer should fail")
  runner.check(
    (out + err).to_lower().contains("empty"),
    "empty layer output should mention empty",
  )

  // Overlapping final spans fail.
  let plan = layer_set(
    good_plan(),
    1,
    "final_span_mm",
    @json.Json::array([@json.Json::number(20.0), @json.Json::number(45.0)]),
  )
  let (code, out, err) = run_checker(plan, [])
  runner.check(code != 0, "overlapping final spans should fail")
  runner.check(
    (out + err).to_lower().contains("overlap"),
    "overlap output should mention overlap",
  )

  // Out-of-order layers fail.
  let plan = object_set(
    good_plan(),
    "out_of_order",
    @json.Json::array([
      @json.Json::array([@json.Json::number(0.0), @json.Json::number(1.0)]),
    ]),
  )
  let (code, out, err) = run_checker(plan, [])
  runner.check(code != 0, "out-of-order layers should fail")
  runner.check(
    (out + err).to_lower().contains("order"),
    "out-of-order output should mention order",
  )

  // A gap below the declared gap fails.
  let plan = layer_set(
    good_plan(),
    1,
    "final_span_mm",
    @json.Json::array([@json.Json::number(28.0), @json.Json::number(45.0)]),
  )
  let (code, out, err) = run_checker(plan, [])
  runner.check(code != 0, "gap below declared should fail")
  runner.check(
    (out + err).to_lower().contains("gap"),
    "gap output should mention gap",
  )

  // A host violation fails.
  let plan = object_set(
    good_plan(),
    "host_violations",
    @json.Json::array([
      json_object([
        ("layer_index", @json.Json::number(1.0)),
        ("label", @json.Json::string("screws")),
        ("host", @json.Json::string("missing")),
        ("message", @json.Json::string("host 'missing' is not in the design")),
      ]),
    ]),
  )
  let (code, out, err) = run_checker(plan, [])
  runner.check(code != 0, "host violation should fail")
  runner.check(
    (out + err).to_lower().contains("host"),
    "host violation output should mention host",
  )

  // A missing plan file fails cleanly.
  let dir = @support.temp_dir("cad-check-explode-missing-")
  let (code, out, err) = @support.run_capture("moon", [
    "run", "scripts/check-explode", "--", dir,
  ])
  @support.remove_tree(dir)
  runner.check(code != 0, "missing plan should fail")
  runner.check(
    (out + err).contains("explode-plan.json"),
    "missing plan output should name explode-plan.json",
  )

  // JSON output is parseable.
  let (code, out, err) = run_checker(good_plan(), ["--json"])
  runner.check(code == 0, "--json good plan failed: \{err}")
  let payload = @json.parse(out) catch {
    err => fail("--json output is not JSON: \{err}")
  }
  match payload {
    @json.Json::Object(map) => {
      match map.get("ok") {
        Some(@json.Json::True) => runner.check(true, "json ok")
        _ => runner.check(false, "--json payload should set ok true")
      }
      match map.get("results") {
        Some(@json.Json::Array(results)) =>
          match results[0] {
            @json.Json::Object(result) =>
              match result.get("layers") {
                Some(@json.Json::Number(n, ..)) =>
                  runner.check(n == 2.0, "json result should report 2 layers")
                _ => runner.check(false, "json result missing layers")
              }
            _ => runner.check(false, "json result is not an object")
          }
        _ => runner.check(false, "--json payload missing results")
      }
    }
    _ => runner.check(false, "--json payload is not an object")
  }

  // --all skips examples without a plan.
  let root = @support.temp_dir("cad-check-explode-all-")
  @fs.mkdir(root + "/build/14", recursive=true) catch {
    err => fail("mkdir: \{err}")
  }
  @support.write_text(
    root + "/build/14/explode-plan.json",
    good_plan().stringify(),
  )
  @fs.mkdir(root + "/build/02", recursive=true) catch {
    err => fail("mkdir: \{err}")
  }
  @support.write_text(root + "/build/02/assembly.step", "")
  let (code, out, err) = @support.run_capture("moon", [
    "run",
    "scripts/check-explode",
    "--",
    "--all",
    "--build-root",
    root + "/build",
  ])
  @support.remove_tree(root)
  runner.check(code == 0, "--all should skip missing plans: \{out}\{err}")
  runner.check(out.contains("02"), "--all output should mention 02")
  runner.check(
    out.to_lower().contains("skip"),
    "--all output should mention skip",
  )
  runner.finish("check_explode_test")
}
