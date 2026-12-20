///|
/// A physical solid inside a component.
///
/// A `BodyPart` carries the exact CAD solid (`node`, millimeters/degrees) and
/// the matching URDF mass properties (`inertial`, meters/radians) so the same
/// geometry feeds both the STEP exporter and the robot simulator. Collisions
/// are cheap analytical primitives in the same local frame.
pub(all) struct BodyPart {
  /// Identifier for this solid within the component; used in generated STEP/URDF product names and collision reports.
  name : String
  /// The placed CAD solid (millimeters/degrees); this is the geometry that reaches the STEP exporter.
  node : @step_cad.SceneNode
  /// Bulk density used for mass properties when no explicit inertial is set.
  density : @urdf.Density
  /// Mass, center of mass, and inertia tensor in meters/radians for this body.
  inertial : @urdf.Inertial
  /// Cheap analytical collision primitives in the body's local frame.
  collisions : Array[@urdf.Collision]
  /// Purchasing/manufacturing metadata for this solid.
  part : PartMeta?
  /// Shared identity for bodies derived from one library component. All bodies
  /// with the same `part_group` form one indivisible part in exported designs;
  /// their separate solids are construction layers, not separate parts.
  part_group : String?
  /// Cutters applied only when this body is exported as a standalone printable
  /// part. They are evaluated by the OCCT kernel, so an enclosed void becomes a
  /// valid `BREP_WITH_VOIDS` solid; they never enter the nominal flat design,
  /// whose boolean representation cannot carry an enclosed region.
  print_cutters : Array[@step_cad.SceneNode]
}

///|
/// Builds a rectangular box body from millimeter dimensions and a
/// millimeter/degree pose.
pub fn BodyPart::box_mm(
  name : String,
  sx_mm : Double,
  sy_mm : Double,
  sz_mm : Double,
  density~ : @urdf.Density = @urdf.Density::aluminum_6061(),
  color~ : @step_cad.Rgb = @step_cad.Rgb::gray(),
  x_mm~ : Double = 0.0,
  y_mm~ : Double = 0.0,
  z_mm~ : Double = 0.0,
  rx_deg~ : Double = 0.0,
  ry_deg~ : Double = 0.0,
  rz_deg~ : Double = 0.0,
) -> BodyPart {
  let origin = @urdf.Origin::from_mm_deg(
    x=x_mm,
    y=y_mm,
    z=z_mm,
    rx_deg~,
    ry_deg~,
    rz_deg~,
  )
  let node = transform_scene_node_urdf(
    centered_cuboid_node(sx_mm, sy_mm, sz_mm, name~, color~),
    @urdf.Transform::from_origin(origin),
  )
  let inertial = @urdf.Inertial::from_box_density(
    sx_mm / 1000.0,
    sy_mm / 1000.0,
    sz_mm / 1000.0,
    density~,
    origin~,
  )
  let collision = @urdf.Collision::new(
    @urdf.Geometry::box_mm(sx_mm, sy_mm, sz_mm),
    name=Some(name),
    origin~,
  )

  //
  {
    name,
    node,
    density,
    inertial,
    collisions: [collision],
    part: None,
    part_group: None,
    print_cutters: [],
  }
}

///|
/// Builds a solid cylinder body, axis along Z, centered on its own frame.
pub fn BodyPart::cylinder_mm(
  name : String,
  diameter_mm : Double,
  length_mm : Double,
  density~ : @urdf.Density = @urdf.Density::aluminum_6061(),
  color~ : @step_cad.Rgb = @step_cad.Rgb::gray(),
  x_mm~ : Double = 0.0,
  y_mm~ : Double = 0.0,
  z_mm~ : Double = 0.0,
  rx_deg~ : Double = 0.0,
  ry_deg~ : Double = 0.0,
  rz_deg~ : Double = 0.0,
) -> BodyPart {
  let origin = @urdf.Origin::from_mm_deg(
    x=x_mm,
    y=y_mm,
    z=z_mm,
    rx_deg~,
    ry_deg~,
    rz_deg~,
  )
  let node = transform_scene_node_urdf(
    centered_cylinder_node(diameter_mm, length_mm, name~, color~),
    @urdf.Transform::from_origin(origin),
  )
  let inertial = @urdf.Inertial::from_cylinder_density(
    diameter_mm / 2000.0,
    length_mm / 1000.0,
    density~,
    origin~,
  )
  let collision = @urdf.Collision::new(
    @urdf.Geometry::cylinder_mm(diameter_mm / 2.0, length_mm),
    name=Some(name),
    origin~,
  )

  //
  {
    name,
    node,
    density,
    inertial,
    collisions: [collision],
    part: None,
    part_group: None,
    print_cutters: [],
  }
}

