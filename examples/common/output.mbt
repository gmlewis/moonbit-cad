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
  /// Destination path for the hierarchical assembly STEP file (`--assembly`).
  assembly : String?
  /// Destination path for the deduplicated, instanced hierarchical assembly STEP file (`--assembly-instanced`).
  assembly_instanced : String?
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
  /// Print bed size `WxDxH` in millimetres used for the fit check (`--bedSize`, default `220x220x250`); empty string keeps the default.
  bed_size : String
  /// True when `--check` was passed; print assembly/hardware warnings to stderr.
  check : Bool
  /// True when `--analyze` was passed; print statics, CoM, inertia, and joint torque margins.
  analyze : Bool
  /// True when `--inspect-json` was passed; print a JSON summary of mass, pose, torque margins, printable parts, and interference.
  inspect_json : Bool
  /// True when `--rl-task` was passed; print the component's RL observation/action/reward contract as JSON.
  rl_task : Bool
  /// True when `--collisions` was passed; analyze placed parts for unintended overlaps.
  collisions : Bool
  /// True when `--validate` was passed; run scripts/validate_step.py --no-mesh and scripts/validate-urdf on the generated outputs.
  validate : Bool
  /// True when `--validate-meshes` was passed; with `--validate`, also check the URDF bundle meshes (requires `--bundle`).
  validate_meshes : Bool
  /// False when `--no-check-explode` was passed; otherwise true, running scripts/check_explode.py on the generated build package.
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
}

///|
/// Returns true when `node` contains a `Difference` boolean whose cutters must
/// be subtracted via OCCT so holes/countersinks appear cut out (not as positive
/// cutter solids) in `assembly.step`, `exploded.step`, and `assembly.glb`.
fn node_has_difference(node : @step_cad.SceneNode) -> Bool {
  match node.shape {
    @step_cad.Shape::Difference(_) => true
    @step_cad.Shape::Union(u) => u.nodes.any(node_has_difference)
    @step_cad.Shape::Fillet(_) | @step_cad.Shape::Chamfer(_) => false
    _ => false
  }
}

///|
/// Evaluates any `Difference` nodes in `design` via OCCT and replaces each one
/// with an `ImportedStep` solid carrying the same node name and color so
/// `assembly.step` / `exploded.step` / `assembly.glb` show real boolean holes.
async fn evaluate_difference_nodes(
  design : @step_cad.Design,
) -> @step_cad.Design {
  let mut any_diff = false
  for node in design.nodes() {
    if node_has_difference(node) {
      any_diff = true
      break
    }
  }
  if !any_diff {
    return design
  }
  let mut out = @step_cad.Design::new(
    name=design.name,
    description=design.description,
    documentation=design.documentation,
  )
  for node in design.nodes() {
    if node_has_difference(node) {
      let single = @step_cad.Design::new(name=node.name).add(node)
      let evaluated = single.to_step_evaluated() catch {
        err => {
          @cli.eprintln(
            "warning: OCCT evaluation failed for \{node.name}: \{err}",
          )
          ""
        }
      }
      if evaluated != "" {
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
      } else {
        out = out.add(node)
      }
    } else {
      out = out.add(node)
    }
  }
  out
}

///|
/// Returns true when a design contains boolean or edge-feature nodes that the
/// flat STEP writer cannot trim.
fn design_has_boolean(design : @step_cad.Design) -> Bool {
  let mut found = false
  for node in design.nodes() {
    match node.shape {
      @step_cad.Shape::Union(_)
      | @step_cad.Shape::Difference(_)
      | @step_cad.Shape::Fillet(_)
      | @step_cad.Shape::Chamfer(_) => found = true
      _ => ()
    }
  }

  //
  found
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
/// Aborts when the chamfer cannot be applied; files larger than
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
    err => abort("cannot read \{path} for the bottom chamfer: \{err}")
  }
  if size <= 0L {
    abort("cannot apply the bottom chamfer: \{path} is empty")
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
        abort("bottom chamfer failed for \{path}: \{trimmed}")
      }
    None =>
      abort(
        "python3 and Python OCP are required for the bottom chamfer of " + path,
      )
  }
}

///|
/// Writes one printable part. Parts whose geometry is a boolean or edge
/// feature are OCCT-evaluated so the printed STEP carries the trimmed solid;
/// OCCT and Python OCP are required. Applies the default 0.35 mm bottom-face
/// elephant-foot chamfer afterward.
async fn write_print_part(
  design : @step_cad.Design,
  path : String,
  bottom_chamfer_mm~ : Double = @cad.DEFAULT_ELEPHANT_FOOT_CHAMFER_MM,
  print_settings~ : String? = None,
) -> Unit {
  if design_has_boolean(design) {
    let text = design.to_step_evaluated() catch {
      err => abort("OCCT evaluation failed for \{path}: \{err}")
    }
    @step_cad.write_text_file(text, Some(path))
  } else {
    @step_cad.write_text_file(design.to_step_file(), Some(path))
  }
  apply_bottom_chamfer(path, chamfer_mm=bottom_chamfer_mm)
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
    @cli.flag(help="Print assembly/hardware warnings to stderr"),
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
      help="Run scripts/validate_step.py --no-mesh and scripts/validate-urdf on the generated STEP and URDF",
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
      help="Run scripts/check_explode.py on the generated build package",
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
    assembly: args.string_opt("assembly"),
    assembly_instanced: args.string_opt("assembly-instanced"),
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
  }
}

