///|
/// Shared output destinations and export flags for the showcase examples.
///
/// Each example builds its own geometry options, calls `with_output_args` to
/// add the standard export flags, then calls `write_output` with the assembled
/// `Component`.

///|
pub(all) struct OutputPaths {
  /// Destination path for the flat (non-hierarchical) STEP file (`-o`/`--out`); `Some("-")` writes to stdout.
  step : String?
  /// Base path for the `--view` artifact: a flat STEP when the design needs no kernel boolean/trim operation, or a SolidCraft command script (`<base>.json`) plus STEP leaf pieces (`<base>.leaves/`) when it does.
  view : String?
  /// Destination path for the hierarchical assembly STEP file (`--assembly`).
  assembly : String?
  /// Destination path for the deduplicated, instanced hierarchical assembly STEP file (`--assembly-instanced`).
  assembly_instanced : String?
  /// Destination path for the flat, trimmed B-Rep STEP file (`--bake`).
  bake : String?
  /// Destination path for the OCCT boolean-evaluated STEP file (`--eval`).
  eval : String?
  /// Destination path for the posed Z-up glTF 2.0 file (`--gltf`).
  gltf : String?
  /// Destination path for the generated Blender 5.0 Python script (`--bpy`).
  bpy : String?
  /// Destination path for the generated Blender 5.0 Python script (`--blender`); alias of `bpy`.
  blender : String?
  /// Destination path for the `.blend` file created via the Blender CLI (`--blend`).
  blend : String?
  /// Destination path for the URDF XML file (`--urdf` / `-u`); `Some("-")` writes to stdout.
  urdf : String?
  /// Destination directory for the ROS 2 URDF bundle with .gltf, .step and printable parts (`--bundle` / `-b`).
  bundle : String?
  /// Destination path for the bill-of-materials CSV (`--bom`); `Some("-")` writes to stdout.
  bom : String?
  /// Destination path for the ordered assembly plan (`--plan`); `Some("-")` writes to stdout.
  plan : String?
  /// Destination path for the power/IO/wiring report (`--report`); `Some("-")` writes to stdout.
  report : String?
  /// Destination path for the ros2_control YAML file (`--control`); `Some("-")` writes to stdout.
  control : String?
  /// Destination path for the firmware pin-map CSV (`--pins`); `Some("-")` writes to stdout.
  pins : String?
  /// Destination path for the `motions.json` animation clips (`--motions`); `Some("-")` writes to stdout.
  motions : String?
  /// True when `--list-motions` was passed; print available motion clip names and descriptions to stdout.
  list_motions : Bool
  /// Destination directory for the complete build package (BOM, sourcing, printable STEP parts, control, URDF bundle) (`--package`).
  build_package : String?
  /// Destination directory for the standalone 3D-printable STEP parts and print-list.csv (`--print-parts`).
  print_parts : String?
  /// Destination directory for the world-posed per-link STEP files used for interference analysis (`--posed-parts`).
  posed_parts : String?
  /// Geometry detail level: `simplified`, `detailed`, or `fully-modeled` (`--detail`, default `simplified`).
  detail : String
  /// Assembly/exploded STEP detail cap (`--assembly-detail`); empty means uncapped (default).
  assembly_detail : String
  /// Manufacturing process for DFM features: `fdm`, `sls`, `cnc`, or `nominal` (`--process`; defaults to `fdm` for `--package`/`--print-parts`, else `nominal`).
  process : String
  /// True when `--fdm` was passed; shortcut for `--process fdm` (enables support-free FDM DFM features such as 45-degree teardrop horizontal bores).
  fdm : Bool
  /// Thread mode override: `none`, `cosmetic`, or `helical` (`--threads`); empty string keeps the default.
  threads : String
  /// Print bed size `WxDxH` in millimeters used for the fit check (`--bedSize`, default `220x220x250`); empty string keeps the default.
  bed_size : String
  /// True when `--check` was passed; print assembly/hardware warnings, and any
  /// declared tolerance stack-up, to stderr.
  check : Bool
  /// True when `--analyze` was passed; print statics, CoM, inertia, and joint torque margins.
  analyze : Bool
  /// True when `--inspect-json` was passed; print a JSON summary of mass, pose, torque margins, printable parts, and interference.
  inspect_json : Bool
  /// True when `--rl-task` was passed; print the component's RL observation/action/reward contract as JSON.
  rl_task : Bool
  /// True when `--collisions` was passed; analyze placed parts for unintended overlaps.
  collisions : Bool
  /// True when `--validate` was passed; run `moon run scripts/validate-step -- --no-mesh` and `moon run scripts/validate-urdf` on the generated outputs.
  validate : Bool
  /// True when `--validate-meshes` was passed; with `--validate`, also check the URDF bundle meshes (requires `--bundle`).
  validate_meshes : Bool
  /// False when `--no-check-explode` was passed; otherwise true, running `moon run scripts/check-explode` on the generated build package.
  check_explode : Bool
  /// True when `--audit` was passed; print every body's world bounding box and mass, and check for stale inertials.
  audit : Bool
  /// Substring selecting which bodies `--audit` lists by link, body, or part name; empty lists all (`--audit-filter`).
  audit_filter : String
  /// True when `--holes` was passed; print the world position of every profile hole and check each extruded profile.
  holes : Bool
  /// Thinnest wall, in millimeters, accepted around a hole before `--holes` advises (`--min-wall`, default 0.6).
  min_wall_mm : Double
  /// True when `--fit` was passed; run the exact OCCT interference check on world-posed per-link STEP files.
  fit : Bool
  /// Substring naming bodies for `--fit-near`; lists every body whose bounding box lies within `--fit-radius` of them.
  fit_near : String
  /// Search radius, in millimeters, for `--fit-near` (`--fit-radius`, default 2).
  fit_radius_mm : Double
  /// True when `--json-errors` was passed; every reported failure becomes one `gmlewis/cad/error@1` line on stderr.
  json_errors : Bool
}

///|
/// Process exit status for a design, validation, or I/O failure.
///
/// The shared example CLI's contract is 0 for success, 1 for a failure, and 2
/// for a usage error; `abort` is never used to report one, because it prints a
/// `PanicError` and exits 134, which a caller cannot tell apart from a crash.
pub const EXIT_FAILURE : Int32 = 1

///|
/// Process exit status for a usage error: an unknown flag, a bad value, or a
/// missing argument.
pub const EXIT_USAGE : Int32 = 2

///|
/// Folds a possibly multi-line message into one line.
///
/// The JSON failure record must stay one line, and a design or explode check
/// can report several lines of detail.
fn error_one_line(message : String) -> String {
  let folded = message.replace(old="\n", new=" ")
  folded.trim().to_owned()
}

///|
/// One-line JSON failure record, schema `gmlewis/cad/error@1`.
///
/// `code` is a stable snake_case identifier a script can branch on; `message`
/// is the same one-line sentence the prose form prints after `error: `.
pub fn error_line_json(code : String, message : String) -> String {
  "{\"schema\":\"gmlewis/cad/error@1\",\"code\":" +
  json_quote(code) +
  ",\"message\":" +
  json_quote(error_one_line(message)) +
  "}"
}

///|
/// Reports a failure on stderr and exits: the one place the example CLI fails.
///
/// Without `json_errors` it prints one `error: <message>` line per message;
/// with `json_errors` (`--json-errors`) it prints exactly one
/// `gmlewis/cad/error@1` line that joins them with `; `. The process then
/// exits with `status` so a caller sees a documented exit code instead of a
/// `PanicError` trace.
///
/// Uses the synchronous `eprintln` so synchronous helpers such as
/// `OutputPaths::detail_level` can report a usage error too.
pub fn[T] report_failure(
  json_errors : Bool,
  status : Int32,
  code : String,
  messages : Array[String],
) -> T {
  if json_errors {
    eprintln(error_line_json(code, messages.join("; ")))
  } else {
    for message in messages {
      eprintln("error: " + message)
    }
  }
  @env.exit(status)
}

///|
/// True when `--json-errors` is on this process's command line.
///
/// `main` has the parsed flag in `OutputPaths`, but a shared builder several
/// frames below it (the gearbox stage parser, a four-bar pose solver) has no
/// `OutputPaths` to read. The flag only ever arrives on argv, so such a helper
/// reads it there and still reports through the one-line JSON contract.
pub fn json_errors_flag() -> Bool {
  @env.args().contains("--json-errors")
}

///|
/// The first long option in `argv` that `spec` does not declare, if any.
///
/// `@cli.Arg` keeps its short option private, so only `--flag` spellings are
/// checked here; an undeclared `-x` short option is caught by `@cli.parse`
/// and reported as a generic usage error. `--help` is always accepted.
fn unknown_long_flag(
  spec : Map[String, @cli.Arg],
  argv : Array[String],
) -> String? {
  for token in argv {
    if !token.has_prefix("--") || token.length() <= 2 {
      continue
    }
    let name = match token.find("=") {
      Some(index) => token.unsafe_substring(start=2, end=index)
      None => token.unsafe_substring(start=2, end=token.length())
    }
    if name == "help" || spec.contains(name) {
      continue
    }
    return Some("--" + name)
  }
  None
}

///|
/// Parses an example's command line under the documented error contract.
///
/// `@cli.parse` reports a usage error by panicking (exit 134), which a script
/// cannot tell apart from a crash. This wrapper checks the raw argv for a long
/// option the spec does not declare, then parses without auto-reporting, so a
/// usage error prints one `error: …` line (or one `gmlewis/cad/error@1` line
/// under `--json-errors`) and exits 2. `--help` still prints the help text and
/// exits 0; `@argparse` handles it before returning.
pub async fn parse_args(
  spec : Map[String, @cli.Arg],
  prog~ : String,
  description~ : String = "",
) -> @cli.Args {
  let argv = @env.args().iter().drop(1).collect()
  let json_errors = argv.contains("--json-errors")
  if unknown_long_flag(spec, argv) is Some(flag) {
    report_failure(json_errors, EXIT_USAGE, "unknown_flag", [
      "unknown flag '" + flag + "' (run --help to list this example's flags)",
    ])
  }
  match @cli.parse(spec, prog~, description~, raise_on_error=false) {
    Some(args) => args
    None =>
      report_failure(json_errors, EXIT_USAGE, "usage_error", [
        "invalid command line (run --help to list this example's flags)",
      ])
  }
}

