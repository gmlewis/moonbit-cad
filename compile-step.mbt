///|
/// Compiles a `Component` tree into a posed `@step_cad.Design` in world
/// coordinates, using the URDF forward kinematics result for every link.

///|
/// Replaces a revolved solid with a coaxial bounding cylinder (or hollow tube
/// when the revolved profile has a through-bore) for glTF visualization.
///
/// The STEP exporter keeps the exact spherical, conical, and toroidal
/// surfaces. The glTF tessellator only handles planes, cylinders, and linear
/// extrusions, so revolved profiles become a cylinder or tube that covers the
/// same axial span and radial extent.
fn gltf_safe_revolved(node : @step_cad.SceneNode) -> @step_cad.SceneNode {
  let (x0, x1, y0, y1, z0, z1) = node.shape.bounding_box()
  let sx = if x1 - x0 > 1.0e-6 { x1 - x0 } else { 1.0 }
  let sy = if y1 - y0 > 1.0e-6 { y1 - y0 } else { 1.0 }
  let outer_d = if sx > sy { sx } else { sy }
  let height = if z1 - z0 > 1.0e-6 { z1 - z0 } else { 1.0 }
  let inner_d = match node.shape {
    @step_cad.Shape::RevolvedProfile(rev) => {
      let mut r_min = 1.0e30
      for seg in rev.segments {
        let (a, b) = match seg {
          @step_cad.RevLine(a, b) => (a, b)
          @step_cad.RevArc(a, b, _) => (a, b)
        }
        if a.0.abs() < r_min {
          r_min = a.0.abs()
        }
        if b.0.abs() < r_min {
          r_min = b.0.abs()
        }
      }
      if r_min < 1.0e29 {
        2.0 * r_min
      } else {
        0.0
      }
    }
    _ => 0.0
  }
  let shape = if inner_d > 1.0 && inner_d < outer_d - 1.0 {
    @step_cad.tube(outer_d, inner_d, height, segments=36)
  } else {
    @step_cad.Cylinder::new(outer_d, height)
  }
  let proxy = shape
    .with_name(node.name)
    .with_color(node.color)
    .translate(x=(x0 + x1) / 2.0, y=(y0 + y1) / 2.0, z=z0)

  //
  transform_scene_node(proxy, @step_cad.Transform::from_node(node))
}

///|
/// Normalizes an angular difference into `(-pi, pi]`.
fn gltf_arc_signed_sweep(a : Double) -> Double {
  let two_pi = 2.0 * @math.PI
  let mut x = a
  while x > @math.PI {
    x = x - two_pi
  }
  while x <= -@math.PI {
    x = x + two_pi
  }

  //
  x
}

///|
/// Samples a closed loop of `ProfileSegment`s into a 2D polygon for glTF
/// extrusion.
fn gltf_sample_arc_loop(
  segs : Array[@step_cad.ProfileSegment],
  arc_steps~ : Int32 = 4,
) -> Array[(Double, Double)] {
  let pts : Array[(Double, Double)] = []
  let steps = if arc_steps < 2 { 2 } else { arc_steps }
  for seg in segs {
    match seg {
      @step_cad.SegmentLine(a, _) => pts.push(a)
      @step_cad.SegmentArc(a, b, c) => {
        let dx = a.0 - c.0
        let dy = a.1 - c.1
        let rho = (dx * dx + dy * dy).sqrt()
        let a0 = @math.atan2(dy, dx)
        let a1 = @math.atan2(b.1 - c.1, b.0 - c.0)
        let delta = gltf_arc_signed_sweep(a1 - a0)
        for k in 0..<steps {
          let ang = a0 + delta * k.to_double() / steps.to_double()
          pts.push((c.0 + rho * @math.cos(ang), c.1 + rho * @math.sin(ang)))
        }
      }
    }
  }

  //
  pts
}

///|
/// Converts an `ExtrudedArcProfile` into a glTF-safe `ExtrudedProfile`, tube,
/// or cylinder.
fn gltf_safe_extruded_arc(
  node : @step_cad.SceneNode,
  e : @step_cad.ExtrudedArcProfile,
) -> @step_cad.SceneNode {
  if e.segments.length() <= 16 && e.holes.length() <= 1 && e.round_bore is None {
    let outer = gltf_sample_arc_loop(e.segments)
    let holes = e.holes.map(fn(h) { gltf_sample_arc_loop(h) })
    if outer.length() >= 3 {
      let ext = @step_cad.ExtrudedProfile::new(outer, e.height_mm, holes~)
        .with_name(node.name)
        .with_color(node.color)
      return transform_scene_node(ext, @step_cad.Transform::from_node(node))
    }
  }
  let (x0, x1, y0, y1, z0, z1) = node.shape.bounding_box()
  let sx = if x1 - x0 > 1.0e-6 { x1 - x0 } else { 1.0 }
  let sy = if y1 - y0 > 1.0e-6 { y1 - y0 } else { 1.0 }
  let outer_d = if sx > sy { sx } else { sy }
  let height = if z1 - z0 > 1.0e-6 { z1 - z0 } else { 1.0 }

  //
  if (sx - sy).abs() <= 0.25 * outer_d {
    let inner_d = match e.round_bore {
      Some((_, bore_d)) => bore_d
      None => 0.0
    }
    let shape = if inner_d > 1.0 && inner_d < outer_d - 1.0 {
      @step_cad.tube(outer_d, inner_d, height, segments=36)
    } else {
      @step_cad.Cylinder::new(outer_d, height)
    }
    let proxy = shape
      .with_name(node.name)
      .with_color(node.color)
      .translate(x=(x0 + x1) / 2.0, y=(y0 + y1) / 2.0, z=z0)
    transform_scene_node(proxy, @step_cad.Transform::from_node(node))
  } else {
    gltf_safe_bounding_box(node)
  }
}

