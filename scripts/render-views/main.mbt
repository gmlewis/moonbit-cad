///|
/// Render a build package's multi-angle contact sheet with SolidCraft.
///
/// Imports `assembly.step` once into a temporary `.sc` design shared by all
/// four ortho views (`iso`, `front`, `left`, `top`), and renders `exploded.step`
/// in parallel so multi-view renders avoid repeating expensive STEP imports.
///
/// Usage:
///   moon run scripts/render-views -- build/13
///   moon run scripts/render-views -- build/13 --width 1280 --height 960 --jobs 2

///|
let ortho_views : Array[String] = ["iso", "front", "left", "top"]

///|
async fn find_solidcraft() -> String? {
  let (code, stdout) = @process.collect_stdout("which", ["solidcraft-cli"]) catch {
    _ => return None
  }
  if code == 0 {
    let text = (stdout.text() catch { _ => "" }).trim().to_owned()
    if text != "" {
      return Some(text)
    }
  }
  None
}

///|
async fn convert_step_to_sc(
  tool : String,
  step : String,
  out_sc : String,
) -> Bool {
  let code = @process.run(tool, [
    "--max-file-size", "2GB", "run", "--in", step, "--save", out_sc, "--validation",
    "off", "--quiet",
  ]) catch {
    _ => return false
  }
  code == 0 && @fs.exists(out_sc)
}

///|
async fn render_one(
  tool : String,
  input : String,
  out : String,
  view : String,
  width : String,
  height : String,
) -> Bool {
  let tmp = out + ".tmp"
  let _ = @process.run("rm", ["-f", tmp]) catch { _ => 0 }
  let (code, _, stderr) = @process.collect_output(tool, [
    "--max-file-size", "2GB", "snapshot", "--in", input, "--out", tmp, "--view",
    view, "--no-grid", "--no-axes", "--width", width, "--height", height,
  ]) catch {
    err => {
      println("warning: could not run solidcraft-cli: \{err}")
      return false
    }
  }
  if code != 0 || !@fs.exists(tmp) {
    let detail = (stderr.text() catch { _ => "" }).trim().to_owned()
    println("warning: \{view} render failed: \{detail}")
    let _ = @process.run("rm", ["-f", tmp]) catch { _ => 0 }
    return false
  }
  let mv_code = @process.run("mv", ["-f", tmp, out]) catch { _ => 1 }
  mv_code == 0
}

///|
async fn main {
  let args = @env.args()
  let mut build_dir = ""
  let mut width = "1024"
  let mut height = "768"
  let mut jobs = 2

  let mut i = 1
  while i < args.length() {
    let arg = args[i]
    i = i + 1
    if arg == "-h" || arg == "--help" {
      println(
        "Usage: moon run scripts/render-views -- <build_dir> [--width W] [--height H] [--jobs N]",
      )
      return
    } else if arg == "--width" && i < args.length() {
      width = args[i]
      i = i + 1
    } else if arg == "--height" && i < args.length() {
      height = args[i]
      i = i + 1
    } else if arg == "--jobs" && i < args.length() {
      let mut n = 0
      let mut ok = true
      for ch in args[i] {
        if ch >= '0' && ch <= '9' {
          n = n * 10 + (ch.to_int() - '0'.to_int())
        } else {
          ok = false
        }
      }
      jobs = if ok && n > 0 { n } else { 2 }
      i = i + 1
    } else if arg == "--timeout" && i < args.length() {
      i = i + 1
    } else if !arg.has_prefix("-") {
      build_dir = arg
    }
  }

  if build_dir == "" {
    println("error: missing build_dir argument")
    @env.exit(2)
    return
  }

  let assembly = build_dir + "/assembly.step"
  if !@fs.exists(assembly) {
    println("error: no assembly.step in \{build_dir}")
    @env.exit(2)
    return
  }

  let tool = match find_solidcraft() {
    Some(t) => t
    None => {
      println("warning: solidcraft-cli is not on PATH; skipping view renders")
      return
    }
  }

  let views_dir = build_dir + "/views"
  let _ = @process.run("mkdir", ["-p", views_dir]) catch { _ => 0 }
  let exploded = build_dir + "/exploded.step"
  let has_exploded = @fs.exists(exploded)
  if !has_exploded {
    println("note: no exploded.step; skipping the exploded render")
  }

  let tmp_dir = {
    let mut dir = "/tmp"
    let res = Some(
      @process.collect_stdout("mktemp", ["-d", "/tmp/sc-render-views-XXXXXX"]),
    ) catch {
      _ => None
    }
    match res {
      Some((0, mk_out)) => {
        let s = (mk_out.text() catch { _ => "" }).trim().to_owned()
        if s != "" {
          dir = s
        }
      }
      _ => ()
    }
    dir
  }

  let written : Array[String] = []
  let ortho_written : Array[String] = []
  let exploded_written : Array[String] = []

  if jobs >= 2 && has_exploded {
    @async.with_task_group(fn(group) {
      group.spawn_bg(async fn() {
        let cached_sc = tmp_dir + "/assembly.sc"
        let source = if convert_step_to_sc(tool, assembly, cached_sc) {
          cached_sc
        } else {
          assembly
        }
        @async.with_task_group(fn(sub) {
          for view in ortho_views {
            let v = view
            let out = views_dir + "/" + v + ".png"
            sub.spawn_bg(async fn() {
              if render_one(tool, source, out, v, width, height) {
                ortho_written.push(out)
              }
            })
          }
        })
      })
      group.spawn_bg(async fn() {
        let out = views_dir + "/exploded.png"
        if render_one(tool, exploded, out, "iso", width, height) {
          exploded_written.push(out)
        }
      })
    })
  } else {
    let cached_sc = tmp_dir + "/assembly.sc"
    let source = if convert_step_to_sc(tool, assembly, cached_sc) {
      cached_sc
    } else {
      assembly
    }
    for view in ortho_views {
      let out = views_dir + "/" + view + ".png"
      if render_one(tool, source, out, view, width, height) {
        ortho_written.push(out)
      }
    }
    if has_exploded {
      let out = views_dir + "/exploded.png"
      if render_one(tool, exploded, out, "iso", width, height) {
        exploded_written.push(out)
      }
    }
  }

  if tmp_dir != "/tmp" && tmp_dir != "" {
    let _ = @process.run("rm", ["-rf", tmp_dir]) catch { _ => 0 }
  }

  for view in ortho_views {
    let p = views_dir + "/" + view + ".png"
    if ortho_written.contains(p) {
      written.push(p)
    }
  }
  for p in exploded_written {
    written.push(p)
  }

  if written.length() > 0 {
    println("Rendered views:")
    for p in written {
      println("  \{p}")
    }
  } else {
    println("warning: no views were rendered")
  }
}