///|
/// Builds a hollow tube body, axis along Z, centered on its own frame.
pub fn BodyPart::tube_mm(
  name : String,
  outer_diam_mm : Double,
  inner_diam_mm : Double,
  length_mm : Double,
  density~ : @urdf.Density = @urdf.Density::aluminum_6061(),
  color~ : @step_cad.Rgb = @step_cad.Rgb::gray(),
  x_mm~ : Double = 0.0,
  y_mm~ : Double = 0.0,
  z_mm~ : Double = 0.0,
  rx_deg~ : Double = 0.0,
  ry_deg~ : Double = 0.0,
  rz_deg~ : Double = 0.0,
) -> BodyPart {
  let origin = @urdf.Origin::from_mm_deg(
    x=x_mm,
    y=y_mm,
    z=z_mm,
    rx_deg~,
    ry_deg~,
    rz_deg~,
  )
  let node = transform_scene_node_urdf(
    centered_tube_node(outer_diam_mm, inner_diam_mm, length_mm, name~, color~),
    @urdf.Transform::from_origin(origin),
  )
  let inertial = @urdf.Inertial::from_tube_density(
    inner_diam_mm / 2000.0,
    outer_diam_mm / 2000.0,
    length_mm / 1000.0,
    density~,
    origin~,
  )
  let collision = @urdf.Collision::new(
    @urdf.Geometry::cylinder_mm(outer_diam_mm / 2.0, length_mm),
    name=Some(name),
    origin~,
  )

  //
  {
    name,
    node,
    density,
    inertial,
    collisions: [collision],
    part: None,
    part_group: None,
    print_cutters: [],
  }
}

///|
/// Builds an extruded-profile body. Its mass comes from the true net profile
/// area; its inertia and collision use the profile's bounding box.
pub fn BodyPart::extruded_profile_mm(
  name : String,
  outer : Array[(Double, Double)],
  height_mm : Double,
  holes~ : Array[Array[(Double, Double)]] = [],
  density~ : @urdf.Density = @urdf.Density::aluminum_6061(),
  color~ : @step_cad.Rgb = @step_cad.Rgb::gray(),
  x_mm~ : Double = 0.0,
  y_mm~ : Double = 0.0,
  z_mm~ : Double = 0.0,
  rx_deg~ : Double = 0.0,
  ry_deg~ : Double = 0.0,
  rz_deg~ : Double = 0.0,
) -> BodyPart {
  let origin = @urdf.Origin::from_mm_deg(
    x=x_mm,
    y=y_mm,
    z=z_mm,
    rx_deg~,
    ry_deg~,
    rz_deg~,
  )
  let node = transform_scene_node_urdf(
    centered_extruded_profile_node(outer, height_mm, holes~, name~, color~),
    @urdf.Transform::from_origin(origin),
  )
  // Net cross-sectional area in square millimeters.
  let mut area_mm2 = @step_cad.polygon_area_2d(outer).abs()
  for hole in holes {
    area_mm2 = area_mm2 - @step_cad.polygon_area_2d(hole).abs()
  }
  let mass = area_mm2 / 1.0e6 * (height_mm / 1000.0) * density.to_kg_per_m3()
  // Bounding-box extents of the profile.
  let mut min_x = outer[0].0
  let mut max_x = outer[0].0
  let mut min_y = outer[0].1
  let mut max_y = outer[0].1
  for pt in outer {
    min_x = if pt.0 < min_x { pt.0 } else { min_x }
    max_x = if pt.0 > max_x { pt.0 } else { max_x }
    min_y = if pt.1 < min_y { pt.1 } else { min_y }
    max_y = if pt.1 > max_y { pt.1 } else { max_y }
  }
  let dx = max_x - min_x
  let dy = max_y - min_y
  let cx = (min_x + max_x) / 2.0
  let cy = (min_y + max_y) / 2.0
  let center_origin = @urdf.Transform::from_origin(origin)
    .compose(
      @urdf.Transform::from_origin(@urdf.Origin::from_mm_deg(x=cx, y=cy)),
    )
    .to_origin()
  let inertial = @urdf.Inertial::from_box(
    dx / 1000.0,
    dy / 1000.0,
    height_mm / 1000.0,
    mass~,
    origin=center_origin,
  )
  let collision = @urdf.Collision::new(
    @urdf.Geometry::box_mm(dx, dy, height_mm),
    name=Some(name),
    origin=center_origin,
  )

  //
  {
    name,
    node,
    density,
    inertial,
    collisions: [collision],
    part: None,
    part_group: None,
    print_cutters: [],
  }
}