///|
/// Replaces a swept solid with a coaxial cylinder/tube (for circular gears and
/// rings) or an accurately positioned bounding box for glTF visualization.
///
/// Herringbone gear flanks are swept B-spline surfaces; the glTF tessellator
/// only handles planes, cylinders, and linear extrusions. The STEP exporter
/// keeps the exact swept B-Rep, while the glTF proxy uses a coaxial hollow
/// tube or cylinder matching the gear's true outer and bore diameters.
fn gltf_safe_swept(node : @step_cad.SceneNode) -> @step_cad.SceneNode {
  let (x0, x1, y0, y1, z0, z1) = node.shape.bounding_box()
  let sx = if x1 - x0 > 1.0e-6 { x1 - x0 } else { 1.0 }
  let sy = if y1 - y0 > 1.0e-6 { y1 - y0 } else { 1.0 }
  let sz = if z1 - z0 > 1.0e-6 { z1 - z0 } else { 1.0 }
  let cx = (x0 + x1) / 2.0
  let cy = (y0 + y1) / 2.0
  let cz = (z0 + z1) / 2.0
  match node.shape {
    @step_cad.Shape::SweptProfile(s) => {
      let hole_diam_xy = fn() -> Double {
        if s.profile.holes.length() == 0 {
          return 0.0
        }
        let hole = s.profile.holes[0]
        if hole.length() < 3 {
          return 0.0
        }
        let mut hx0 = hole[0].0
        let mut hx1 = hole[0].0
        let mut hy0 = hole[0].1
        let mut hy1 = hole[0].1
        for pt in hole {
          if pt.0 < hx0 {
            hx0 = pt.0
          }
          if pt.0 > hx1 {
            hx1 = pt.0
          }
          if pt.1 < hy0 {
            hy0 = pt.1
          }
          if pt.1 > hy1 {
            hy1 = pt.1
          }
        }
        (hx1 - hx0 + (hy1 - hy0)) / 2.0
      }
      let hole_diam_xz = fn() -> Double {
        if s.profile.holes.length() == 0 {
          return 0.0
        }
        let hole = s.profile.holes[0]
        if hole.length() < 3 {
          return 0.0
        }
        let mut hx0 = hole[0].0
        let mut hx1 = hole[0].0
        let mut hz0 = hole[0].2
        let mut hz1 = hole[0].2
        for pt in hole {
          if pt.0 < hx0 {
            hx0 = pt.0
          }
          if pt.0 > hx1 {
            hx1 = pt.0
          }
          if pt.2 < hz0 {
            hz0 = pt.2
          }
          if pt.2 > hz1 {
            hz1 = pt.2
          }
        }
        (hx1 - hx0 + (hz1 - hz0)) / 2.0
      }
      let max_xy = if sx > sy { sx } else { sy }
      let max_xz = if sx > sz { sx } else { sz }
      if (sx - sy).abs() <= 0.15 * max_xy {
        let inner_d = hole_diam_xy()
        let shape = if inner_d > 1.0 && inner_d < max_xy - 1.0 {
          @step_cad.tube(max_xy, inner_d, sz, segments=36)
        } else {
          @step_cad.Cylinder::new(max_xy, sz)
        }
        let proxy = shape
          .with_name(node.name)
          .with_color(node.color)
          .translate(x=cx, y=cy, z=z0)
        return transform_scene_node(proxy, @step_cad.Transform::from_node(node))
      } else if (sx - sz).abs() <= 0.15 * max_xz {
        let inner_d = hole_diam_xz()
        let shape = if inner_d > 1.0 && inner_d < max_xz - 1.0 {
          @step_cad.tube(max_xz, inner_d, sy, segments=36)
        } else {
          @step_cad.Cylinder::new(max_xz, sy)
        }
        let proxy = shape
          .with_name(node.name)
          .with_color(node.color)
          .rotate_x(-90.0)
          .translate(x=cx, y=y0, z=cz)
        return transform_scene_node(proxy, @step_cad.Transform::from_node(node))
      }
    }
    _ => ()
  }

  //
  gltf_safe_bounding_box(node)
}

///|
/// Replaces an imported STEP solid with a coaxial cylinder (when the solid has
/// a circular cross-section along X, Y, or Z, such as a round motor controller
/// PCB or wheel hub flange) or an accurately positioned bounding box.
fn gltf_safe_imported_step(node : @step_cad.SceneNode) -> @step_cad.SceneNode {
  let (x0, x1, y0, y1, z0, z1) = node.shape.bounding_box()
  let sx = if x1 - x0 > 1.0e-6 { x1 - x0 } else { 1.0 }
  let sy = if y1 - y0 > 1.0e-6 { y1 - y0 } else { 1.0 }
  let sz = if z1 - z0 > 1.0e-6 { z1 - z0 } else { 1.0 }
  let cx = (x0 + x1) / 2.0
  let cy = (y0 + y1) / 2.0
  let cz = (z0 + z1) / 2.0
  let max_xy = if sx > sy { sx } else { sy }
  let max_xz = if sx > sz { sx } else { sz }
  let max_yz = if sy > sz { sy } else { sz }

  //
  if (sx - sy).abs() <= 0.15 * max_xy && sz < 0.8 * max_xy {
    let cyl = @step_cad.Cylinder::new(max_xy, sz)
      .with_name(node.name)
      .with_color(node.color)
      .translate(x=cx, y=cy, z=z0)
    transform_scene_node(cyl, @step_cad.Transform::from_node(node))
  } else if (sx - sz).abs() <= 0.15 * max_xz && sy < 0.8 * max_xz {
    let cyl = @step_cad.Cylinder::new(max_xz, sy)
      .with_name(node.name)
      .with_color(node.color)
      .rotate_x(-90.0)
      .translate(x=cx, y=y0, z=cz)
    transform_scene_node(cyl, @step_cad.Transform::from_node(node))
  } else if (sy - sz).abs() <= 0.15 * max_yz && sx < 0.8 * max_yz {
    let cyl = @step_cad.Cylinder::new(max_yz, sx)
      .with_name(node.name)
      .with_color(node.color)
      .rotate_y(90.0)
      .translate(x=x0, y=cy, z=cz)
    transform_scene_node(cyl, @step_cad.Transform::from_node(node))
  } else {
    gltf_safe_bounding_box(node)
  }
}

