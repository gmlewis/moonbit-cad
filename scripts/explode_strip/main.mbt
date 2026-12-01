///|
/// Print the ASCII layer strip of a package's `explode-plan.json`.
///
/// Usage:
///   moon run scripts/explode_strip [build/<example>]

///|
fn usage() -> Unit {
  println("usage: moon run scripts/explode_strip [build/<example>]")
  println("")
  println("Prints the layer strip of the given package's explode-plan.json")
  println("(defaults to build/14).")
}

///|
async fn main {
  let args = @env.args()
  let mut dir = "build/14"
  let mut i = 1
  while i < args.length() {
    let arg = args[i]
    if arg == "-h" || arg == "--help" {
      usage()
      return
    } else {
      dir = arg
      i += 1
    }
  }
  let path = dir + "/explode-plan.json"
  let text = @fs.read_file(path).text() catch {
    _ => {
      println("error: missing \{path}")
      @env.exit(2)
      return
    }
  }
  let plan = @json.parse(text) catch {
    err => {
      println("error: cannot read \{path}: \{err}")
      @env.exit(2)
      return
    }
  }
  println(@cad.explode_plan_strip(plan).trim().to_owned())
}
