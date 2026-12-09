///|
let sample_help : String =
  #|Usage: 08-wbr-biped [options]
  #|
  #|Options:
  #|  -o, --out <FILE>          Output STEP file path
  #|  --package <DIR>           Write build package directory
  #|  --assembly <FILE>         Write assembly STEP
  #|  --detail <LEVEL>          Detail level [default: standard]
  #|  --scale <FACTOR>          Overall geometry scale [default: 1.0]
  #|  --tolerance <MM>          3D-print clearance tolerance [default: 0.2]
  #|  --pose <NAME>             Robot pose preset: standing (default), crouched, tall, or pitched [default: standing]
  #|  --hipDeg <DEG>            Override hip angle in degrees [default: -999]
  #|  --crankLength <MM>        Crank length (0 = 128 * scale) [default: 0.0]
  #|  --numTeeth <N>            Gear tooth count (12..60) [default: 24]
  #|

///|
fn approx_eq(a : Double, b : Double, delta : Double) -> Bool {
  (a - b).abs() <= delta
}

///|
fn find_param(params : Array[Param], name : String) -> Param? {
  for p in params {
    if p.name == name {
      return Some(p)
    }
  }
  None
}

///|
test "parse_help extracts numeric sliders" {
  let params = parse_help(sample_help)
  match find_param(params, "scale") {
    Some(p) =>
      match p.kind {
        Number(def_v, lo, hi, step, is_int) => {
          assert_true(approx_eq(def_v, 1.0, 1.0e-9))
          assert_true(approx_eq(lo, 0.65, 1.0e-9))
          assert_true(approx_eq(hi, 2.0, 1.0e-9))
          assert_true(approx_eq(step, 0.01, 1.0e-9))
          assert_false(is_int)
        }
        _ => fail("expected number param for scale")
      }
    None => fail("scale not found")
  }
  match find_param(params, "tolerance") {
    Some(p) =>
      match p.kind {
        Number(def_v, lo, hi, _, _) => {
          assert_true(approx_eq(def_v, 0.2, 1.0e-9))
          assert_true(approx_eq(lo, 0.02, 1.0e-9))
          assert_true(approx_eq(hi, 0.5, 1.0e-9))
        }
        _ => fail("expected number param for tolerance")
      }
    None => fail("tolerance not found")
  }
  match find_param(params, "numTeeth") {
    Some(p) =>
      match p.kind {
        Number(def_v, lo, hi, step, is_int) => {
          assert_true(approx_eq(def_v, 24.0, 1.0e-9))
          assert_true(approx_eq(lo, 12.0, 1.0e-9))
          assert_true(approx_eq(hi, 60.0, 1.0e-9))
          assert_true(approx_eq(step, 1.0, 1.0e-9))
          assert_true(is_int)
        }
        _ => fail("expected integer param for numTeeth")
      }
    None => fail("numTeeth not found")
  }
}

///|
test "parse_help extracts pose enum" {
  let params = parse_help(sample_help)
  match find_param(params, "pose") {
    Some(p) =>
      match p.kind {
        Enum(def_v, opts) => {
          assert_eq(def_v, "standing")
          assert_eq(opts, ["standing", "crouched", "tall", "pitched"])
        }
        _ => fail("expected enum param for pose")
      }
    None => fail("pose not found")
  }
}

///|
test "parse_help skips output paths and sentinel defaults" {
  let params = parse_help(sample_help)
  for name in ["package", "out", "assembly", "detail", "hipDeg"] {
    assert_true(find_param(params, name) is None)
  }
}

///|
test "parse_help zero defaults use reference hints" {
  let params = parse_help(sample_help)
  match find_param(params, "crankLength") {
    Some(p) =>
      match p.kind {
        Number(def_v, _, hi, _, _) => {
          assert_true(approx_eq(def_v, 0.0, 1.0e-9))
          assert_true(hi > 128.0)
        }
        _ => fail("expected number param for crankLength")
      }
    None => fail("crankLength not found")
  }
}

///|
test "build_command forwards values and rejects out of range" {
  let params = parse_help(sample_help)
  let values : Map[String, ParamValue] = {
    "scale": Num(1.3),
    "tolerance": Num(0.15),
    "pose": Str("crouched"),
  }
  let cmd = build_command(
    "./run-example.sh", "08-wbr-biped", params, values, "/tmp/test-package",
  )
  assert_true(cmd.contains("--scale"))
  assert_true(cmd.contains("1.3"))
  assert_true(cmd.contains("--pose"))
  assert_true(cmd.contains("crouched"))
  assert_true(cmd.contains("--headless"))
  assert_true(cmd.contains("--release"))
  let bad_values : Map[String, ParamValue] = { "scale": Num(9.0) }
  let res : Result[Array[String], CustomizeError] = Ok(
    build_command(
      "./run-example.sh", "08-wbr-biped", params, bad_values, "/tmp/test-package",
    ),
  ) catch {
    e => Err(e)
  }
  assert_true(res is Err(_))
}