///|
/// Parses the `--detail` flag, aborting on an invalid value.
pub fn OutputPaths::detail_level(
  self : OutputPaths,
) -> @step_common.DetailLevel {
  match @cad.parse_detail_level(self.detail) {
    Some(level) => level
    None =>
      abort(
        "error: invalid --detail '" +
        self.detail +
        "' (expected simplified, detailed, or fully-modeled)",
      )
  }
}

///|
/// Parses `--assembly-detail`; `None` when the flag was not given (assembly
/// STEP keeps every body). Aborts on an invalid value.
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
      abort(
        "error: invalid --assembly-detail '" +
        self.assembly_detail +
        "' (expected simplified, detailed, or fully-modeled)",
      )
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
/// otherwise. Aborts on an invalid `--process` value.
pub fn OutputPaths::mfg_process(self : OutputPaths) -> @step_common.MfgProcess {
  if self.process != "" {
    match @step_common.MfgProcess::parse(self.process) {
      Some(proc) => return proc
      None =>
        abort(
          "error: invalid --process '" +
          self.process +
          "' (expected fdm, sls, cnc, or nominal)",
        )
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
      abort(
        "error: invalid --bedSize '" +
        self.bed_size +
        "' (expected WxDxH in mm, e.g. 220x220x250)",
      )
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
      abort(
        "error: invalid --threads '" +
        self.threads +
        "' (expected none, cosmetic, or helical)",
      )
  }
}

///|
fn any_output(output : OutputPaths) -> Bool {
  output.step is Some(_) ||
  output.assembly is Some(_) ||
  output.assembly_instanced is Some(_) ||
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
  output.assembly is Some(_) ||
  output.assembly_instanced is Some(_) ||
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
/// `explode-offsets.json`. Returns false when the offsets are missing or
/// invalid; callers decide whether that is fatal (the package build wants
/// it to be).
pub async fn derive_explode_plan(dir : String) -> Bool {
  let offsets_path = dir + "/explode-offsets.json"
  let text = @fs.read_file(offsets_path).text() catch {
    err => {
      @cli.eprintln("error: cannot read \{offsets_path}: \{err}")
      return false
    }
  }
  let doc = @cad.parse_explode_offsets(text) catch {
    @cad.ExplodeError(msg) => {
      @cli.eprintln("error: invalid explode-offsets.json in \{dir}:\n\{msg}")
      return false
    }
  }
  let trimmed = if dir.has_suffix("/") { dir[:dir.length() - 1] } else { dir }
  let parts = trimmed.split("/").collect()
  let example = match parts.last() {
    Some(part) => part.to_owned()
    None => dir
  }
  let plan = @cad.build_explode_plan(doc, example~) catch {
    @cad.ExplodeError(msg) => {
      @cli.eprintln("error: invalid explode-offsets.json in \{dir}:\n\{msg}")
      return false
    }
  }
  @fs.write_file(dir + "/explode-plan.json", plan.stringify(indent=2)) catch {
    err => {
      @cli.eprintln("error: cannot write \{dir}/explode-plan.json: \{err}")
      return false
    }
  }
  //
  true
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
    @cad.ExplodeError(msg) => abort(msg)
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
    design.write_step_file(Some(dir + "/" + link.name + ".step"))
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
/// Validates the component's robot, then writes every requested output.
///
/// When `example_dir` is given, the shared supplier catalog and that example's
/// `supplier-links.txt` are applied before any output is written.
pub async fn write_output(
  comp : @cad.Component,
  output : OutputPaths,
  joint_positions~ : Map[String, Double] = Map([]),
  example_dir~ : String = "",
) -> Unit {
  let assembly_cap = output.assembly_detail_level()
  let comp = if example_dir == "" {
    comp
  } else {
    comp.with_supplier_links(load_supplier_links(example_dir))
  }
  let robot = comp.to_robot()
  if robot.has_errors() {
    for diagnostic in robot.diagnostics() {
      if diagnostic.severity().is_error() {
        @cli.eprintln("error: " + diagnostic.message())
      }
    }
    abort("")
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
  if design_errors > 0 {
    @cli.eprintln(
      "error: design checks found " + design_errors.to_string() + " error(s)",
    )
    abort("")
  }
  let bed = output.print_bed()
  if output.inspect_json && output.build_package is None {
    println(comp.inspect_json(bed~, joint_positions~))
  }
  if output.rl_task {
    match comp.rl_task {
      Some(_) =>
        if output.build_package is None {
          println(comp.rl_task_json(joint_positions~))
        }
      None => {
        @cli.eprintln("error: this component has no RL task")
        abort("")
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
  match output.eval {
    Some(path) => design.write_step_evaluated(Some(path))
    None => ()
  }
  match output.gltf {
    Some(path) => @cad.gltf_safe_design(design).to_gltf_file(Some(path))
    None => ()
  }
  match output.bpy {
    Some(path) => design.write_blender_python(Some(path))
    None => ()
  }
  match output.blender {
    Some(path) => design.write_blender_python(Some(path))
    None => ()
  }
  match output.blend {
    Some(path) => design.create_blender_file(path)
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
          if design_has_boolean(part.design) {
            write_print_part(
              part.design,
              dir + "/" + rel,
              print_settings=settings,
            )
          } else {
            apply_bottom_chamfer(dir + "/" + rel)
            ensure_print_settings_comment(dir + "/" + rel, settings)
          }
        }
      }
      let asm_design = evaluate_difference_nodes(design)
      if asm_design.nodes.length() > 1 && !design_has_boolean(asm_design) {
        @step_cad.write_text_file(
          asm_design.to_instanced_step_string(assembly_name=comp.display_name()),
          Some(dir + "/assembly.step"),
        )
      } else {
        asm_design.write_step_file(Some(dir + "/assembly.step"))
      }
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
      // First-class exploded view: whenever the tree declares any
      // `ExplodeSpec`, write the exploded, role-colored STEP automatically.
      // Emit explicit offsets so the plan comes from declarations, not from
      // reconstructing displacements out of the exploded STEP.
      if comp.has_explode_spec() {
        let diag = comp.explode_diagnostics(joint_positions~)
        if output.check_explode && !diag.is_ok() {
          @cli.eprintln(diag.message())
          abort("")
        }
        @step_cad.write_text_file(
          diag.to_json(),
          Some(dir + "/explode-diagnostics.json"),
        )
        @step_cad.write_text_file(
          explode_offsets_json(comp.explode_offsets(joint_positions~), design),
          Some(dir + "/explode-offsets.json"),
        )
        let raw_exp = comp.to_exploded_design(
          joint_positions~,
          trace_lines=true,
          cap=assembly_cap,
        )
        let exp_design = evaluate_difference_nodes(
          raw_exp.with_documentation(
            build_step_documentation(comp, raw_exp.documentation),
          ),
        )
        if exp_design.nodes.length() > 1 && !design_has_boolean(exp_design) {
          @step_cad.write_text_file(
            exp_design.to_instanced_step_string(
              assembly_name=comp.display_name() + " (Exploded)",
            ),
            Some(dir + "/exploded.step"),
          )
        } else {
          exp_design.write_step_file(Some(dir + "/exploded.step"))
        }
      }
      comp
      .to_urdf_bundle(joint_positions~)
      .write_to_dir(dir + "/bundle", checked=true)
    }
    None => ()
  }
  if output.validate || output.validate_meshes {
    let tag = comp.name.replace(old=" ", new="-")
    let mut temp_step = false
    let step_path = match output.step {
      Some(path) =>
        if path == "-" {
          @cli.eprintln(
            "error: --validate cannot check a STEP stream on stdout",
          )
          abort("")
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
    @cli.eprintln(
      "validate: scripts/validate_step.py " + step_path + " --no-mesh",
    )
    let step_code = @process.run("python3", [
      "scripts/validate_step.py", step_path, "--no-mesh",
    ])
    if step_code != 0 {
      if temp_step {
        @fs.remove(step_path, allow_missing=true)
      }
      @cli.eprintln("error: STEP validation failed")
      abort("")
    }
    let mut temp_urdf = false
    let urdf_path = if output.validate_meshes {
      match output.bundle {
        Some(dir) => dir + "/urdf/" + robot.name + ".urdf"
        None => {
          @cli.eprintln(
            "error: --validate-meshes needs --bundle <dir> so the meshes exist",
          )
          abort("")
        }
      }
    } else {
      match output.urdf {
        Some(path) =>
          if path == "-" {
            @cli.eprintln(
              "error: --validate cannot check a URDF stream on stdout",
            )
            abort("")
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
      @cli.eprintln("error: URDF validation failed")
      abort("")
    }
  }
  // Derive a validated explode plan for every package from the declared
  // canonical offsets, then honour `--check-explode` here. Examples that
  // write their exploded STEP after this function returns re-derive with
  // the same helper.
  match output.build_package {
    Some(dir) =>
      if @fs.exists(dir + "/exploded.step") &&
        @fs.exists(dir + "/explode-offsets.json") {
        if !derive_explode_plan(dir) {
          abort("")
        }
        if output.check_explode {
          let code = @process.run("moon", [
            "run", "scripts/check-explode", "--", dir,
          ])
          if code != 0 {
            @cli.eprintln("error: explode plan validation failed")
            abort("")
          }
        }
      }
    None => ()
  }
}