///|
/// Replaces any shape the glTF tessellator cannot handle with an accurately
/// positioned axis-aligned bounding box.
///
/// Note that `@step_cad.Cuboid::new(sx, sy, sz)` has its minimum corner at
/// `(0, 0, 0)` and spans `[0..sx, 0..sy, 0..sz]`, so it must be translated by
/// `(x0, y0, z0)` to match `[x0..x1, y0..y1, z0..z1]`.
fn gltf_safe_bounding_box(node : @step_cad.SceneNode) -> @step_cad.SceneNode {
  let (x0, x1, y0, y1, z0, z1) = node.shape.bounding_box()
  let sx = if x1 - x0 > 1.0e-6 { x1 - x0 } else { 1.0 }
  let sy = if y1 - y0 > 1.0e-6 { y1 - y0 } else { 1.0 }
  let sz = if z1 - z0 > 1.0e-6 { z1 - z0 } else { 1.0 }
  let box_node = @step_cad.Cuboid::new(sx, sy, sz)
    .with_name(node.name)
    .with_color(node.color)
    .translate(x=x0, y=y0, z=z0)

  //
  transform_scene_node(box_node, @step_cad.Transform::from_node(node))
}

///|
/// True when `gltf_safe_node` substitutes a proxy solid for `shape`.
///
/// Mirrors the dispatch in `gltf_safe_node`: cuboids, cylinders, and extruded
/// profiles pass through unchanged, booleans and fillets keep their own node
/// but are rebuilt from their children (so this recurses into them), and every
/// other shape is replaced by a coaxial cylinder, tube, or bounding box.
pub fn gltf_needs_proxy(shape : @step_cad.Shape) -> Bool {
  match shape {
    @step_cad.Shape::Cuboid(_)
    | @step_cad.Shape::Cylinder(_)
    | @step_cad.Shape::ExtrudedProfile(_) => false
    @step_cad.Shape::Fillet(f) => gltf_needs_proxy(f.base.shape)
    @step_cad.Shape::Chamfer(c) => gltf_needs_proxy(c.base.shape)
    @step_cad.Shape::Union(u) =>
      u.nodes.any(fn(child) { gltf_needs_proxy(child.shape) })
    @step_cad.Shape::Difference(d) =>
      gltf_needs_proxy(d.base.shape) ||
      d.cutters.any(fn(cutter) { gltf_needs_proxy(cutter.shape) })
    _ => true
  }
}

///|
/// Makes a scene node safe for the glTF tessellator.
///
/// Revolved profiles (bearing rings and balls, button and countersunk heads,
/// chamfered shafts, socketed screws) become coaxial bounding cylinders or
/// tubes, swept profiles (herringbone gears) become coaxial tubes or cylinders,
/// imported STEP solids become coaxial cylinders or centered bounding boxes,
/// and booleans are rebuilt from their converted children. Shapes that compile
/// to planes, cylinders, and linear extrusions pass through unchanged, so the
/// STEP output always keeps its exact analytic B-Rep.
pub fn gltf_safe_node(node : @step_cad.SceneNode) -> @step_cad.SceneNode {
  match node.shape {
    @step_cad.Shape::Cuboid(_)
    | @step_cad.Shape::Cylinder(_)
    | @step_cad.Shape::ExtrudedProfile(_) => node
    @step_cad.Shape::ChamferedPrism(_) => flatten_chamfered_prism(node)
    @step_cad.Shape::RevolvedProfile(_)
    | @step_cad.Shape::SocketedSolid(_)
    | @step_cad.Shape::ConicalNut(_)
    | @step_cad.Shape::SlitTube(_)
    | @step_cad.Shape::AcornNut(_)
    | @step_cad.Shape::ConicalExtrusion(_)
    | @step_cad.Shape::BevelGearBody(_)
    | @step_cad.Shape::SquareHoleWasher(_)
    | @step_cad.Shape::TabWasher(_)
    | @step_cad.Shape::HexHeadWasherFace(_) => gltf_safe_revolved(node)
    @step_cad.Shape::ExtrudedArcProfile(e) => gltf_safe_extruded_arc(node, e)
    @step_cad.Shape::SweptProfile(_) => gltf_safe_swept(node)
    @step_cad.Shape::ImportedStep(_) => gltf_safe_imported_step(node)
    @step_cad.Shape::Fillet(f) => {
      let base = gltf_safe_node(f.base)
        .with_name(node.name)
        .with_color(node.color)
      transform_scene_node(base, @step_cad.Transform::from_node(node))
    }
    @step_cad.Shape::Chamfer(c) => {
      let base = gltf_safe_node(c.base)
        .with_name(node.name)
        .with_color(node.color)
      transform_scene_node(base, @step_cad.Transform::from_node(node))
    }
    @step_cad.Shape::Union(union) => {
      let children = union.nodes.map(gltf_safe_node)
      let rebuilt = @step_cad.union_all(children, name=node.name).with_color(
        node.color,
      )
      transform_scene_node(rebuilt, @step_cad.Transform::from_node(node))
    }
    @step_cad.Shape::Difference(difference) => {
      let base = gltf_safe_node(difference.base)
      let cutters = difference.cutters.map(gltf_safe_node)
      let rebuilt = @step_cad.difference(base, cutters, name=node.name).with_color(
        node.color,
      )
      transform_scene_node(rebuilt, @step_cad.Transform::from_node(node))
    }
    _ => gltf_safe_bounding_box(node)
  }
}