///|
/// Evaluates every kernel-dependent node of `design` (a boolean join/cut or
/// an edge feature) with the headless OCCT/OCP evaluator and replaces it with
/// an `ImportedStep` carrying the same node name and color.
///
/// The result compiles through the ordinary assembly writers as flat, trimmed
/// B-Rep geometry, so `assembly.step`, `exploded.step`, and the animated glTF
/// derived from them show the baked solids instead of nominal boolean faces.
/// Nodes that need no kernel are kept unchanged. If one node fails to
/// evaluate, a warning is printed and the original node is kept so the build
/// can still finish.
pub async fn bake_kernel_nodes(design : @step_cad.Design) -> @step_cad.Design {
  if !design_needs_kernel(design) {
    return design
  }
  let mut out = @step_cad.Design::new(
    name=design.name,
    description=design.description,
    documentation=design.documentation,
  )
  for node in design.nodes() {
    if !shape_needs_kernel(node.shape) {
      out = out.add(node)
      continue
    }
    let single = @step_cad.Design::new(name=node.name).add(node)
    let evaluated = single.to_step_evaluated() catch {
      err => {
        @cli.eprintln(
          "warning: could not bake '\{node.name}' for the assembly STEP: \{err}",
        )
        ""
      }
    }
    if evaluated == "" {
      out = out.add(node)
      continue
    }
    let renamed = evaluated.replace_all(
      old="'evaluated'",
      new="'" + node.name + "'",
    )
    match @step_cad.ImportedStep::from_string(renamed, source=node.name) {
      Ok(imp) =>
        out = out.add(
          imp.as_shape().with_name(node.name).with_color(node.color),
        )
      Err(_) => out = out.add(node)
    }
  }
  out
}

///|
/// Returns hierarchical STEP text for `design` with every kernel-dependent
/// node baked to flat trimmed B-Rep. Use this for build-package
/// `assembly.step` and `exploded.step`, which feed the animated glTF export.
pub async fn baked_assembly_step_text(
  design : @step_cad.Design,
  assembly_name~ : String,
) -> String {
  let baked = bake_kernel_nodes(design)
  if baked.nodes.length() > 1 && !design_needs_kernel(baked) {
    baked.to_instanced_step_string(assembly_name~)
  } else {
    baked.to_step_file()
  }
}

///|
/// Returns true when `shape` needs a CAD kernel to evaluate a boolean join,
/// boolean cut, or edge trim anywhere in its tree.
///
/// The scan recurses into `Union` and `Difference` operands: the example 02
/// housing's trimmed fillet collar is a `Difference` nested inside the
/// housing's `Union`, and a shallow top-level check misses nested booleans.
/// Exact `ImportedStep` B-Reps and analytic primitives need no kernel.
pub fn shape_needs_kernel(shape : @step_cad.Shape) -> Bool {
  match shape {
    @step_cad.Shape::Union(u) =>
      u.nodes.length() > 1 ||
      u.nodes.any(fn(child) { shape_needs_kernel(child.shape) })
    @step_cad.Shape::Difference(d) =>
      !d.cutters.is_empty() ||
      shape_needs_kernel(d.base.shape) ||
      d.cutters.any(fn(cutter) { shape_needs_kernel(cutter.shape) })
    @step_cad.Shape::Fillet(_) | @step_cad.Shape::Chamfer(_) => true
    _ => false
  }
}

///|
/// Returns true when any body in `design` needs a CAD kernel to evaluate a
/// boolean join/cut or an edge trim. This is the single predicate that routes
/// exports to the evaluated or live-kernel path instead of the nominal flat
/// STEP writer.
pub fn design_needs_kernel(design : @step_cad.Design) -> Bool {
  let mut found = false
  for node in design.nodes() {
    if shape_needs_kernel(node.shape) {
      found = true
    }
  }

  //
  found
}

///|
/// Base path shared by the `--view` STEP, SolidCraft script, and leaf directory:
/// `foo.step`/`foo.stp` become `foo`, any other path is used as-is.
fn view_base_path(path : String) -> String {
  if path.has_suffix(".step") {
    path.unsafe_substring(start=0, end=path.length() - 5)
  } else if path.has_suffix(".stp") {
    path.unsafe_substring(start=0, end=path.length() - 4)
  } else {
    path
  }
}

///|
/// Resolves `path` against the current working directory when it is relative,
/// so paths written into a SolidCraft command script stay valid when the app
/// resolves them from its own working directory.
fn absolute_path(path : String) -> String {
  if path.has_prefix("/") {
    path
  } else {
    match @env.current_dir() {
      Some(dir) => dir + "/" + path
      None => path
    }
  }
}

///|
/// Writes the two-mode `--view` artifact for `design`.
///
/// A design with no boolean join/cut or edge trimming writes a flat STEP at
/// `path` (the caller opens it directly in SolidCraft). A design that needs a
/// kernel writes a SolidCraft JSON command script at `<base>.json` plus the
/// STEP leaf pieces it inserts under `<base>.leaves/`, and removes any stale
/// STEP at `path` so a viewer cannot open the untrimmed nominal shape.
pub async fn write_view_artifact(
  design : @step_cad.Design,
  path : String,
  json_errors : Bool,
) -> Unit {
  if path == "-" {
    report_failure(json_errors, EXIT_USAGE, "bad_output_path", [
      "--view cannot write to stdout",
    ])
  }
  let base = view_base_path(path)
  let script_path = base + ".json"
  let leaves_dir = absolute_path(base + ".leaves")
  // Clear both alternatives so a previous run's mode cannot be picked up.
  @fs.rmdir(leaves_dir, recursive=true, allow_missing=true) catch {
    _ => ()
  }
  if !design_needs_kernel(design) {
    @fs.remove(script_path, allow_missing=true) catch {
      _ => ()
    }
    @step_cad.write_text_file(design.to_step_file(), Some(path))
    return
  }

  //
  @fs.remove(path, allow_missing=true) catch {
    _ => ()
  }
  // Pin the leaf headers through the step library's timestamp hook so repeated
  // views are byte-identical and reuse SolidCraft's import cache.
  design
  .with_timestamp("1970-01-01T00:00:00")
  .write_solidcraft_script(script_path, leaves_dir~)
  @cli.eprintln("Wrote SolidCraft command script: " + script_path)
}

///|
/// Returns true when `shape` needs a baked and tessellated mesh for Blender
/// export (booleans, fillets, chamfers, imported STEP solids, or smooth
/// B-spline sweeps and bevel gears).
fn shape_needs_baked_mesh(shape : @step_cad.Shape) -> Bool {
  match shape {
    @step_cad.Shape::Difference(_)
    | @step_cad.Shape::Union(_)
    | @step_cad.Shape::Fillet(_)
    | @step_cad.Shape::Chamfer(_)
    | @step_cad.Shape::ImportedStep(_) => true
    @step_cad.Shape::SweptProfile(swept) =>
      swept.smooth_sides || swept.smooth_helix || swept.smooth_profile
    @step_cad.Shape::BevelGearBody(body) => body.smooth
    _ => false
  }
}

///|
/// Returns true when any body in `design` needs a baked and tessellated mesh
/// for Blender export.
pub fn design_needs_baked_mesh(design : @step_cad.Design) -> Bool {
  for node in design.nodes() {
    if shape_needs_baked_mesh(node.shape) {
      return true
    }
  }

  //
  false
}

///|
fn py_quote(s : String) -> String {
  "'" +
  s.replace_all(old="\\", new="\\\\").replace_all(old="'", new="\\'") +
  "'"
}

///|
fn tcl_quote(s : String) -> String {
  "\"" + s.replace(old="\\", new="\\\\").replace(old="\"", new="\\\"") + "\""
}

///|
fn sibling_stl_path(bpy_path : String, fallback_name : String) -> String {
  if bpy_path == "-" {
    "/tmp/" + fallback_name + ".stl"
  } else if bpy_path.has_suffix(".py") {
    bpy_path.unsafe_substring(start=0, end=bpy_path.length() - 3) + ".stl"
  } else {
    bpy_path + ".stl"
  }
}

///|
fn baked_stl_blender_python(stl_path : String, name : String) -> String {
  let abs_stl = absolute_path(stl_path)
  [
    "import bpy",
    "",
    "bpy.ops.wm.read_factory_settings(use_empty=True)",
    "",
    "stl_path = " + py_quote(abs_stl),
    "if hasattr(bpy.ops.wm, 'stl_import'):",
    "    bpy.ops.wm.stl_import(filepath=stl_path)",
    "else:",
    "    bpy.ops.import_mesh.stl(filepath=stl_path)",
    "",
    "mat = bpy.data.materials.new(name=" + py_quote(name + "_material") + ")",
    "mat.use_nodes = True",
    "for obj in bpy.context.selected_objects:",
    "    if obj.type == 'MESH':",
    "        obj.name = " + py_quote(name),
    "        obj.data.materials.append(mat)",
    "        try:",
    "            bpy.ops.object.shade_smooth()",
    "        except Exception:",
    "            pass",
    "",
  ].join("\n")
}

///|
async fn find_executable_tool(names : Array[String]) -> String? {
  let home = @env.get_env_var("HOME").unwrap_or("")
  for name in names {
    if home != "" {
      let candidate = home + "/tools/bin/" + name
      if (@fs.exists(candidate) catch { _ => false }) &&
        (@fs.can_execute(candidate) catch { _ => false }) {
        return Some(candidate)
      }
    }
    match @env.get_env_var("PATH") {
      Some(path) =>
        for dir in path.split(":") {
          let part = dir.to_owned()
          if part != "" {
            let candidate = part + "/" + name
            if (@fs.exists(candidate) catch { _ => false }) &&
              (@fs.can_execute(candidate) catch { _ => false }) {
              return Some(candidate)
            }
          }
        }
      None => ()
    }
  }

  //
  None
}

///|
async fn find_blender_cli() -> String? {
  match @env.get_env_var("BLENDER") {
    Some(path) if path != "" =>
      if (@fs.exists(path) catch { _ => false }) &&
        (@fs.can_execute(path) catch { _ => false }) {
        return Some(path)
      }
    _ => ()
  }
  match find_executable_tool(["blender"]) {
    Some(path) => return Some(path)
    None => ()
  }
  for
    path in [
      "/Applications/Blender.app/Contents/MacOS/Blender", "/usr/local/bin/blender",
      "/opt/homebrew/bin/blender",
    ] {
    if (@fs.exists(path) catch { _ => false }) &&
      (@fs.can_execute(path) catch { _ => false }) {
      return Some(path)
    }
  }

  //
  None
}