///|
/// Builds a body from a `@step_cad.Sketch2D`, extruded on `plane`.
///
/// The sketch supplies the outer and hole loops; the STEP writer normalizes
/// their winding. With `centered=true` the solid straddles the sketch plane.
pub fn BodyPart::extruded_sketch_mm(
  name : String,
  sketch : @step_cad.Sketch2D,
  plane : @step_cad.Plane,
  thickness_mm : Double,
  density~ : @urdf.Density = @urdf.Density::aluminum_6061(),
  color~ : @step_cad.Rgb = @step_cad.Rgb::gray(),
  x_mm~ : Double = 0.0,
  y_mm~ : Double = 0.0,
  z_mm~ : Double = 0.0,
  rx_deg~ : Double = 0.0,
  ry_deg~ : Double = 0.0,
  rz_deg~ : Double = 0.0,
  centered~ : Bool = false,
) -> BodyPart {
  let origin = @urdf.Origin::from_mm_deg(
    x=x_mm,
    y=y_mm,
    z=z_mm,
    rx_deg~,
    ry_deg~,
    rz_deg~,
  )
  let raw_node = sketch
    .extrude_on(plane, thickness_mm, centered~)
    .with_name(name)
    .with_color(color)
  let (lx0, lx1, ly0, ly1, lz0, lz1) = raw_node.bounding_box()
  let node = transform_scene_node_urdf(
    raw_node,
    @urdf.Transform::from_origin(origin),
  )
  let mut area_mm2 = @step_cad.polygon_area_2d(sketch.outer).abs()
  for hole in sketch.holes {
    area_mm2 = area_mm2 - @step_cad.polygon_area_2d(hole).abs()
  }
  let mass = area_mm2 / 1.0e6 * (thickness_mm / 1000.0) * density.to_kg_per_m3()
  let center_origin = @urdf.Transform::from_origin(origin)
    .compose(
      @urdf.Transform::from_origin(
        @urdf.Origin::from_mm_deg(
          x=(lx0 + lx1) / 2.0,
          y=(ly0 + ly1) / 2.0,
          z=(lz0 + lz1) / 2.0,
        ),
      ),
    )
    .to_origin()
  let inertial = @urdf.Inertial::from_box(
    (lx1 - lx0) / 1000.0,
    (ly1 - ly0) / 1000.0,
    (lz1 - lz0) / 1000.0,
    mass~,
    origin=center_origin,
  )
  let collision = @urdf.Collision::new(
    @urdf.Geometry::box_mm(lx1 - lx0, ly1 - ly0, lz1 - lz0),
    name=Some(name),
    origin=center_origin,
  )

  //
  {
    name,
    node,
    density,
    inertial,
    collisions: [collision],
    part: None,
    part_group: None,
    print_cutters: [],
  }
}

///|
/// Replaces a body's URDF/MJCF collision geometry while preserving its exact
/// STEP visual geometry, mass, inertia, and part metadata.
pub fn BodyPart::with_collisions(
  self : BodyPart,
  collisions : Array[@urdf.Collision],
) -> BodyPart {
  { ..self, collisions, }
}

///|
/// Builds a body from a pre-existing scene node and inertia.
pub fn BodyPart::custom(
  name : String,
  node : @step_cad.SceneNode,
  inertial : @urdf.Inertial,
  collisions~ : Array[@urdf.Collision] = [],
  density~ : @urdf.Density = @urdf.Density::aluminum_6061(),
  part~ : PartMeta? = None,
  part_group~ : String? = None,
) -> BodyPart {
  {
    name,
    node,
    density,
    inertial,
    collisions,
    part,
    part_group,
    print_cutters: [],
  }
}

///|
/// Rigidly transforms a body (CAD node, inertia, and collision frames).
pub fn BodyPart::transform_by(
  self : BodyPart,
  urdf_xform : @urdf.Transform,
) -> BodyPart {
  let node = transform_scene_node_urdf(self.node, urdf_xform)
  let inertial = self.inertial.transform_by(urdf_xform)
  let collisions = self.collisions.map(fn(c) {
    let new_origin = urdf_xform
      .compose(@urdf.Transform::from_origin(c.origin))
      .to_origin()
    { ..c, origin: new_origin, }
  })
  let print_cutters = self.print_cutters.map(fn(cutter) {
    transform_scene_node_urdf(cutter, urdf_xform)
  })

  //
  { ..self, node, inertial, collisions, print_cutters, }
}

///|
/// Attaches purchasing/manufacturing metadata to this body.
pub fn BodyPart::with_part(self : BodyPart, part : PartMeta) -> BodyPart {
  { ..self, part: Some(part), }
}

///|
/// Marks this body as one layer of an indivisible library component.
pub fn BodyPart::with_part_group(self : BodyPart, group : String) -> BodyPart {
  { ..self, part_group: Some(group), }
}

///|
/// How an attached child component connects to its parent.
#derive(Debug)
pub(all) enum ConnectionKind {
  MergeRigid
  Fixed
  Revolute(@urdf.JointLimit)
  Continuous(@urdf.JointLimit?)
  Prismatic(@urdf.JointLimit)
}

