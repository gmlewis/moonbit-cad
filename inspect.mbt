///|
/// Machine-readable summary of the assembled design, written to
/// `inspect.json` in the build package and printed by `--inspect-json`.
///
/// The schema is deliberately flat and deterministic: a customizer, CI job,
/// or agent can read masses, poses, torque margins, printable parts, and the
/// interference pass without parsing prose.

///|
fn inspect_bbox(
  bbox : (Double, Double, Double, Double, Double, Double)?,
) -> @json.Json {
  match bbox {
    Some((x0, x1, y0, y1, z0, z1)) =>
      @json.Json::array([
        @json.Json::number(x0),
        @json.Json::number(y0),
        @json.Json::number(z0),
        @json.Json::number(x1),
        @json.Json::number(y1),
        @json.Json::number(z1),
      ])
    None => @json.Json::null()
  }
}

///|
fn inspect_opt_number(value : Double?) -> @json.Json {
  match value {
    Some(number) => @json.Json::number(number)
    None => @json.Json::null()
  }
}

///|
fn inspect_vec3(value : (Double, Double, Double)) -> @json.Json {
  @json.Json::array([
    @json.Json::number(value.0),
    @json.Json::number(value.1),
    @json.Json::number(value.2),
  ])
}

///|
fn inspect_object(entries : Array[(String, @json.Json)]) -> @json.Json {
  let map : Map[String, @json.Json] = Map([])
  for entry in entries {
    map.set(entry.0, entry.1)
  }

  //
  @json.Json::object(map)
}

///|
/// True when this body's inertia is its bounding-box approximation instead of
/// the exact solid's inertia.
///
/// `BodyPart` does not record which constructor built it, so the answer is
/// derived from the body's shape family: extruded and arc-loop profiles
/// (`BodyPart::extruded_profile_mm`, `BodyPart::extruded_sketch_mm`), revolved
/// profiles, swept profiles, and imported vendor STEP solids carry a
/// bounding-box inertial, and a shape with no analytic or mesh inertial
/// (booleans, fillets, chamfers) falls back to its bounding box in
/// `node_inertial`. A box or a cylinder carries a closed-form inertial.
///
/// `BodyPart::tube_mm` builds an `ExtrudedArcProfile` with an exact
/// hollow-cylinder inertial (`Inertial::from_tube_density`) and a single
/// `Cylinder` collision primitive, so it is excluded from the bounding-box
/// heuristic.
fn inspect_body_inertia_from_bounding_box(body : BodyPart) -> Bool {
  match body.node.shape {
    @step_cad.Shape::Cuboid(_) | @step_cad.Shape::Cylinder(_) => false
    @step_cad.Shape::ExtrudedArcProfile(_) =>
      !(body.collisions.length() == 1 &&
      body.collisions[0].geometry is @urdf.Geometry::Cylinder(_, _))
    @step_cad.Shape::ExtrudedProfile(_)
    | @step_cad.Shape::RevolvedProfile(_)
    | @step_cad.Shape::SweptProfile(_)
    | @step_cad.Shape::ImportedStep(_) => true
    shape => shape.analysis_mesh() is Err(_)
  }
}

///|
/// The `analysis` block of `inspect.json`: the assumptions the numbers rest on.
///
/// `inertia_from_bounding_box` is true when at least one body's inertia is a
/// bounding-box approximation (see
/// `inspect_body_inertia_from_bounding_box`); `statics` names the static mode
/// the torque margins use; `gltf_proxies` is true when the glTF export
/// substitutes at least one proxy solid for this component (see
/// `gltf_needs_proxy`). Every value is derived from the compiled bodies.
fn inspect_analysis(links : Array[CompiledLink]) -> @json.Json {
  let mut inertia_from_bounding_box = false
  let mut gltf_proxies = false
  for link in links {
    for body in link.bodies {
      if inspect_body_inertia_from_bounding_box(body) {
        inertia_from_bounding_box = true
      }
      if gltf_needs_proxy(body.node.shape) {
        gltf_proxies = true
      }
    }
  }
  inspect_object([
    (
      "inertia_from_bounding_box",
      @json.Json::boolean(inertia_from_bounding_box),
    ),
    // The only static analysis mode that exists: gravity loads at the
    // requested joint positions. A string, so a future mode can add a value.
    ("statics", @json.Json::string("gravity_only")),
    ("gltf_proxies", @json.Json::boolean(gltf_proxies)),
  ])
}