///|
async fn step_to_stl_for_blender(
  step_path : String,
  stl_path : String,
  json_errors : Bool,
) -> Unit {
  let abs_step = absolute_path(step_path)
  let abs_stl = absolute_path(stl_path)
  match find_executable_tool(["solidcraft-cli"]) {
    Some(sc) => {
      let tmp = @fs.tmpdir(prefix="ex-stl-") catch { _ => "" }
      if tmp != "" {
        let script_path = tmp + "/export.json"
        let script = "[{\"command\":\"file.insert_step\",\"params\":{\"path\":" +
          json_quote(abs_step) +
          ",\"flatten\":true}},{\"command\":\"file.export_stl\",\"params\":{\"path\":" +
          json_quote(abs_stl) +
          ",\"quality\":\"fine\"}}]\n"
        @fs.write_file(script_path, script) catch {
          _ => ()
        }
        let code = @process.run(sc, [
          "run", script_path, "--validation", "off", "--quiet",
        ]) catch {
          _ => -1
        }
        @fs.rmdir(tmp, recursive=true, allow_missing=true) catch {
          _ => ()
        }
        let size = @fs.file_size(abs_stl) catch { _ => 0L }
        if code == 0 && size > 84L {
          return
        }
      }
    }
    None => ()
  }
  match find_executable_tool(["occt-draw", "DRAWEXE", "draw"]) {
    Some(occt) => {
      let tcl = "pload ALL\ntestreadstep " +
        tcl_quote(abs_step) +
        " a\nincmesh a 0.01 -a 5 -parallel\nwritestl a " +
        tcl_quote(abs_stl) +
        "\nexit\n"
      let (r_in, w_in) = @process.write_to_process() catch {
        err =>
          report_failure(json_errors, EXIT_FAILURE, "stl_export_failed", [
            "cannot spawn OCCT DRAWEXE for STL export: \{err}",
          ])
      }
      w_in.write(tcl) catch {
        _ => ()
      }
      w_in.close()
      let (code, _) = @process.collect_output_merged(
        occt,
        ["-b"],
        extra_env=Map([("TK_SILENCE_DEPRECATION", "1")]),
        stdin=r_in,
      ) catch {
        err =>
          report_failure(json_errors, EXIT_FAILURE, "stl_export_failed", [
            "OCCT DRAWEXE failed during STL export: \{err}",
          ])
      }
      let size = @fs.file_size(abs_stl) catch { _ => 0L }
      if code == 0 && size > 0L {
        return
      }
      report_failure(json_errors, EXIT_FAILURE, "stl_export_failed", [
        "OCCT DRAWEXE failed to tessellate \{step_path} to \{stl_path}",
      ])
    }
    None =>
      report_failure(json_errors, EXIT_FAILURE, "stl_export_failed", [
        "neither solidcraft-cli nor occt-draw/DRAWEXE found for baked Blender STL tessellation",
      ])
  }
}

///|
/// Writes a Blender Python script for `design` at `path`. Designs with
/// booleans, edge features, imported STEP solids, or smooth B-spline surfaces
/// are baked to STEP, tessellated to a sibling `.stl`, and imported via
/// Blender's STL importer.
async fn write_blender_python_baked(
  design : @step_cad.Design,
  path : String,
  json_errors : Bool,
) -> Unit {
  if !design_needs_baked_mesh(design) {
    design.write_blender_python(stdout_path(Some(path)))
    return
  }
  let tmp = @fs.tmpdir(prefix="ex-bpy-") catch {
    err =>
      report_failure(json_errors, EXIT_FAILURE, "bake_failed", [
        "cannot create temporary directory: \{err}",
      ])
  }
  defer (@fs.rmdir(tmp, recursive=true, allow_missing=true) catch { _ => () })
  let tmp_step = tmp + "/baked.step"
  if design_needs_kernel(design) {
    write_baked_step(design, tmp_step, json_errors, "--bpy")
  } else {
    @step_cad.write_text_file(design.to_step_file(), Some(tmp_step))
  }
  let stl_path = sibling_stl_path(path, design.name)
  step_to_stl_for_blender(tmp_step, stl_path, json_errors)
  let script = baked_stl_blender_python(stl_path, design.name)
  @step_cad.write_text_file(script, stdout_path(Some(path)))
}

///|
/// Writes a `.blend` file for `design` at `path`. Designs needing a baked mesh
/// are baked to STEP, tessellated to a temporary STL, and imported via the
/// Blender CLI.
async fn write_blend_file_baked(
  design : @step_cad.Design,
  path : String,
  json_errors : Bool,
) -> Unit {
  if !design_needs_baked_mesh(design) {
    design.create_blender_file(path)
    return
  }
  let blender = match find_blender_cli() {
    Some(bin) => bin
    None =>
      report_failure(json_errors, EXIT_FAILURE, "blend_export_failed", [
        "Blender CLI not found (checked $BLENDER, ~/tools/bin/blender, PATH, and standard install locations)",
      ])
  }
  let tmp = @fs.tmpdir(prefix="ex-blend-") catch {
    err =>
      report_failure(json_errors, EXIT_FAILURE, "bake_failed", [
        "cannot create temporary directory: \{err}",
      ])
  }
  defer (@fs.rmdir(tmp, recursive=true, allow_missing=true) catch { _ => () })
  let tmp_step = tmp + "/baked.step"
  let tmp_stl = tmp + "/baked.stl"
  if design_needs_kernel(design) {
    write_baked_step(design, tmp_step, json_errors, "--blend")
  } else {
    @step_cad.write_text_file(design.to_step_file(), Some(tmp_step))
  }
  step_to_stl_for_blender(tmp_step, tmp_stl, json_errors)
  let script = tmp + "/script.py"
  @step_cad.write_text_file(
    baked_stl_blender_python(tmp_stl, design.name),
    Some(script),
  )
  let expr = "import bpy; bpy.ops.wm.save_as_mainfile(filepath=" +
    py_quote(absolute_path(path)) +
    ")"
  let (code, output) = @process.collect_output_merged(blender, [
    "--background", "--factory-startup", "--python-exit-code", "1", "--python", script,
    "--python-expr", expr,
  ]) catch {
    err =>
      report_failure(json_errors, EXIT_FAILURE, "blend_export_failed", [
        "failed to run Blender at \{blender}: \{err}",
      ])
  }
  if code != 0 {
    let msg = (output.text() catch { _ => "" }).trim().to_owned()
    report_failure(json_errors, EXIT_FAILURE, "blend_export_failed", [
      "failed to write '\{path}': blender exited with status \{code}: \{msg}",
    ])
  }
}

///|
/// cad_version_line stamps this repository's version, from `get_version()`,
/// into every generated STEP HEADER. `gmlewis/step` writes the STEP text and
/// contributes its own version and the exact command line; this line adds the
/// version of the module that authored the design.
fn cad_version_line() -> String {
  "  CAD version: " + @cad.get_version()
}

///|
/// Formats a self-documenting STEP header comment block containing the exact
/// invocation command and all component parameters (preserving any existing
/// part-level documentation).
fn build_step_documentation(comp : @cad.Component, existing : String) -> String {
  let lines : Array[String] = [
    "  Generated by the gmlewis/cad MoonBit CAD library.",
    "  Repository: https://github.com/gmlewis/moonbit-cad",
    "  Component:  " + comp.display_name(),
    "  Command:    " + @env.args().join(" "),
    cad_version_line(),
  ]
  if !comp.parameters.is_empty() {
    lines.push("  Parameters:")
    let keys : Array[String] = []
    comp.parameters.each(fn(k, _) { keys.push(k) })
    keys.sort()
    for k in keys {
      match comp.parameters.get(k) {
        Some(v) => lines.push("    " + k + " = " + v)
        None => ()
      }
    }
  }
  if existing != "" {
    lines.push(existing)
  }

  //
  lines.join("\n")
}

///|
/// Writes `provenance.json` next to exported printable STEPs so downstream
/// `.3mf` mesh exports can embed the exact MoonBit command, the repository
/// version, and the parameters used to generate the parts.
async fn write_provenance_json(dir : String, comp : @cad.Component) -> Unit {
  let argv = @env.args()
  let quoted_args = argv.map(json_quote).join(", ")
  let shell_cmd = argv.join(" ")
  let params_entries : Array[String] = []
  comp.parameters.each(fn(k, v) {
    params_entries.push(json_quote(k) + ": " + json_quote(v))
  })
  let params_json = "{" + params_entries.join(", ") + "}"
  let doc =
    $|{
    $|  "schema": "gmlewis/cad/provenance@1",
    $|  "component": \{json_quote(comp.display_name())},
    $|  "command": \{json_quote(shell_cmd)},
    $|  "version": \{json_quote(@cad.get_version())},
    $|  "argv": [\{quoted_args}],
    $|  "elephant_foot_chamfer_mm": \{@cad.DEFAULT_ELEPHANT_FOOT_CHAMFER_MM},
    $|  "parameters": \{params_json}
    $|}
    $|
  @step_cad.write_text_file(doc, Some(dir + "/provenance.json"))
}

///|
/// Maximum STEP file size (bytes) for OCCT bottom-face chamfering. Larger
/// multi-body B-spline cartridges (the 30–40 MB swept herringbone gearsets)
/// take minutes to chamfer, so `apply_bottom_chamfer` skips them and leaves
/// the file unchamfered; builds stay bounded and printable.
const MAX_CHAMFER_STEP_BYTES : Int64 = 10L * 1024L * 1024L

///|
/// Applies a 45-degree bottom-face (`z = 0`) elephant-foot chamfer to a
/// printable STEP file in place via `scripts/csg_eval.py --chamfer-bottom`.
/// Fails with exit 1 when the chamfer cannot be applied; files larger than
/// `MAX_CHAMFER_STEP_BYTES` are skipped with a note so the oversized gear
/// cartridges (which every planetary example prints) still build.
pub async fn apply_bottom_chamfer(
  path : String,
  chamfer_mm~ : Double = @cad.DEFAULT_ELEPHANT_FOOT_CHAMFER_MM,
) -> Unit {
  if chamfer_mm <= 0.0 {
    return
  }
  let size = @fs.file_size(path) catch {
    err =>
      report_failure(false, EXIT_FAILURE, "chamfer_failed", [
        "cannot read \{path} for the bottom chamfer: \{err}",
      ])
  }
  if size <= 0L {
    report_failure(false, EXIT_FAILURE, "chamfer_failed", [
      "cannot apply the bottom chamfer: \{path} is empty",
    ])
  }
  if size > MAX_CHAMFER_STEP_BYTES {
    @cli.eprintln(
      "note: skipping bottom chamfer for \{path} (\{size} bytes exceeds the \{MAX_CHAMFER_STEP_BYTES}-byte limit)",
    )
    return
  }
  let res = Some(
    @process.collect_output_merged("python3", [
      "scripts/csg_eval.py",
      path,
      "-o",
      path,
      "--chamfer-bottom",
      chamfer_mm.to_string(),
    ]),
  ) catch {
    _ => None
  }
  match res {
    Some((code, out)) =>
      if code != 0 {
        let msg = out.text() catch { _ => "" }
        let trimmed = msg.trim()
        report_failure(false, EXIT_FAILURE, "chamfer_failed", [
          "bottom chamfer failed for \{path}: \{trimmed}",
        ])
      }
    None =>
      report_failure(false, EXIT_FAILURE, "chamfer_failed", [
        "python3 and Python OCP are required for the bottom chamfer of " + path,
      ])
  }
}