///|
/// The kinematic parameters of an attachment plus the shared geometric mate
/// pair.
///
/// The pair owns the parent connector name, child connector name, offset, twist,
/// flip, and fit. `JointSpec` keeps only what is kinematic: the joint kind,
/// limits, dynamics, mimic, and transmission reduction.
#derive(Debug)
pub(all) struct JointSpec {
  /// Kinematic kind of the joint (fixed, revolute/continuous/prismatic with limits, or rigid merge).
  kind : ConnectionKind
  /// Shared mate pair: parent/child connector names, offset, twist, flip, and fit.
  pair : @step_common.MatePair
  /// Optional joint dynamics (damping, friction) exported to URDF/MJCF.
  dynamics : @urdf.JointDynamics?
  /// Optional mimic relationship to another joint.
  mimic : @urdf.JointMimic?
  /// Optional transmission reduction ratio between the joint and its actuator.
  transmission_reduction : Double?
}

///|
/// joint_pair builds the pair template used by the `JointSpec` constructors.
/// The parent and child names are filled in when the attachment is created.
fn joint_pair(
  offset_mm : Double,
  angle_deg : Double,
  flip_axis : Bool,
) -> @step_common.MatePair {
  @step_common.MatePair::new(
    parent="",
    child="",
    offset_mm~,
    twist_deg=angle_deg,
    flip_axis~,
  )
}

///|
/// Folds the child's bodies directly into the parent link: no joint is emitted.
pub fn JointSpec::merge_rigid(
  offset_mm~ : Double = 0.0,
  angle_deg~ : Double = 0.0,
  flip_axis~ : Bool = false,
) -> JointSpec {
  {
    kind: MergeRigid,
    pair: joint_pair(offset_mm, angle_deg, flip_axis),
    dynamics: None,
    mimic: None,
    transmission_reduction: None,
  }
}

///|
/// Creates a fixed kinematic joint.
pub fn JointSpec::fixed(
  offset_mm~ : Double = 0.0,
  angle_deg~ : Double = 0.0,
  flip_axis~ : Bool = false,
) -> JointSpec {
  {
    kind: Fixed,
    pair: joint_pair(offset_mm, angle_deg, flip_axis),
    dynamics: None,
    mimic: None,
    transmission_reduction: None,
  }
}

///|
/// Creates a revolute joint with the given limit.
pub fn JointSpec::revolute(
  limit : @urdf.JointLimit,
  offset_mm~ : Double = 0.0,
  angle_deg~ : Double = 0.0,
  flip_axis~ : Bool = false,
  dynamics~ : @urdf.JointDynamics? = None,
  mimic~ : @urdf.JointMimic? = None,
  transmission_reduction~ : Double? = None,
) -> JointSpec {
  {
    kind: Revolute(limit),
    pair: joint_pair(offset_mm, angle_deg, flip_axis),
    dynamics,
    mimic,
    transmission_reduction,
  }
}

///|
/// Creates a revolute joint from degree-based limits, converting each bound to
/// radians for the URDF joint limit.
pub fn JointSpec::revolute_deg(
  lower_deg~ : Double,
  upper_deg~ : Double,
  effort~ : Double,
  velocity~ : Double,
) -> JointSpec {
  let deg_to_rad = @math.PI / 180.0

  //
  JointSpec::revolute(
    @urdf.JointLimit::new(
      effort~,
      velocity~,
      lower=Some(lower_deg * deg_to_rad),
      upper=Some(upper_deg * deg_to_rad),
    ),
  )
}

///|
/// Creates a continuous joint limited only by effort and velocity (no angular
/// bounds).
pub fn JointSpec::continuous_limit(
  effort~ : Double,
  velocity~ : Double,
) -> JointSpec {
  JointSpec::continuous(limit=Some(@urdf.JointLimit::new(effort~, velocity~)))
}

///|
/// Creates a continuous joint with an optional limit.
pub fn JointSpec::continuous(
  limit~ : @urdf.JointLimit? = None,
  offset_mm~ : Double = 0.0,
  angle_deg~ : Double = 0.0,
  flip_axis~ : Bool = false,
  dynamics~ : @urdf.JointDynamics? = None,
  mimic~ : @urdf.JointMimic? = None,
  transmission_reduction~ : Double? = None,
) -> JointSpec {
  {
    kind: Continuous(limit),
    pair: joint_pair(offset_mm, angle_deg, flip_axis),
    dynamics,
    mimic,
    transmission_reduction,
  }
}

///|
/// Creates a prismatic joint with the given limit.
pub fn JointSpec::prismatic(
  limit : @urdf.JointLimit,
  offset_mm~ : Double = 0.0,
  angle_deg~ : Double = 0.0,
  flip_axis~ : Bool = false,
  dynamics~ : @urdf.JointDynamics? = None,
  mimic~ : @urdf.JointMimic? = None,
  transmission_reduction~ : Double? = None,
) -> JointSpec {
  {
    kind: Prismatic(limit),
    pair: joint_pair(offset_mm, angle_deg, flip_axis),
    dynamics,
    mimic,
    transmission_reduction,
  }
}

