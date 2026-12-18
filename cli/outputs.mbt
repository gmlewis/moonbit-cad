///|
/// Output generation for the `gmlewis/cad/cli` runtime.

///|
fn analysis_number(value : Double) -> String {
  let rounded = (value * 1000.0).round() / 1000.0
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
/// Prints a design check report to stdout and its counts to stderr.
fn print_check_report(title : String, report : @cad.CheckReport) -> Unit {
  println("=== " + title + " ===")
  println(report.text)
  eprintln(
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
  if !stack.gaps.is_empty() || !stack.errors.is_empty() {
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
  }
  lines
}

///|
/// Prints the component's declared tolerance stack-up to stderr, returning the
/// number of failures.
fn print_stack_up(comp : @cad.Component) -> Int32 {
  let mut failures = 0
  let stack = comp.stack_up()
  let lines = stack_up_lines(stack)
  for line in lines {
    eprintln(line)
  }
  for _ in stack.errors {
    failures = failures + 1
  }
  match stack.limit_mm {
    Some(limit) => if stack.worst_case_mm > limit { failures = failures + 1 }
    None => ()
  }
  failures
}

///|
/// Writes the component provenance JSON into `dir`.
async fn write_provenance_json(dir : String, comp : @cad.Component) -> Unit {
  let doc = "{\n  \"schema\": \"gmlewis/cad/provenance@1\",\n  \"component\": \"" +
    json_escape(comp.display_name()) +
    "\",\n  \"version\": \"" +
    json_escape(@cad.get_version()) +
    "\"\n}\n"
  @fs.write_file(dir + "/provenance.json", doc, create_mode=CreateOrTruncate) catch {
    _ => ()
  }
}

///|
/// Writes world-posed per-link STEP files for interference analysis.
async fn write_posed_parts(
  comp : @cad.Component,
  robot : @urdf.Robot,
  dir : String,
) -> Unit {
  @fs.mkdir(dir, recursive=true, allow_exist=true) catch {
    err => cli_fail("cannot create \{dir}: \{err.to_string()}")
  }
  let (links, _, _) = comp.compile_links()
  let fk = robot.forward_kinematics()
  for link in links {
    let world = fk.get(link.name).unwrap_or(@urdf.Transform::identity())
    let mut design = @step_cad.Design::new(name=link.name)
    for body in link.bodies {
      design = design.add(
        @cad.transform_scene_node_urdf(body.node, world).with_name(
          link.name + "_" + body.name,
        ),
      )
    }
    let path = dir + "/" + link.name + ".step"
    @fs.write_file(path, design.to_step_file(), create_mode=CreateOrTruncate) catch {
      err => cli_fail("cannot write \{path}: \{err.to_string()}")
    }
    report_wrote(path)
  }
}

///|
/// Writes standalone printable STEP parts, the print list, and provenance.
async fn write_print_parts(comp : @cad.Component, dir : String) -> Unit {
  @fs.mkdir(dir, recursive=true, allow_exist=true) catch {
    err => cli_fail("cannot create \{dir}: \{err.to_string()}")
  }
  for part in comp.printable_parts() {
    let name = @cad.sanitize_part_number(part.part_number)
    let path = dir + "/" + name + ".step"
    bake_design_to_path(part.design, path, context="--print-parts")
    report_wrote(path)
  }
  let csv_path = dir + "/print-list.csv"
  @fs.write_file(csv_path, comp.print_list_csv(), create_mode=CreateOrTruncate) catch {
    err => cli_fail("cannot write \{csv_path}: \{err.to_string()}")
  }
  write_provenance_json(dir, comp)
}

///|
/// Writes the complete build package into `dir`.
async fn write_build_package(
  comp : @cad.Component,
  design : @step_cad.Design,
  dir : String,
) -> Unit {
  @fs.mkdir(dir, recursive=true, allow_exist=true) catch {
    err => cli_fail("cannot create \{dir}: \{err.to_string()}")
  }
  @fs.mkdir(dir + "/printable", recursive=true, allow_exist=true) catch {
    _ => ()
  }
  write_provenance_json(dir, comp)
  for file in comp.build_package_files() {
    let full = dir + "/" + file.path
    ensure_parent_dir(full)
    @fs.write_file(full, file.content, create_mode=CreateOrTruncate) catch {
      err => cli_fail("cannot write \{full}: \{err.to_string()}")
    }
  }
  let asm_path = dir + "/assembly.step"
  let asm_text = if design.nodes().length() > 1 {
    design.to_instanced_step_string(assembly_name=comp.display_name())
  } else {
    design.to_step_file()
  }
  @fs.write_file(asm_path, asm_text, create_mode=CreateOrTruncate) catch {
    err => cli_fail("cannot write \{asm_path}: \{err.to_string()}")
  }
  let gltf_path = dir + "/assembly.gltf"
  let gltf_text = @cad.gltf_safe_design(design).to_gltf_checked() catch {
    err => cli_fail("glTF export failed for \{gltf_path}: \{err}")
  }
  @fs.write_file(gltf_path, gltf_text, create_mode=CreateOrTruncate) catch {
    err => cli_fail("cannot write \{gltf_path}: \{err.to_string()}")
  }
  comp.to_urdf_bundle().write_to_dir(dir + "/bundle", checked=true) catch {
    err => cli_fail("cannot write URDF bundle: \{err.to_string()}")
  }
}

///|
/// True when `opts` requests at least one file or directory output.
fn has_file_output(opts : CliOptions) -> Bool {
  opts.step is Some(_) ||
  opts.stl is Some(_) ||
  opts.threemf is Some(_) ||
  opts.png is Some(_) ||
  opts.view is Some(_) ||
  opts.gltf is Some(_) ||
  opts.urdf is Some(_) ||
  opts.blend is Some(_) ||
  opts.bpy is Some(_) ||
  opts.assembly is Some(_) ||
  opts.assembly_instanced is Some(_) ||
  opts.bake is Some(_) ||
  opts.build_package is Some(_) ||
  opts.bundle is Some(_) ||
  opts.bom is Some(_) ||
  opts.plan is Some(_) ||
  opts.report is Some(_) ||
  opts.control is Some(_) ||
  opts.pins is Some(_) ||
  opts.print_parts is Some(_) ||
  opts.posed_parts is Some(_)
}

///|
/// True when `opts` should emit the default STEP document to stdout.
fn should_emit_default_step(opts : CliOptions) -> Bool {
  !has_file_output(opts) &&
  !(opts.analyze ||
  opts.inspect_json ||
  opts.collisions ||
  opts.check ||
  opts.audit ||
  opts.holes)
}

///|
/// Generates every requested output for `comp` and returns 0 on success.
async fn emit_outputs(
  comp : @cad.Component,
  opts : CliOptions,
  command : String,
) -> Int32 {
  if opts.collisions {
    let reports = comp.collision_reports()
    let mut collisions = 0
    let mut contacts = 0
    let mut fits = 0
    let mut indeterminate = 0
    for report in reports {
      match report.kind {
        @step_collision.CollisionKind::Collision => {
          collisions = collisions + 1
          eprintln("collision: " + report.summary())
        }
        @step_collision.CollisionKind::Contact => contacts = contacts + 1
        @step_collision.CollisionKind::InterferenceFit => fits = fits + 1
        @step_collision.CollisionKind::Indeterminate => {
          indeterminate = indeterminate + 1
          eprintln("indeterminate: " + report.summary())
        }
        @step_collision.CollisionKind::Clearance => ()
      }
    }
    eprintln(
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
  if opts.audit {
    let report = comp.audit_report()
    print_check_report("audit", report)
    design_errors = design_errors + report.errors
  }
  if opts.holes {
    let report = comp.hole_report()
    print_check_report("holes", report)
    design_errors = design_errors + report.errors
  }
  if design_errors > 0 {
    cli_fail("design checks found \{design_errors} error(s)")
  }
  if opts.inspect_json {
    println(comp.inspect_json())
  }
  if opts.analyze {
    print_robot_analysis(@cad.analyze_robot(comp, [("default", Map([]))]))
  }
  if opts.check {
    let warnings = comp.assembly_checks()
    for warning in warnings {
      eprintln("warning: " + warning)
    }
    let control_warnings = comp.control_checks()
    for warning in control_warnings {
      eprintln("warning: " + warning)
    }
    let harness_warnings = comp.harness_checks()
    for warning in harness_warnings {
      eprintln("warning: " + warning)
    }
    let wiring_warnings = comp.wiring_checks()
    for warning in wiring_warnings {
      eprintln("warning: " + warning)
    }
    eprintln(
      "hardware checks: " +
      (warnings.length() +
      control_warnings.length() +
      harness_warnings.length() +
      wiring_warnings.length()).to_string() +
      " warning(s)",
    )
    let stack_failures = print_stack_up(comp)
    if stack_failures > 0 {
      cli_fail("stack-up checks found \{stack_failures} error(s)")
    }
  }
  if !has_file_output(opts) {
    if !should_emit_default_step(opts) {
      return 0
    }
    @stdio.stdout.write(comp.to_design().to_step_file())
    return 0
  }
  let design = comp.to_design()
  match opts.step {
    Some(path) => write_output_text(path, design.to_step_file())
    None => ()
  }
  let mut view_step_path : String? = None
  match opts.view {
    Some(view_path) =>
      if write_view_artifact(design, view_path) {
        if !opts.headless {
          let code = stream_solidcraft_live(
            view_base_path(view_path) + ".json",
            verbose=opts.verbose,
          )
          if code != 0 {
            cli_fail("failed to stream SolidCraft script into SolidCraft")
          }
        }
      } else {
        view_step_path = Some(view_path)
        if !opts.headless {
          open_in_solidcraft(view_path)
        }
      }
    None => ()
  }
  match opts.gltf {
    Some(path) =>
      if design_needs_baked_mesh(design) {
        let tmp = @fs.tmpdir(prefix="cad-cli-gltf-") catch {
          err => cli_fail("cannot create temporary directory: \{err}")
        }
        defer (@fs.rmdir(tmp, recursive=true, allow_missing=true) catch {
          _ => ()
        })
        let tmp_step = tmp + "/baked.step"
        let tmp_stl = tmp + "/baked.stl"
        bake_design_to_path(design, tmp_step, context="--gltf")
        let _ = step_to_stl(
          tmp_step,
          tmp_stl,
          deflection_mm=opts.deflection_mm,
          deflection_explicit=opts.deflection_explicit,
        )
        let stl_data = @fs.read_file(tmp_stl) catch {
          err => cli_fail("cannot read baked STL: \{err.to_string()}")
        }
        let gltf = stl_bytes_to_gltf(stl_data.binary(), name=opts.name)
        write_output_text(path, gltf)
      } else {
        let gltf = @cad.gltf_safe_design(design).to_gltf_checked() catch {
          err => cli_fail("glTF export failed for \{path}: \{err}")
        }
        if gltf == "" {
          cli_fail("glTF export failed for \{path}")
        }
        write_output_text(path, gltf)
      }
    None => ()
  }
  match opts.urdf {
    Some(path) => {
      let robot = comp.to_robot()
      write_output_text(path, robot.to_urdf_xml())
    }
    None => ()
  }
  match opts.blend {
    Some(path) => {
      write_blend_file(
        design,
        path,
        deflection_mm=opts.deflection_mm,
        deflection_explicit=opts.deflection_explicit,
        name=opts.name,
      )
      report_wrote(path)
    }
    None => ()
  }
  match opts.bpy {
    Some(path) =>
      if design_needs_baked_mesh(design) {
        let stl_path = sibling_stl_path(path, opts.name)
        let tmp = @fs.tmpdir(prefix="cad-cli-bpy-") catch {
          err => cli_fail("cannot create temporary directory: \{err}")
        }
        defer (@fs.rmdir(tmp, recursive=true, allow_missing=true) catch {
          _ => ()
        })
        let tmp_step = tmp + "/baked.step"
        bake_design_to_path(design, tmp_step, context="--bpy")
        let _ = step_to_stl(
          tmp_step,
          stl_path,
          deflection_mm=opts.deflection_mm,
          deflection_explicit=opts.deflection_explicit,
        )
        report_wrote(stl_path)
        write_output_text(
          path,
          baked_stl_blender_python(stl_path, name=opts.name),
        )
      } else {
        write_output_text(path, comp.to_blender_python())
      }
    None => ()
  }
  match opts.assembly {
    Some(path) =>
      write_output_text(
        path,
        design.to_assembly_step(assembly_name=comp.display_name()),
      )
    None => ()
  }
  match opts.assembly_instanced {
    Some(path) =>
      write_output_text(
        path,
        design.to_instanced_step_string(assembly_name=comp.display_name()),
      )
    None => ()
  }
  match opts.bom {
    Some(path) => write_output_text(path, comp.to_bom_csv())
    None => ()
  }
  match opts.plan {
    Some(path) => write_output_text(path, comp.assembly_plan_text())
    None => ()
  }
  match opts.report {
    Some(path) => write_output_text(path, comp.report_text())
    None => ()
  }
  match opts.control {
    Some(path) => write_output_text(path, comp.to_ros2_control_yaml())
    None => ()
  }
  match opts.pins {
    Some(path) => write_output_text(path, comp.to_pin_map_csv())
    None => ()
  }
  match opts.print_parts {
    Some(dir) => write_print_parts(comp, dir)
    None => ()
  }
  match opts.posed_parts {
    Some(dir) => write_posed_parts(comp, comp.to_robot(), dir)
    None => ()
  }
  match opts.bundle {
    Some(dir) =>
      comp.to_urdf_bundle().write_to_dir(dir, checked=true) catch {
        err => cli_fail("cannot write URDF bundle \{dir}: \{err.to_string()}")
      }
    None => ()
  }
  match opts.build_package {
    Some(dir) => write_build_package(comp, design, dir)
    None => ()
  }
  match opts.bake {
    Some(path) => bake_design(design, path)
    None => ()
  }
  let derived_needed = opts.stl is Some(_) ||
    opts.threemf is Some(_) ||
    opts.png is Some(_)
  if derived_needed {
    let mut temp_dir : String? = None
    let mut step_source : String? = None
    let needs_kernel = design_needs_kernel(design)
    match opts.bake {
      Some(path) => if is_regular_file(path) { step_source = Some(path) }
      None => ()
    }
    if !needs_kernel {
      match opts.step {
        Some(path) =>
          if step_source is None && path != "-" && is_regular_file(path) {
            step_source = Some(path)
          }
        None => ()
      }
      match view_step_path {
        Some(path) =>
          if step_source is None && is_regular_file(path) {
            step_source = Some(path)
          }
        None => ()
      }
    }
    defer (match temp_dir {
      Some(dir) =>
        @fs.rmdir(dir, recursive=true, allow_missing=true) catch {
          _ => ()
        }
      None => ()
    })
    if step_source is None {
      let dir = @fs.tmpdir(prefix="cad-cli-step-") catch {
        err => cli_fail("cannot create temporary directory: \{err.to_string()}")
      }
      temp_dir = Some(dir)
      let path = dir + "/" + opts.name + ".step"
      bake_design_to_path(design, path, context="derived mesh export")
      step_source = Some(path)
    }
    let source = step_source.unwrap()
    match opts.stl {
      Some(path) => {
        let _ = step_to_stl(
          source,
          path,
          deflection_mm=opts.deflection_mm,
          deflection_explicit=opts.deflection_explicit,
        )
        report_wrote(path)
      }
      None => ()
    }
    match opts.threemf {
      Some(path) => {
        step_to_3mf(
          source,
          path,
          deflection_mm=opts.deflection_mm,
          deflection_explicit=opts.deflection_explicit,
          command~,
        )
        report_wrote(path)
      }
      None => ()
    }
    match opts.png {
      Some(path) => {
        step_to_png(source, path)
        report_wrote(path)
      }
      None => ()
    }
  }
  if opts.headless {
    match opts.step {
      Some(path) =>
        if path != "-" {
          if opts.inspect_json {
            eprintln("Generated " + path)
          } else {
            println("Generated " + path)
          }
        }
      None => ()
    }
    match opts.bake {
      Some(path) =>
        if opts.inspect_json {
          eprintln("Generated " + path)
        } else {
          println("Generated " + path)
        }
      None => ()
    }
  }
  0
}