///|
fn csg_sibling_path(path : String) -> String {
  if path.has_suffix(".step") {
    path.unsafe_substring(start=0, end=path.length() - 5) + "-csg.step"
  } else if path.has_suffix(".stp") {
    path.unsafe_substring(start=0, end=path.length() - 4) + "-csg.step"
  } else {
    path + "-csg.step"
  }
}

///|
/// Writes `design` as a flat, trimmed B-Rep STEP through the headless
/// `scripts/csg_eval.py` evaluator. `--bake` is the one-command path and
/// `--eval` shares it. It needs Python OCP (`cadquery-ocp`) only — no
/// SolidCraft and no DRAW executable — and reports failures through the shared
/// error contract instead of panicking.
async fn write_baked_step(
  design : @step_cad.Design,
  path : String,
  json_errors : Bool,
  flag : String,
) -> Unit {
  let text = design.to_step_evaluated() catch {
    @step_cad.CsgEvalError(msg) =>
      report_failure(json_errors, EXIT_FAILURE, "bake_failed", [
        flag + " " + path + ": " + msg,
      ])
    err =>
      report_failure(json_errors, EXIT_FAILURE, "bake_failed", [
        flag + " " + path + ": " + err.to_string(),
      ])
  }
  @step_cad.write_text_file(text, stdout_path(Some(path)))
}

///|
/// Writes one printable part as the **baked** geometry at `path` and keeps the
/// raw CSG tree beside it as `<name>-csg.step`. The boolean tree is evaluated
/// with `scripts/csg_eval.py` (bodies keep their design names); baking
/// failures abort loudly via `report_failure(..., "bake_failed", ...)` instead
/// of silently writing an unevaluated CSG tree.
async fn write_print_part(
  design : @step_cad.Design,
  path : String,
  bottom_chamfer_mm~ : Double = @cad.DEFAULT_ELEPHANT_FOOT_CHAMFER_MM,
  print_settings~ : String? = None,
  json_errors~ : Bool = false,
) -> Unit {
  if design_needs_kernel(design) {
    let csg_path = csg_sibling_path(path)
    @step_cad.write_text_file(design.to_csg_step(), Some(csg_path))
    let args : Array[String] = ["scripts/csg_eval.py", csg_path, "-o", path]
    let result = Some(@process.collect_output_merged("python3", args)) catch {
      _ => None
    }
    match result {
      Some((code, out)) =>
        if code != 0 {
          let msg = (out.text() catch { _ => "" }).trim().to_owned()
          report_failure(json_errors, EXIT_FAILURE, "bake_failed", [
            "could not evaluate printable part \{path}: \{msg}",
          ])
        } else if bottom_chamfer_mm > 0.0 {
          // Chamfer the evaluated, flat B-Rep; chamfering the CSG tree would
          // only see its flat leaves.
          apply_bottom_chamfer(path, chamfer_mm=bottom_chamfer_mm)
        }
      None =>
        report_failure(json_errors, EXIT_FAILURE, "bake_failed", [
          "python3/csg_eval.py unavailable while evaluating printable part \{path}",
        ])
    }
  } else {
    @step_cad.write_text_file(design.to_step_file(), Some(path))
  }
  ensure_print_settings_comment(path, print_settings)
}

///|
/// Ensures the printable STEP file at `path` carries the one-line
/// `layer_height_mm=...` print metadata in its STEP header comment. Used
/// after OCCT rewrites the file, which drops the original documentation.
async fn ensure_print_settings_comment(
  path : String,
  settings : String?,
) -> Unit {
  match settings {
    None => ()
    Some(line) => {
      let text = @fs.read_file(path).text() catch { _ => return }
      if text.contains("layer_height_mm=") {
        return
      }
      match text.find("HEADER;") {
        Some(idx) => {
          let head = text[:idx + 7].to_owned()
          let tail = text[idx + 7:].to_owned()
          @step_cad.write_text_file(
            head + "\n/* " + line + " */\n" + tail,
            Some(path),
          )
        }
        None => ()
      }
    }
  }
}

///|
/// Adds the standard output options to an example's argument spec.
pub fn with_output_args(spec : Map[String, @cli.Arg]) -> Map[String, @cli.Arg] {
  spec.set(
    "out",
    @cli.opt_string(
      short='o',
      help="Write flat STEP file to path ('-' for stdout)",
    ),
  )
  spec.set(
    "view",
    @cli.opt_string(
      help="Write the --view artifact to path: a STEP file when the design has no booleans or edge trimming, or a SolidCraft live-kernel command script plus STEP leaf pieces when it does",
    ),
  )
  spec.set(
    "assembly",
    @cli.opt_string(help="Write hierarchical assembly STEP file to path"),
  )
  spec.set(
    "assembly-instanced",
    @cli.opt_string(
      help="Write a deduplicated, instanced hierarchical assembly STEP to path",
    ),
  )
  spec.set(
    "bake",
    @cli.opt_string(
      help="Write flat, trimmed B-Rep STEP to path with the headless OCCT/OCP evaluator (Python OCP only; no SolidCraft)",
    ),
  )
  spec.set(
    "eval",
    @cli.opt_string(help="Write OCCT boolean-evaluated STEP file to path"),
  )
  spec.set(
    "gltf",
    @cli.opt_string(help="Write posed Z-up glTF 2.0 file to path"),
  )
  spec.set(
    "bpy",
    @cli.opt_string(help="Write Blender 5.0 Python script to path"),
  )
  spec.set(
    "blender",
    @cli.opt_string(help="Write Blender 5.0 Python script to path"),
  )
  spec.set(
    "blend",
    @cli.opt_string(help="Create .blend file via Blender CLI at path"),
  )
  spec.set(
    "urdf",
    @cli.opt_string(
      short='u',
      help="Write URDF XML file to path ('-' for stdout)",
    ),
  )
  spec.set(
    "bundle",
    @cli.opt_string(
      short='b',
      help="Write ROS 2 URDF bundle (with .gltf, .step, and printable parts) to directory",
    ),
  )
  spec.set(
    "bom",
    @cli.opt_string(help="Write bill-of-materials CSV to path ('-' for stdout)"),
  )
  spec.set(
    "plan",
    @cli.opt_string(help="Write ordered assembly plan to path ('-' for stdout)"),
  )
  spec.set(
    "report",
    @cli.opt_string(
      help="Write power/IO/wiring report to path ('-' for stdout)",
    ),
  )
  spec.set(
    "control",
    @cli.opt_string(help="Write ros2_control YAML to path ('-' for stdout)"),
  )
  spec.set(
    "pins",
    @cli.opt_string(help="Write firmware pin-map CSV to path ('-' for stdout)"),
  )
  spec.set(
    "motions",
    @cli.opt_string(
      help="Write motions.json animation clips to path ('-' for stdout)",
    ),
  )
  spec.set(
    "list-motions",
    @cli.flag(help="List available motion clips and descriptions to stdout"),
  )
  spec.set(
    "package",
    @cli.opt_string(
      help="Write the complete build package (BOM, sourcing, printable STEP parts, control, URDF bundle) to a directory",
    ),
  )
  spec.set(
    "posed-parts",
    @cli.opt_string(
      help="Write world-posed per-link STEP files for interference analysis to directory",
    ),
  )
  spec.set(
    "print-parts",
    @cli.opt_string(
      help="Write standalone 3D-printable STEP parts and print-list.csv to directory",
    ),
  )
  spec.set(
    "detail",
    @cli.opt_string(
      help="Geometry detail level: simplified, detailed, or fully-modeled",
    ),
  )
  spec.set(
    "assembly-detail",
    @cli.opt_string(
      help="Cap the detail level of the assembly/exploded STEP exports: simplified, detailed, or fully-modeled (default: same as --detail). Bodies tagged above the cap are omitted from assembly exports; printable parts are unaffected",
    ),
  )
  spec.set(
    "process",
    @cli.opt_string(
      help="Manufacturing process for DFM features: fdm, sls, cnc, or nominal (default: fdm for --package/--print-parts, nominal otherwise)",
    ),
  )
  spec.set(
    "fdm",
    @cli.flag(
      help="Shortcut for --process fdm (enable support-free FDM DFM features such as 45-degree teardrop horizontal bores)",
    ),
  )
  spec.set(
    "bedSize",
    @cli.opt_string(
      help="Print bed size WxDxH in mm for the fit check (default 220x220x250)",
    ),
  )
  spec.set(
    "threads",
    @cli.opt_string(help="Thread mode override: none, cosmetic, or helical"),
  )
  spec.set(
    "check",
    @cli.flag(
      help="Print assembly/hardware warnings, and any declared tolerance stack-up, to stderr",
    ),
  )
  spec.set(
    "analyze",
    @cli.flag(help="Print statics, CoM, inertia, and joint torque margins"),
  )
  spec.set(
    "inspect-json",
    @cli.flag(
      help="Print a JSON summary of mass, pose, torque margins, printable parts, and interference",
    ),
  )
  spec.set(
    "rl-task",
    @cli.flag(
      help="Print the component's RL observation/action/reward contract as JSON",
    ),
  )
  spec.set(
    "collisions",
    @cli.flag(help="Analyze placed parts for unintended overlaps"),
  )
  spec.set(
    "validate",
    @cli.flag(
      help="Run `moon run scripts/validate-step -- --no-mesh` and `moon run scripts/validate-urdf` on the generated STEP and URDF",
    ),
  )
  spec.set(
    "validate-meshes",
    @cli.flag(
      help="With --validate, also check the URDF bundle meshes (requires --bundle)",
    ),
  )
  spec.set(
    "check-explode",
    @cli.flag(
      help="Run `moon run scripts/check-explode` on the generated build package",
    ),
  )
  spec.set(
    "no-check-explode",
    @cli.flag(help="Skip explode plan validation for --package output"),
  )
  spec.set(
    "audit",
    @cli.flag(
      help="Print every body's world bounding box and mass, flag stale placeholder inertials, and list bodies that touch nothing",
    ),
  )
  spec.set(
    "audit-filter",
    @cli.opt_string(
      help="Only list bodies whose link, body, or part name contains this text (--audit)",
    ),
  )
  spec.set(
    "holes",
    @cli.flag(
      help="Print the world entry/exit center of every profile hole and reject holes that cross a profile boundary",
    ),
  )
  spec.set(
    "min-wall",
    @cli.opt_string(
      help="Thinnest wall in mm accepted around a hole before --holes advises (default 0.6)",
    ),
  )
  spec.set(
    "fit",
    @cli.flag(
      help="Run scripts/check_interferences.py on world-posed per-link STEP files (exact OCCT overlap check)",
    ),
  )
  spec.set(
    "fit-near",
    @cli.opt_string(
      help="List every body whose bounding box lies within --fit-radius of the bodies matching this text",
    ),
  )
  spec.set(
    "fit-radius",
    @cli.opt_string(help="Search radius in mm for --fit-near (default 2)"),
  )
  spec.set(
    "json-errors",
    @cli.flag(
      help="Report every failure as one `gmlewis/cad/error@1` JSON line on stderr",
    ),
  )

  //
  spec
}