///|
/// A child component snapped onto one of its parent's mates.
pub(all) struct Attachment {
  /// Name of the joint emitted for this attachment (or the merged pair's tag).
  joint_name : String
  /// The attached child component.
  child : Component
  /// The resolved relationship: parent/child connector names, offset, twist,
  /// flip, and fit all live in the shared pair inside `spec`.
  spec : JointSpec
  /// False for children that belong to the parent as a purchased/assembled
  /// item (e.g. a motor rotor), so the BOM does not count them separately.
  bom_external : Bool
  /// Optional first-class exploded-view separation for this attachment.
  explode : ExplodeSpec?
}

///|
/// A reusable, parameterized CAD + robotics building block.
///
/// Bodies provide B-Rep geometry and mass properties; mates are named frames
/// other components snap onto; attachments hold the child `Component` tree.
pub(all) struct Component {
  /// Component name; also used as the root link name unless `robot_name` overrides it.
  name : String
  /// Free-form human description of the component.
  description : String
  /// User-set key/value parameters (e.g. `print_in_place_gearset`), read by exporters and builders.
  parameters : Map[String, String]
  /// Solid bodies making up this component's geometry.
  bodies : Array[BodyPart]
  /// Named mate connectors other components can attach to, keyed by connector name.
  mates : Map[String, @step_common.MateConnector]
  /// Child components attached to this component, in declaration order.
  attachments : Array[Attachment]
  /// Optional name for the exported robot/design when the root link name
  /// differs from the assembly name (e.g. `base_link` inside a Galileo robot).
  robot_name : String?
  /// Purchasing/manufacturing metadata when the whole component is one part.
  part : PartMeta?
  /// Typed electrical/mechanical/fluid/sensor interfaces.
  ports : Array[Port]
  /// Fastener schedule entries for this component.
  fasteners : Array[Fastener]
  /// Explicit fit records (nominal and allowed range).
  fits : Array[Fit]
  /// Declared tolerance stack-up chain over `fits`, when one is declared; see
  /// `Component::with_stack_chain` and `Component::stack_up`.
  stack_chain : StackChain?
  /// Electrical ratings when this component is an actuator.
  actuator : ActuatorSpec?
  /// Measuring characteristics when this component is a sensor.
  sensor : SensorSpec?
  /// PCB envelope metadata when this component is a circuit board.
  pcb : PcbSpec?
  /// Point-to-point cable runs belonging to this component.
  wiring : Array[WireRun]
  /// Joint-to-actuator control bindings declared on this component.
  control : Array[ControlBinding]
  /// Routed cable bundles belonging to this component.
  cables : Array[CableRoute]
  /// Closed-chain constraints whose anchors are declared on this root
  /// component (millimeters, converted to meters for URDF/MJCF).
  loops : Array[@urdf.LoopConstraint]
  /// Optional RL observation/action/reward contract exported as `rl_task.json`.
  rl_task : RlTaskSpec?
  /// Opt-in structural FEA load cases for this component's printed parts.
  fea_load_cases : Array[FeaLoadCase]
  /// Named poses for static analysis and control-constant generation. Empty
  /// means "use the zero pose"; see `Component::analysis_poses`.
  analysis_poses : Array[(String, Map[String, Double])]
  /// Declared kinematic or procedural motion clips for this component, keyed by
  /// canonical name in insertion order, exported as `motions.json` and as MJCF
  /// keyframes in URDF bundles.
  motions : Map[String, @step_common.MotionClip]
}

///|
/// Creates an empty component with a default `"origin"` mate.
pub fn Component::new(name : String, description~ : String = "") -> Component {
  let mates : Map[String, @step_common.MateConnector] = Map([])
  mates.set("origin", @step_common.MateConnector::new("origin"))

  //
  {
    name,
    description,
    parameters: Map([]),
    bodies: [],
    mates,
    attachments: [],
    robot_name: None,
    part: None,
    ports: [],
    fasteners: [],
    fits: [],
    stack_chain: None,
    actuator: None,
    sensor: None,
    pcb: None,
    wiring: [],
    control: [],
    cables: [],
    loops: [],
    rl_task: None,
    fea_load_cases: [],
    analysis_poses: [],
    motions: Map([]),
  }
}

///|
/// Declares a closed-chain constraint between two links.
///
/// Anchors are millimeters in each link's local frame and are converted to
/// meters for the URDF/MJCF robot. Declare loop constraints on the root
/// component; `to_robot()` carries them into the robot.
pub fn Component::add_loop_constraint(
  self : Component,
  name~ : String,
  body1~ : String,
  anchor1~ : (Double, Double, Double),
  body2~ : String,
  anchor2~ : (Double, Double, Double),
) -> Component {
  let constraint = @urdf.LoopConstraint::connect(
    name~,
    body1~,
    anchor1=(anchor1.0 / 1000.0, anchor1.1 / 1000.0, anchor1.2 / 1000.0),
    body2~,
    anchor2=(anchor2.0 / 1000.0, anchor2.1 / 1000.0, anchor2.2 / 1000.0),
  )
  let loops = self.loops.copy()
  loops.push(constraint)

  //
  { ..self, loops, }
}

