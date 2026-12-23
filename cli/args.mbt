///|
/// Parsed configuration for one `gmlewis/cad/cli` invocation.
///
/// Built by `parse_cli_args` from the command line; paths are already
/// tilde-expanded and derived sibling paths (`--stl`, `--3mf`, `--png`,
/// `--view`) are resolved.
pub struct CliOptions {
  /// Component name from `--name` (or the program default).
  name : String
  /// Explicit STEP destination, or the headless `/tmp/<name>.step` default.
  step : String?
  /// Binary STL destination (explicit or derived sibling path).
  stl : String?
  /// OrcaSlicer 3MF destination (explicit or derived sibling path).
  threemf : String?
  /// Four-view PNG preview destination (explicit or derived sibling path).
  png : String?
  /// SolidCraft `--view` destination (explicit or `_build/solidcraft-view/...`).
  view : String?
  /// glTF 2.0 destination.
  gltf : String?
  /// URDF XML destination.
  urdf : String?
  /// Blender `.blend` destination.
  blend : String?
  /// Blender Python script destination.
  bpy : String?
  /// Hierarchical assembly STEP destination.
  assembly : String?
  /// Instanced assembly STEP destination.
  assembly_instanced : String?
  /// Flat, trimmed B-Rep STEP destination from `--bake`.
  bake : String?
  /// Build package directory from `--package`.
  build_package : String?
  /// ROS 2 URDF bundle directory from `--bundle`.
  bundle : String?
  /// Bill-of-materials CSV destination.
  bom : String?
  /// Ordered assembly plan destination.
  plan : String?
  /// Power/IO/wiring report destination.
  report : String?
  /// ros2_control YAML destination.
  control : String?
  /// Firmware pin-map CSV destination.
  pins : String?
  /// Standalone printable parts directory.
  print_parts : String?
  /// World-posed per-link STEP directory.
  posed_parts : String?
  /// Print the `inspect@1` JSON summary on stdout.
  inspect_json : Bool
  /// Print assembly/hardware warnings on stderr.
  check : Bool
  /// Print statics, CoM, inertia, and joint torque margins.
  analyze : Bool
  /// Print every body's world bounding box and mass.
  audit : Bool
  /// Print the world position of every profile hole.
  holes : Bool
  /// Analyze placed parts for unintended overlaps.
  collisions : Bool
  /// Report failures as one `gmlewis/cad/error@1` JSON line on stderr.
  json_errors : Bool
  /// Never open or raise SolidCraft (`--headless` or `--no-open`).
  headless : Bool
  /// Print per-command progress during `--view` live streaming.
  verbose : Bool
  /// True when a non-STEP format replaced the default STEP output.
  no_step_output : Bool
  /// STL/3MF tessellation chord deflection in millimeters.
  deflection_mm : Double
  /// True when the caller explicitly passed `--deflection <mm>`.
  deflection_explicit : Bool
  /// Tokens belonging to caller-registered extra options.
  extra_tokens : Array[String]
}

///|
priv enum CliParse {
  Parsed(CliOptions)
  HelpRequested(String)
  UsageError(Int32, String)
}

///|
priv struct RawOutputs {
  mut step : String?
  mut stl : String?
  mut threemf : String?
  mut png : String?
  mut gltf : String?
  mut urdf : String?
  mut blend : String?
  mut bpy : String?
  mut assembly : String?
  mut assembly_instanced : String?
  mut bake : String?
  mut build_package : String?
  mut bundle : String?
  mut bom : String?
  mut plan : String?
  mut report : String?
  mut control : String?
  mut pins : String?
  mut print_parts : String?
  mut posed_parts : String?
  mut stl_requested : Bool
  mut threemf_requested : Bool
  mut png_requested : Bool
  mut no_step_output : Bool
}

///|
fn RawOutputs::new() -> RawOutputs {
  {
    step: None,
    stl: None,
    threemf: None,
    png: None,
    gltf: None,
    urdf: None,
    blend: None,
    bpy: None,
    assembly: None,
    assembly_instanced: None,
    bake: None,
    build_package: None,
    bundle: None,
    bom: None,
    plan: None,
    report: None,
    control: None,
    pins: None,
    print_parts: None,
    posed_parts: None,
    stl_requested: false,
    threemf_requested: false,
    png_requested: false,
    no_step_output: false,
  }
}