///|
/// Reads an optional numeric CLI flag, falling back to `default` when the
/// flag is absent or not a number.
fn cli_double(args : @cli.Args, name : String, default : Double) -> Double {
  match args.string_opt(name) {
    Some(text) => @string.parse_double(text.trim()) catch { _ => default }
    None => default
  }
}

///|
/// Collects the standard output values from parsed arguments.
pub fn output_paths(args : @cli.Args) -> OutputPaths {
  {
    step: args.string_opt("out"),
    view: args.string_opt("view"),
    assembly: args.string_opt("assembly"),
    assembly_instanced: args.string_opt("assembly-instanced"),
    bake: args.string_opt("bake"),
    eval: args.string_opt("eval"),
    gltf: args.string_opt("gltf"),
    bpy: args.string_opt("bpy"),
    blender: args.string_opt("blender"),
    blend: args.string_opt("blend"),
    urdf: args.string_opt("urdf"),
    bundle: args.string_opt("bundle"),
    bom: args.string_opt("bom"),
    plan: args.string_opt("plan"),
    report: args.string_opt("report"),
    control: args.string_opt("control"),
    pins: args.string_opt("pins"),
    motions: args.string_opt("motions"),
    list_motions: args.flag("list-motions"),
    build_package: args.string_opt("package"),
    print_parts: args.string_opt("print-parts"),
    posed_parts: args.string_opt("posed-parts"),
    detail: args.string_opt("detail").unwrap_or("simplified"),
    assembly_detail: args.string_opt("assembly-detail").unwrap_or(""),
    process: args.string_opt("process").unwrap_or(""),
    fdm: args.flag("fdm"),
    threads: args.string_opt("threads").unwrap_or(""),
    bed_size: args.string_opt("bedSize").unwrap_or(""),
    check: args.flag("check"),
    analyze: args.flag("analyze"),
    inspect_json: args.flag("inspect-json"),
    rl_task: args.flag("rl-task"),
    collisions: args.flag("collisions"),
    validate: args.flag("validate"),
    validate_meshes: args.flag("validate-meshes"),
    check_explode: !args.flag("no-check-explode"),
    audit: args.flag("audit"),
    audit_filter: args.string_opt("audit-filter").unwrap_or(""),
    holes: args.flag("holes"),
    min_wall_mm: cli_double(args, "min-wall", 0.6),
    fit: args.flag("fit"),
    fit_near: args.string_opt("fit-near").unwrap_or(""),
    fit_radius_mm: cli_double(args, "fit-radius", 2.0),
    json_errors: args.flag("json-errors"),
  }
}

///|
/// Parses the `--detail` flag; an invalid value is a usage error (exit 2).
pub fn OutputPaths::detail_level(
  self : OutputPaths,
) -> @step_common.DetailLevel {
  match @cad.parse_detail_level(self.detail) {
    Some(level) => level
    None =>
      report_failure(self.json_errors, EXIT_USAGE, "invalid_value", [
        "invalid --detail '" +
        self.detail +
        "' (expected simplified, detailed, or fully-modeled)",
      ])
  }
}

///|
/// Parses `--assembly-detail`; `None` when the flag was not given (assembly
/// STEP keeps every body). An invalid value is a usage error (exit 2).
pub fn OutputPaths::assembly_detail_level(
  self : OutputPaths,
) -> @step_common.DetailLevel? {
  if self.assembly_detail == "" {
    return None
  }

  //
  match @cad.parse_detail_level(self.assembly_detail) {
    Some(level) => Some(level)
    None =>
      report_failure(self.json_errors, EXIT_USAGE, "invalid_value", [
        "invalid --assembly-detail '" +
        self.assembly_detail +
        "' (expected simplified, detailed, or fully-modeled)",
      ])
  }
}

///|
/// Detail level to build printable artifacts at. When `--assembly-detail` is
/// set, printables always build at `max(--detail, detailed)` so the printed
/// part never silently inherits the coarsened assembly detail; otherwise
/// this is just `--detail`.
pub fn OutputPaths::print_detail_level(
  self : OutputPaths,
) -> @step_common.DetailLevel {
  let requested = self.detail_level()

  //
  match self.assembly_detail_level() {
    Some(_) =>
      match requested {
        @step_common.DetailLevel::Simplified =>
          @step_common.DetailLevel::Detailed
        other => other
      }
    None => requested
  }
}

///|
/// Resolves the manufacturing process from `--process` / `--fdm`, defaulting to
/// `Fdm` for printable exports (`--package` or `--print-parts`) and `Nominal`
/// otherwise. An invalid `--process` value is a usage error (exit 2).
pub fn OutputPaths::mfg_process(self : OutputPaths) -> @step_common.MfgProcess {
  if self.process != "" {
    match @step_common.MfgProcess::parse(self.process) {
      Some(proc) => return proc
      None =>
        report_failure(self.json_errors, EXIT_USAGE, "invalid_value", [
          "invalid --process '" +
          self.process +
          "' (expected fdm, sls, cnc, or nominal)",
        ])
    }
  }

  //
  if self.fdm || self.build_package is Some(_) || self.print_parts is Some(_) {
    @step_common.MfgProcess::Fdm
  } else {
    @step_common.MfgProcess::Nominal
  }
}

///|
/// Parses `--bedSize WxDxH`, falling back to the 220 x 220 x 250 mm default.
pub fn OutputPaths::print_bed(self : OutputPaths) -> @cad.PrintBedSpec {
  if self.bed_size == "" {
    return @cad.PrintBedSpec::default()
  }

  //
  match @cad.PrintBedSpec::parse(self.bed_size) {
    Some(bed) => bed
    None =>
      report_failure(self.json_errors, EXIT_USAGE, "invalid_value", [
        "invalid --bedSize '" +
        self.bed_size +
        "' (expected WxDxH in mm, e.g. 220x220x250)",
      ])
  }
}

///|
/// Parses the `--threads` flag, returning `None` when it was not given.
pub fn OutputPaths::thread_rep(
  self : OutputPaths,
) -> @step_common.ThreadRepresentation? {
  if self.threads == "" {
    return None
  }

  //
  match @cad.parse_thread_rep(self.threads) {
    Some(rep) => Some(rep)
    None =>
      report_failure(self.json_errors, EXIT_USAGE, "invalid_value", [
        "invalid --threads '" +
        self.threads +
        "' (expected none, cosmetic, or helical)",
      ])
  }
}

///|
fn any_output(output : OutputPaths) -> Bool {
  output.step is Some(_) ||
  output.view is Some(_) ||
  output.assembly is Some(_) ||
  output.assembly_instanced is Some(_) ||
  output.bake is Some(_) ||
  output.eval is Some(_) ||
  output.gltf is Some(_) ||
  output.bpy is Some(_) ||
  output.blender is Some(_) ||
  output.blend is Some(_) ||
  output.urdf is Some(_) ||
  output.bundle is Some(_) ||
  output.bom is Some(_) ||
  output.plan is Some(_) ||
  output.report is Some(_) ||
  output.control is Some(_) ||
  output.pins is Some(_) ||
  output.motions is Some(_) ||
  output.list_motions ||
  output.build_package is Some(_) ||
  output.print_parts is Some(_) ||
  output.posed_parts is Some(_) ||
  output.analyze ||
  output.inspect_json ||
  output.rl_task ||
  output.collisions ||
  output.validate ||
  output.validate_meshes
}

///|
/// True when any output writes a file (everything except stdout-only
/// summaries such as `--analyze` and `--inspect-json`).
fn has_file_output(output : OutputPaths) -> Bool {
  output.step is Some(_) ||
  output.view is Some(_) ||
  output.assembly is Some(_) ||
  output.assembly_instanced is Some(_) ||
  output.bake is Some(_) ||
  output.eval is Some(_) ||
  output.gltf is Some(_) ||
  output.bpy is Some(_) ||
  output.blender is Some(_) ||
  output.blend is Some(_) ||
  output.urdf is Some(_) ||
  output.bundle is Some(_) ||
  output.bom is Some(_) ||
  output.plan is Some(_) ||
  output.report is Some(_) ||
  output.control is Some(_) ||
  output.pins is Some(_) ||
  output.motions is Some(_) ||
  output.build_package is Some(_) ||
  output.print_parts is Some(_) ||
  output.posed_parts is Some(_) ||
  output.collisions ||
  output.validate ||
  output.validate_meshes
}

///|
fn analysis_number(value : Double) -> String {
  let rounded = (value * 1000.0).round() / 1000.0

  //
  rounded.to_string()
}

///|
/// Prints the whole-robot statics table to stdout.
fn print_robot_analysis(analysis : @cad.RobotAnalysis) -> Unit {
  println("Robot analysis: " + analysis_number(analysis.total_mass_kg) + " kg")
  for pose in analysis.poses {
    println(
      "Pose '" +
      pose.name +
      "': CoM (" +
      analysis_number(pose.com_m.0) +
      ", " +
      analysis_number(pose.com_m.1) +
      ", " +
      analysis_number(pose.com_m.2) +
      ") m, Iyy " +
      analysis_number(pose.inertia.iyy) +
      " kg m^2",
    )
    println(
      "  joint                     tau_static   tau_rated   safety   status",
    )
    for joint in pose.joints {
      println(
        "  " +
        joint.joint +
        "  " +
        analysis_number(joint.tau_static_nm) +
        "  " +
        analysis_number(joint.tau_rated_nm) +
        "  " +
        (if joint.passive { "-" } else { analysis_number(joint.safety_factor) }) +
        "  " +
        (if joint.passive {
          "PASSIVE"
        } else if joint.ok {
          "OK"
        } else {
          "LOW"
        }),
      )
    }
    for contact in pose.contacts {
      println(
        "  contact '" +
        contact.name +
        "' min z " +
        analysis_number(contact.min_z_m) +
        " m",
      )
    }
    if pose.contact_misalignment_m > 0.0 {
      println(
        "  contact misalignment " +
        analysis_number(pose.contact_misalignment_m * 1000.0) +
        " mm",
      )
    }
  }
  for warning in analysis.warnings {
    println("warning: " + warning)
  }
}

///|
fn stdout_path(path : String?) -> String? {
  match path {
    Some(p) => if p == "-" { None } else { Some(p) }
    None => None
  }
}

///|
/// The directory that must exist before `path` can be written as a file.
///
/// `"."` when `path` has no separator, so a bare file name is always writable.
fn path_parent(path : String) -> String {
  match path.rev_find("/") {
    Some(0) => "/"
    Some(slash) => path[0:slash].to_owned()
    None => "."
  }
}