///|
/// Makes every node in a design safe for glTF tessellation.
pub fn gltf_safe_design(design : @step_cad.Design) -> @step_cad.Design {
  let mut safe = @step_cad.Design::new(
    name=design.name,
    description=design.description,
    documentation=design.documentation,
  )
  for node in design.nodes {
    safe = safe.add(gltf_safe_node(node))
  }

  //
  safe
}

///|
/// Compares two strings lexicographically by UTF-16 code unit, independent of
/// their lengths (the standard `Compare` instance uses shortlex order).
fn compare_lexicographic(a : String, b : String) -> Int32 {
  let la = a.length()
  let lb = b.length()
  let n = if la < lb { la } else { lb }
  for i in 0..<n {
    let x = a.get(i).unwrap_or(0)
    let y = b.get(i).unwrap_or(0)
    if x != y {
      return if x < y { -1 } else { 1 }
    }
  }

  //
  la.compare(lb)
}

///|
/// Formats the component's name, description, and sorted parameters for STEP
/// headers.
pub fn Component::format_documentation(self : Component) -> String {
  let lines : Array[String] = [self.display_name()]
  if self.description != "" {
    lines.push(self.description)
  }
  let keys : Array[String] = []
  for key in self.parameters.keys() {
    keys.push(key)
  }
  keys.sort_by(compare_lexicographic)
  for key in keys {
    lines.push("\{key}=\{self.parameters.get(key).unwrap_or("")}")
  }

  //
  lines.join("\n")
}

///|
/// Name of a body in a flattened design. Bodies of one library component
/// carry a shared part identity and collapse to a single exported part;
/// renamed bodies keep their explicit name.
fn design_node_name(link_name : String, body : BodyPart) -> String {
  match body.part_group {
    Some(group) if body.name.contains("/") => "\{link_name}_\{group}"
    _ => "\{link_name}_\{body.name}"
  }
}

///|
/// Rewrites the product names embedded in an ImportedStep shape to `name`.
///
/// The flat STEP writer seeds its repository with the imported products
/// unchanged, so a vendor file (or an OCCT-evaluated solid, whose products are
/// all named `evaluated`) would otherwise leak its own product names into the
/// written assembly. The glTF explode metadata matches leaves against the
/// declared `explode-offsets.json`, which uses design node names; renaming the
/// import here keeps the two in lockstep. Non-import shapes pass through.
fn rename_imported_products(
  node : @step_cad.SceneNode,
  name : String,
) -> @step_cad.SceneNode {
  match node.shape {
    @step_cad.Shape::ImportedStep(imported) =>
      imported
      .renamed(name)
      .as_shape()
      .with_name(name)
      .with_color(node.color)
      .rotate_x(node.rx)
      .rotate_y(node.ry)
      .rotate_z(node.rz)
      .translate(x=node.tx, y=node.ty, z=node.tz)
    _ => node
  }
}

///|
/// Ranks the detail levels for cap comparisons: Simplified < Detailed < FullyModeled.
fn detail_level_rank(level : @step_common.DetailLevel) -> Int32 {
  match level {
    @step_common.DetailLevel::Simplified => 0
    @step_common.DetailLevel::Detailed => 1
    @step_common.DetailLevel::FullyModeled => 2
  }
}

///|
/// Whether a body may appear in a design exported at detail `cap`. A `None`
/// cap keeps everything; a body tagged with a level above the cap is dropped.
/// Untagged bodies are always kept.
fn body_passes_detail_cap(
  body : BodyPart,
  cap : @step_common.DetailLevel?,
) -> Bool {
  match cap {
    None => true
    Some(cap_level) =>
      match body.part {
        None => true
        Some(part) =>
          match part.detail {
            None => true
            Some(level) =>
              detail_level_rank(level) <= detail_level_rank(cap_level)
          }
      }
  }
}

///|
/// Produces a posed design with every link's bodies in world coordinates
/// (millimeters and degrees) for the given joint positions.
///
/// When `cap` is set, bodies whose `PartMeta::detail` exceeds the cap are
/// omitted from the design (bodies without a tag are always included). Use
/// this to keep assembly/exploded STEP free of expensive high-detail bodies
/// such as helical threads; printable exports should call it with `None`.
pub fn Component::to_design(
  self : Component,
  joint_positions~ : Map[String, Double] = Map([]),
  cap~ : @step_common.DetailLevel? = None,
) -> @step_cad.Design {
  let (links, joints, transmissions) = self.compile_links()
  let robot = robot_from_compiled(self, links, joints, transmissions)
  let fk = robot.forward_kinematics(joint_positions~)
  let mut design = @step_cad.Design::new(
    name=self.display_name(),
    description=self.description,
    documentation=self.format_documentation(),
  )
  for link in links {
    let world_xform = fk.get(link.name).unwrap_or(@urdf.Transform::identity())
    for body in link.bodies {
      if !body_passes_detail_cap(body, cap) {
        continue
      }
      let node_name = design_node_name(link.name, body)
      let placed_node = rename_imported_products(
        transform_scene_node_urdf(body.node, world_xform),
        node_name,
      ).with_name(node_name)
      design = design.add(placed_node)
    }
  }

  //
  design
}