///|
/// Returns the name used for the exported robot and design: the explicit robot
/// name when set, otherwise the root component name.
pub fn Component::display_name(self : Component) -> String {
  self.robot_name.unwrap_or(self.name)
}

///|
/// Sets the exported robot/design name independently of the root link name.
pub fn Component::with_robot_name(self : Component, name : String) -> Component {
  { ..self, robot_name: Some(name), }
}

///|
/// Replaces the component's own collision primitives with one exact rolling
/// cylinder (axis local Z, oriented by the millimeter/degree pose). Use for
/// wheels and tires so simulators get a true cylinder instead of a bounding
/// box; attached child bodies keep their own collisions.
pub fn Component::with_collision_cylinder_mm(
  self : Component,
  radius_mm~ : Double,
  length_mm~ : Double,
  x_mm~ : Double = 0.0,
  y_mm~ : Double = 0.0,
  z_mm~ : Double = 0.0,
  rx_deg~ : Double = 0.0,
  ry_deg~ : Double = 0.0,
  rz_deg~ : Double = 0.0,
) -> Component {
  let origin = @urdf.Origin::from_mm_deg(
    x=x_mm,
    y=y_mm,
    z=z_mm,
    rx_deg~,
    ry_deg~,
    rz_deg~,
  )
  let collision = @urdf.Collision::new(
    @urdf.Geometry::cylinder_mm(radius_mm, length_mm),
    name=Some(self.name + "_cylinder"),
    origin~,
  )
  let bodies : Array[BodyPart] = []
  for i in 0..<self.bodies.length() {
    let body = self.bodies[i]
    if i == 0 {
      bodies.push({ ..body, collisions: [collision], })
    } else {
      bodies.push({ ..body, collisions: [], })
    }
  }

  //
  { ..self, bodies, }
}

///|
/// Replaces the component description.
pub fn Component::with_description(
  self : Component,
  description : String,
) -> Component {
  { ..self, description, }
}

///|
/// Records a design parameter for documentation and STEP headers.
pub fn Component::with_param(
  self : Component,
  key : String,
  value : String,
) -> Component {
  self.parameters.set(key, value)

  //
  self
}

///|
/// Appends a body to this component.
pub fn Component::add_body(self : Component, body : BodyPart) -> Component {
  self.bodies.push(body)

  //
  self
}

///|
/// Appends several bodies to this component.
pub fn Component::add_bodies(
  self : Component,
  bodies : Array[BodyPart],
) -> Component {
  for body in bodies {
    self.bodies.push(body)
  }

  //
  self
}

///|
/// Registers a mate connector on this component.
pub fn Component::add_mate(
  self : Component,
  mate : @step_common.MateConnector,
) -> Component {
  self.mates.set(mate.name, mate)

  //
  self
}

///|
/// Registers a mate from millimeter/degree inputs.
pub fn Component::add_mate_mm_deg(
  self : Component,
  name : String,
  x~ : Double = 0.0,
  y~ : Double = 0.0,
  z~ : Double = 0.0,
  rx_deg~ : Double = 0.0,
  ry_deg~ : Double = 0.0,
  rz_deg~ : Double = 0.0,
  axis~ : (Double, Double, Double) = (0.0, 0.0, 1.0),
) -> Component {
  self.add_mate(
    @step_common.MateConnector::from_mm_deg(
      name,
      x~,
      y~,
      z~,
      rx_deg~,
      ry_deg~,
      rz_deg~,
      axis~,
    ),
  )
}

///|
/// Looks up a mate connector by name.
pub fn Component::get_mate(
  self : Component,
  name : String,
) -> @step_common.MateConnector? {
  self.mates.get(name)
}

///|
/// Attaches a child component onto a parent mate.
pub fn Component::attach(
  self : Component,
  joint_name : String,
  parent_mate~ : String,
  child : Component,
  child_mate~ : String = "origin",
  spec~ : JointSpec = JointSpec::fixed(),
  bom_external~ : Bool = true,
  explode~ : ExplodeSpec? = None,
) -> Component {
  let pair = @step_common.MatePair::new(
    parent=parent_mate,
    child=child_mate,
    offset_mm=spec.pair.offset_mm,
    twist_deg=spec.pair.twist_deg,
    flip_axis=spec.pair.flip_axis,
    fit=spec.pair.fit,
    description=spec.pair.description,
  )
  let spec = { ..spec, pair, }
  self.attachments.push({ joint_name, child, spec, bom_external, explode, })

  //
  self
}