///|
/// The `stack_up` block of `inspect.json`.
///
/// Present only when the component declares a tolerance chain, because an
/// absent key means "nothing was declared" and an empty object would mean "a
/// chain with no gaps". Every value comes from `Component::stack_up`, so the
/// assumptions listed on `StackUp` (independent symmetric half-ranges, no
/// thermal or process model, a declared chain only) are what this block
/// reports. `limit_mm` is null when the chain declares no limit, and `ok` folds
/// the limit verdict together with any reported error.
fn inspect_stack_up(stack : StackUp) -> @json.Json {
  let gaps : Array[@json.Json] = []
  for gap in stack.gaps {
    gaps.push(
      inspect_object([
        ("name", @json.Json::string(gap.name)),
        ("nominal", @json.Json::number(gap.nominal_mm)),
        ("half_range", @json.Json::number(gap.half_range_mm)),
      ]),
    )
  }

  //
  inspect_object([
    ("gaps", @json.Json::array(gaps)),
    ("worst_case_mm", @json.Json::number(stack.worst_case_mm)),
    ("rss_mm", @json.Json::number(stack.rss_mm)),
    ("limit_mm", inspect_opt_number(stack.limit_mm)),
    ("ok", @json.Json::boolean(stack.ok)),
  ])
}

///|
/// Whole-robot summary as a JSON document.
///
/// Includes the mass, CoM, inertia, world bounding box, links, joints,
/// static torque margins, printable parts (size, bed fit, estimated printed
/// mass), the OBB interference pass, BOM totals, and the generated view names.
/// The `analysis` block states the assumptions those numbers rest on, and a
/// `stack_up` block appears only when the component declares a tolerance
/// chain (see `Component::with_stack_chain`).
pub fn Component::inspect_json(
  self : Component,
  bed~ : PrintBedSpec = PrintBedSpec::default(),
  joint_positions~ : Map[String, Double] = Map([]),
) -> String {
  let (links, joints, transmissions) = self.compile_links()
  let robot = robot_from_compiled(self, links, joints, transmissions)
  let analysis = analyze_robot(self, [("default", joint_positions)])
  let pose = analysis.poses[0]
  let design = self.to_design(joint_positions~)
  let bom = self.bom()

  let links_json : Array[@json.Json] = []
  for link in links {
    let mass = match link.urdf_link.inertial {
      Some(inertial) => inertial.mass
      None => 0.0
    }
    links_json.push(
      inspect_object([
        ("name", @json.Json::string(link.name)),
        ("mass_kg", @json.Json::number(mass)),
        ("bodies", @json.Json::number(link.bodies.length().to_double())),
      ]),
    )
  }

  let joints_json : Array[@json.Json] = []
  for joint in robot.joints {
    let (lower, upper, effort, velocity) = match joint.limit {
      Some(limit) => (limit.lower, limit.upper, limit.effort, limit.velocity)
      None => (None, None, 0.0, 0.0)
    }
    joints_json.push(
      inspect_object([
        ("name", @json.Json::string(joint.name)),
        ("type", @json.Json::string(joint.joint_type.to_urdf_str())),
        ("parent", @json.Json::string(joint.parent)),
        ("child", @json.Json::string(joint.child)),
        ("lower", inspect_opt_number(lower)),
        ("upper", inspect_opt_number(upper)),
        ("effort_nm", @json.Json::number(effort)),
        ("velocity_rad_s", @json.Json::number(velocity)),
      ]),
    )
  }

  let margins_json : Array[@json.Json] = []
  for joint in pose.joints {
    margins_json.push(
      inspect_object([
        ("joint", @json.Json::string(joint.joint)),
        ("tau_static_nm", @json.Json::number(joint.tau_static_nm)),
        ("tau_rated_nm", @json.Json::number(joint.tau_rated_nm)),
        ("safety_factor", @json.Json::number(joint.safety_factor)),
        ("ok", @json.Json::boolean(joint.ok)),
      ]),
    )
  }

  let part_map = printable_part_map(self.printable_parts())
  let parts_json : Array[@json.Json] = []
  for line in bom.lines {
    if line.process == "purchased" {
      continue
    }
    match part_map.get(line.part_number) {
      Some(part) => {
        let bbox = match part.bbox_mm() {
          Some((w, d, h)) =>
            @json.Json::array([
              @json.Json::number(w),
              @json.Json::number(d),
              @json.Json::number(h),
            ])
          None => @json.Json::null()
        }
        parts_json.push(
          inspect_object([
            ("part_number", @json.Json::string(line.part_number)),
            ("quantity", @json.Json::number(line.quantity.to_double())),
            ("process", @json.Json::string(line.process)),
            ("bbox_mm", bbox),
            ("fits_bed", @json.Json::boolean(part.fits_bed(bed))),
            ("est_mass_g", @json.Json::number(part.est_mass_g(line))),
          ]),
        )
      }
      None => ()
    }
  }

  let mut purchased = 0
  let mut cost = 0.0
  for line in bom.lines {
    if line.process == "purchased" {
      purchased = purchased + 1
      cost = cost + line.total_cost_usd
    }
  }

  let reports = self.collision_reports(joint_positions~)
  let mut collisions = 0
  let mut contacts = 0
  let mut fits = 0
  let mut indeterminate = 0
  for report in reports {
    match report.kind {
      @step_collision.CollisionKind::Collision => collisions = collisions + 1
      @step_collision.CollisionKind::Contact => contacts = contacts + 1
      @step_collision.CollisionKind::InterferenceFit => fits = fits + 1
      @step_collision.CollisionKind::Indeterminate =>
        indeterminate = indeterminate + 1
      @step_collision.CollisionKind::Clearance => ()
    }
  }
  // Worst overlapping pairs by volume (any kind with a positive AABB
  // overlap), capped at 25 entries.
  let overlapping = reports.filter(fn(report) {
    report.overlap_volume_mm3 > 0.0
  })
  overlapping.sort_by(fn(a, b) {
    if a.overlap_volume_mm3 > b.overlap_volume_mm3 {
      -1
    } else if a.overlap_volume_mm3 < b.overlap_volume_mm3 {
      1
    } else {
      0
    }
  })
  let pair_entries : Array[@json.Json] = []
  let pair_cap = if overlapping.length() > 25 {
    25
  } else {
    overlapping.length()
  }
  for i in 0..<pair_cap {
    let report = overlapping[i]
    pair_entries.push(
      inspect_object([
        ("a", @json.Json::string(report.instance_a)),
        ("b", @json.Json::string(report.instance_b)),
        ("volume_mm3", @json.Json::number(report.overlap_volume_mm3)),
      ]),
    )
  }
  // Best-effort minimum clearance: smallest positive separation seen among
  // non-touching pairs. `None` when nothing measurable was found.
  let mut min_clearance : Double? = None
  for report in reports {
    if report.separation_mm > 0.0 {
      match min_clearance {
        None => min_clearance = Some(report.separation_mm)
        Some(current) =>
          if report.separation_mm < current {
            min_clearance = Some(report.separation_mm)
          }
      }
    }
  }
  let interference = inspect_object([
    ("collisions", @json.Json::number(collisions.to_double())),
    ("contacts", @json.Json::number(contacts.to_double())),
    ("fits", @json.Json::number(fits.to_double())),
    ("indeterminate", @json.Json::number(indeterminate.to_double())),
    ("pairs", @json.Json::array(pair_entries)),
    ("min_clearance_mm", inspect_opt_number(min_clearance)),
  ])

  let entries : Array[(String, @json.Json)] = [
    // Version tag first: every sibling machine artifact carries one, and a
    // consumer can branch on it before reading any value.
    ("schema", @json.Json::string("gmlewis/cad/inspect@1")),
    // Then the assumptions the numbers below rest on, so an engineer can see
    // them without reading the library.
    ("analysis", inspect_analysis(links)),
    ("name", @json.Json::string(self.display_name())),
    ("total_mass_kg", @json.Json::number(pose.total_mass_kg)),
    ("com_m", inspect_vec3(pose.com_m)),
    (
      "inertia_kgm2",
      inspect_object([
        ("ixx", @json.Json::number(pose.inertia.ixx)),
        ("iyy", @json.Json::number(pose.inertia.iyy)),
        ("izz", @json.Json::number(pose.inertia.izz)),
      ]),
    ),
    ("world_bbox_mm", inspect_bbox(design_bbox(design))),
    ("links", @json.Json::array(links_json)),
    ("joints", @json.Json::array(joints_json)),
    ("torque_margins", @json.Json::array(margins_json)),
    ("printable_parts", @json.Json::array(parts_json)),
    ("interference_summary", interference),
    (
      "bom",
      inspect_object([
        ("lines", @json.Json::number(bom.lines.length().to_double())),
        ("purchased", @json.Json::number(purchased.to_double())),
        ("estimated_cost_usd", @json.Json::number(cost)),
      ]),
    ),
    (
      "views",
      @json.Json::array([
        @json.Json::string("iso"),
        @json.Json::string("front"),
        @json.Json::string("left"),
        @json.Json::string("top"),
        @json.Json::string("exploded"),
      ]),
    ),
    (
      "view_files",
      @json.Json::array([
        @json.Json::string("views/iso.png"),
        @json.Json::string("views/front.png"),
        @json.Json::string("views/left.png"),
        @json.Json::string("views/top.png"),
        @json.Json::string("views/exploded.png"),
      ]),
    ),
  ]
  // A declared chain adds one additive key. Nothing is inferred from the
  // component's fits, so a component without a chain keeps this document
  // exactly as it was.
  match self.stack_chain {
    Some(_) => entries.push(("stack_up", inspect_stack_up(self.stack_up())))
    None => ()
  }

  //
  inspect_object(entries).stringify()
}