///|
/// Exports the posed design as a flat `ADVANCED_BREP_SHAPE_REPRESENTATION`
/// STEP file (zero external CAD kernel calls; readable directly by SolidCraft
/// and all standard STEP viewers).
pub fn Component::to_step_file(
  self : Component,
  joint_positions~ : Map[String, Double] = Map([]),
  cap~ : @step_common.DetailLevel? = None,
) -> String {
  self.to_design(joint_positions~, cap~).to_step_file()
}

///|
/// Exports the posed design as a hierarchical assembly STEP file.
pub fn Component::to_assembly_step(
  self : Component,
  joint_positions~ : Map[String, Double] = Map([]),
  cap~ : @step_common.DetailLevel? = None,
) -> String {
  self
  .to_design(joint_positions~, cap~)
  .to_assembly_step(assembly_name=self.display_name())
}

///|
/// Exports the posed design as a Z-up glTF 2.0 JSON document.
pub fn Component::to_gltf(
  self : Component,
  joint_positions~ : Map[String, Double] = Map([]),
  cap~ : @step_common.DetailLevel? = None,
) -> String {
  gltf_safe_design(self.to_design(joint_positions~, cap~)).to_gltf()
}

///|
/// Exports the posed design as a Blender 5.0 Python script.
pub fn Component::to_blender_python(
  self : Component,
  joint_positions~ : Map[String, Double] = Map([]),
  segments~ : Int32 = 36,
  cap~ : @step_common.DetailLevel? = None,
) -> String {
  self.to_design(joint_positions~, cap~).to_blender_python(segments~)
}

///|
/// Cumulative explosion state used while walking the component tree.
priv struct ExplodeCtx {
  fk : Map[String, @urdf.Transform]
  offsets : Map[String, (Double, Double, Double)]
  merged_offsets : Map[String, (Double, Double, Double)]
  traces : Array[((Double, Double, Double), (Double, Double, Double))]
  scale : Double
}

///|
fn explode_transform_of_placement(
  p : @step_common.Placement,
) -> @step_cad.Transform {
  let t : @step_cad.Transform = { rot: p.rot, trans: p.trans, }

  //
  t
}

///|
fn explode_unit(v : (Double, Double, Double)) -> (Double, Double, Double) {
  let len = (v.0 * v.0 + v.1 * v.1 + v.2 * v.2).sqrt()

  //
  if len < 1.0e-12 {
    (0.0, 0.0, 1.0)
  } else {
    (v.0 / len, v.1 / len, v.2 / len)
  }
}

///|
fn explode_displacement(
  spec : ExplodeSpec,
  parent_world : @step_cad.Transform,
  parent_mate : @step_common.MateConnector,
  flip_axis : Bool,
  scale : Double,
) -> (Double, Double, Double) {
  match spec {
    AlongMate(distance_mm, order) => {
      let mut axis = explode_unit(parent_mate.axis)
      if flip_axis {
        axis = (-axis.0, -axis.1, -axis.2)
      }
      let world_axis = parent_world.apply_dir(axis)
      let d = distance_mm * order.to_double() * scale
      (world_axis.0 * d, world_axis.1 * d, world_axis.2 * d)
    }
    AlongMateLocal(distance_mm, order) => {
      // axis is authored in the mate's own rotated frame for this variant.
      let mate_frame : @step_cad.Transform = {
        rot: parent_mate.placement.rot,
        trans: (0.0, 0.0, 0.0),
      }
      let mut axis = explode_unit(mate_frame.apply_dir(parent_mate.axis))
      if flip_axis {
        axis = (-axis.0, -axis.1, -axis.2)
      }
      let world_axis = parent_world.apply_dir(axis)
      let d = distance_mm * order.to_double() * scale
      (world_axis.0 * d, world_axis.1 * d, world_axis.2 * d)
    }
    OffsetMm(dx, dy, dz, order) => {
      let world = parent_world.apply_dir((dx, dy, dz))
      let d = order.to_double() * scale
      (world.0 * d, world.1 * d, world.2 * d)
    }
  }
}

///|
fn collect_explode_offsets(
  comp : Component,
  parent_offset : (Double, Double, Double),
  world : @step_cad.Transform,
  ctx : ExplodeCtx,
) -> Unit {
  ctx.offsets.set(comp.name, parent_offset)
  for att in comp.attachments {
    let pair = att.spec.pair
    let p_mate = comp.mates
      .get(pair.parent)
      .unwrap_or(@step_common.MateConnector::new(pair.parent))
    let c_mate = att.child.mates
      .get(pair.child)
      .unwrap_or(@step_common.MateConnector::new(pair.child))
    let (snap_placement, _) = @step_common.snap_connectors(
      p_mate,
      c_mate,
      offset_mm=pair.offset_mm,
      twist_rad=pair.twist_deg * @math.PI / 180.0,
      flip_axis=pair.flip_axis,
    )
    let snap_world = world.compose(
      explode_transform_of_placement(snap_placement),
    )
    let child_world = match ctx.fk.get(att.child.name) {
      Some(t) => urdf_to_step_transform(t)
      None => snap_world
    }
    let child_offset = match att.explode {
      Some(spec) => {
        let d = explode_displacement(
          spec,
          world,
          p_mate,
          pair.flip_axis,
          ctx.scale,
        )
        let offset = (
          parent_offset.0 + d.0,
          parent_offset.1 + d.1,
          parent_offset.2 + d.2,
        )
        if d.0 * d.0 + d.1 * d.1 + d.2 * d.2 > 1.0e-12 {
          let from = world.apply(p_mate.placement.trans)
          let to = (
            child_world.trans.0 + offset.0,
            child_world.trans.1 + offset.1,
            child_world.trans.2 + offset.2,
          )
          ctx.traces.push((from, to))
        }
        offset
      }
      None => parent_offset
    }
    if att.spec.kind is MergeRigid {
      ctx.merged_offsets.set(att.child.name, child_offset)
    }
    collect_explode_offsets(att.child, child_offset, child_world, ctx)
  }
}

