///|
/// Derive `explode-plan.json` and `explode-plan.md` for build packages from
/// their declared `explode-offsets.json`.
///
/// Usage:
///   moon run scripts/explode_plan [--all] [build/<example> ...]

///|
fn usage() -> Unit {
  println("usage: moon run scripts/explode_plan [--all] [build/<example> ...]")
  println("")
  println(
    "Derives explode-plan.json / explode-plan.md from each package's declared",
  )
  println(
    "explode-offsets.json and refreshes the START-HERE.md 'Exploded view' section.",
  )
}

///|
fn base_name(path : String) -> String {
  let mut out = path
  while out.has_suffix("/") {
    out = out[:out.length() - 1].to_owned()
  }
  let parts = out.split("/").collect()

  //
  if parts.length() == 0 {
    path
  } else {
    parts[parts.length() - 1].to_owned()
  }
}

///|
async fn derive_one(dir : String) -> Bool {
  let offsets_path = dir + "/explode-offsets.json"
  let text = @fs.read_file(offsets_path).text() catch {
    _ => {
      println("error: cannot read \{offsets_path}")
      return false
    }
  }
  let doc = @cad.parse_explode_offsets(text) catch {
    err => {
      println("error: \{dir}: \{err}")
      return false
    }
  }
  let plan = @cad.build_explode_plan(doc, example=base_name(dir)) catch {
    err => {
      println("error: \{dir}: \{err}")
      return false
    }
  }
  @fs.write_file(dir + "/explode-plan.json", plan.stringify(indent=2)) catch {
    err => {
      println("error: cannot write \{dir}/explode-plan.json: \{err}")
      return false
    }
  }
  let plan_md = @cad.explode_plan_markdown(plan)
  @fs.write_file(dir + "/explode-plan.md", plan_md) catch {
    err => {
      println("error: cannot write \{dir}/explode-plan.md: \{err}")
      return false
    }
  }
  let guide_path = dir + "/START-HERE.md"
  let guide = @fs.read_file(guide_path).text() catch { _ => "" }
  if guide != "" {
    let embedded = @cad.embed_explode_plan_section(guide, plan_md)
    if embedded != guide {
      @fs.write_file(guide_path, embedded) catch {
        err => {
          println("error: cannot write \{guide_path}: \{err}")
          return false
        }
      }
    }
  }
  println("  wrote \{dir}/explode-plan.json")

  //
  true
}

///|
async fn main {
  let args = @env.args()
  let mut all = false
  let dirs : Array[String] = []
  for arg in args[1:] {
    if arg == "--all" {
      all = true
    } else if arg == "-h" || arg == "--help" {
      usage()
      return
    } else {
      dirs.push(arg)
    }
  }
  if !all && dirs.length() == 0 {
    usage()
    println("error: no packages given (pass --all to process build/*)")
    @env.exit(2)
  }
  let targets = if all {
    let entries = @fs.readdir("build", sort=true) catch { _ => [] }
    let out : Array[String] = []
    for entry in entries {
      if @fs.exists("build/" + entry + "/explode-offsets.json") {
        out.push("build/" + entry)
      }
    }
    out
  } else {
    dirs
  }
  let mut written = 0
  let mut failed = 0
  for dir in targets {
    if derive_one(dir) {
      written += 1
    } else {
      failed += 1
    }
  }
  println("wrote \{written} explode plan(s)")
  if failed > 0 {
    println("error: \{failed} package(s) failed")
    @env.exit(1)
  }
}