///|
/// Every file output in `output` as `(flag, path)`, skipping stdout (`-`).
///
/// The flag names the option in the failure message, so a caller that passed
/// several outputs learns which one was rejected.
fn file_output_paths(output : OutputPaths) -> Array[(String, String)] {
  let candidates : Array[(String, String?)] = [
    ("-o", output.step),
    ("--view", output.view),
    ("--assembly", output.assembly),
    ("--assembly-instanced", output.assembly_instanced),
    ("--blend", output.blend),
    ("--blender", output.blender),
    ("--bom", output.bom),
    ("--bpy", output.bpy),
    ("--control", output.control),
    ("--bake", output.bake),
    ("--eval", output.eval),
    ("--gltf", output.gltf),
    ("--motions", output.motions),
    ("--pins", output.pins),
    ("--plan", output.plan),
    ("--report", output.report),
    ("--urdf", output.urdf),
  ]
  let paths : Array[(String, String)] = []
  for candidate in candidates {
    let (flag, path) = candidate
    match path {
      Some(path) => if path != "-" { paths.push((flag, path)) }
      None => ()
    }
  }

  //
  paths
}

///|
/// Every directory output in `output` as `(flag, directory)`.
///
/// These are created when missing; only an existing regular file at the path
/// is an error.
fn dir_output_paths(output : OutputPaths) -> Array[(String, String)] {
  let candidates : Array[(String, String?)] = [
    ("--bundle", output.bundle),
    ("--package", output.build_package),
    ("--posed-parts", output.posed_parts),
    ("--print-parts", output.print_parts),
  ]
  let paths : Array[(String, String)] = []
  for candidate in candidates {
    let (flag, dir) = candidate
    match dir {
      Some(dir) => paths.push((flag, dir))
      None => ()
    }
  }

  //
  paths
}

///|
/// Reports `bad_output_path` unless every requested output can be created.
///
/// A missing parent directory used to surface as a bare
/// `@fs.open(): "<path>": No such file or directory` from the writer: no
/// `error:` prefix, no stable code, and nothing a script can branch on. This
/// runs before anything is written, so a rejected path never leaves half a
/// build package behind.
async fn preflight_output_paths(output : OutputPaths) -> Unit {
  for entry in file_output_paths(output) {
    let (flag, path) = entry
    let parent = path_parent(path)
    let kind = @fs.kind(parent) catch { _ => @fs.FileKind::Unknown }
    match kind {
      @fs.FileKind::Directory => ()
      @fs.FileKind::Unknown =>
        report_failure(output.json_errors, EXIT_FAILURE, "bad_output_path", [
          flag +
          " " +
          path +
          ": parent directory '" +
          parent +
          "' does not exist (create it first)",
        ])
      _ =>
        report_failure(output.json_errors, EXIT_FAILURE, "bad_output_path", [
          flag +
          " " +
          path +
          ": parent path '" +
          parent +
          "' is not a directory",
        ])
    }
  }
  for entry in dir_output_paths(output) {
    let (flag, dir) = entry
    let kind = @fs.kind(dir) catch { _ => @fs.FileKind::Unknown }
    match kind {
      @fs.FileKind::Directory | @fs.FileKind::Unknown => ()
      _ =>
        report_failure(output.json_errors, EXIT_FAILURE, "bad_output_path", [
          flag + " " + dir + ": path exists and is not a directory",
        ])
    }
  }
}

///|
/// Loads the shared supplier catalog and overlays the example's own
/// `supplier-links.txt` when one is present.
///
/// The catalog lives at `catalog/suppliers.txt` relative to the repository
/// root, so examples keep one shared default mapping while still being able to
/// override a supplier, URL, note, or cost locally.
pub async fn load_supplier_links(
  example_dir : String,
) -> Array[@cad.SupplierLink] {
  let catalog_text = @fs.read_file("catalog/suppliers.txt").text() catch {
    _ => ""
  }
  let example_text = if example_dir == "" {
    ""
  } else {
    @fs.read_file(example_dir + "/supplier-links.txt").text() catch {
      _ => ""
    }
  }

  //
  @cad.merge_supplier_links(
    @cad.parse_supplier_links(catalog_text),
    @cad.parse_supplier_links(example_text),
  )
}

///|
/// Derives `explode-plan.json` for a build package from the declared
/// `explode-offsets.json`, reporting a failure through the error contract.
///
/// The package build treats a missing or invalid plan as fatal, so this
/// reports the reason as a `explode_check_failed` failure: one `error: …` line
/// in prose, one `gmlewis/cad/error@1` line under `--json-errors`, exit 1.
pub async fn derive_explode_plan(dir : String, json_errors : Bool) -> Unit {
  match explode_plan_problem(dir) {
    Some(message) =>
      report_failure(json_errors, EXIT_FAILURE, "explode_check_failed", [
        message,
      ])
    None => ()
  }
}

///|
/// Derives `explode-plan.json`, returning the reason it could not instead of
/// printing it, so `write_output` can report it through the error contract:
/// one `error: …` line in prose, one `gmlewis/cad/error@1` line under
/// `--json-errors`.
async fn explode_plan_problem(dir : String) -> String? {
  let offsets_path = dir + "/explode-offsets.json"
  let text = @fs.read_file(offsets_path).text() catch {
    err => return Some("cannot read \{offsets_path}: \{err}")
  }
  let doc = @cad.parse_explode_offsets(text) catch {
    @cad.ExplodeError(msg) =>
      return Some("invalid explode-offsets.json in \{dir}: \{msg}")
  }
  let trimmed = if dir.has_suffix("/") { dir[:dir.length() - 1] } else { dir }
  let parts = trimmed.split("/").collect()
  let example = match parts.last() {
    Some(part) => part.to_owned()
    None => dir
  }
  let plan = @cad.build_explode_plan(doc, example~) catch {
    @cad.ExplodeError(msg) =>
      return Some("invalid explode-offsets.json in \{dir}: \{msg}")
  }
  @fs.write_file(dir + "/explode-plan.json", plan.stringify(indent=2)) catch {
    err => return Some("cannot write \{dir}/explode-plan.json: \{err}")
  }
  //
  None
}

///|
/// Serializes explicit explode offsets into the canonical JSON contract
/// (`explode-offsets.json`). Written by the joint-tree mechanism so its
/// plan comes from declared offsets rather than STEP reconstruction.
fn explode_offsets_json(
  offsets : Array[(String, (Double, Double, Double))],
  design : @step_cad.Design,
) -> String {
  let centers : Map[String, (Double, Double, Double)] = Map([])
  for node in design.nodes() {
    let (x0, x1, y0, y1, z0, z1) = node.bounding_box()
    centers.set(node.name, ((x0 + x1) / 2.0, (y0 + y1) / 2.0, (z0 + z1) / 2.0))
  }
  let nodes : Array[@cad.ExplodeOffsetNode] = []
  for (name, offset) in offsets {
    let color = @cad.explode_role_color(name, "")
    let node = match centers.get(name) {
      Some(center) =>
        @cad.ExplodeOffsetNode::new(
          name~,
          offset_mm=offset,
          assembled_center_mm=center,
          color~,
        )
      None => @cad.ExplodeOffsetNode::new(name~, offset_mm=offset, color~)
    }
    nodes.push(node)
  }

  //
  @cad.ExplodeOffsets::freeform(nodes).to_json() catch {
    @cad.ExplodeError(msg) =>
      report_failure(false, EXIT_FAILURE, "explode_check_failed", [msg])
  }
}

///|
/// Writes one world-posed STEP file per link into `dir`, the form the exact
/// interference check needs (the `--bundle` parts are link-local instead).
async fn write_posed_parts(
  comp : @cad.Component,
  robot : @urdf.Robot,
  dir : String,
  joint_positions~ : Map[String, Double],
) -> Unit {
  @fs.mkdir(dir, recursive=true, allow_exist=true)
  let (links, _, _) = comp.compile_links()
  let fk = robot.forward_kinematics(joint_positions~)

  //
  for link in links {
    let world = fk.get(link.name).unwrap_or(@urdf.Transform::identity())
    let mut design = @step_cad.Design::new(name=link.name).with_documentation(
      cad_version_line(),
    )

    //
    for body in link.bodies {
      design = design.add(
        @cad.transform_scene_node_urdf(body.node, world).with_name(
          link.name + "_" + body.name,
        ),
      )
    }
    let posed = if design_needs_kernel(design) {
      bake_kernel_nodes(design)
    } else {
      design
    }
    posed.write_step_file(Some(dir + "/" + link.name + ".step"))
  }
}

///|
/// Runs scripts/check_interferences.py on world-posed per-link STEP files and
/// removes the temporary files afterwards. Returns false when any two solids
/// share positive volume.
async fn run_fit_check(
  comp : @cad.Component,
  robot : @urdf.Robot,
  joint_positions~ : Map[String, Double],
) -> Bool {
  let dir = "/tmp/" + robot.name + "-fit-posed"
  write_posed_parts(comp, robot, dir, joint_positions~)

  //
  @cli.eprintln(
    "fit: python3 scripts/check_interferences.py --parts-dir " + dir,
  )
  let code = @process.run("python3", [
    "scripts/check_interferences.py", "--parts-dir", dir,
  ])

  //
  let (links, _, _) = comp.compile_links()
  for link in links {
    @fs.remove(dir + "/" + link.name + ".step", allow_missing=true)
  }

  //
  if code != 0 {
    @cli.eprintln("error: solids share positive volume (see overlap list)")
    return false
  }

  //
  true
}

///|
/// Prints a design check report to stdout and its error count to stderr.
async fn print_check_report(title : String, report : @cad.CheckReport) -> Unit {
  println("=== " + title + " ===")
  println(report.text)

  //
  @cli.eprintln(
    title +
    ": " +
    report.errors.to_string() +
    " error(s), " +
    report.warnings.to_string() +
    " advisory",
  )
}

///|
/// Lines of a declared tolerance stack-up report.
///
/// One line per declared gap, one line per gap that could not be analyzed,
/// then the arithmetic worst case, the root-sum-square total, and the verdict
/// against the declared limit when the chain declares one. Pure text, so a
/// whitebox test can pin the shape of `--check` output without running an
/// example.
fn stack_up_lines(stack : @cad.StackUp) -> Array[String] {
  let lines : Array[String] = []
  for gap in stack.gaps {
    lines.push(
      "stack-up gap '" +
      gap.name +
      "': nominal " +
      analysis_number(gap.nominal_mm) +
      " mm, half-range " +
      analysis_number(gap.half_range_mm) +
      " mm",
    )
  }
  for error in stack.errors {
    lines.push("stack-up error: " + error)
  }
  lines.push(
    "stack-up worst case: " + analysis_number(stack.worst_case_mm) + " mm",
  )
  lines.push("stack-up RSS: " + analysis_number(stack.rss_mm) + " mm")
  match stack.limit_mm {
    Some(limit) =>
      lines.push(
        "stack-up limit: " +
        analysis_number(limit) +
        " mm, worst case " +
        (if stack.worst_case_mm <= limit {
          "within the limit"
        } else {
          "exceeds the limit"
        }),
      )
    None => ()
  }

  //
  lines
}