///|
fn normalize_out_path(path : String) -> String {
  let mut p = path
  while p.has_prefix("./") {
    p = p[2:].to_owned()
  }
  p
}

///|
fn RawOutputs::set_output(
  self : RawOutputs,
  label : String,
  kind : String,
  path : String,
) -> String? {
  let current = match kind {
    "step" => self.step
    "stl" => self.stl
    "3mf" => self.threemf
    "png" => self.png
    "gltf" => self.gltf
    "urdf" => self.urdf
    "blend" => self.blend
    "py" => self.bpy
    "bake" => self.bake
    _ => None
  }
  match current {
    Some(cur) =>
      if normalize_out_path(cur) == normalize_out_path(path) {
        None
      } else {
        Some(
          label +
          " output already requested as " +
          cur +
          " (got " +
          path +
          "); give each output kind at most one path",
        )
      }
    None => {
      match kind {
        "step" => self.step = Some(path)
        "stl" => {
          self.stl = Some(path)
          self.stl_requested = true
        }
        "3mf" => {
          self.threemf = Some(path)
          self.threemf_requested = true
        }
        "png" => {
          self.png = Some(path)
          self.png_requested = true
        }
        "gltf" => {
          self.gltf = Some(path)
          self.no_step_output = true
        }
        "urdf" => {
          self.urdf = Some(path)
          self.no_step_output = true
        }
        "blend" => {
          self.blend = Some(path)
          self.no_step_output = true
        }
        "py" => {
          self.bpy = Some(path)
          self.no_step_output = true
        }
        "bake" => self.bake = Some(path)
        _ => ()
      }
      None
    }
  }
}

///|
fn path_ext_lower(path : String) -> String {
  let base = path_basename(path)
  match base.rev_find(".") {
    Some(dot) if dot > 0 => base[dot + 1:].to_owned().to_lower()
    _ => ""
  }
}

///|
fn sibling_output(step_path : String?, name : String, ext : String) -> String {
  match step_path {
    None => name + "." + ext
    Some(path) => {
      let dir = match path.rev_find("/") {
        Some(index) => path[:index + 1].to_owned()
        None => ""
      }
      let stem = path_stem(path)
      dir + stem + "." + ext
    }
  }
}

///|
fn is_negative_number_token(s : String) -> Bool {
  if s.length() < 2 || !s.has_prefix("-") {
    return false
  }
  match s.get_char(1) {
    Some(ch) => (ch >= '0' && ch <= '9') || ch == '.'
    None => false
  }
}

///|
fn option_like(s : String) -> Bool {
  s.has_prefix("-") && s != "-" && !is_negative_number_token(s)
}

///|
fn take_required_value(
  inline : String?,
  args : Array[String],
  index : Int32,
) -> (String?, Int32) {
  match inline {
    Some(v) => if v == "" { (None, index) } else { (Some(v), index) }
    None =>
      if index < args.length() && !option_like(args[index]) {
        (Some(args[index]), index + 1)
      } else {
        (None, index)
      }
  }
}

///|
fn take_numeric_value(
  inline : String?,
  args : Array[String],
  index : Int32,
) -> (String?, Int32) {
  match inline {
    Some(v) => if v == "" { (None, index) } else { (Some(v), index) }
    None =>
      if index < args.length() &&
        (!args[index].has_prefix("-") || is_negative_number_token(args[index])) {
        (Some(args[index]), index + 1)
      } else {
        (None, index)
      }
  }
}

///|
fn take_optional_value(
  inline : String?,
  args : Array[String],
  index : Int32,
) -> (String?, Int32) {
  match inline {
    Some(v) => if v == "" { (None, index) } else { (Some(v), index) }
    None =>
      if index < args.length() && !args[index].has_prefix("-") {
        (Some(args[index]), index + 1)
      } else {
        (None, index)
      }
  }
}

///|
/// Example path shown when a path-taking flag is given without a value.
fn flag_path_hint(opt : String) -> String {
  match opt {
    "--bake" | "--eval" => "baked.step"
    "--package" | "-b" | "--bundle" | "--print-parts" | "--posed-parts" =>
      "out_dir"
    "--gltf" => "out.gltf"
    "--urdf" | "-u" => "out.urdf"
    "--blend" | "--bpy" | "--blender" => "out.py"
    "--assembly" | "--assembly-instanced" => "out.step"
    "--bom" | "--pins" => "out.csv"
    "--plan" | "--report" => "out.txt"
    "--control" => "out.yaml"
    _ => "out.step"
  }
}