///|
/// Attaches a child to a named component anywhere in this component's tree.
///
/// The tree's attachment arrays are shared, so this lets an assembly builder
/// reach a nested link (for example a motor's rotor) without rebuilding the
/// intermediate components.
pub fn Component::attach_to(
  self : Component,
  target_name : String,
  joint_name : String,
  parent_mate~ : String,
  child : Component,
  child_mate~ : String = "origin",
  spec~ : JointSpec = JointSpec::fixed(),
  bom_external~ : Bool = true,
  explode~ : ExplodeSpec? = None,
) -> Component {
  if self.name == target_name {
    return self.attach(
      joint_name,
      parent_mate~,
      child,
      child_mate~,
      spec~,
      bom_external~,
      explode~,
    )
  }
  for i in 0..<self.attachments.length() {
    let att = self.attachments[i]
    let updated = att.child.attach_to(
      target_name,
      joint_name,
      parent_mate~,
      child,
      child_mate~,
      spec~,
      bom_external~,
      explode~,
    )
    self.attachments[i] = { ..att, child: updated, }
  }

  //
  self
}

///|
/// Recursively sums the mass of every body in the component tree.
pub fn Component::total_mass_kg(self : Component) -> Double {
  let mut mass = 0.0
  for body in self.bodies {
    mass = mass + body.inertial.mass
  }
  for att in self.attachments {
    mass = mass + att.child.total_mass_kg()
  }

  //
  mass
}

///|
/// Attaches an opt-in structural FEA load case to this component. Returns a new
/// component; the caller's arrays are never mutated.
pub fn Component::add_fea_load_case(
  self : Component,
  load_case : FeaLoadCase,
) -> Component {
  let cases = self.fea_load_cases.copy()
  cases.push(load_case)

  //
  { ..self, fea_load_cases: cases, }
}

///|
/// Collects this component's load cases and every descendant's, depth-first.
pub fn Component::fea_load_cases(self : Component) -> Array[FeaLoadCase] {
  let cases : Array[FeaLoadCase] = []
  for load_case in self.fea_load_cases {
    cases.push(load_case)
  }
  for att in self.attachments {
    for load_case in att.child.fea_load_cases() {
      cases.push(load_case)
    }
  }

  //
  cases
}

///|
/// Declares the named poses used for statics and control-constant generation.
/// Each pose is joint positions in radians keyed by joint name, evaluated with
/// the same FK used by `--analyze`. Overrides the default single zero pose.
pub fn Component::with_analysis_poses(
  self : Component,
  poses : Array[(String, Map[String, Double])],
) -> Component {
  { ..self, analysis_poses: poses, }
}

///|
/// The poses used for statics and control constants: the poses declared with
/// `with_analysis_poses`, or a single zero pose named `"default"` when none
/// were declared.
pub fn Component::analysis_poses(
  self : Component,
) -> Array[(String, Map[String, Double])] {
  if self.analysis_poses.length() == 0 {
    [("default", Map([]))]
  } else {
    self.analysis_poses
  }
}

///|
/// Builds an extruded arc-profile body. Its mass comes from the exact analytic
/// profile volume; its inertia and collision use the profile's bounding box.
pub fn BodyPart::extruded_arc_profile_mm(
  name : String,
  profile : @step_cad.ExtrudedArcProfile,
  density~ : @urdf.Density = @urdf.Density::aluminum_6061(),
  color~ : @step_cad.Rgb = @step_cad.Rgb::gray(),
  x_mm~ : Double = 0.0,
  y_mm~ : Double = 0.0,
  z_mm~ : Double = 0.0,
  rx_deg~ : Double = 0.0,
  ry_deg~ : Double = 0.0,
  rz_deg~ : Double = 0.0,
) -> BodyPart {
  let origin = @urdf.Origin::from_mm_deg(
    x=x_mm,
    y=y_mm,
    z=z_mm,
    rx_deg~,
    ry_deg~,
    rz_deg~,
  )
  let centered = centered_extruded_arc_profile_node(profile, name~, color~)
  let node = transform_scene_node_urdf(
    centered,
    @urdf.Transform::from_origin(origin),
  )
  let mass = profile.volume() / 1.0e9 * density.to_kg_per_m3()
  let (lx0, lx1, ly0, ly1, lz0, lz1) = centered.bounding_box()
  let center_origin = @urdf.Transform::from_origin(origin)
    .compose(
      @urdf.Transform::from_origin(
        @urdf.Origin::from_mm_deg(
          x=(lx0 + lx1) / 2.0,
          y=(ly0 + ly1) / 2.0,
          z=(lz0 + lz1) / 2.0,
        ),
      ),
    )
    .to_origin()
  let inertial = @urdf.Inertial::from_box(
    (lx1 - lx0) / 1000.0,
    (ly1 - ly0) / 1000.0,
    (lz1 - lz0) / 1000.0,
    mass~,
    origin=center_origin,
  )
  let collision = @urdf.Collision::new(
    @urdf.Geometry::box_mm(lx1 - lx0, ly1 - ly0, lz1 - lz0),
    name=Some(name),
    origin=center_origin,
  )

  //
  {
    name,
    node,
    density,
    inertial,
    collisions: [collision],
    part: None,
    part_group: None,
    print_cutters: [],
  }
}