///|
/// Prints the component's declared tolerance stack-up to stderr, one report
/// line at a time, and returns the number of failures.
///
/// A failure is one reported error (a chain name with no fit, or a fit whose
/// range is inverted) plus one when the arithmetic worst case exceeds the
/// declared limit. Does nothing when no chain is declared, so `--check` output
/// is unchanged for every component that does not declare one.
async fn print_stack_up(comp : @cad.Component) -> Int32 {
  let mut failures = 0
  match comp.stack_chain {
    Some(_) => {
      let stack = comp.stack_up()
      for line in stack_up_lines(stack) {
        @cli.eprintln(line)
      }
      for _ in stack.errors {
        failures = failures + 1
      }
      match stack.limit_mm {
        Some(limit) =>
          if stack.worst_case_mm > limit {
            failures = failures + 1
          }
        None => ()
      }
    }
    None => ()
  }

  //
  failures
}

///|
/// Validates the component's robot, then writes every requested output.
///
/// When `example_dir` is given, the shared supplier catalog and that example's
/// `supplier-links.txt` are applied before any output is written.
pub async fn write_output(
  comp : @cad.Component,
  output : OutputPaths,
  joint_positions~ : Map[String, Double] = Map([]),
  example_dir~ : String = "",
  custom_explode? : (@step_cad.Design) -> (
    @step_cad.Design,
    @cad.ExplodeOffsets,
  ),
  explode_flag~ : Bool = false,
  explode_name~ : String = "",
) -> Unit {
  preflight_output_paths(output)
  let assembly_cap = output.assembly_detail_level()
  let comp = if example_dir == "" {
    comp
  } else {
    comp.with_supplier_links(load_supplier_links(example_dir))
  }
  let robot = comp.to_robot()
  if robot.has_errors() {
    let messages : Array[String] = []
    for diagnostic in robot.diagnostics() {
      if diagnostic.severity().is_error() {
        messages.push(diagnostic.message())
      }
    }
    if messages.is_empty() {
      messages.push("the assembled robot tree has errors")
    }
    report_failure(
      output.json_errors,
      EXIT_FAILURE,
      "design_check_failed",
      messages,
    )
  }
  if output.collisions {
    let reports = comp.collision_reports(joint_positions~)
    let mut collisions = 0
    let mut contacts = 0
    let mut fits = 0
    let mut indeterminate = 0
    for report in reports {
      match report.kind {
        @step_collision.CollisionKind::Collision => {
          collisions = collisions + 1
          @cli.eprintln("collision: " + report.summary())
        }
        @step_collision.CollisionKind::Contact => contacts = contacts + 1
        @step_collision.CollisionKind::InterferenceFit => fits = fits + 1
        @step_collision.CollisionKind::Indeterminate => {
          indeterminate = indeterminate + 1
          @cli.eprintln("indeterminate: " + report.summary())
        }
        @step_collision.CollisionKind::Clearance => ()
      }
    }
    @cli.eprintln(
      "collision analysis: " +
      collisions.to_string() +
      " collision(s), " +
      contacts.to_string() +
      " contact(s), " +
      fits.to_string() +
      " declared fit(s), " +
      indeterminate.to_string() +
      " indeterminate",
    )
  }
  let mut design_errors = 0
  if output.audit {
    let report = comp.audit_report(filter=output.audit_filter, joint_positions~)
    print_check_report("audit", report)
    design_errors = design_errors + report.errors
  }
  if output.fit_near != "" {
    let report = comp.audit_neighbors(
      output.fit_near,
      radius_mm=output.fit_radius_mm,
      joint_positions~,
    )
    print_check_report("near " + output.fit_near, report)
    design_errors = design_errors + report.errors
  }
  if output.holes {
    let report = comp.hole_report(
      min_wall_mm=output.min_wall_mm,
      joint_positions~,
    )
    print_check_report("holes", report)
    design_errors = design_errors + report.errors
  }
  if output.fit && !run_fit_check(comp, robot, joint_positions~) {
    design_errors = design_errors + 1
  }
  if output.check {
    let stack_failures = print_stack_up(comp)
    design_errors = design_errors + stack_failures
  }
  if design_errors > 0 {
    report_failure(output.json_errors, EXIT_FAILURE, "design_check_failed", [
      "design checks found " + design_errors.to_string() + " error(s)",
    ])
  }
  let bed = output.print_bed()
  if output.inspect_json {
    // Printed in every mode: `--package` also writes the same document to
    // `inspect.json`, and a caller that asked for JSON on stdout must get it.
    println(comp.inspect_json(bed~, joint_positions~))
  }
  if output.rl_task {
    match comp.rl_task {
      Some(_) =>
        if output.build_package is None {
          println(comp.rl_task_json(joint_positions~))
        }
      None =>
        report_failure(output.json_errors, EXIT_FAILURE, "no_rl_task", [
          "this component has no RL task",
        ])
    }
  }
  if output.list_motions {
    let clips = comp.motions()
    if clips.is_empty() {
      println("No motions defined.")
    } else {
      for _name, clip in clips {
        let flags : Array[String] = []
        if clip.default_loop() {
          flags.push("loop")
        }
        if clip.reversible() {
          flags.push("reversible")
        }
        if clip.supports_exploded() {
          flags.push("exploded")
        }
        let flag_text = if flags.is_empty() {
          ""
        } else {
          " [" + flags.join(", ") + "]"
        }
        let desc_text = if clip.description() == "" {
          ""
        } else {
          " — " + clip.description()
        }
        println(
          clip.name() +
          " (" +
          clip.label() +
          ", " +
          clip.duration_s().to_string() +
          "s)" +
          flag_text +
          desc_text,
        )
      }
    }
  }
  if output.analyze {
    print_robot_analysis(
      @cad.analyze_robot(comp, [("default", joint_positions)]),
    )
    if !has_file_output(output) && !output.check && !output.collisions {
      return
    }
  }
  if output.check {
    let warnings = comp.assembly_checks(bed~)
    for warning in warnings {
      @cli.eprintln("warning: " + warning)
    }
    let control_warnings = comp.control_checks()
    for warning in control_warnings {
      @cli.eprintln("warning: " + warning)
    }
    let harness_warnings = comp.harness_checks()
    for warning in harness_warnings {
      @cli.eprintln("warning: " + warning)
    }
    let wiring_warnings = comp.wiring_checks()
    for warning in wiring_warnings {
      @cli.eprintln("warning: " + warning)
    }
    @cli.eprintln(
      "hardware checks: " +
      (warnings.length() +
      control_warnings.length() +
      harness_warnings.length() +
      wiring_warnings.length()).to_string() +
      " warning(s)",
    )
  }
  if !any_output(output) {
    if output.collisions {
      let reports = comp.collision_reports(joint_positions~)
      let mut collisions = 0
      let mut contacts = 0
      let mut fits = 0
      let mut indeterminate = 0
      for report in reports {
        match report.kind {
          @step_collision.CollisionKind::Collision => {
            collisions = collisions + 1
            @cli.eprintln("collision: " + report.summary())
          }
          @step_collision.CollisionKind::Contact => contacts = contacts + 1
          @step_collision.CollisionKind::InterferenceFit => fits = fits + 1
          @step_collision.CollisionKind::Indeterminate => {
            indeterminate = indeterminate + 1
            @cli.eprintln("indeterminate: " + report.summary())
          }
          @step_collision.CollisionKind::Clearance => ()
        }
      }
      @cli.eprintln(
        "collision analysis: " +
        collisions.to_string() +
        " collision(s), " +
        contacts.to_string() +
        " contact(s), " +
        fits.to_string() +
        " declared fit(s), " +
        indeterminate.to_string() +
        " indeterminate",
      )
    }
    if output.check {
      return
    }
    comp.to_design(joint_positions~, cap=assembly_cap).write_step_file(None)
    return
  }
  let raw_design = comp.to_design(joint_positions~, cap=assembly_cap)
  let design = raw_design.with_documentation(
    build_step_documentation(comp, raw_design.documentation),
  )
  match output.step {
    Some(_) => design.write_step_file(stdout_path(output.step))
    None => ()
  }
  match output.view {
    Some(path) => write_view_artifact(design, path, output.json_errors)
    None => ()
  }
  match output.assembly {
    Some(_) =>
      @step_cad.write_text_file(
        design.to_assembly_step(assembly_name=comp.display_name()),
        stdout_path(output.assembly),
      )
    None => ()
  }
  match output.assembly_instanced {
    Some(_) =>
      @step_cad.write_text_file(
        design.to_instanced_step_string(assembly_name=comp.display_name()),
        stdout_path(output.assembly_instanced),
      )
    None => ()
  }
  match output.bake {
    Some(path) => write_baked_step(design, path, output.json_errors, "--bake")
    None => ()
  }
  match output.eval {
    Some(path) => write_baked_step(design, path, output.json_errors, "--eval")
    None => ()
  }
  match output.gltf {
    Some(path) => @cad.gltf_safe_design(design).to_gltf_file(Some(path))
    None => ()
  }
  match output.bpy {
    Some(path) => write_blender_python_baked(design, path, output.json_errors)
    None => ()
  }
  match output.blender {
    Some(path) => write_blender_python_baked(design, path, output.json_errors)
    None => ()
  }
  match output.blend {
    Some(path) => write_blend_file_baked(design, path, output.json_errors)
    None => ()
  }
  match output.urdf {
    Some(_) => robot.write_urdf(stdout_path(output.urdf), checked=true)
    None => ()
  }
  match output.bundle {
    Some(dir) =>
      comp.to_urdf_bundle(joint_positions~).write_to_dir(dir, checked=true)
    None => ()
  }
  match output.bom {
    Some(_) =>
      @step_cad.write_text_file(comp.to_bom_csv(), stdout_path(output.bom))
    None => ()
  }
  match output.plan {
    Some(_) =>
      @step_cad.write_text_file(
        comp.assembly_plan_text(),
        stdout_path(output.plan),
      )
    None => ()
  }
  match output.report {
    Some(_) =>
      @step_cad.write_text_file(comp.report_text(), stdout_path(output.report))
    None => ()
  }
  match output.control {
    Some(_) =>
      @step_cad.write_text_file(
        comp.to_ros2_control_yaml(),
        stdout_path(output.control),
      )
    None => ()
  }
  match output.pins {
    Some(_) =>
      @step_cad.write_text_file(comp.to_pin_map_csv(), stdout_path(output.pins))
    None => ()
  }
  match output.motions {
    Some(_) =>
      @step_cad.write_text_file(
        comp.motions_json(),
        stdout_path(output.motions),
      )
    None => ()
  }
  match output.posed_parts {
    Some(dir) => write_posed_parts(comp, robot, dir, joint_positions~)
    None => ()
  }
  match output.print_parts {
    Some(dir) => {
      @fs.mkdir(dir, recursive=true, allow_exist=true)
      let mut skipped_layers = 0
      for part in comp.printable_parts() {
        if comp.is_gearset_layer(part.part_number) {
          // Printed as one job via the print-in-place cartridge (see
          // print-list.csv); loose gearset layers are not standalone parts.
          skipped_layers += 1
          continue
        }
        let part_design = part.design.with_documentation(
          build_step_documentation(comp, part.design.documentation),
        )
        write_print_part(
          part_design,
          dir + "/" + @cad.sanitize_part_number(part.part_number) + ".step",
          print_settings=comp.print_settings_line(
            part.part_number,
            part.meta.process,
          ),
          json_errors=output.json_errors,
        )
      }
      if skipped_layers > 0 {
        @cli.eprintln(
          "note: skipped \{skipped_layers} print-in-place gearset layer(s); the cartridge ships in the --package output (print-list.csv lists it)",
        )
      }
      @step_cad.write_text_file(
        comp.print_list_csv(bed~),
        Some(dir + "/print-list.csv"),
      )
      write_provenance_json(dir, comp)
    }
    None => ()
  }
  match output.build_package {
    Some(dir) => {
      @fs.mkdir(dir, recursive=true, allow_exist=true)
      // Remove stale printable STEPs from earlier configurations before rewriting.
      @fs.rmdir(dir + "/printable", recursive=true) catch {
        _ => ()
      }
      @fs.mkdir(dir + "/printable", recursive=true, allow_exist=true)
      write_provenance_json(dir, comp)
      let written : Map[String, Bool] = Map([])
      let pkg_name = if example_dir == "" {
        ""
      } else {
        match example_dir.rev_find("/") {
          Some(slash) => example_dir[slash + 1:].to_owned()
          None => example_dir
        }
      }
      for
        file in comp.build_package_files(name=pkg_name, bed~, joint_positions~) {
        let full_path = dir + "/" + file.path
        match file.path.rev_find("/") {
          Some(slash) =>
            if slash > 0 {
              let parent = file.path[0:slash].to_owned()
              @fs.mkdir(dir + "/" + parent, recursive=true, allow_exist=true)
            }
          None => ()
        }
        @step_cad.write_text_file(file.content, Some(full_path))
        written.set(file.path, true)
      }
      for part in comp.printable_parts() {
        let rel = "printable/" +
          @cad.sanitize_part_number(part.part_number) +
          ".step"
        if written.contains(rel) {
          let settings = comp.print_settings_line(
            part.part_number,
            part.meta.process,
          )
          if design_needs_kernel(part.design) {
            write_print_part(
              part.design,
              dir + "/" + rel,
              print_settings=settings,
              json_errors=output.json_errors,
            )
          } else {
            apply_bottom_chamfer(dir + "/" + rel)
            ensure_print_settings_comment(dir + "/" + rel, settings)
          }
        }
      }
      @step_cad.write_text_file(
        baked_assembly_step_text(design, assembly_name=comp.display_name()),
        Some(dir + "/assembly.step"),
      )
      @cad.gltf_safe_design(design).to_gltf_file(Some(dir + "/assembly.gltf"))
      // The interactive preview: START-HERE.html loads viewer.js, which fetches
      // assembly.gltf. The static views/iso.png remains the offline fallback.
      let viewer = @fs.read_file("scripts/viewer.js").text() catch { _ => "" }
      if viewer == "" {
        @cli.eprintln(
          "warning: scripts/viewer.js is missing; START-HERE.html will use the static render",
        )
      } else {
        @step_cad.write_text_file(viewer, Some(dir + "/viewer.js"))
      }
      let preview = @fs.read_file("scripts/preview.html").text() catch {
        _ => ""
      }
      if preview != "" {
        @step_cad.write_text_file(preview, Some(dir + "/preview.html"))
      }
      // First-class exploded view: use `custom_explode` when provided (e.g.
      // hand-authored ExplodeStack or gearbox offset policy), otherwise use
      // the component's declared joint-tree `ExplodeSpec`s.
      let mut wrote_exploded = false
      match custom_explode {
        Some(make_exploded) => {
          let asm_name = if explode_name == "" {
            comp.display_name() + " (Exploded)"
          } else {
            explode_name
          }
          let (exp_design, declared_offsets) = make_exploded(design)
          let exp_text = baked_assembly_step_text(
            exp_design,
            assembly_name=asm_name,
          )
          @step_cad.write_text_file(exp_text, Some(dir + "/exploded.step"))
          @step_cad.write_text_file(
            declared_offsets.to_json(),
            Some(dir + "/explode-offsets.json"),
          )
          if explode_flag {
            match output.step {
              Some(path) => @step_cad.write_text_file(exp_text, Some(path))
              None =>
                match output.view {
                  Some(view_path) =>
                    write_view_artifact(
                      exp_design,
                      view_path,
                      output.json_errors,
                    )
                  None => ()
                }
            }
          }
          wrote_exploded = true
        }
        None =>
          if comp.has_explode_spec() {
            let diag = comp.explode_diagnostics(joint_positions~)
            if output.check_explode && !diag.is_ok() {
              report_failure(
                output.json_errors,
                EXIT_FAILURE,
                "explode_check_failed",
                [diag.message()],
              )
            }
            @step_cad.write_text_file(
              diag.to_json(),
              Some(dir + "/explode-diagnostics.json"),
            )
            @step_cad.write_text_file(
              explode_offsets_json(
                comp.explode_offsets(joint_positions~),
                design,
              ),
              Some(dir + "/explode-offsets.json"),
            )
            let raw_exp = comp.to_exploded_design(
              joint_positions~,
              trace_lines=true,
              cap=assembly_cap,
            )
            let exp_design = raw_exp.with_documentation(
              build_step_documentation(comp, raw_exp.documentation),
            )
            @step_cad.write_text_file(
              baked_assembly_step_text(
                exp_design,
                assembly_name=comp.display_name() + " (Exploded)",
              ),
              Some(dir + "/exploded.step"),
            )
            wrote_exploded = true
          }
      }
      comp
      .to_urdf_bundle(joint_positions~)
      .write_to_dir(dir + "/bundle", checked=true)
      // Derive a validated explode plan only when this run wrote exploded
      // artifacts, so stale files from previous builds are never checked.
      if wrote_exploded {
        match explode_plan_problem(dir) {
          Some(message) =>
            report_failure(
              output.json_errors,
              EXIT_FAILURE,
              "explode_check_failed",
              [message],
            )
          None => ()
        }
        if output.check_explode {
          let code = @process.run("moon", [
            "run", "scripts/check-explode", "--", dir,
          ])
          if code != 0 {
            report_failure(
              output.json_errors,
              EXIT_FAILURE,
              "explode_check_failed",
              ["explode plan validation failed"],
            )
          }
        }
      }
    }
    None =>
      if explode_flag {
        match custom_explode {
          Some(make_exploded) => {
            let asm_name = if explode_name == "" {
              comp.display_name() + " (Exploded)"
            } else {
              explode_name
            }
            let (exp_design, _) = make_exploded(design)
            let exp_text = baked_assembly_step_text(
              exp_design,
              assembly_name=asm_name,
            )
            @step_cad.write_text_file(
              exp_text,
              Some("/tmp/" + asm_name + ".step"),
            )
            match output.step {
              Some(path) => @step_cad.write_text_file(exp_text, Some(path))
              None =>
                match output.view {
                  Some(view_path) =>
                    write_view_artifact(
                      exp_design,
                      view_path,
                      output.json_errors,
                    )
                  None => ()
                }
            }
          }
          None => ()
        }
      }
  }
  if output.validate || output.validate_meshes {
    let tag = comp.name.replace(old=" ", new="-")
    let mut temp_step = false
    let step_path = match output.step {
      Some(path) =>
        if path == "-" {
          report_failure(output.json_errors, EXIT_USAGE, "bad_output_path", [
            "--validate cannot check a STEP stream on stdout",
          ])
        } else {
          path
        }
      None => {
        temp_step = true
        "/tmp/" + tag + ".validate.step"
      }
    }
    if temp_step {
      design.write_step_file(Some(step_path))
    }
    let step_args : Array[String] = [
      "run", "scripts/validate-step", "--", "--no-mesh", step_path,
    ]
    @cli.eprintln("validate: moon " + step_args.join(" "))
    // The MoonBit validator inherits our stdout/stderr, so its PASS/FAIL
    // report streams straight to the caller (and to CI logs).
    let step_code = @process.run("moon", step_args)
    if step_code != 0 {
      if temp_step {
        @fs.remove(step_path, allow_missing=true)
      }
      // Exit 1 through the shared error contract: panicking here would print
      // a PanicError stack and exit 134, which no script can tell apart from
      // a crash.
      report_failure(
        output.json_errors,
        EXIT_FAILURE,
        "step_validation_failed",
        ["STEP validation failed: " + step_path],
      )
    }
    let mut temp_urdf = false
    let urdf_path = if output.validate_meshes {
      match output.bundle {
        Some(dir) => dir + "/urdf/" + robot.name + ".urdf"
        None =>
          report_failure(output.json_errors, EXIT_USAGE, "bad_output_path", [
            "--validate-meshes needs --bundle <dir> so the meshes exist",
          ])
      }
    } else {
      match output.urdf {
        Some(path) =>
          if path == "-" {
            report_failure(output.json_errors, EXIT_USAGE, "bad_output_path", [
              "--validate cannot check a URDF stream on stdout",
            ])
          } else {
            path
          }
        None => {
          temp_urdf = true
          "/tmp/" + tag + ".validate.urdf"
        }
      }
    }
    if temp_urdf {
      robot.write_urdf(Some(urdf_path), checked=true)
    }
    let urdf_args : Array[String] = [
      "run", "scripts/validate-urdf", "--", urdf_path,
    ]
    if output.validate_meshes {
      urdf_args.push("--check-meshes")
    }
    @cli.eprintln("validate: moon " + urdf_args.join(" "))
    let urdf_code = @process.run("moon", urdf_args)
    if temp_step {
      @fs.remove(step_path, allow_missing=true)
    }
    if temp_urdf {
      @fs.remove(urdf_path, allow_missing=true)
    }
    if urdf_code != 0 {
      report_failure(
        output.json_errors,
        EXIT_FAILURE,
        "urdf_validation_failed",
        ["URDF validation failed"],
      )
    }
  }
}