///|
fn cli_usage(code : Int32, message : String) -> CliParse {
  UsageError(code, message)
}

///|
fn parse_cli_args(
  args : Array[String],
  prog~ : String = "PROG",
  description~ : String = "",
  default_name~ : String = "part",
  extra~ : Map[String, @step_cli.Arg] = Map([]),
) -> CliParse {
  let raw = RawOutputs::new()
  let mut name = default_name
  let mut view = false
  let mut view_explicit : String? = None
  let mut headless = false
  let mut verbose = false
  let mut inspect_json = false
  let mut check = false
  let mut analyze = false
  let mut audit = false
  let mut holes = false
  let mut collisions = false
  let mut json_errors = false
  let mut deflection_mm = 0.01
  let mut deflection_explicit = false
  let extra_tokens : Array[String] = []
  let mut help = false
  let mut error : (Int32, String)? = None
  let mut i = 0
  while i < args.length() && error is None && !help {
    let token = args[i]
    i += 1
    if token == "--" {
      continue
    }
    let mut opt = token
    let mut inline : String? = None
    if token.has_prefix("-") {
      match token.find("=") {
        Some(eq) => {
          opt = token[:eq].to_owned()
          inline = Some(token[eq + 1:].to_owned())
        }
        None => ()
      }
    }
    if !opt.has_prefix("-") || opt == "-" {
      error = Some((2, "unexpected argument: " + token))
    } else if opt == "-h" || opt == "--help" {
      help = true
    } else if opt == "--headless" || opt == "--no-open" {
      headless = true
    } else if opt == "--verbose" {
      verbose = true
    } else if opt == "--release" {
      ()
    } else if opt == "--inspect-json" {
      inspect_json = true
    } else if opt == "--check" {
      check = true
    } else if opt == "--analyze" {
      analyze = true
    } else if opt == "--audit" {
      audit = true
    } else if opt == "--holes" {
      holes = true
    } else if opt == "--collisions" {
      collisions = true
    } else if opt == "--json-errors" {
      json_errors = true
    } else if opt == "-o" || opt == "--out" || opt == "--step" {
      let (value, next) = take_required_value(inline, args, i)
      i = next
      match value {
        None =>
          error = Some((2, opt + " needs a path, e.g. " + opt + " out.step"))
        Some(v) => {
          let path = expand_tilde(v)
          let ext = path_ext_lower(path)
          let is_foreign = ext == "stl" ||
            ext == "3mf" ||
            ext == "png" ||
            ext == "gltf" ||
            ext == "urdf" ||
            ext == "blend" ||
            ext == "py"
          if opt == "--step" && is_foreign {
            error = Some(
              (
                2,
                "--step wants a STEP file, but " +
                path +
                " ends in ." +
                ext +
                "; use -o " +
                path +
                " to let the extension choose the output",
              ),
            )
          } else if opt == "--step" {
            match raw.set_output("STEP", "step", path) {
              Some(msg) => error = Some((2, msg))
              None => ()
            }
          } else {
            let (label, kind) = match ext {
              "stl" => ("STL", "stl")
              "3mf" => ("3MF", "3mf")
              "png" => ("PNG", "png")
              "gltf" => (".gltf", "gltf")
              "urdf" => (".urdf", "urdf")
              "blend" => (".blend", "blend")
              "py" => (".py", "py")
              _ => ("STEP", "step")
            }
            match raw.set_output(label, kind, path) {
              Some(msg) => error = Some((2, msg))
              None => ()
            }
          }
        }
      }
    } else if opt == "--name" {
      let (value, next) = take_required_value(inline, args, i)
      i = next
      match value {
        None => error = Some((2, "--name needs a value"))
        Some(v) => name = v
      }
    } else if opt == "--deflection" {
      let (value, next) = take_numeric_value(inline, args, i)
      i = next
      match value {
        None => error = Some((2, "--deflection needs a value in millimeters"))
        Some(v) => {
          let parsed = @string.parse_double(v.trim().to_owned()) catch {
            _ => {
              error = Some(
                (2, "--deflection must be a positive number (got " + v + ")"),
              )
              0.0
            }
          }
          if error is None && parsed <= 0.0 {
            error = Some(
              (2, "--deflection must be a positive number (got " + v + ")"),
            )
          } else if error is None {
            deflection_mm = parsed
            deflection_explicit = true
          }
        }
      }
    } else if opt == "--stl" || opt == "-stl" {
      raw.stl_requested = true
      let (value, next) = take_optional_value(inline, args, i)
      i = next
      match value {
        Some(v) =>
          match raw.set_output("STL", "stl", expand_tilde(v)) {
            Some(msg) => error = Some((2, msg))
            None => ()
          }
        None => ()
      }
    } else if opt == "--3mf" || opt == "-3mf" {
      raw.threemf_requested = true
      let (value, next) = take_optional_value(inline, args, i)
      i = next
      match value {
        Some(v) =>
          match raw.set_output("3MF", "3mf", expand_tilde(v)) {
            Some(msg) => error = Some((2, msg))
            None => ()
          }
        None => ()
      }
    } else if opt == "--png" || opt == "-png" {
      raw.png_requested = true
      let (value, next) = take_optional_value(inline, args, i)
      i = next
      match value {
        Some(v) =>
          match raw.set_output("PNG", "png", expand_tilde(v)) {
            Some(msg) => error = Some((2, msg))
            None => ()
          }
        None => ()
      }
    } else if opt == "--view" {
      view = true
      let (value, next) = take_optional_value(inline, args, i)
      i = next
      match value {
        Some(v) => {
          let path = expand_tilde(v)
          match view_explicit {
            Some(cur) =>
              if normalize_out_path(cur) != normalize_out_path(path) {
                error = Some(
                  (
                    2,
                    "view output already requested as " +
                    cur +
                    " (got " +
                    path +
                    ")",
                  ),
                )
              }
            None => view_explicit = Some(path)
          }
        }
        None => ()
      }
    } else if opt == "--bake" ||
      opt == "--eval" ||
      opt == "--package" ||
      opt == "-b" ||
      opt == "--bundle" ||
      opt == "--gltf" ||
      opt == "--urdf" ||
      opt == "-u" ||
      opt == "--blend" ||
      opt == "--bpy" ||
      opt == "--blender" ||
      opt == "--assembly" ||
      opt == "--assembly-instanced" ||
      opt == "--bom" ||
      opt == "--plan" ||
      opt == "--report" ||
      opt == "--control" ||
      opt == "--pins" ||
      opt == "--print-parts" ||
      opt == "--posed-parts" {
      let (value, next) = take_required_value(inline, args, i)
      i = next
      match value {
        None =>
          error = Some(
            (2, opt + " needs a path, e.g. " + opt + " " + flag_path_hint(opt)),
          )
        Some(v) => {
          let path = expand_tilde(v)
          let kind = match opt {
            "--bake" | "--eval" => "bake"
            "--gltf" => "gltf"
            "--urdf" | "-u" => "urdf"
            "--blend" =>
              if path_ext_lower(path) == "py" {
                "py"
              } else {
                "blend"
              }
            "--bpy" | "--blender" => "py"
            "--assembly" => "assembly"
            "--assembly-instanced" => "assembly_instanced"
            "--bom" => "bom"
            "--plan" => "plan"
            "--report" => "report"
            "--control" => "control"
            "--pins" => "pins"
            "--package" => "build_package"
            "-b" | "--bundle" => "bundle"
            "--print-parts" => "print_parts"
            "--posed-parts" => "posed_parts"
            _ => ""
          }
          let label = match opt {
            "--bake" => "baked STEP"
            "--eval" => "evaluated STEP"
            "--gltf" => ".gltf"
            "--urdf" | "-u" => ".urdf"
            "--blend" =>
              if path_ext_lower(path) == "py" {
                ".py"
              } else {
                ".blend"
              }
            "--bpy" | "--blender" => ".bpy"
            _ => opt
          }
          let ok = match kind {
            "bake" => raw.set_output(label, "bake", path)
            "gltf" => raw.set_output(label, "gltf", path)
            "urdf" => raw.set_output(label, "urdf", path)
            "blend" => raw.set_output(label, "blend", path)
            "py" => raw.set_output(label, "py", path)
            "assembly" => {
              raw.assembly = Some(path)
              None
            }
            "assembly_instanced" => {
              raw.assembly_instanced = Some(path)
              None
            }
            "bom" => {
              raw.bom = Some(path)
              None
            }
            "plan" => {
              raw.plan = Some(path)
              None
            }
            "report" => {
              raw.report = Some(path)
              None
            }
            "control" => {
              raw.control = Some(path)
              None
            }
            "pins" => {
              raw.pins = Some(path)
              None
            }
            "build_package" => {
              raw.build_package = Some(path)
              None
            }
            "bundle" => {
              raw.bundle = Some(path)
              None
            }
            "print_parts" => {
              raw.print_parts = Some(path)
              None
            }
            "posed_parts" => {
              raw.posed_parts = Some(path)
              None
            }
            _ => None
          }
          match ok {
            Some(msg) => error = Some((2, msg))
            None => ()
          }
        }
      }
    } else if opt.has_prefix("--") &&
      opt.length() > 2 &&
      extra.contains(opt[2:].to_owned()) {
      extra_tokens.push(token)
      if inline is None && i < args.length() && !option_like(args[i]) {
        extra_tokens.push(args[i])
        i += 1
      }
    } else if !opt.has_prefix("--") && opt.length() >= 2 && !extra.is_empty() {
      extra_tokens.push(token)
      if inline is None && i < args.length() && !option_like(args[i]) {
        extra_tokens.push(args[i])
        i += 1
      }
    } else {
      error = Some((2, "unknown flag '" + opt + "' (run --help to list flags)"))
    }
  }
  if error is None && help {
    return HelpRequested(help_text(prog~, description~, default_name~))
  }
  match error {
    Some((code, msg)) => return cli_usage(code, msg)
    None => ()
  }
  if headless && view {
    return cli_usage(
      1, "--headless and --view are mutually exclusive: --headless never raises the SolidCraft GUI, --view opens it.",
    )
  }
  if view && raw.no_step_output {
    return cli_usage(
      1, "--view cannot be combined with --gltf, --urdf, --blend, or --bpy.",
    )
  }
  if view && view_explicit is Some(_) && raw.step is Some(_) {
    return cli_usage(1, "use either --view <path> or -o <path>, not both.")
  }
  let derived_requested = raw.stl_requested ||
    raw.threemf_requested ||
    raw.png_requested
  if derived_requested && raw.no_step_output {
    return cli_usage(
      1, "--stl, --3mf, and --png need a STEP file, which --gltf, --urdf, --blend, and --bpy replace.",
    )
  }
  if derived_requested &&
    (raw.build_package is Some(_) || raw.bundle is Some(_)) {
    return cli_usage(
      1, "--stl, --3mf, and --png cannot be combined with --package/--bundle.",
    )
  }
  let mut view_path : String? = None
  if view {
    view_path = match view_explicit {
      Some(p) => Some(p)
      None =>
        match raw.step {
          Some(p) => Some(p)
          None => Some("_build/solidcraft-view/" + name + ".step")
        }
    }
    raw.step = None
  }
  let sibling_base = match raw.step {
    Some(p) => Some(p)
    None => view_path
  }
  let stl_final = if raw.stl_requested {
    match raw.stl {
      Some(p) => Some(p)
      None => Some(sibling_output(sibling_base, name, "stl"))
    }
  } else {
    None
  }
  let threemf_final = if raw.threemf_requested {
    match raw.threemf {
      Some(p) => Some(p)
      None => Some(sibling_output(sibling_base, name, "3mf"))
    }
  } else {
    None
  }
  let png_final = if raw.png_requested {
    match raw.png {
      Some(p) => Some(p)
      None => Some(sibling_output(sibling_base, name, "png"))
    }
  } else {
    None
  }
  let other_output = raw.bake is Some(_) ||
    raw.build_package is Some(_) ||
    raw.bundle is Some(_) ||
    raw.gltf is Some(_) ||
    raw.urdf is Some(_) ||
    raw.blend is Some(_) ||
    raw.bpy is Some(_) ||
    raw.assembly is Some(_) ||
    raw.assembly_instanced is Some(_) ||
    raw.bom is Some(_) ||
    raw.plan is Some(_) ||
    raw.report is Some(_) ||
    raw.control is Some(_) ||
    raw.pins is Some(_) ||
    raw.print_parts is Some(_) ||
    raw.posed_parts is Some(_) ||
    raw.stl_requested ||
    raw.threemf_requested ||
    raw.png_requested ||
    inspect_json ||
    check ||
    analyze ||
    audit ||
    holes ||
    collisions
  if headless &&
    !view &&
    raw.step is None &&
    !raw.no_step_output &&
    !other_output {
    raw.step = Some("/tmp/" + name + ".step")
  }
  Parsed({
    name,
    step: raw.step,
    stl: stl_final,
    threemf: threemf_final,
    png: png_final,
    view: view_path,
    gltf: raw.gltf,
    urdf: raw.urdf,
    blend: raw.blend,
    bpy: raw.bpy,
    assembly: raw.assembly,
    assembly_instanced: raw.assembly_instanced,
    bake: raw.bake,
    build_package: raw.build_package,
    bundle: raw.bundle,
    bom: raw.bom,
    plan: raw.plan,
    report: raw.report,
    control: raw.control,
    pins: raw.pins,
    print_parts: raw.print_parts,
    posed_parts: raw.posed_parts,
    inspect_json,
    check,
    analyze,
    audit,
    holes,
    collisions,
    json_errors,
    headless,
    verbose,
    no_step_output: raw.no_step_output,
    deflection_mm,
    deflection_explicit,
    extra_tokens,
  })
}