///|
fn explode_is_default_color(color : @step_cad.Rgb) -> Bool {
  // `BodyPart` builders default to `Rgb::grey()`; treat that as "no explicit
  // color" so the exploded view can apply a role palette.
  (color.r - 0.2).abs() < 1.0e-9 &&
  (color.g - 0.2).abs() < 1.0e-9 &&
  (color.b - 0.2).abs() < 1.0e-9
}

///|
fn explode_name_matches(name : String, needles : Array[String]) -> Bool {
  needles.fold(init=false, fn(acc, needle) { acc || name.contains(needle) })
}

///|
/// Deterministic role-based color for an exploded-view body.
pub fn explode_role_color(
  link_name : String,
  body_name : String,
) -> @step_cad.Rgb {
  let name = (link_name + "/" + body_name).to_lower()

  //
  if explode_name_matches(name, [
      "gear", "planet", "ring", "sun", "pinion", "herringbone",
    ]) {
    @step_cad.Rgb::new(0.10, 0.55, 0.55)
  } else if explode_name_matches(name, [
      "bearing", "bolt", "screw", "pin", "shaft", "dowel", "washer", "fastener",
      "spring",
    ]) {
    @step_cad.Rgb::new(0.55, 0.58, 0.62)
  } else if explode_name_matches(name, [
      "pcb", "moteus", "imu", "mcu", "board", "sensor", "encoder", "camera",
    ]) {
    @step_cad.Rgb::new(0.12, 0.48, 0.20)
  } else if explode_name_matches(name, [
      "battery", "tire", "rubber", "tpu", "cable", "gasket",
    ]) {
    @step_cad.Rgb::new(0.12, 0.12, 0.14)
  } else if explode_name_matches(name, [
      "housing", "barrel", "backplate", "cap", "cover", "shroud", "casing", "lid",
    ]) {
    @step_cad.Rgb::new(0.36, 0.42, 0.52)
  } else if explode_name_matches(name, [
      "crank", "link", "strut", "arm", "yoke", "rod", "guide", "pivot",
    ]) {
    @step_cad.Rgb::new(0.84, 0.86, 0.90)
  } else {
    @step_cad.Rgb::new(0.72, 0.72, 0.75)
  }
}

///|
fn explode_add_trace(
  design : @step_cad.Design,
  from : (Double, Double, Double),
  to : (Double, Double, Double),
) -> @step_cad.Design {
  let d = (to.0 - from.0, to.1 - from.1, to.2 - from.2)
  let len = (d.0 * d.0 + d.1 * d.1 + d.2 * d.2).sqrt()
  if len < 0.5 {
    return design
  }
  let dir = (d.0 / len, d.1 / len, d.2 / len)
  let cos_angle = if dir.2 > 1.0 {
    1.0
  } else if dir.2 < -1.0 {
    -1.0
  } else {
    dir.2
  }
  let angle = @math.acos(cos_angle)
  let (axis, angle) = if cos_angle > 0.999999 {
    ((0.0, 0.0, 1.0), 0.0)
  } else if cos_angle < -0.999999 {
    ((1.0, 0.0, 0.0), @math.PI)
  } else {
    ((-dir.1, dir.0, 0.0), angle)
  }
  let rot = @step_common.Placement::rotation_axis_angle(axis, angle)
  let (rx, ry, rz) = @step_cad.matrix_to_euler(rot.rot)
  let dashes = 5
  let dash_len = len / (2.0 * dashes.to_double())
  let mut out = design
  for i in 0..<dashes {
    let start = 2.0 * i.to_double() * dash_len
    let node = @step_cad.Cylinder::new(1.4, dash_len)
      .with_name("explode_trace_" + out.nodes.length().to_string())
      .with_color(@step_cad.Rgb::new(0.25, 0.35, 0.85))
      .rotate_x(rx)
      .rotate_y(ry)
      .rotate_z(rz)
      .translate(
        x=from.0 + dir.0 * start,
        y=from.1 + dir.1 * start,
        z=from.2 + dir.2 * start,
      )
    out = out.add(node)
  }

  //
  out
}

///|
/// Resolves the explode offset for `body` inside `link_name`. Only checks
/// `merged_offsets` (components folded via `MergeRigid`), so a direct body of
/// `link_name` whose name happens to share a prefix with a separate kinematic
/// link (e.g. `wall_chassis`'s `gear_web_boss_r` vs link `gear_web`, or
/// `carrier_hub`'s `carrier_bearing_journal` vs link `carrier`) never inherits
/// another link's explode offset.
fn body_explode_offset(
  link_name : String,
  body : BodyPart,
  offsets : Map[String, (Double, Double, Double)],
  merged_offsets : Map[String, (Double, Double, Double)],
) -> (Double, Double, Double) {
  let mut best_len = -1
  let mut best = offsets.get(link_name).unwrap_or((0.0, 0.0, 0.0))
  for k, off in merged_offsets {
    if k != link_name &&
      (
        body.name == k ||
        body.name.has_prefix(k + "_") ||
        body.name.has_prefix(k + "/")
      ) &&
      k.length() > best_len {
      best_len = k.length()
      best = off
    }
  }
  best
}

