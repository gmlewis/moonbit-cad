///|
/// Run every design check on one example with a single command.
///
/// Usage:
///   moon run scripts/design-check -- <example> [example options...]
///
/// Runs the example with `--audit`, `--holes`, and `--fit` (body table,
/// placeholder-inertia and floating-part advisories, hole positions and
/// profile validity, and the exact OCCT interference check), then runs
/// `scripts/check-bom` on `build/<example>` when that package exists.
/// Example options such as `--motor 5010` are passed through. The exit
/// status is non-zero when any check reports an error.

///|
fn design_check_usage() -> Unit {
  println(
    "usage: moon run scripts/design-check -- <example> [example options...]",
  )
  println("")
  println("Runs --audit, --holes, and --fit on the example, then check_bom")
  println("on its build package when one exists.")
}

///|
/// design_check_cmd_dir finds the `moon run` target of `examples/<n>-*`: its
/// `cmd` package when it has one, otherwise the example package itself.
async fn design_check_cmd_dir(number : String) -> String? {
  let entries = @fs.readdir("examples") catch { _ => [] }

  //
  let mut found = ""

  //
  for name in entries {
    if !name.has_prefix(number + "-") {
      continue
    }
    let base = "examples/" + name
    if @fs.exists(base + "/cmd/moon.pkg") {
      found = base + "/cmd"
    } else if @fs.exists(base + "/moon.pkg") {
      found = base
    }
  }

  //
  if found == "" {
    None
  } else {
    Some(found)
  }
}

///|
async fn main {
  let args = @env.args()
  if args.length() < 2 || args[1] == "-h" || args[1] == "--help" {
    design_check_usage()
    return
  }

  //
  // 1. Locate the example and collect the options passed through to it.
  let number = args[1]
  let cmd = match design_check_cmd_dir(number) {
    Some(dir) => dir
    None => {
      println("error: no example starts with '\{number}-' under examples/")
      @env.exit(2)
      return
    }
  }
  let mut passed_through : Array[String] = []
  for i, arg in args {
    if i >= 2 {
      passed_through = [..passed_through, arg]
    }
  }

  //
  // 2. Design checks. Without an output path the example writes its STEP to
  // stdout, which would bury the reports; send it to a scratch file instead.
  let scratch = "-o=/tmp/design-check-\{number}.step"
  let run_args = [
    "run", cmd, "--", scratch, "--audit", "--holes", "--fit", ..passed_through,
  ]
  let design_code = @process.run("moon", run_args) catch {
    err => {
      println("error: cannot run moon: \{err}")
      @env.exit(2)
      return
    }
  }

  //
  // 3. BOM consistency, when a build package exists.
  let mut bom_code = 0
  if @fs.exists("build/" + number + "/bom.csv") {
    bom_code = @process.run("moon", [
      "run",
      "scripts/check-bom",
      "--",
      "build/" + number,
    ]) catch {
      err => {
        println("error: cannot run moon: \{err}")
        @env.exit(2)
        return
      }
    }
  }

  //
  // 4. Verdict.
  if design_code != 0 || bom_code != 0 {
    println(
      "FAILED: design checks for example \{number} (design exit \{design_code}, BOM exit \{bom_code})",
    )
    @env.exit(1)
    return
  }
  println("OK: all design checks passed for example \{number}")
}