///|
/// Builds a centered, purely analytic rounded-rectangle plate body: rounded
/// corners, circular holes, bolt circles, and the central bore all compile to
/// exact `CYLINDRICAL_SURFACE` + `CIRCLE` B-Rep entities with zero booleans.
pub fn BodyPart::rect_plate_mm(
  name : String,
  width_mm~ : Double,
  height_mm~ : Double,
  thickness_mm~ : Double,
  corner_radius_mm~ : Double = 0.0,
  bore_diam_mm~ : Double = 0.0,
  holes~ : Array[(Double, Double, Double)] = [],
  bolt_circles~ : Array[(Int32, Double, Double)] = [],
  density~ : @urdf.Density = @urdf.Density::aluminum_6061(),
  color~ : @step_cad.Rgb = @step_cad.Rgb::gray(),
  x_mm~ : Double = 0.0,
  y_mm~ : Double = 0.0,
  z_mm~ : Double = 0.0,
  rx_deg~ : Double = 0.0,
  ry_deg~ : Double = 0.0,
  rz_deg~ : Double = 0.0,
) -> BodyPart {
  let hole_loops : Array[Array[@step_cad.ProfileSegment]] = []
  for h in holes {
    let (cx, cy, diam) = h
    if diam > 0.0 {
      hole_loops.push(@step_cad.arc_circle_loop(cx, cy, diam))
    }
  }
  for group in bolt_circles {
    let (count, bcd, diam) = group
    for
      arc_hole in @step_cad.PointPattern2D::ring(count, diam_mm=bcd).to_arc_holes(
        diam,
      ) {
      hole_loops.push(arc_hole)
    }
  }
  let profile = @step_cad.ExtrudedArcProfile::new(
    @step_cad.arc_rounded_rect_loop(width_mm, height_mm, corner_radius_mm~),
    thickness_mm,
    round_bore?=if bore_diam_mm > 0.0 {
      Some(((0.0, 0.0), bore_diam_mm))
    } else {
      None
    },
    holes=hole_loops,
  )
  BodyPart::extruded_arc_profile_mm(
    name,
    profile,
    density~,
    color~,
    x_mm~,
    y_mm~,
    z_mm~,
    rx_deg~,
    ry_deg~,
    rz_deg~,
  )
}

///|
/// Builds a centered, purely analytic round plate body: the outer wall, the
/// central bore, and every hole or bolt circle compile to exact
/// `CYLINDRICAL_SURFACE` + `CIRCLE` B-Rep entities with zero booleans.
pub fn BodyPart::round_plate_mm(
  name : String,
  outer_diam_mm~ : Double,
  thickness_mm~ : Double,
  bore_diam_mm~ : Double = 0.0,
  holes~ : Array[(Double, Double, Double)] = [],
  bolt_circles~ : Array[(Int32, Double, Double)] = [],
  density~ : @urdf.Density = @urdf.Density::aluminum_6061(),
  color~ : @step_cad.Rgb = @step_cad.Rgb::gray(),
  x_mm~ : Double = 0.0,
  y_mm~ : Double = 0.0,
  z_mm~ : Double = 0.0,
  rx_deg~ : Double = 0.0,
  ry_deg~ : Double = 0.0,
  rz_deg~ : Double = 0.0,
) -> BodyPart {
  let hole_loops : Array[Array[@step_cad.ProfileSegment]] = []
  for h in holes {
    let (cx, cy, diam) = h
    if diam > 0.0 {
      hole_loops.push(@step_cad.arc_circle_loop(cx, cy, diam))
    }
  }
  for group in bolt_circles {
    let (count, bcd, diam) = group
    for
      arc_hole in @step_cad.PointPattern2D::ring(count, diam_mm=bcd).to_arc_holes(
        diam,
      ) {
      hole_loops.push(arc_hole)
    }
  }
  let profile = @step_cad.ExtrudedArcProfile::new(
    @step_cad.arc_circle_loop(0.0, 0.0, outer_diam_mm),
    thickness_mm,
    round_bore?=if bore_diam_mm > 0.0 {
      Some(((0.0, 0.0), bore_diam_mm))
    } else {
      None
    },
    holes=hole_loops,
  )
  BodyPart::extruded_arc_profile_mm(
    name,
    profile,
    density~,
    color~,
    x_mm~,
    y_mm~,
    z_mm~,
    rx_deg~,
    ry_deg~,
    rz_deg~,
  )
}