///|
/// Produces an exploded, role-colored design for this component tree.
///
/// Each `ExplodeSpec` on an attachment moves that child and every descendant
/// cumulatively, so a leg that separates also carries its wheel. `scale`
/// multiplies every separation (0 reproduces the assembled placement, 2 doubles
/// it). `trace_lines` adds thin dashed coaxial guides between each parent mate
/// origin and its exploded child mate origin.
///
/// Bodies keep an explicit color; the builder's default gray is replaced by a
/// deterministic role palette.
pub fn Component::to_exploded_design(
  self : Component,
  joint_positions~ : Map[String, Double] = Map([]),
  scale~ : Double = 1.0,
  trace_lines~ : Bool = false,
  cap~ : @step_common.DetailLevel? = None,
) -> @step_cad.Design {
  let (links, joints, transmissions) = self.compile_links()
  let robot = robot_from_compiled(self, links, joints, transmissions)
  let fk = robot.forward_kinematics(joint_positions~)
  let root_world = match fk.get(self.name) {
    Some(t) => urdf_to_step_transform(t)
    None => @step_cad.Transform::identity()
  }
  let offsets : Map[String, (Double, Double, Double)] = Map([])
  let merged_offsets : Map[String, (Double, Double, Double)] = Map([])
  let traces : Array[((Double, Double, Double), (Double, Double, Double))] = []
  let ctx : ExplodeCtx = { fk, offsets, merged_offsets, traces, scale, }
  collect_explode_offsets(self, (0.0, 0.0, 0.0), root_world, ctx)
  let mut design = @step_cad.Design::new(
    name=self.display_name(),
    description=self.description,
    documentation=self.format_documentation(),
  )
  for link in links {
    let world = fk.get(link.name).unwrap_or(@urdf.Transform::identity())
    for body in link.bodies {
      if !body_passes_detail_cap(body, cap) {
        continue
      }
      let offset = body_explode_offset(link.name, body, offsets, merged_offsets)
      let node_name = design_node_name(link.name, body)
      let placed = rename_imported_products(
        transform_scene_node_urdf(body.node, world),
        node_name,
      ).with_name(node_name)
      let colored = if explode_is_default_color(placed.color) {
        placed.with_color(explode_role_color(link.name, body.name))
      } else {
        placed
      }
      design = design.add(colored.translate(x=offset.0, y=offset.1, z=offset.2))
    }
  }
  if trace_lines {
    for trace in ctx.traces {
      design = explode_add_trace(design, trace.0, trace.1)
    }
  }

  //
  design
}

///|
/// Non-raising diagnostics for a first-class `ExplodeSpec` explosion. Mirrors
/// `ExplodeDiagnostics` so the joint-tree mechanism gets the same loud-failure
/// checks as a declared `@cad.ExplodeStack`.
pub struct ExplodeTreeDiagnostics {
  /// Specs that declare separation but leave the child at its parent's offset.
  ineffective_specs : Array[String]
  /// Offsets containing NaN or infinity.
  non_finite : Array[String]
  /// Link names that collide in the offsets map.
  duplicate_links : Array[String]
  /// `(child, child_order, parent_order)` where order decreases down a chain.
  order_regressions : Array[(String, Int32, Int32)]
}

///|
/// Only definite errors fail a build. A decreasing `order` can be intentional
/// (it scales separation), and a spec on a rigidly merged child is ignored by
/// design, so those two fields are advisory and never make `is_ok()` false.
pub fn ExplodeTreeDiagnostics::is_ok(self : ExplodeTreeDiagnostics) -> Bool {
  self.non_finite.length() == 0 && self.duplicate_links.length() == 0
}

///|
/// Multi-line, human-readable summary of the diagnostics; prefixes every entry
/// with its category (ineffective spec, non-finite offset, duplicate link, or
/// order regression).
pub fn ExplodeTreeDiagnostics::message(self : ExplodeTreeDiagnostics) -> String {
  let mut msg = "explode tree diagnostics:"
  for name in self.ineffective_specs {
    msg = msg + "\n  spec has no effect: " + name
  }
  for name in self.non_finite {
    msg = msg + "\n  non-finite offset: " + name
  }
  for name in self.duplicate_links {
    msg = msg + "\n  duplicate link: " + name
  }
  for (name, child, parent) in self.order_regressions {
    msg = msg +
      "\n  order regression at " +
      name +
      ": " +
      child.to_string() +
      " < " +
      parent.to_string()
  }

  //
  msg
}

///|
/// Serializes diagnostics into `explode-diagnostics.json` for a build package.
/// Advisory findings (ineffective specs, order regressions) are included even
/// when `is_ok()` is true, so they are discoverable without calling the API.
pub fn ExplodeTreeDiagnostics::to_json(self : ExplodeTreeDiagnostics) -> String {
  json_object([
    ("schema", @json.Json::string("gmlewis/cad/explode-diagnostics@1")),
    ("is_ok", @json.Json::boolean(self.is_ok())),
    ("message", @json.Json::string(self.message())),
    ("ineffective_specs", json_strings(self.ineffective_specs)),
    ("non_finite", json_strings(self.non_finite)),
    ("duplicate_links", json_strings(self.duplicate_links)),
    (
      "order_regressions",
      @json.Json::array(
        self.order_regressions.map(fn(r) {
          @json.Json::array([
            @json.Json::string(r.0),
            @json.Json::number(r.1.to_double()),
            @json.Json::number(r.2.to_double()),
          ])
        }),
      ),
    ),
  ]).stringify()
}