///|
/// Generates the help text for a `gmlewis/cad/cli` program.
pub fn help_text(
  prog~ : String,
  description~ : String = "",
  default_name~ : String = "part",
) -> String {
  let head = if description == "" { prog } else { "\{prog}: \{description}" }
  let lines : Array[String] = [
    head,
    "",
    "Usage:",
    "  " + prog + " [options]",
    "",
    "Options:",
    "  --name <text>           component name (default: " + default_name + ")",
    "  -o, --out <path>        write the output named by <path>'s extension (.step/.stp, .stl, .3mf, .png, .gltf, .urdf, .blend, .py)",
    "  --step <path>           write the STEP document to <path> instead of stdout",
    "  --stl [<path>]          also write a binary STL (alias: -stl)",
    "  --3mf [<path>]          also write an OrcaSlicer-ready 3MF (alias: -3mf)",
    "  --png [<path>]          also render a four-view PNG preview (alias: -png)",
    "  --view [<path>]         open the design in SolidCraft (default: _build/solidcraft-view/<name>.step)",
    "  --headless, --no-open   generate only; never open SolidCraft (mutually exclusive with --view)",
    "  --verbose               print per-command progress during --view live streaming",
    "  --release               accepted for run-example.sh compatibility (no effect at runtime)",
    "  --bake <path>           write flat, trimmed B-Rep STEP to <path>",
    "  --eval <path>           alias of --bake (write evaluated STEP to <path>)",
    "  --package <dir>         write the complete build package to <dir>",
    "  -b, --bundle <dir>      write the ROS 2 URDF bundle to <dir>",
    "  --gltf <path>           write posed Z-up glTF 2.0 to <path>",
    "  -u, --urdf <path>       write URDF XML to <path>",
    "  --blend <path>          create a .blend file via the Blender CLI at <path> (a .py path writes the Blender Python script)",
    "  --bpy <path>            write a Blender Python script to <path>",
    "  --blender <path>        alias of --bpy",
    "  --assembly <path>       write hierarchical assembly STEP to <path>",
    "  --assembly-instanced <path>  write instanced hierarchical assembly STEP to <path>",
    "  --bom <path>            write bill-of-materials CSV to <path>",
    "  --plan <path>           write the ordered assembly plan to <path>",
    "  --report <path>         write the power/IO/wiring report to <path>",
    "  --control <path>        write ros2_control YAML to <path>",
    "  --pins <path>           write firmware pin-map CSV to <path>",
    "  --print-parts <dir>     write standalone printable STEP parts to <dir>",
    "  --posed-parts <dir>     write world-posed per-link STEP files to <dir>",
    "  --inspect-json          print the inspect@1 JSON summary on stdout",
    "  --check                 print assembly/hardware warnings on stderr",
    "  --analyze               print statics, CoM, inertia, and joint torque margins",
    "  --audit                 print every body's world bounding box and mass",
    "  --holes                 print the world position of every profile hole",
    "  --collisions            analyze placed parts for unintended overlaps",
    "  --json-errors           report failures as gmlewis/cad/error@1 JSON lines",
    "  --deflection <mm>       STL/3MF tessellation deflection override (default: 0.01)",
    "  -h, --help              print this help",
  ]
  lines.join("\n") + "\n"
}