///|
fn explode_spec_order(spec : ExplodeSpec) -> Int32 {
  match spec {
    AlongMate(_, order) => order
    AlongMateLocal(_, order) => order
    OffsetMm(_, _, _, order) => order
  }
}

///|
fn explode_finite(v : Double) -> Bool {
  // NaN is the only value that is not equal to itself.
  v == v && v.abs() < 1.0e30
}

///|
fn explode_vec_near(
  a : (Double, Double, Double),
  b : (Double, Double, Double),
) -> Bool {
  (a.0 - b.0).abs() < 1.0e-9 &&
  (a.1 - b.1).abs() < 1.0e-9 &&
  (a.2 - b.2).abs() < 1.0e-9
}

///|
priv struct ExplodeTreeCtx {
  offsets : Map[String, (Double, Double, Double)]
  ineffective : Array[String]
  regressions : Array[(String, Int32, Int32)]
  non_finite : Array[String]
  duplicates : Array[String]
  seen : Map[String, Bool]
}

///|
fn walk_explode_tree(
  comp : Component,
  parent_order : Int32?,
  ctx : ExplodeTreeCtx,
) -> Unit {
  let offset = ctx.offsets.get(comp.name).unwrap_or((0.0, 0.0, 0.0))
  if !explode_finite(offset.0) ||
    !explode_finite(offset.1) ||
    !explode_finite(offset.2) {
    ctx.non_finite.push(comp.name)
  }
  if ctx.seen.contains(comp.name) {
    ctx.duplicates.push(comp.name)
  } else {
    ctx.seen.set(comp.name, true)
  }
  for att in comp.attachments {
    let child_offset = ctx.offsets
      .get(att.child.name)
      .unwrap_or((0.0, 0.0, 0.0))
    match att.explode {
      Some(spec) => {
        let order = explode_spec_order(spec)
        match parent_order {
          Some(po) =>
            if order < po {
              ctx.regressions.push((att.child.name, order, po))
            }
          None => ()
        }
        if explode_vec_near(child_offset, offset) {
          ctx.ineffective.push(att.child.name)
        }
        walk_explode_tree(att.child, Some(order), ctx)
      }
      None => walk_explode_tree(att.child, parent_order, ctx)
    }
  }
}

///|
/// Computes the per-link explode offset map. Shared by `explode_offsets()` and
/// `explode_diagnostics()` so both see exactly the tree `to_exploded_design()`
/// uses.
fn Component::explode_offset_maps(
  self : Component,
  joint_positions~ : Map[String, Double] = Map([]),
  scale~ : Double = 1.0,
) -> (
  Map[String, (Double, Double, Double)],
  Map[String, (Double, Double, Double)],
) {
  let robot = self.to_robot()
  let fk = robot.forward_kinematics(joint_positions~)
  let root_world = match fk.get(self.name) {
    Some(t) => urdf_to_step_transform(t)
    None => @step_cad.Transform::identity()
  }
  let offsets : Map[String, (Double, Double, Double)] = Map([])
  let merged_offsets : Map[String, (Double, Double, Double)] = Map([])
  let traces : Array[((Double, Double, Double), (Double, Double, Double))] = []
  let ctx : ExplodeCtx = { fk, offsets, merged_offsets, traces, scale, }
  collect_explode_offsets(self, (0.0, 0.0, 0.0), root_world, ctx)

  //
  (offsets, merged_offsets)
}

///|
/// Explicit per-node explode offsets — the canonical output contract shared by
/// all three mechanisms. One entry per exploded design node, in node order.
/// Node names match `to_design` (imported multi-body bodies collapse to their
/// shared `part_group`), so the offsets line up with the products in the
/// written STEP/GLB — collapsing bodies share a link, hence share an offset.
pub fn Component::explode_offsets(
  self : Component,
  joint_positions~ : Map[String, Double] = Map([]),
  scale~ : Double = 1.0,
) -> Array[(String, (Double, Double, Double))] {
  let (offsets, merged_offsets) = self.explode_offset_maps(
    joint_positions~,
    scale~,
  )
  let (links, _, _) = self.compile_links()
  let out : Array[(String, (Double, Double, Double))] = []
  for link in links {
    for body in link.bodies {
      let offset = body_explode_offset(link.name, body, offsets, merged_offsets)
      out.push((design_node_name(link.name, body), offset))
    }
  }

  //
  out
}

///|
/// Non-raising validation of the `ExplodeSpec` tree. Use `is_ok()` to gate a
/// build and `message()` for the failure text.
pub fn Component::explode_diagnostics(
  self : Component,
  joint_positions~ : Map[String, Double] = Map([]),
  scale~ : Double = 1.0,
) -> ExplodeTreeDiagnostics {
  let (offsets, _) = self.explode_offset_maps(joint_positions~, scale~)
  let ctx : ExplodeTreeCtx = {
    offsets,
    ineffective: [],
    regressions: [],
    non_finite: [],
    duplicates: [],
    seen: Map([]),
  }
  walk_explode_tree(self, None, ctx)

  //
  {
    ineffective_specs: ctx.ineffective,
    non_finite: ctx.non_finite,
    duplicate_links: ctx.duplicates,
    order_regressions: ctx.regressions,
  }
}
