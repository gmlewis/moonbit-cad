///|
/// 14-krc-actuator
///
/// Exact reproduction of the open-source KRC Actuator: a compact outrunner
/// with an integrated 10:1 cycloidal reducer, a 14-bit MT6816 magnetic encoder,
/// and a FOC driver board (KRC_FOC_v2_6).
///
/// The upstream MIT-licensed STEP assembly at
/// <https://github.com/KoshiroRobot/KRC-Actuator> is the source of truth. The
/// bespoke parts are modeled parametrically in MoonBit, including the
/// 10-segment eccentric shaft (real CSG, exported through the OCCT evaluation
/// path), both nine-lobe cycloidal disks, the two-piece printed output hub, and
/// the two-piece cover (dish and fan retaining plate), and the two-piece ring
/// housing with its parametric 6810 bearings. The custom motor core and 40 mm
/// fan remain vendored as exact B-Reps under `components/vendor/krc-*.step`. The controller is one
/// purchased component: its board uses the exact upstream outline and the
/// visible connectors and packages are simplified envelopes at their measured
/// positions.
///
/// `--explode` writes an exploded, color-coded view anchored on the bottom
/// cover. Every layer lifts upward in assembly order: the fan and its
/// retaining plate out of the cover pocket, the side-mounted controller out
/// through the housing opening, and the motor, ring housing, cycloidal stage
/// and output hub above them.

///|
/// Root of the vendored exact part STEPs.
const VENDOR_DIR : String = "components/vendor/"

///|
/// The rotor spins about the actuator Z axis at the mid-height of its bearing
/// stack (z = 69.5..94.5 mm in the upstream assembly).
const ROTOR_AXIS_Z : Double = 82.0

///|
/// The output hub rotates about the same Z axis; mid-height of its output
/// bearing journal.
const OUTPUT_AXIS_Z : Double = 78.0

///|
/// Cycloidal disk 1 rotates about its eccentric bore axis, measured from the
/// upstream geometry (11.52 mm bore; full-precision world center).
const DISK1_AXIS_X : Double = -2.3757070349709926

///|
const DISK1_AXIS_Y : Double = -0.34061133860967274

///|
const DISK1_AXIS_Z : Double = 79.0

///|
/// Cycloidal disk 2 is the opposite eccentric, 180 degrees phased.
const DISK2_AXIS_X : Double = 2.3757070349710236

///|
const DISK2_AXIS_Y : Double = 0.3406113386096776

///|
const DISK2_AXIS_Z : Double = 85.0

///|
/// The two M3x30 rotor screws pass through the eccentric shaft; their exact
/// measured centers come from the upstream shaft's r = 1.65 mm passages.
const SHAFT_SCREW_X : Double = 0.527608399669

///|
const SHAFT_SCREW_Y : Double = -3.679980214160

///|
/// Ten ring pins mesh with nine-lobe disks. With the ring fixed and the output
/// taken from the disk carrier, the stage reduction is
/// `N / (N - L) = 10 / (10 - 9) = 10:1`.
const CYCLOIDAL_RATIO : Double = 10.0

///|
/// Disk-relative spin for the cycloidal stage: the disk's absolute spin is
/// `-omega / 10`, so about its eccentric axis (which orbits at `omega`) the
/// relative rate is `-1.1 omega`.
const DISK_MIMIC : Double = -1.1

///|
/// The output carrier turns at the disk's absolute spin, `-omega / 10`.
const OUTPUT_MIMIC : Double = -0.1

///|
/// Reads a vendored STEP part.
async fn vendor_step(file : String) -> String {
  let path = VENDOR_DIR + file + ".step"
  let data = @fs.read_file(path) catch {
    _ =>
      @common.report_failure(
        @common.json_errors_flag(),
        @common.EXIT_FAILURE,
        "input_read_failed",
        ["cannot read " + path],
      )
  }

  //
  data.text() catch {
    _ =>
      @common.report_failure(
        @common.json_errors_flag(),
        @common.EXIT_FAILURE,
        "input_read_failed",
        ["cannot decode " + path + " as text"],
      )
  }
}

///|
/// Exact B-Rep volumes of the vendored parts (mm³), measured from the upstream
/// STEP assembly. They replace the conservative bounding-box mass that the
/// generic imported-body helper would otherwise assign.
fn vendor_volume_mm3(file : String) -> Double {
  match file {
    "krc-custom-motor" => 80871.519
    "krc-fan" => 9792.4137
    _ => 0.0
  }
}

///|
/// Builds one exact imported body from a vendored STEP.
fn krc_body(
  name : String,
  file : String,
  text : String,
  description : String,
  material : String,
  density : @urdf.Density,
  color : @step_cad.Rgb,
  part_number : String,
  process~ : String = "CNC machined",
  supplier~ : String = "KRC Robot",
  supplier_url~ : String = "https://github.com/KoshiroRobot/KRC-Actuator",
  unit_cost_usd~ : Double = 0.0,
  bom_quantity~ : Int32 = 1,
  volume_mm3~ : Double = 0.0,
  x_mm~ : Double = 0.0,
  y_mm~ : Double = 0.0,
  z_mm~ : Double = 0.0,
  rz_deg~ : Double = 0.0,
) -> @cad.BodyPart {
  let part = @cad.PartMeta::new(
    part_number,
    description~,
    supplier~,
    supplier_url~,
    material~,
    process~,
    unit_cost_usd~,
    bom_quantity~,
  )
  let body = @cad.BodyPart::imported_step(
    name,
    text,
    source=VENDOR_DIR + file + ".step",
    density~,
    color~,
    part=Some(part),
    x_mm~,
    y_mm~,
    z_mm~,
    rz_deg~,
  )
  // The imported-body helper derives mass and inertia from the bounding box,
  // which overstates hollow machined parts several-fold. When the exact B-Rep
  // volume is known, keep the box inertia but scale its mass to the measured
  // volume so the robot analysis and control constants stay physical.
  let measured_volume = if volume_mm3 > 0.0 {
    volume_mm3
  } else {
    vendor_volume_mm3(file)
  }
  if measured_volume > 0.0 {
    let (x0, x1, y0, y1, z0, z1) = body.node.bounding_box()
    let sx = x1 - x0
    let sy = y1 - y0
    let sz = z1 - z0
    if sx > 1.0e-3 && sy > 1.0e-3 && sz > 1.0e-3 {
      let box_mm3 = sx * sy * sz
      let virtual_density = density.to_kg_per_m3() * (measured_volume / box_mm3)
      let origin = @urdf.Origin::from_mm_deg(
        x=(x0 + x1) / 2.0,
        y=(y0 + y1) / 2.0,
        z=(z0 + z1) / 2.0,
      )
      let inertial = @urdf.Inertial::from_box_density(
        sx / 1000.0,
        sy / 1000.0,
        sz / 1000.0,
        density=@urdf.Density::kg_per_m3(virtual_density),
        origin~,
      )
      return { ..body, inertial, }
    }
  }

  //
  body
}

///|
/// A purchased cylindrical hardware body (pin) at a measured center.
fn hardware_cylinder_body(
  name : String,
  diameter_mm : Double,
  length_mm : Double,
  x : Double,
  y : Double,
  z_center : Double,
  density : @urdf.Density,
  color : @step_cad.Rgb,
  part : @cad.PartMeta,
) -> @cad.BodyPart {
  {
    ..@cad.BodyPart::cylinder_mm(
      name,
      diameter_mm,
      length_mm,
      density~,
      color~,
      x_mm=x,
      y_mm=y,
      z_mm=z_center,
    ),
    part: Some(part),
  }
}

///|
/// A purchased cylindrical bushing body at a measured center.
fn hardware_tube_body(
  name : String,
  outer_diam_mm : Double,
  inner_diam_mm : Double,
  length_mm : Double,
  x : Double,
  y : Double,
  z_center : Double,
  density : @urdf.Density,
  color : @step_cad.Rgb,
  part : @cad.PartMeta,
) -> @cad.BodyPart {
  {
    ..@cad.BodyPart::tube_mm(
      name,
      outer_diam_mm,
      inner_diam_mm,
      length_mm,
      density~,
      color~,
      x_mm=x,
      y_mm=y,
      z_mm=z_center,
    ),
    part: Some(part),
  }
}

///|
/// The 17 x 23 x 4 mm bearing used throughout the actuator, modeled as a
/// revolved ring: inner radius 8.5, outer radius 11.5, width 4, and 0.2 mm
/// rounds on all four circular edges (matching the source's four tori).
fn bearing_ring_body(
  name : String,
  x : Double,
  y : Double,
  z_bottom : Double,
  density : @urdf.Density,
  color : @step_cad.Rgb,
  part : @cad.PartMeta,
) -> @cad.BodyPart {
  let profile = @step_cad.RevolvedProfile::new([
    @step_cad.RevLine((8.5, 0.2), (8.5, 3.8)),
    @step_cad.RevArc((8.5, 3.8), (8.7, 4.0), (8.7, 3.8)),
    @step_cad.RevLine((8.7, 4.0), (11.3, 4.0)),
    @step_cad.RevArc((11.3, 4.0), (11.5, 3.8), (11.3, 3.8)),
    @step_cad.RevLine((11.5, 3.8), (11.5, 0.2)),
    @step_cad.RevArc((11.5, 0.2), (11.3, 0.0), (11.3, 0.2)),
    @step_cad.RevLine((11.3, 0.0), (8.7, 0.0)),
    @step_cad.RevArc((8.7, 0.0), (8.5, 0.2), (8.7, 0.2)),
  ])
  let node = profile
    .as_shape()
    .with_name(name)
    .with_color(color)
    .translate(x~, y~, z=z_bottom)
  let origin = @urdf.Origin::from_mm_deg(x~, y~, z=z_bottom + 2.0)
  let mass = 751.8248e-9 * density.to_kg_per_m3()
  let inertial = @urdf.Inertial::from_tube(
    0.0085,
    0.0115,
    0.004,
    mass~,
    origin~,
  )
  let collision = @urdf.Collision::new(
    @urdf.Geometry::cylinder_mm(11.5, 4.0),
    name=Some(name),
    origin~,
  )

  //
  @cad.BodyPart::custom(
    name,
    node,
    inertial,
    collisions=[collision],
    density~,
    part=Some(part),
  )
}

///|
/// Places one parametric ISO 4762 socket-head cap screw at a measured
/// head-seat plane. The component's head is on +Z and its shank on -Z, so
/// `head_up = false` flips it for screws installed from below. The body defers
/// its BOM quantity to the matching fastener-schedule entry.
fn parametric_m3_screw_body(
  name : String,
  length_mm : Double,
  x : Double,
  y : Double,
  seat_z : Double,
  head_up : Bool,
  color : @step_cad.Rgb,
  part_override~ : @cad.PartMeta? = None,
) -> @cad.BodyPart {
  let comp = @components.iso_shcs_screw(name~, length_mm~)
  if comp.bodies.length() != 1 {
    abort(
      "error: ISO 4762 screw component produced " +
      comp.bodies.length().to_string() +
      " bodies",
    )
  }
  let body = comp.bodies[0]
  let origin = @urdf.Origin::from_mm_deg(
    x~,
    y~,
    z=seat_z,
    rx_deg=if head_up { 0.0 } else { 180.0 },
  )
  let placed = body.transform_by(@urdf.Transform::from_origin(origin))
  let part = match part_override {
    Some(meta) => meta
    None =>
      match placed.part {
        Some(meta) => meta
        None =>
          @cad.PartMeta::new(
            "ISO4762-M3x\{length_mm}",
            description="ISO 4762 socket head cap screw M3 x \{length_mm} mm",
            material="steel",
            process="purchased",
            unit_cost_usd=0.35,
          )
      }
  }

  //
  {
    ..placed,
    name,
    node: placed.node.with_name(name).with_color(color),
    part: Some(part.with_bom_quantity(0)),
  }
}

///|
/// The measured outline of the upstream brass heat-set insert: a 2.0 mm
/// outer radius with fifteen knurl flutes, each an 11-degree mouth whose two
/// flats meet at a 90-degree V on a 1.8 mm vertex radius. The 13.0472-degree
/// outer arcs reproduce the source's analytic cylindrical faces.
fn knurled_insert_outline(
  outer_radius : Double,
  vertex_radius : Double,
  flutes : Int32,
  arc_deg : Double,
) -> Array[@step_cad.ProfileSegment] {
  let point = fn(deg : Double, radius : Double) {
    let a = deg * @math.PI / 180.0
    (radius * @math.cos(a), radius * @math.sin(a))
  }
  let pitch_deg = 360.0 / flutes.to_double()
  let segs : Array[@step_cad.ProfileSegment] = []
  for i in 0..<flutes {
    let a0 = pitch_deg * i.to_double()
    let a1 = a0 + arc_deg
    let a2 = a0 + pitch_deg
    let am = (a1 + a2) / 2.0
    segs.push(
      @step_cad.ProfileSegment::SegmentArc(
        point(a0, outer_radius),
        point(a1, outer_radius),
        (0.0, 0.0),
      ),
    )
    segs.push(
      @step_cad.ProfileSegment::SegmentLine(
        point(a1, outer_radius),
        point(am, vertex_radius),
      ),
    )
    segs.push(
      @step_cad.ProfileSegment::SegmentLine(
        point(am, vertex_radius),
        point(a2, outer_radius),
      ),
    )
  }

  //
  segs
}

///|
/// A 4 mm OD x 3.1 mm bore x 3 mm long knurled brass heat-set insert, the
/// exact measured upstream part (13.3121 mm^3).
fn insert_m3_body(
  name : String,
  x : Double,
  y : Double,
  z_bottom : Double,
  density : @urdf.Density,
  color : @step_cad.Rgb,
  part : @cad.PartMeta,
) -> @cad.BodyPart {
  let shape = @step_cad.ExtrudedArcProfile::new(
      knurled_insert_outline(2.0, 1.8, 15, 13.0472),
      3.0,
      round_bore=((0.0, 0.0), 3.1),
    )
    .as_shape()
    .with_name(name)
    .with_color(color)
    .translate(x~, y~, z=z_bottom)
  let origin = @urdf.Origin::from_mm_deg(x~, y~, z=z_bottom + 1.5)
  let mass = 13.3121 * 1.0e-9 * density.to_kg_per_m3()
  let inertial = @urdf.Inertial::from_tube(
    0.00155,
    0.002,
    0.003,
    mass~,
    origin~,
  )
  let collision = @urdf.Collision::new(
    @urdf.Geometry::cylinder_mm(2.0, 3.0),
    name=Some(name),
    origin~,
  )

  //
  @cad.BodyPart::custom(
    name,
    shape,
    inertial,
    collisions=[collision],
    density~,
    part=Some(part),
  )
}

///|
/// One cylindrical segment of the eccentric shaft, axis +Z from `z0` to `z1`.
fn shaft_cylinder(
  name : String,
  diameter : Double,
  z0 : Double,
  z1 : Double,
  cx : Double,
  cy : Double,
) -> @step_cad.SceneNode {
  @step_cad.Cylinder::new(diameter, z1 - z0)
  .with_name(name)
  .translate(x=cx, y=cy, z=z0)
}

///|
/// The exact KRC eccentric shaft: ten abutted cylindrical segments (lower
/// journal, thrust flange, two 180-degree-phased eccentric bearing journals,
/// upper collar and journal), minus the two r = 1.65 mm M3 passages and their
/// r = 3 mm top counterbores. Segment z levels and journal centers are the
/// measured upstream values; the part is real CSG, so the exported solid is
/// produced by the OCCT evaluation pass.
fn eccentric_shaft_node() -> @step_cad.SceneNode {
  let outer = @step_cad.union_all(
    [
      shaft_cylinder("shaft_seg_1", 16.96, 63.5, 73.5, 0.0, 0.0),
      shaft_cylinder("shaft_seg_2", 19.0, 73.5, 75.0, 0.0, 0.0),
      shaft_cylinder(
        "shaft_seg_3",
        19.0,
        75.0,
        76.5,
        DISK1_AXIS_X,
        DISK1_AXIS_Y,
      ),
      shaft_cylinder(
        "shaft_seg_4",
        16.96,
        76.5,
        80.5,
        DISK1_AXIS_X,
        DISK1_AXIS_Y,
      ),
      shaft_cylinder(
        "shaft_seg_5",
        19.0,
        80.5,
        82.0,
        DISK1_AXIS_X,
        DISK1_AXIS_Y,
      ),
      shaft_cylinder(
        "shaft_seg_6",
        19.0,
        82.0,
        83.5,
        DISK2_AXIS_X,
        DISK2_AXIS_Y,
      ),
      shaft_cylinder(
        "shaft_seg_7",
        16.96,
        83.5,
        87.5,
        DISK2_AXIS_X,
        DISK2_AXIS_Y,
      ),
      shaft_cylinder(
        "shaft_seg_8",
        19.0,
        87.5,
        89.0,
        DISK2_AXIS_X,
        DISK2_AXIS_Y,
      ),
      shaft_cylinder("shaft_seg_9", 19.0, 89.0, 90.5, 0.0, 0.0),
      shaft_cylinder("shaft_seg_10", 16.96, 90.5, 94.5, 0.0, 0.0),
    ],
    name="eccentric_shaft",
  )

  //
  @step_cad.difference(
    outer,
    [
      shaft_cylinder(
        "shaft_hole_1",
        3.3,
        63.5,
        90.5,
        SHAFT_SCREW_X,
        SHAFT_SCREW_Y,
      ),
      shaft_cylinder(
        "shaft_cbore_1",
        6.0,
        90.5,
        94.5,
        SHAFT_SCREW_X,
        SHAFT_SCREW_Y,
      ),
      shaft_cylinder(
        "shaft_hole_2",
        3.3,
        63.5,
        90.5,
        -SHAFT_SCREW_X,
        -SHAFT_SCREW_Y,
      ),
      shaft_cylinder(
        "shaft_cbore_2",
        6.0,
        90.5,
        94.5,
        -SHAFT_SCREW_X,
        -SHAFT_SCREW_Y,
      ),
    ],
    name="eccentric_shaft",
  )
}

///|
/// The eccentric shaft as one purchased body. Its 6833.7928 mm^3 volume is the
/// exact sum of the ten segments minus the four hole volumes measured from the
/// upstream part; the inertia uses the shaft's bounding cylinder.
fn eccentric_shaft_body(
  density : @urdf.Density,
  color : @step_cad.Rgb,
  part : @cad.PartMeta,
) -> @cad.BodyPart {
  let origin = @urdf.Origin::from_mm_deg(z=79.0)
  let mass = 6833.7928 * 1.0e-9 * density.to_kg_per_m3()
  let inertial = @urdf.Inertial::from_cylinder(0.0118757, 0.031, mass~, origin~)
  let collision = @urdf.Collision::new(
    @urdf.Geometry::cylinder_mm(11.8757, 31.0),
    name=Some("eccentric_shaft"),
    origin~,
  )

  //
  @cad.BodyPart::custom(
    "eccentric_shaft",
    eccentric_shaft_node().with_color(color),
    inertial,
    collisions=[collision],
    density~,
    part=Some(part),
  )
}

///|
/// The six shoulder-bolt / output-pin centers on the 20.5 mm circle at the
/// measured 19.1301 degree phase.
fn output_pin_centers() -> Array[(Double, Double)] {
  let out : Array[(Double, Double)] = []
  for i in 0..<6 {
    let a = (19.1301 + 60.0 * i.to_double()) * @math.PI / 180.0
    out.push((20.5 * @math.cos(a), 20.5 * @math.sin(a)))
  }

  //
  out
}

///|
/// A straight cylindrical cutter for one output-hub hole, axis +Z from `z0`.
fn cylinder_cutter(
  name : String,
  diameter : Double,
  z0 : Double,
  z1 : Double,
  cx : Double,
  cy : Double,
) -> @step_cad.SceneNode {
  @step_cad.Cylinder::new(diameter, z1 - z0)
  .with_name(name)
  .translate(x=cx, y=cy, z=z0)
}

///|
/// The lower output-carrier cross-section `(r, z)`: a 54 mm base disc, a 2 mm
/// radial step to the 49.92 mm barrel, a 45-degree top chamfer, and the stepped
/// 21 / 23.04 / 25.8 mm central bore. The six M3 counterbores are cut
/// separately, stopping 0.2 mm short so their print bridge stays solid.
fn output_bottom_profile() -> Array[@step_cad.Vec2] {
  [
    (10.5, 65.5),
    (27.0, 65.5),
    (27.0, 67.0),
    (24.96, 67.0),
    (24.96, 74.5),
    (23.96, 75.5),
    (12.9, 75.5),
    (12.9, 73.5),
    (11.52, 73.5),
    (11.52, 69.5),
    (10.5, 69.5),
  ]
}

///|
/// The upper output-hub cross-section `(r, z)`: a 45-degree bottom chamfer from
/// the 47.92 mm face, the 49.92 mm neck, the 54 mm flange, and the stepped
/// 25.8 / 23.04 / 21 mm central bore with a blind 1 mm floor over the six
/// clearance bores.
fn output_top_profile() -> Array[@step_cad.Vec2] {
  [
    (12.9, 88.5),
    (23.96, 88.5),
    (24.96, 89.5),
    (24.96, 97.0),
    (27.0, 97.0),
    (27.0, 108.5),
    (10.5, 108.5),
    (10.5, 94.5),
    (11.52, 94.5),
    (11.52, 90.5),
    (12.9, 90.5),
  ]
}

///|
/// One printed output-hub body: its revolved cross-section minus its stepped
/// hole cutters. The six holes make this real CSG, evaluated by the OCCT pass
/// before export.
fn printed_output_body(
  name : String,
  profile : Array[@step_cad.Vec2],
  cutters : Array[@step_cad.SceneNode],
  volume_mm3 : Double,
  z_bottom : Double,
  z_top : Double,
  inner_radius : Double,
  outer_radius : Double,
  density : @urdf.Density,
  color : @step_cad.Rgb,
  part : @cad.PartMeta,
) -> @cad.BodyPart {
  let base = @step_cad.RevolvedProfile::polyline(profile, closed=true)
    .as_shape()
    .with_name(name)
  let node = @step_cad.difference(base, cutters, name~).with_color(color)
  let origin = @urdf.Origin::from_mm_deg(z=(z_bottom + z_top) / 2.0)
  let mass = volume_mm3 * 1.0e-9 * density.to_kg_per_m3()
  let inertial = @urdf.Inertial::from_tube(
    inner_radius / 1000.0,
    outer_radius / 1000.0,
    (z_top - z_bottom) / 1000.0,
    mass~,
    origin~,
  )
  let collision = @urdf.Collision::new(
    @urdf.Geometry::cylinder_mm(outer_radius, z_top - z_bottom),
    name=Some(name),
    origin~,
  )

  //
  @cad.BodyPart::custom(
    name,
    node,
    inertial,
    collisions=[collision],
    density~,
    part=Some(part),
  )
}

///|
/// A rounded-square (filleted rectangle) closed CCW profile.
fn rounded_square_profile(
  half : Double,
  radius : Double,
) -> Array[@step_cad.ProfileSegment] {
  let c = half - radius

  //
  [
    @step_cad.ProfileSegment::SegmentLine((half, -c), (half, c)),
    @step_cad.ProfileSegment::SegmentArc((half, c), (c, half), (c, c)),
    @step_cad.ProfileSegment::SegmentLine((c, half), (-c, half)),
    @step_cad.ProfileSegment::SegmentArc((-c, half), (-half, c), (-c, c)),
    @step_cad.ProfileSegment::SegmentLine((-half, c), (-half, -c)),
    @step_cad.ProfileSegment::SegmentArc((-half, -c), (-c, -half), (-c, -c)),
    @step_cad.ProfileSegment::SegmentLine((-c, -half), (c, -half)),
    @step_cad.ProfileSegment::SegmentArc((c, -half), (half, -c), (c, -c)),
  ]
}

///|
/// A box cutter: a cuboid whose minimum corner is `(x0, y0, z0)`.
fn box_cutter(
  name : String,
  sx : Double,
  sy : Double,
  sz : Double,
  x0 : Double,
  y0 : Double,
  z0 : Double,
) -> @step_cad.SceneNode {
  @step_cad.Cuboid::new(sx, sy, sz).with_name(name).translate(x=x0, y=y0, z=z0)
}

///|
/// Extends `from_` by `distance` along the direction away from `toward`.
fn extend_away(
  from_ : (Double, Double),
  toward : (Double, Double),
  distance : Double,
) -> (Double, Double) {
  let dx = from_.0 - toward.0
  let dy = from_.1 - toward.1

  //
  let n = (dx * dx + dy * dy).sqrt()
  (from_.0 + dx / n * distance, from_.1 + dy / n * distance)
}

///|
/// One quarter of a disc as a closed CCW profile: `quadrant` 0 = NE,
/// 1 = NW, 2 = SW, 3 = SE of `center`.
fn quarter_disc(
  name : String,
  center : (Double, Double),
  radius : Double,
  quadrant : Int32,
  z0 : Double,
  z1 : Double,
) -> @step_cad.SceneNode {
  let (cx, cy) = center
  let segs = match quadrant {
    0 =>
      [
        @step_cad.ProfileSegment::SegmentLine((cx, cy), (cx + radius, cy)),
        @step_cad.ProfileSegment::SegmentArc(
          (cx + radius, cy),
          (cx, cy + radius),
          (cx, cy),
        ),
        @step_cad.ProfileSegment::SegmentLine((cx, cy + radius), (cx, cy)),
      ]
    1 =>
      [
        @step_cad.ProfileSegment::SegmentLine((cx, cy), (cx, cy + radius)),
        @step_cad.ProfileSegment::SegmentArc(
          (cx, cy + radius),
          (cx - radius, cy),
          (cx, cy),
        ),
        @step_cad.ProfileSegment::SegmentLine((cx - radius, cy), (cx, cy)),
      ]
    2 =>
      [
        @step_cad.ProfileSegment::SegmentLine((cx, cy), (cx - radius, cy)),
        @step_cad.ProfileSegment::SegmentArc(
          (cx - radius, cy),
          (cx, cy - radius),
          (cx, cy),
        ),
        @step_cad.ProfileSegment::SegmentLine((cx, cy - radius), (cx, cy)),
      ]
    _ =>
      [
        @step_cad.ProfileSegment::SegmentLine((cx, cy), (cx, cy - radius)),
        @step_cad.ProfileSegment::SegmentArc(
          (cx, cy - radius),
          (cx + radius, cy),
          (cx, cy),
        ),
        @step_cad.ProfileSegment::SegmentLine((cx + radius, cy), (cx, cy)),
      ]
  }

  //
  @step_cad.ExtrudedArcProfile::new(segs, z1 - z0)
  .as_shape()
  .with_name(name)
  .translate(z=z0)
}

///|
/// The material fillet left in one recess corner: a square corner minus the
/// tangent quarter disc. Subtracting it from a recess cutter keeps it solid.
fn corner_sliver(
  name : String,
  x0 : Double,
  y0 : Double,
  radius : Double,
  center : (Double, Double),
  quadrant : Int32,
) -> @step_cad.SceneNode {
  @step_cad.difference(
    box_cutter(name + "_square", radius, radius, 2.0, x0, y0, 34.0),
    [quarter_disc(name + "_disc", center, radius, quadrant, 34.0, 36.0)],
    name~,
  )
}

///|
/// The lower cover's revolved cross-section (r, z) in the vendored STEP frame:
/// a 95.6 mm bottom disc, a 6.5 mm-radius toroidal rim out to Ø108.6 at z = 29,
/// the 108.6 mm outer wall up to the z = 36 top face, and the 39 mm fan inlet.
fn cover_body_profile() -> Array[@step_cad.RevSegment] {
  [
    @step_cad.RevLine((19.5, 22.5), (47.8, 22.5)),
    @step_cad.RevArc((47.8, 22.5), (54.3, 29.0), (47.8, 29.0)),
    @step_cad.RevLine((54.3, 29.0), (54.3, 36.0)),
    @step_cad.RevLine((54.3, 36.0), (19.5, 36.0)),
    @step_cad.RevLine((19.5, 36.0), (19.5, 22.5)),
  ]
}

///|
/// One insert post on the cover's top face: a 2 mm-tall round-ended tab blended
/// into the Ø108.6 rim. `outline` is the measured top-face outline in wire
/// order (two rim points then two inner points); the rim points are extended
/// outward and the result is clipped by the rim shell.
fn cover_post(
  name : String,
  center : (Double, Double),
  outline : Array[(Double, Double)],
) -> @step_cad.SceneNode {
  let (cx, cy) = center
  let tab = @step_cad.ExtrudedProfile::new(
      [
        extend_away(outline[0], outline[3], 1.5),
        extend_away(outline[1], outline[2], 1.5),
        outline[2],
        outline[3],
      ],
      2.1,
    )
    .with_name(name + "_tab")
    .translate(z=35.9)
  let round = cylinder_cutter(name + "_round", 8.9166, 35.9, 38.0, cx, cy)
  let shell = @step_cad.difference(
    cylinder_cutter(name + "_big", 120.0, 35.9, 38.5, 0.0, 0.0),
    [cylinder_cutter(name + "_rim", 108.6, 35.9, 38.5, 0.0, 0.0)],
    name=name + "_shell",
  )

  //
  @step_cad.difference(
    @step_cad.union_all([tab, round], name=name + "_full"),
    [shell],
    name~,
  )
}

///|
/// The lower cover body as one CSG solid: the revolved dish minus the fan
/// pocket, fan-cover seat, connector recess, wire slot, and holes, plus the
/// three insert posts. Coordinates are the vendored STEP frame (z = 22.5..38).
fn krc_cover_body_node() -> @step_cad.SceneNode {
  let base = @step_cad.RevolvedProfile::new(cover_body_profile())
    .as_shape()
    .with_name("cover_body_base")
  let pocket = @step_cad.ExtrudedArcProfile::new(
      rounded_square_profile(20.25, 4.25),
      12.0,
    )
    .as_shape()
    .with_name("cover_body_pocket")
    .translate(z=24.5)
  let seat_pos = @step_cad.difference(
    box_cutter("cover_seat_pos_box", 6.75, 28.914, 1.0, 20.25, -14.457, 35.0),
    [
      cylinder_cutter("cover_seat_pos_f0", 20.0, 35.0, 36.0, 30.25, 14.457),
      cylinder_cutter("cover_seat_pos_f1", 20.0, 35.0, 36.0, 30.25, -14.457),
    ],
    name="cover_seat_pos",
  )
  let seat_neg = @step_cad.difference(
    box_cutter("cover_seat_neg_box", 6.75, 28.914, 1.0, -27.0, -14.457, 35.0),
    [
      cylinder_cutter("cover_seat_neg_f0", 20.0, 35.0, 36.0, -30.25, 14.457),
      cylinder_cutter("cover_seat_neg_f1", 20.0, 35.0, 36.0, -30.25, -14.457),
    ],
    name="cover_seat_neg",
  )
  // The connector recess is open to the top and the -Y side. Its two inner
  // corners keep the r4.1675 milled fillets, modeled as square-corner slivers
  // cut out of the recess cutter.
  let notch = @step_cad.difference(
    box_cutter("cover_notch_box", 44.15, 30.269, 2.0, -22.075, -60.0, 34.0),
    [
      corner_sliver(
        "cover_notch_corner_pos",
        17.9075,
        -33.8988,
        4.1675,
        (17.9075, -33.8988),
        0,
      ),
      corner_sliver(
        "cover_notch_corner_neg",
        -22.075,
        -33.8988,
        4.1675,
        (-17.9075, -33.8988),
        1,
      ),
    ],
    name="cover_notch",
  )
  let slot = box_cutter("cover_slot", 4.0, 12.481, 6.5, -13.0, -32.731, 30.0)
  // 45-degree ramp at the slot's outer end, added back after the slot cut. It
  // overlaps the surrounding material so the union is not face-on-face.
  let ramp = @step_cad.ExtrudedProfile::new(
      [(-29.731, 28.0), (-29.731, 30.0), (-32.731, 33.0), (-32.731, 28.0)],
      4.2,
    )
    .with_name("cover_slot_ramp")
    .rotate_x(90.0)
    .rotate_z(90.0)
    .translate(x=-13.1)
  let cut = @step_cad.difference(
    base,
    [
      pocket,
      seat_pos,
      seat_neg,
      notch,
      slot,
      cylinder_cutter("cover_ear_pos", 10.0, 32.0, 36.5, 27.0, 0.0),
      cylinder_cutter("cover_ear_neg", 10.0, 32.0, 36.5, -27.0, 0.0),
      cylinder_cutter("cover_pilot_pos", 3.8, 24.5, 32.0, 27.0, 0.0),
      cylinder_cutter("cover_pilot_neg", 3.8, 24.5, 32.0, -27.0, 0.0),
    ],
    name="cover_body_cut",
  )
  let with_ramp = @step_cad.union_all([cut, ramp], name="cover_body_ramp")
  let posts = @step_cad.union_all(
    [
      cover_post("cover_post_y_pos", (0.0, 50.45), [
        (4.7586, 54.0911),
        (-4.7586, 54.0911),
        (-4.4445, 50.1002),
        (4.4445, 50.1002),
      ]),
      cover_post("cover_post_xy_pos", (43.691, -25.225), [
        (44.465, -31.1666),
        (49.2236, -22.9245),
        (45.6103, -21.201),
        (41.1658, -28.8992),
      ]),
      cover_post("cover_post_xy_neg", (-43.691, -25.225), [
        (-49.2236, -22.9245),
        (-44.465, -31.1666),
        (-41.1658, -28.8992),
        (-45.6103, -21.201),
      ]),
    ],
    name="cover_body_posts",
  )
  let full = @step_cad.union_all([with_ramp, posts], name="cover_body_full")

  //
  @step_cad.difference(
    full,
    [
      cylinder_cutter("cover_insert0", 4.8, 27.0, 38.5, 0.0, 50.45),
      cylinder_cutter("cover_insert1", 4.8, 27.0, 38.5, 43.691, -25.225),
      cylinder_cutter("cover_insert2", 4.8, 27.0, 38.5, -43.691, -25.225),
    ],
    name="cover_body",
  )
}

///|
/// The fan retaining cover as one CSG solid: a 1 mm plate over the fan pocket
/// with two Ø9.5 locating bosses and a Ø37.33 intake, in the vendored frame.
fn krc_fan_cover_node() -> @step_cad.SceneNode {
  let plate = @step_cad.ExtrudedArcProfile::new(
      rounded_square_profile(20.0, 4.0),
      1.0,
    )
    .as_shape()
    .with_name("fan_cover_plate")
    .translate(z=35.0)
  let blank = @step_cad.union_all(
    [
      plate,
      // The neck boxes overlap the plate by 0.1 mm: interior overlap keeps the
      // fused outline exact and avoids a face-on-face union at x = ±20.
      box_cutter("fan_cover_neck_pos", 7.1, 28.914, 1.0, 19.9, -14.457, 35.0),
      box_cutter("fan_cover_neck_neg", 7.1, 28.914, 1.0, -27.0, -14.457, 35.0),
      cylinder_cutter("fan_cover_ear_pos", 9.5, 32.0, 36.0, 27.0, 0.0),
      cylinder_cutter("fan_cover_ear_neg", 9.5, 32.0, 36.0, -27.0, 0.0),
    ],
    name="fan_cover_blank",
  )

  //
  @step_cad.difference(
    blank,
    [
      cylinder_cutter("fan_cover_corner0", 20.5, 35.0, 36.0, 30.25, 14.457),
      cylinder_cutter("fan_cover_corner1", 20.5, 35.0, 36.0, -30.25, 14.457),
      cylinder_cutter("fan_cover_corner2", 20.5, 35.0, 36.0, -30.25, -14.457),
      cylinder_cutter("fan_cover_corner3", 20.5, 35.0, 36.0, 30.25, -14.457),
      cylinder_cutter("fan_cover_intake", 37.3334, 35.0, 36.0, 0.0, 0.0),
      cylinder_cutter("fan_cover_screw0", 3.5, 32.0, 33.0, 27.0, 0.0),
      cylinder_cutter("fan_cover_screw1", 3.5, 32.0, 33.0, -27.0, 0.0),
      cylinder_cutter("fan_cover_cbore0", 6.0, 33.0, 36.5, 27.0, 0.0),
      cylinder_cutter("fan_cover_cbore1", 6.0, 33.0, 36.5, -27.0, 0.0),
    ],
    name="fan_cover",
  )
}

///|
/// The inner cycloidal ring housing cross-section (r, z): a Ø108.6 cup with a
/// Ø92 bore, a Ø65.08 bearing seat and its 45-degree lead-in. Coordinates are
/// the vendored STEP frame (z = 43..75.5).
fn krc_housing_in_profile() -> Array[@step_cad.RevSegment] {
  [
    @step_cad.RevLine((46.0, 43.0), (54.3, 43.0)),
    @step_cad.RevLine((54.3, 43.0), (54.3, 75.5)),
    @step_cad.RevLine((54.3, 75.5), (30.5, 75.5)),
    @step_cad.RevLine((30.5, 75.5), (30.5, 74.0)),
    @step_cad.RevLine((30.5, 74.0), (32.54, 74.0)),
    @step_cad.RevLine((32.54, 74.0), (32.54, 66.5)),
    @step_cad.RevLine((32.54, 66.5), (33.54, 65.5)),
    @step_cad.RevLine((33.54, 65.5), (46.0, 65.5)),
    @step_cad.RevLine((46.0, 65.5), (46.0, 43.0)),
  ]
}

///|
/// The front housing's revolved cross-section (r, z): a 108.6 mm puck with a
/// 6.5 mm-radius toroidal rim from z = 92 to the z = 98.5 top face. The central
/// cavity, bearing seat, lead-in and holes are cut separately.
fn krc_housing_front_profile() -> Array[@step_cad.RevSegment] {
  [
    @step_cad.RevLine((0.0, 75.5), (54.3, 75.5)),
    @step_cad.RevLine((54.3, 75.5), (54.3, 92.0)),
    @step_cad.RevArc((54.3, 92.0), (47.8, 98.5), (47.8, 92.0)),
    @step_cad.RevLine((47.8, 98.5), (0.0, 98.5)),
  ]
}

///|
/// The inner ring housing as one CSG solid: the revolved cup minus the ten ring
/// pin holes (Ø3.2 x 4 mm, blind from the top) and six M3x45 clearance holes.
fn krc_housing_in_node() -> @step_cad.SceneNode {
  let base = @step_cad.RevolvedProfile::new(krc_housing_in_profile())
    .as_shape()
    .with_name("housing_in_base")
  let cutters : Array[@step_cad.SceneNode] = []
  for i in 0..<10 {
    let a = 36.0 * i.to_double() * @math.PI / 180.0
    cutters.push(
      cylinder_cutter(
        "housing_in_pin_\{i + 1}",
        3.2,
        71.5,
        75.5,
        38.5 * @math.cos(a),
        38.5 * @math.sin(a),
      ),
    )
  }
  for i in 0..<6 {
    let a = 60.0 * i.to_double() * @math.PI / 180.0
    cutters.push(
      cylinder_cutter(
        "housing_in_m3_\{i + 1}",
        3.3,
        43.0,
        75.5,
        50.65 * @math.cos(a),
        50.65 * @math.sin(a),
      ),
    )
  }

  //
  @step_cad.difference(base, cutters, name="housing_in")
}

///|
/// One flat-sided rim notch around an M3x45 counterbore, cut radially outward
/// from the screw axis. `half_width` is tangential; `z0..z1` the slot height.
fn housing_front_rim_slot(
  name : String,
  angle_deg : Double,
  half_width : Double,
  z0 : Double,
  z1 : Double,
) -> @step_cad.SceneNode {
  let a = angle_deg * @math.PI / 180.0
  let ca = @math.cos(a)
  let sa = @math.sin(a)
  let cx = 50.65 * ca
  let cy = 50.65 * sa
  let point = fn(radial : Double, tangent : Double) {
    (cx + radial * ca - tangent * sa, cy + radial * sa + tangent * ca)
  }

  //
  @step_cad.ExtrudedProfile::new(
    [
      point(-0.5, -half_width),
      point(10.0, -half_width),
      point(10.0, half_width),
      point(-0.5, half_width),
    ],
    z1 - z0,
  )
  .with_name(name)
  .translate(z=z0)
}

///|
/// The front housing as one CSG solid: the revolved puck minus the twelve-lobed
/// stator cavity with its pin scallops, the central bore, the Ø65.08 bearing
/// seat and its 45-degree lead-in, the ten ring-pin web holes, and the six
/// M3x45 holes with their flat-sided rim notches.
fn krc_housing_front_node() -> @step_cad.SceneNode {
  let base = @step_cad.RevolvedProfile::new(krc_housing_front_profile())
    .as_shape()
    .with_name("housing_front_base")
  // Twelve-lobed cavity: Ø24.8 lobes on a 29.45 mm circle at 18 + 30k degrees,
  // joined through the center, plus the ten Ø6.7 pin scallops and the twenty
  // Ø2 holes flanking them. All are open to the z = 75.5 bottom face, so start
  // at z = 75.0 to avoid coplanar-face degeneracy in OCCT boolean cuts.
  let cutters : Array[@step_cad.SceneNode] = []
  for i in 0..<12 {
    let a = (18.0 + 30.0 * i.to_double()) * @math.PI / 180.0
    cutters.push(
      cylinder_cutter(
        "housing_front_lobe_\{i + 1}",
        24.8,
        75.0,
        88.5,
        29.45 * @math.cos(a),
        29.45 * @math.sin(a),
      ),
    )
  }
  cutters.push(
    cylinder_cutter("housing_front_center", 37.33, 75.0, 88.5, 0.0, 0.0),
  )
  for i in 0..<10 {
    let adeg = 36.0 * i.to_double()
    let a = adeg * @math.PI / 180.0
    let px = 38.5 * @math.cos(a)
    let py = 38.5 * @math.sin(a)
    cutters.push(
      cylinder_cutter("housing_front_scallop_\{i + 1}", 6.7, 75.0, 88.5, px, py),
    )
    for s in [-1.0, 1.0] {
      cutters.push(
        cylinder_cutter(
          "housing_front_scallop_hole_\{i + 1}_\{if s > 0.0 { 2 } else { 1 }}",
          2.0,
          75.0,
          88.5,
          px + 1.87 * @math.cos(a) - s * 3.928 * @math.sin(a),
          py + 1.87 * @math.sin(a) + s * 3.928 * @math.cos(a),
        ),
      )
    }
  }
  // The 45-degree lead-in from the Ø65.08 seat rim (r = 32.54 at z = 97.5)
  // through r = 33.54 at z = 98.5, extended 0.5 mm above the top face.
  let leadin = @step_cad.RevolvedProfile::new([
      @step_cad.RevLine((0.0, 99.0), (34.04, 99.0)),
      @step_cad.RevLine((34.04, 99.0), (32.54, 97.5)),
      @step_cad.RevLine((32.54, 97.5), (0.0, 97.5)),
    ])
    .as_shape()
    .with_name("housing_front_leadin")
  cutters.push(
    cylinder_cutter("housing_front_bore", 61.0, 88.0, 90.5, 0.0, 0.0),
  )
  cutters.push(
    cylinder_cutter("housing_front_seat", 65.08, 90.0, 97.7, 0.0, 0.0),
  )
  cutters.push(leadin)
  for i in 0..<10 {
    let a = 36.0 * i.to_double() * @math.PI / 180.0
    cutters.push(
      cylinder_cutter(
        "housing_front_web_hole_\{i + 1}",
        3.2,
        88.0,
        94.5,
        38.5 * @math.cos(a),
        38.5 * @math.sin(a),
      ),
    )
  }
  for i in 0..<6 {
    let adeg = 60.0 * i.to_double()
    let a = adeg * @math.PI / 180.0
    let px = 50.65 * @math.cos(a)
    let py = 50.65 * @math.sin(a)
    cutters.push(
      cylinder_cutter("housing_front_m3_\{i + 1}", 3.3, 75.0, 85.5, px, py),
    )
    cutters.push(
      cylinder_cutter("housing_front_m3_cb_\{i + 1}", 6.0, 85.0, 94.5, px, py),
    )
    cutters.push(
      cylinder_cutter(
        "housing_front_m3_head_\{i + 1}",
        11.0,
        94.0,
        99.0,
        px,
        py,
      ),
    )
    cutters.push(
      housing_front_rim_slot(
        "housing_front_slot_\{i + 1}",
        adeg,
        3.0,
        85.0,
        94.5,
      ),
    )
    cutters.push(
      housing_front_rim_slot(
        "housing_front_slot_head_\{i + 1}",
        adeg,
        5.5,
        94.0,
        99.0,
      ),
    )
  }

  //
  @step_cad.difference(base, cutters, name="housing_front")
}

///|
/// The inner ring housing body (volume 116723.2065 mm³ from the source).
fn housing_in_body(
  density : @urdf.Density,
  color : @step_cad.Rgb,
  part : @cad.PartMeta,
) -> @cad.BodyPart {
  let origin = @urdf.Origin::from_mm_deg(z=59.25)
  let mass = 116723.2065 * 1.0e-9 * density.to_kg_per_m3()
  let inertial = @urdf.Inertial::from_tube(
    0.046,
    0.0543,
    0.0325,
    mass~,
    origin~,
  )
  let collision = @urdf.Collision::new(
    @urdf.Geometry::cylinder_mm(54.3, 32.5),
    name=Some("housing_in"),
    origin~,
  )

  //
  @cad.BodyPart::custom(
    "housing_in",
    krc_housing_in_node().with_color(color),
    inertial,
    collisions=[collision],
    density~,
    part=Some(part),
  )
}

///|
/// The front housing body (volume 103856.3599 mm³ from the source).
fn housing_front_body(
  density : @urdf.Density,
  color : @step_cad.Rgb,
  part : @cad.PartMeta,
) -> @cad.BodyPart {
  let origin = @urdf.Origin::from_mm_deg(z=87.0)
  let mass = 103856.3599 * 1.0e-9 * density.to_kg_per_m3()
  let inertial = @urdf.Inertial::from_tube(0.033, 0.0478, 0.023, mass~, origin~)
  let collision = @urdf.Collision::new(
    @urdf.Geometry::cylinder_mm(54.3, 23.0),
    name=Some("housing_front"),
    origin~,
  )

  //
  @cad.BodyPart::custom(
    "housing_front",
    krc_housing_front_node().with_color(color),
    inertial,
    collisions=[collision],
    density~,
    part=Some(part),
  )
}

///|
/// The lower cover body, placed 1 mm below the vendored STEP frame.
fn cover_body_body(
  density : @urdf.Density,
  color : @step_cad.Rgb,
  part : @cad.PartMeta,
) -> @cad.BodyPart {
  let origin = @urdf.Origin::from_mm_deg(z=29.25 - 1.0)
  let mass = 97562.7081 * 1.0e-9 * density.to_kg_per_m3()
  let inertial = @urdf.Inertial::from_tube(
    0.0195,
    0.0543,
    0.0135,
    mass~,
    origin~,
  )
  let collision = @urdf.Collision::new(
    @urdf.Geometry::cylinder_mm(54.3, 15.5),
    name=Some("cover_body"),
    origin=@urdf.Origin::from_mm_deg(z=30.25 - 1.0),
  )

  //
  @cad.BodyPart::custom(
    "cover_body",
    krc_cover_body_node().with_color(color).translate(z=-1.0),
    inertial,
    collisions=[collision],
    density~,
    part=Some(part),
  )
}

///|
/// The fan retaining cover, placed 1 mm below the vendored STEP frame.
fn fan_cover_body(
  density : @urdf.Density,
  color : @step_cad.Rgb,
  part : @cad.PartMeta,
) -> @cad.BodyPart {
  let origin = @urdf.Origin::from_mm_deg(z=34.0 - 1.0)
  let mass = 1004.5925 * 1.0e-9 * density.to_kg_per_m3()
  let inertial = @urdf.Inertial::from_box(0.0635, 0.04, 0.004, mass~, origin~)
  let collision = @urdf.Collision::new(
    @urdf.Geometry::box_mm(63.5, 40.0, 4.0),
    name=Some("fan_cover"),
    origin~,
  )

  //
  @cad.BodyPart::custom(
    "fan_cover",
    krc_fan_cover_node().with_color(color).translate(z=-1.0),
    inertial,
    collisions=[collision],
    density~,
    part=Some(part),
  )
}

///|
/// A closed CCW circle loop centered at `(cx, cy)`.
fn circle_loop_at(
  cx : Double,
  cy : Double,
  radius : Double,
) -> Array[@step_cad.ProfileSegment] {
  @step_gears.arc_circle_segments(2.0 * radius).map(fn(seg) {
    match seg {
      @step_cad.ProfileSegment::SegmentLine((x0, y0), (x1, y1)) =>
        @step_cad.ProfileSegment::SegmentLine(
          (x0 + cx, y0 + cy),
          (x1 + cx, y1 + cy),
        )
      @step_cad.ProfileSegment::SegmentArc((x0, y0), (x1, y1), (ax, ay)) =>
        @step_cad.ProfileSegment::SegmentArc(
          (x0 + cx, y0 + cy),
          (x1 + cx, y1 + cy),
          (ax + cx, ay + cy),
        )
    }
  })
}

///|
/// A cycloidal disk generated from `@step_cycloidal.cycloidal_disk_outline`
/// and `arc_outline_runs`: the exact nine-lobe epitrochoid, the measured
/// 11.52 mm bore with a 1 mm-deep 10.5 mm shoulder, and six output-pin holes
/// on the 20.5 mm circle. The shoulder is a 1 mm annular ring unioned into the
/// bore, matching the source's stepped center bore.
fn cycloidal_disk_bodies(
  name : String,
  pin_circle_radius_mm : Double,
  lobe_phase_deg : Double,
  output_hole_radius_mm : Double,
  output_hole_phase_deg : Double,
  step_at_top : Bool,
  x : Double,
  y : Double,
  z_bottom : Double,
  density : @urdf.Density,
  color : @step_cad.Rgb,
  part : @cad.PartMeta,
  volume_mm3 : Double,
) -> Array[@cad.BodyPart] {
  let params = match
    @step_cycloidal.CycloidalParams::new(
      num_lobes=9,
      pin_circle_radius_mm~,
      ring_pin_radius_mm=2.5,
      eccentricity_mm=2.4,
      num_disks=2,
      disk_thickness_mm=5.0,
      disk_gap_mm=1.0,
      output_pin_count=6,
      output_pin_circle_radius_mm=20.5,
      output_pin_radius_mm=2.5,
      input_bore_radius_mm=4.1,
      eccentric_bearing_outer_radius_mm=11.52,
      outer_wall_mm=6.0,
      tolerance_mm=0.1,
      samples_per_lobe=64,
    ) {
    Ok(p) => p
    Err(_) => abort("error: invalid cycloidal disk parameters")
  }
  let outline = @step_cycloidal.cycloidal_disk_outline(
    params,
    lobe_phase_rad=lobe_phase_deg * @math.PI / 180.0,
  )
  let holes : Array[Array[@step_cad.ProfileSegment]] = [
    circle_loop_at(0.0, 0.0, 11.52),
  ]
  for i in 0..<6 {
    let a = (output_hole_phase_deg + 60.0 * i.to_double()) * @math.PI / 180.0
    holes.push(
      circle_loop_at(
        20.5 * @math.cos(a),
        20.5 * @math.sin(a),
        output_hole_radius_mm,
      ),
    )
  }
  let disk = @step_cad.ExtrudedArcProfile::new(
      @step_gears.arc_outline_runs(outline),
      5.0,
      holes~,
    )
    .as_shape()
    .with_name(name)
    .with_color(color)
    .translate(x~, y~, z=z_bottom)
  // 1 mm shoulder annulus (bore 10.5 inside the 11.52 mm through-bore).
  let ring_z = if step_at_top { z_bottom + 4.0 } else { z_bottom }
  let ring = @step_cad.ExtrudedArcProfile::new(
      @step_gears.arc_circle_segments(23.04),
      1.0,
      holes=[@step_gears.arc_circle_segments(21.0)],
    )
    .as_shape()
    .with_name(name + "_step")
    .with_color(color)
    .translate(x~, y~, z=ring_z)
  // Keep the shoulder as its own body. A nominal union here would make the
  // whole design contain a boolean, which switches the build package's
  // assembly STEP to the flat writer and breaks per-part animation names.
  let disk_origin = @urdf.Origin::from_mm_deg(x~, y~, z=z_bottom + 2.5)
  let disk_mass = (volume_mm3 - 70.56) * 1.0e-9 * density.to_kg_per_m3()
  let disk_inertial = @urdf.Inertial::from_cylinder(
    0.039,
    0.005,
    mass=disk_mass,
    origin=disk_origin,
  )
  let disk_collision = @urdf.Collision::new(
    @urdf.Geometry::cylinder_mm(39.0, 5.0),
    name=Some(name),
    origin=disk_origin,
  )
  let disk_body = @cad.BodyPart::custom(
    name,
    disk,
    disk_inertial,
    collisions=[disk_collision],
    density~,
    part=Some(part),
  )
  let ring_origin = @urdf.Origin::from_mm_deg(x~, y~, z=ring_z + 0.5)
  let ring_mass = 70.56 * 1.0e-9 * density.to_kg_per_m3()
  let ring_inertial = @urdf.Inertial::from_tube(
    0.0105,
    0.01152,
    0.001,
    mass=ring_mass,
    origin=ring_origin,
  )
  let ring_body = @cad.BodyPart::custom(
    name + "_step",
    ring,
    ring_inertial,
    density~,
    part=Some(part.with_bom_quantity(0)),
  )

  //
  [disk_body, ring_body]
}

///|
/// Builds a purchased box from a measured envelope.
fn envelope_box(
  name : String,
  sx : Double,
  sy : Double,
  sz : Double,
  cx : Double,
  cy : Double,
  cz : Double,
  density : @urdf.Density,
  color : @step_cad.Rgb,
  part : @cad.PartMeta,
) -> @cad.BodyPart {
  let origin = @urdf.Origin::from_mm_deg(x=cx, y=cy, z=cz)
  let node = @step_cad.Cuboid::new(sx, sy, sz)
    .with_name(name)
    .with_color(color)
    .translate(x=cx - sx / 2.0, y=cy - sy / 2.0, z=cz - sz / 2.0)
  let inertial = @urdf.Inertial::from_box_density(
    sx / 1000.0,
    sy / 1000.0,
    sz / 1000.0,
    density~,
    origin~,
  )
  let collision = @urdf.Collision::new(
    @urdf.Geometry::box_mm(sx, sy, sz),
    name=Some(name),
    origin~,
  )

  //
  @cad.BodyPart::custom(
    name,
    node,
    inertial,
    collisions=[collision],
    density~,
    part=Some(part),
  )
}

///|
/// Appends a concave relief notch as a chain of short chords.
///
/// `ExtrudedArcProfile` supports clockwise minor arcs, but the upstream
/// outline's split tangent point is 1.8 um out of position, which the loop
/// validator rejects. Chords keep the loop exactly closed and approximate the
/// 3.1 mm relief to a few microns.
fn board_notch(
  segs : Array[@step_cad.ProfileSegment],
  cx : Double,
  cy : Double,
  radius : Double,
  first : (Double, Double),
  last : (Double, Double),
  steps : Int32,
) -> Unit {
  let a0 = @math.atan2(first.1 - cy, first.0 - cx)
  let a1 = @math.atan2(last.1 - cy, last.0 - cx)
  let two_pi = 2.0 * @math.PI
  let mut delta = a1 - a0
  while delta > @math.PI {
    delta = delta - two_pi
  }
  while delta <= -@math.PI {
    delta = delta + two_pi
  }
  let mut prev = first
  for i in 1..<steps {
    let t = i.to_double() / steps.to_double()
    let angle = a0 + delta * t
    let p = (cx + radius * @math.cos(angle), cy + radius * @math.sin(angle))
    segs.push(@step_cad.ProfileSegment::SegmentLine(prev, p))
    prev = p
  }
  segs.push(@step_cad.ProfileSegment::SegmentLine(prev, last))
}

///|
/// The controller PCB outline, taken from the upstream board's outer wire:
/// a 43.95 x 57.0 mm plate with two concave 3.1 mm relief notches for the
/// housing screws and rounded corners. Coordinates are the upstream values at
/// full precision so every circular arc is exactly concentric.
fn pcb_board_outline() -> Array[@step_cad.ProfileSegment] {
  let segs : Array[@step_cad.ProfileSegment] = []
  segs.push(
    @step_cad.ProfileSegment::SegmentArc(
      (-20.459122194640, -15.391584763210),
      (-21.974999999995, -17.998763566315),
      (-18.974999999996, -17.998763566315),
    ),
  )
  segs.push(
    @step_cad.ProfileSegment::SegmentLine(
      (-21.974999999995, -17.998763566315),
      (-21.974999999997, -48.0),
    ),
  )
  segs.push(
    @step_cad.ProfileSegment::SegmentArc(
      (-21.974999999997, -48.0),
      (-20.974999999996, -49.0),
      (-20.974999999996, -48.0),
    ),
  )
  segs.push(
    @step_cad.ProfileSegment::SegmentLine(
      (-20.974999999996, -49.0),
      (20.975000000009, -49.0),
    ),
  )
  segs.push(
    @step_cad.ProfileSegment::SegmentArc(
      (20.975000000009, -49.0),
      (21.975000000009, -47.999999999999),
      (20.975000000009, -48.0),
    ),
  )
  segs.push(
    @step_cad.ProfileSegment::SegmentLine(
      (21.975000000009, -47.999999999999),
      (21.975000000009, -17.998763566322),
    ),
  )
  segs.push(
    @step_cad.ProfileSegment::SegmentArc(
      (21.975000000009, -17.998763566322),
      (20.459122194647, -15.391584763213),
      (18.975000000009, -17.998763566322),
    ),
  )
  board_notch(
    segs,
    21.992715129106,
    -12.6975,
    3.1,
    (20.459122194647, -15.391584763213),
    (20.459122194647, -10.003415236787),
    36,
  )
  segs.push(
    @step_cad.ProfileSegment::SegmentArc(
      (20.459122194647, -10.003415236787),
      (21.975000000009, -7.396236433677),
      (18.975000000009, -7.396236433677),
    ),
  )
  segs.push(
    @step_cad.ProfileSegment::SegmentLine(
      (21.975000000009, -7.396236433677),
      (21.975000000009, 5.0),
    ),
  )
  segs.push(
    @step_cad.ProfileSegment::SegmentArc(
      (21.975000000009, 5.0),
      (18.975000000009, 8.0),
      (18.975000000009, 5.0),
    ),
  )
  segs.push(
    @step_cad.ProfileSegment::SegmentLine(
      (18.975000000009, 8.0),
      (-18.974999999997, 8.0),
    ),
  )
  segs.push(
    @step_cad.ProfileSegment::SegmentArc(
      (-18.974999999997, 8.0),
      (-21.974999999996, 5.0),
      (-18.974999999996, 5.0),
    ),
  )
  segs.push(
    @step_cad.ProfileSegment::SegmentLine(
      (-21.974999999996, 5.0),
      (-21.974999999996, -7.396232291277),
    ),
  )
  segs.push(
    @step_cad.ProfileSegment::SegmentArc(
      (-21.974999999996, -7.396232291277),
      (-20.459121318766, -10.003411592970),
      (-18.974999999996, -7.396232291277),
    ),
  )
  board_notch(
    segs,
    -21.992715129106,
    -12.6975,
    3.1,
    (-20.459121318766, -10.003411592970),
    (-20.459122194640, -15.391584763210),
    36,
  )

  //
  segs
}

///|
/// The simplified purchased controller: the exact 1.438 mm FR4 board outline
/// (bottom face z = 40.007 mm) plus measured envelopes for the visible
/// connectors, bulk capacitors, inductor and packages.
fn pcb_component() -> @cad.Component {
  let fr4 = @urdf.Density::fr4_pcb()
  let pcb_part = @cad.PartMeta::new(
    "KRC-FOC-V2.6",
    description="KRC_FOC_v2_6 FOC driver board with STM32G431, DRV8323, TCAN3414 and MT6816 encoder",
    supplier="KRC Robot",
    supplier_url="https://github.com/KoshiroRobot/KRC-Actuator",
    material="FR-4",
    process="purchased",
    unit_cost_usd=35.0,
  )
  let board_height = 1.438
  let board_z0 = 40.007
  let board_node = @step_cad.ExtrudedArcProfile::new(
      pcb_board_outline(),
      board_height,
    )
    .as_shape()
    .with_name("pcb_board")
    .with_color(@step_cad.Rgb::new(0.05, 0.38, 0.16))
    .translate(z=board_z0)
  let board_origin = @urdf.Origin::from_mm_deg(
    x=0.0,
    y=-20.5,
    z=board_z0 + board_height / 2.0,
  )
  let board_inertial = @urdf.Inertial::from_box_density(
    43.95 / 1000.0,
    57.0 / 1000.0,
    board_height / 1000.0,
    density=fr4,
    origin=board_origin,
  )
  let board_collision = @urdf.Collision::new(
    @urdf.Geometry::box_mm(43.95, 57.0, board_height),
    name=Some("pcb_board"),
    origin=board_origin,
  )
  let board = @cad.BodyPart::custom(
    "pcb_board",
    board_node,
    board_inertial,
    collisions=[board_collision],
    density=fr4,
    part=Some(pcb_part),
  )

  let plastic = @urdf.Density::g_per_cm3(1.4)
  let power_part = @cad.PartMeta::new(
    "XT30PW-M",
    description="AMASS XT30PW-M power connector, 2x",
    supplier="KRC Robot",
    supplier_url="https://github.com/KoshiroRobot/KRC-Actuator",
    material="nylon",
    process="purchased",
    unit_cost_usd=1.2,
  )
  let signal_part = @cad.PartMeta::new(
    "S3B-PH-K-S",
    description="JST PH 3-pin side-entry connector, 2x",
    supplier="KRC Robot",
    supplier_url="https://github.com/KoshiroRobot/KRC-Actuator",
    material="nylon",
    process="purchased",
    unit_cost_usd=0.4,
  )
  let header_part = @cad.PartMeta::new(
    "1X02",
    description="2-pin 2.54 mm side-entry header",
    supplier="KRC Robot",
    supplier_url="https://github.com/KoshiroRobot/KRC-Actuator",
    material="nylon",
    process="purchased",
    unit_cost_usd=0.2,
  )
  let cap_part = @cad.PartMeta::new(
    "EEE-FTH101XAP",
    description="Panasonic 100 uF 25 V SMD electrolytic capacitor, 2x",
    supplier="KRC Robot",
    supplier_url="https://github.com/KoshiroRobot/KRC-Actuator",
    material="aluminum",
    process="purchased",
    unit_cost_usd=1.0,
  )
  let inductor_part = @cad.PartMeta::new(
    "YNR4030-220M",
    description="22 uH 4x4 mm shielded power inductor",
    supplier="KRC Robot",
    supplier_url="https://github.com/KoshiroRobot/KRC-Actuator",
    material="ferrite",
    process="purchased",
    unit_cost_usd=0.6,
  )
  let ic_part = @cad.PartMeta::new(
    "KRC-ICS",
    description="STM32G431CBT6, DRV8323RS, TCAN3414, MT6816 encoder and support packages",
    supplier="KRC Robot",
    supplier_url="https://github.com/KoshiroRobot/KRC-Actuator",
    material="silicon",
    process="purchased",
    unit_cost_usd=12.0,
  )

  let amber = @step_cad.Rgb::new(0.95, 0.62, 0.08)
  let natural = @step_cad.Rgb::new(0.92, 0.92, 0.86)
  let black = @step_cad.Rgb::new(0.08, 0.08, 0.10)
  let can = @step_cad.Rgb::new(0.18, 0.20, 0.28)

  let ferrite = @step_cad.Rgb::new(0.25, 0.25, 0.30)

  //
  @cad.Component::new(
    "krc_pcb",
    description="KRC_FOC_v2_6 controller: exact FR4 outline, simplified components",
  )
  .add_body(board)
  .add_body(
    envelope_box(
      "pcb_power_left", 13.47, 14.13, 7.09, -6.858, -43.515, 38.385, plastic, amber,
      power_part,
    ),
  )
  .add_body(
    envelope_box(
      "pcb_power_right", 13.47, 14.13, 7.09, 6.858, -43.515, 38.385, plastic, amber,
      power_part,
    ),
  )
  .add_body(
    envelope_box(
      "pcb_signal_left", 7.9, 7.6, 8.18, -17.78, -46.74, 39.22, plastic, natural,
      signal_part,
    ),
  )
  .add_body(
    envelope_box(
      "pcb_signal_right", 7.9, 7.6, 8.18, 17.78, -46.74, 39.22, plastic, natural,
      signal_part,
    ),
  )
  .add_body(
    envelope_box(
      "pcb_header", 2.54, 5.09, 12.64, 17.653, -40.005, 36.91, plastic, black, header_part,
    ),
  )
  .add_body(
    envelope_box(
      "pcb_cap_lower",
      7.3,
      7.02,
      7.7,
      -15.49,
      -37.72,
      36.08,
      @urdf.Density::g_per_cm3(1.0),
      can,
      cap_part,
    ),
  )
  .add_body(
    envelope_box(
      "pcb_cap_upper",
      7.02,
      7.3,
      7.7,
      -17.653,
      3.316,
      45.38,
      @urdf.Density::g_per_cm3(1.0),
      can,
      cap_part,
    ),
  )
  .add_body(
    envelope_box(
      "pcb_inductor",
      5.49,
      5.5,
      3.0,
      -11.049,
      -5.08,
      43.03,
      @urdf.Density::g_per_cm3(3.0),
      ferrite,
      inductor_part,
    ),
  )
  .add_body(
    envelope_box(
      "pcb_mcu",
      8.99,
      8.99,
      1.61,
      10.265,
      -8.345,
      42.325,
      @urdf.Density::g_per_cm3(1.8),
      black,
      ic_part,
    ),
  )
  .add_body(
    envelope_box(
      "pcb_driver",
      9.9,
      9.9,
      1.0,
      -6.319,
      -12.796,
      41.98,
      @urdf.Density::g_per_cm3(1.8),
      black,
      ic_part,
    ),
  )
  .add_body(
    envelope_box(
      "pcb_can",
      3.0,
      3.0,
      1.0,
      16.764,
      -15.24,
      42.03,
      @urdf.Density::g_per_cm3(1.8),
      black,
      ic_part,
    ),
  )
  .add_body(
    envelope_box(
      "pcb_crystal",
      2.64,
      3.3,
      0.81,
      11.516,
      -0.717,
      41.935,
      @urdf.Density::g_per_cm3(2.6),
      black,
      ic_part,
    ),
  )
  .add_body(
    envelope_box(
      "pcb_encoder",
      3.9,
      4.9,
      1.58,
      0.0,
      0.0,
      42.49,
      @urdf.Density::g_per_cm3(1.8),
      black,
      ic_part,
    ),
  )
  .add_body(
    envelope_box(
      "pcb_diode",
      3.25,
      3.25,
      1.43,
      -15.232,
      -6.723,
      42.255,
      @urdf.Density::g_per_cm3(1.8),
      black,
      ic_part,
    ),
  )
  .add_port(
    @cad.Port::new(
      "power",
      @cad.PortKind::Power,
      spec="24 V, 20 A (2x XT30PW-M)",
    ),
  )
  .add_port(@cad.Port::new("can", @cad.PortKind::Bus, spec="CAN 2.0B"))
  .add_port(
    @cad.Port::new("motor", @cad.PortKind::Power, spec="3-phase, DRV8323"),
  )
  .add_port(
    @cad.Port::new(
      "encoder",
      @cad.PortKind::Sensor,
      spec="MT6816, 14-bit magnetic, SPI/ABZ",
    ),
  )
  .with_sensor(
    @cad.SensorSpec::new(
      @cad.SensorKind::Encoder,
      model="MT6816",
      interface="SPI/ABZ",
      voltage_v=3.3,
      current_ma=12.0,
      range="360 deg",
      resolution="14-bit (0.022 deg)",
    ),
  )
}

///|
/// Clearance between two exploded layers, in millimeters.
const EXPLODE_GAP : Double = 10.0

///|
/// Slide of the side-mounted controller out through the housing's -Y opening,
/// in millimeters. The thermal pads travel with the board they are bonded to.
const EXPLODE_SLIDE_Y : Double = -135.0

///|
/// One purchased screw group. The fastener schedule, the BOM and the exploded
/// stack all read this table, so a host or insertion direction cannot drift
/// between them.
pub(all) struct ScrewGroup {
  /// Canonical schedule key for this screw group; also used as the fastener name in the BOM.
  schedule_name : String
  /// Part number of the purchased screw (e.g. ISO 4762 designation).
  part_number : String
  /// Human-readable description of the screw (size, head type, drive).
  description : String
  /// Glob prefix matched against scene-graph node names to find this group's instances (expanded with `_*`).
  node_pattern : String
  /// Fully qualified node name this group clamps.
  host : String
  /// Part the shank passes through before reaching the host.
  through : String
  /// Number of screws in the group.
  quantity : Int32
  /// Screw length under the head, in millimeters.
  length_mm : Double
  /// Recommended tightening torque, in newton-meters.
  torque_nm : Double
  /// Purchase price per screw, in US dollars.
  unit_cost_usd : Double
  /// Assembly-guide reference keys listing where this screw group is used.
  references : Array[String]
  /// Why the group sits where it does in the exploded view.
  reason : String
}

///|
fn krc_screw_groups() -> Array[ScrewGroup] {
  [
    {
      schedule_name: "housing_m3x16_screws",
      part_number: "ISO4762-M3x16",
      description: "ISO 4762 socket head cap screw M3 x 16 mm",
      node_pattern: "krc_housing_m3x16",
      host: "krc_custom_motor_custom_motor",
      through: "krc_housing_bearing_top",
      quantity: 3,
      length_mm: 16.0,
      torque_nm: 0.6,
      unit_cost_usd: 0.35,
      references: ["housing"],
      reason: "internal stator/core screws travel with the vendored motor unit",
    },
    {
      schedule_name: "housing_m3x8_screws",
      part_number: "ISO4762-M3x8",
      description: "ISO 4762 socket head cap screw M3 x 8 mm",
      node_pattern: "krc_housing_m3x8",
      host: "krc_custom_motor_custom_motor",
      through: "krc_cover_insert_d5",
      quantity: 3,
      length_mm: 8.0,
      torque_nm: 0.6,
      unit_cost_usd: 0.30,
      references: ["housing"],
      reason: "flange screws into the cover D5 inserts hold the motor in place",
    },
    {
      schedule_name: "rotor_m3x30_screws",
      part_number: "ISO4762-M3x30",
      description: "ISO 4762 socket head cap screw M3 x 30 mm",
      node_pattern: "krc_rotor_m3x30",
      host: "krc_custom_motor_custom_motor",
      through: "krc_rotor_eccentric_shaft",
      quantity: 2,
      length_mm: 30.0,
      torque_nm: 0.6,
      unit_cost_usd: 0.55,
      references: ["custom_motor"],
      reason: "clamp the eccentric shaft to the motor; heads sit on the shaft top",
    },
    {
      schedule_name: "output_m3x17_21_screws",
      part_number: "SHOULDER-M3-17-21",
      description: "M3 shoulder bolt, 17 mm shoulder / 21 mm thread",
      node_pattern: "krc_output_m3x17_21",
      host: "krc_output_output_body_top",
      through: "krc_output_output_body_bottom",
      quantity: 6,
      length_mm: 21.0,
      torque_nm: 0.6,
      unit_cost_usd: 2.0,
      references: ["output_body_top"],
      reason: "shoulder bolts carry the disks and thread into the output hub",
    },
    {
      schedule_name: "ring_m3x45_screws",
      part_number: "ISO4762-M3x45",
      description: "ISO 4762 socket head cap screw M3 x 45 mm",
      node_pattern: "krc_ring_gear_m3x45",
      host: "krc_ring_gear_housing_in",
      through: "krc_housing_front_housing_front",
      quantity: 6,
      length_mm: 45.0,
      torque_nm: 0.6,
      unit_cost_usd: 0.80,
      references: ["ring_gear"],
      reason: "long bolts clamp the two ring-housing halves together",
    },
    {
      schedule_name: "cover_m3x5_screws",
      part_number: "ISO4762-M3x5",
      description: "ISO 4762 socket head cap screw M3 x 5 mm",
      node_pattern: "krc_cover_m3x5",
      host: "krc_cover_fan_cover",
      through: "krc_cover_fan",
      quantity: 2,
      length_mm: 5.0,
      torque_nm: 0.6,
      unit_cost_usd: 0.25,
      references: ["fan_cover"],
      reason: "short screws hold the fan retaining plate in the cover dish",
    },
  ]
}

///|
/// Looks up one screw group by schedule name. Aborts on a typo so the fastener
/// schedule and the exploded stack cannot silently disagree.
fn screw_group(name : String) -> ScrewGroup {
  for g in krc_screw_groups() {
    if g.schedule_name == name {
      return g
    }
  }

  //
  abort("error: unknown KRC screw group " + name)
}

///|
/// The exploded view's ordered layers. Every layer carries a label and a
/// reason, so `plan_json()` emits them into `explode-plan.json`. Screw
/// layers read their host and reason from `krc_screw_groups()`;
/// `diagnostics()` validates every one.
fn krc_explode_stack() -> @cad.ExplodeStack {
  let m3x16 = screw_group("housing_m3x16_screws")
  let m3x8 = screw_group("housing_m3x8_screws")
  let m3x30 = screw_group("rotor_m3x30_screws")
  let shoulder = screw_group("output_m3x17_21_screws")
  let m3x45 = screw_group("ring_m3x45_screws")
  let m3x5 = screw_group("cover_m3x5_screws")

  //
  @cad.ExplodeStack::z_axis(anchor="krc_cover_cover_body", gap_mm=EXPLODE_GAP)
  .group(
    @cad.ExplodeLayer::new(label="cover d4 inserts", patterns=[
      "krc_cover_insert_d4_*",
    ])
    .glob()
    .with_color(@step_cad.Rgb::new(0.95, 0.75, 0.10))
    .with_reason("pressed into the cover dish")
    .with_host("krc_cover_cover_body"),
  )
  .group(
    @cad.ExplodeLayer::new(label="cover d5 inserts", patterns=[
      "krc_cover_insert_d5_*",
    ])
    .glob()
    .with_color(@step_cad.Rgb::new(0.95, 0.75, 0.10))
    .with_reason("threaded seats for the motor flange screws")
    .with_host("krc_cover_cover_body"),
  )
  .group(
    @cad.ExplodeLayer::new(label="fan", patterns=["krc_cover_fan"])
    .exact()
    .with_color(@step_cad.Rgb::new(0.30, 0.30, 0.34))
    .with_reason("cooling fan lifted out of its pocket")
    .with_host("krc_cover_cover_body"),
  )
  .group(
    @cad.ExplodeLayer::new(label="fan cover", patterns=["krc_cover_fan_cover"])
    .exact()
    .with_color(@step_cad.Rgb::new(0.42, 0.42, 0.48))
    .with_reason("retaining plate over the fan")
    .with_host("krc_cover_fan"),
  )
  .group(
    @cad.ExplodeLayer::new(label="cover m3x5 screws", patterns=[
      m3x5.node_pattern + "_*",
    ])
    .glob()
    .with_color(@step_cad.Rgb::new(0.20, 0.45, 0.90))
    .with_reason(m3x5.reason)
    .with_host(m3x5.host),
  )
  .group(
    @cad.ExplodeLayer::new(label="controller", patterns=[
      "krc_pcb_*", "krc_thermal_pad_*",
    ])
    .glob()
    .with_color(@step_cad.Rgb::new(0.05, 0.38, 0.16))
    .with_slide((0.0, EXPLODE_SLIDE_Y, 0.0))
    .with_reason(
      "board and bonded thermal pads leave through the -Y side opening",
    ),
  )
  .group(
    @cad.ExplodeLayer::new(label="motor core", patterns=[
      "krc_custom_motor_*",
      m3x16.node_pattern + "_*",
    ])
    .glob()
    .with_color(@step_cad.Rgb::new(0.22, 0.24, 0.28))
    .with_reason(m3x16.reason)
    .with_host(m3x16.host),
  )
  .group(
    @cad.ExplodeLayer::new(label="motor m3x8 flange screws", patterns=[
      m3x8.node_pattern + "_*",
    ])
    .glob()
    .with_color(@step_cad.Rgb::new(0.20, 0.45, 0.90))
    .with_reason(m3x8.reason)
    .with_host(m3x8.host),
  )
  .group(
    @cad.ExplodeLayer::new(label="top bearing", patterns=[
      "krc_housing_bearing_top",
    ])
    .exact()
    .with_color(@step_cad.Rgb::new(0.80, 0.80, 0.84))
    .with_reason("6703 bearing lifted off the motor hub"),
  )
  .group(
    @cad.ExplodeLayer::new(label="output shoulder bolts", patterns=[
      shoulder.node_pattern + "_*",
      "krc_output_output_bush_*",
    ])
    .glob()
    .with_color(@step_cad.Rgb::new(0.20, 0.45, 0.90))
    .with_reason(shoulder.reason)
    .with_host(shoulder.host),
  )
  .group(
    @cad.ExplodeLayer::new(label="output carrier", patterns=[
      "krc_output_output_body_bottom",
    ])
    .exact()
    .with_color(@step_cad.Rgb::new(0.10, 0.72, 0.85))
    .with_reason("carrier disc the shoulder bolts pass through"),
  )
  .group(
    @cad.ExplodeLayer::new(label="inner 6810 bearing", patterns=[
      "bearing_50_65_in_*",
    ])
    .glob()
    .with_color(@step_cad.Rgb::new(0.80, 0.80, 0.84))
    .with_reason("bearing lifted off the carrier it rides on")
    .with_host("krc_output_output_body_bottom"),
  )
  .group(
    @cad.ExplodeLayer::new(label="KRC-HOUSING-IN", patterns=[
      "krc_ring_gear_housing_in",
    ])
    .exact()
    .with_color(@step_cad.Rgb::new(0.22, 0.24, 0.28))
    .with_reason("inner cup that houses the bearing, lifted off above it")
    .with_host("bearing_50_65_in"),
  )
  .group(
    @cad.ExplodeLayer::new(label="eccentric shaft", patterns=[
      "krc_rotor_eccentric_shaft", "krc_rotor_rotor_bearing_*",
    ])
    .glob()
    .with_color(@step_cad.Rgb::new(0.72, 0.72, 0.78))
    .with_reason(
      "shaft lifts out with its four 6703 rotor bearings still on it",
    ),
  )
  .group(
    @cad.ExplodeLayer::new(label="shaft m3x30 screws", patterns=[
      m3x30.node_pattern + "_*",
    ])
    .glob()
    .with_color(@step_cad.Rgb::new(0.20, 0.45, 0.90))
    .with_reason(m3x30.reason)
    .with_host(m3x30.through),
  )
  .group(
    @cad.ExplodeLayer::new(label="disk 1", patterns=["krc_disk1_*"])
    .glob()
    .with_color(@step_cad.Rgb::new(0.95, 0.55, 0.15))
    .with_reason("lower nine-lobe cycloidal disk"),
  )
  .group(
    @cad.ExplodeLayer::new(label="disk 2", patterns=["krc_disk2_*"])
    .glob()
    .with_color(@step_cad.Rgb::new(0.15, 0.65, 0.95))
    .with_reason("upper nine-lobe cycloidal disk"),
  )
  .group(
    @cad.ExplodeLayer::new(label="ring pins", patterns=[
      "krc_ring_gear_ring_pin_*", "krc_ring_gear_ring_bush_*",
    ])
    .glob()
    .with_color(@step_cad.Rgb::new(0.72, 0.72, 0.78))
    .with_reason("ring pins stay in their bushings"),
  )
  .group(
    @cad.ExplodeLayer::new(label="KRC-HOUSING-FRONT", patterns=[
      "krc_housing_front_*",
    ])
    .glob()
    .with_color(@step_cad.Rgb::new(0.22, 0.24, 0.28))
    .with_reason("front dish lifted off the ring pins"),
  )
  .group(
    @cad.ExplodeLayer::new(label="front 6810 bearing", patterns=[
      "bearing_50_65_front_*",
    ])
    .glob()
    .with_color(@step_cad.Rgb::new(0.80, 0.80, 0.84))
    .with_reason("front output bearing lifted out of the front dish"),
  )
  .group(
    @cad.ExplodeLayer::new(label="output inserts", patterns=[
      "krc_output_insert_m3_*",
    ])
    .glob()
    .with_color(@step_cad.Rgb::new(0.95, 0.75, 0.10))
    .with_reason("heat-set inserts lifted out of the output hub")
    .with_host("krc_output_output_body_top"),
  )
  .group(
    @cad.ExplodeLayer::new(label="KRC-OUTPUT-TOP", patterns=[
      "krc_output_output_body_top",
    ])
    .exact()
    .with_color(@step_cad.Rgb::new(0.10, 0.72, 0.85))
    .with_reason("printed output hub"),
  )
  .group(
    @cad.ExplodeLayer::new(label="ring m3x45 screws", patterns=[
      m3x45.node_pattern + "_*",
    ])
    .glob()
    .with_color(@step_cad.Rgb::new(0.20, 0.45, 0.90))
    .with_reason(m3x45.reason)
    .with_host(m3x45.host),
  )
}

///|
/// A display-only exploded view built from the assembled design. The stack
/// declares every layer's offset, slide, host and role color, so `apply()` is
/// the whole writer; strict diagnostics reject a mis-specified stack.
fn exploded_design(
  design : @step_cad.Design,
  name~ : String,
) -> @step_cad.Design {
  let applied = krc_explode_stack().apply(design) catch {
    @cad.ExplodeError(msg) =>
      @common.report_failure(
        @common.json_errors_flag(),
        @common.EXIT_FAILURE,
        "explode_failed",
        [msg],
      )
  }
  let mut out = @step_cad.Design::new(
    name~,
    description="Exploded, color-coded view",
  )
  for node in applied.nodes() {
    out = out.add(node)
  }

  //
  out
}

///|
/// Adds the fastener schedule for the imported screw and bearing compounds so
/// the BOM and assembly guide carry the right purchased quantities.
fn add_fasteners(comp : @cad.Component) -> @cad.Component {
  let mut out = comp
  for g in krc_screw_groups() {
    let part = @cad.PartMeta::new(
      g.part_number,
      description=g.description,
      material="steel",
      process="purchased",
      unit_cost_usd=g.unit_cost_usd,
    )
    out = out.add_fastener(
      @cad.Fastener::new(
        g.schedule_name,
        @cad.FastenerKind::Screw,
        thread="M3",
        length_mm=g.length_mm,
        engagement_mm=4.0,
        quantity=g.quantity,
        torque_nm=g.torque_nm,
        references=g.references,
        part=Some(part),
        host=g.host,
      ),
    )
  }

  //
  out
}

///|
async fn main {
  let base_spec = {
    "explode": @cli.flag(
      help="Write an exploded, color-coded view instead of the assembled STEP",
    ),
  }
  let spec = @common.with_output_args(base_spec)
  let args = @common.parse_args(
    spec,
    prog="14-krc-actuator",
    description="KRC Actuator: 10:1 cycloidal direct-drive actuator module.",
  )
  let output = @common.output_paths(args)
  let explode = args.flag("explode")

  // Exact upstream mechanical parts. The custom motor core (housing, stator
  // lamination, windings, rotor bell and magnet ring) is one vendored STEP.
  let custom_motor_text = vendor_step("krc-custom-motor")
  let fan_text = vendor_step("krc-fan")

  let alu = @urdf.Density::aluminum_6061()
  let steel = @urdf.Density::steel()
  let bronze = @urdf.Density::g_per_cm3(8.8)
  let brass = @urdf.Density::brass()
  let bearing_part = @cad.PartMeta::new(
    "BEARING-6703",
    description="6703-2RS thin-section bearing, 17 x 23 x 4 mm",
    supplier="KRC Robot",
    supplier_url="https://github.com/KoshiroRobot/KRC-Actuator",
    material="bearing steel",
    process="purchased",
    unit_cost_usd=1.5,
  )
  let bearing_color = @step_cad.Rgb::new(0.80, 0.80, 0.84)
  let screw_blue = @step_cad.Rgb::new(0.20, 0.45, 0.90)
  let insert_color = @step_cad.Rgb::new(0.95, 0.75, 0.10)
  let insert_part = @cad.PartMeta::new(
    "INSERT-M3",
    description="M3 heat-set insert, 4 mm OD x 3 mm long",
    supplier="KRC Robot",
    supplier_url="https://github.com/KoshiroRobot/KRC-Actuator",
    material="brass",
    process="purchased",
    unit_cost_usd=0.05,
  )
  let shoulder_part = @cad.PartMeta::new(
    "SHOULDER-M3-17-21",
    description="M3 shoulder bolt, 17 mm shoulder / 21 mm thread",
    supplier="KRC Robot",
    supplier_url="https://github.com/KoshiroRobot/KRC-Actuator",
    material="alloy steel",
    process="purchased",
    unit_cost_usd=2.0,
  )
  let shaft_part = @cad.PartMeta::new(
    "KRC-ECCENTRIC-SHAFT",
    description="Eccentric shaft with two journals 180 degrees phased",
    supplier="KRC Robot",
    supplier_url="https://github.com/KoshiroRobot/KRC-Actuator",
    material="hardened steel",
    process="CNC machined",
  )

  let housing = @cad.Component::new(
      "krc_housing",
      description="CNC outrunner housing bolt pattern and bottom bearing",
    )
    .add_body(
      parametric_m3_screw_body(
        "m3x16_1", 16.0, 21.9925, -12.6975, 56.5, true, screw_blue,
      ),
    )
    .add_body(
      parametric_m3_screw_body(
        "m3x16_2", 16.0, 0.0, 25.395, 56.5, true, screw_blue,
      ),
    )
    .add_body(
      parametric_m3_screw_body(
        "m3x16_3", 16.0, -21.993, -12.6975, 56.5, true, screw_blue,
      ),
    )
    .add_body(
      parametric_m3_screw_body(
        "m3x8_1", 8.0, 0.0, 50.45, 39.552, true, screw_blue,
      ),
    )
    .add_body(
      parametric_m3_screw_body(
        "m3x8_2", 8.0, -43.691, -25.225, 39.552, true, screw_blue,
      ),
    )
    .add_body(
      parametric_m3_screw_body(
        "m3x8_3", 8.0, 43.691, -25.225, 39.552, true, screw_blue,
      ),
    )
    .add_body(
      bearing_ring_body(
        "bearing_top", 0.0, 0.0, 56.0, steel, bearing_color, bearing_part,
      ),
    )
    .add_mate_mm_deg("rotor_axis", z=ROTOR_AXIS_Z)
    .add_mate_mm_deg("output_axis", z=OUTPUT_AXIS_Z)

  let custom_motor = @cad.Component::new(
      "krc_custom_motor",
      description="Custom 42-pole outrunner core: CNC housing, laminated stator, windings, rotor bell and magnets (one vendored STEP)",
    )
    .add_body(
      krc_body(
        "custom_motor",
        "krc-custom-motor",
        custom_motor_text,
        "Custom KRC outrunner motor core: CNC housing, stator lamination, 24-coil winding set, rotor bell and 42-pole magnet ring",
        "mixed (aluminum / silicon steel / copper / NdFeB)",
        @urdf.Density::g_per_cm3(5.346),
        @step_cad.Rgb::new(0.22, 0.24, 0.28),
        "KRC-CUSTOM-MOTOR",
        volume_mm3=80871.519,
      ),
    )
    .add_port(
      @cad.Port::new("phases", @cad.PortKind::Power, spec="3-phase WYE"),
    )

  let rotor = @cad.Component::new(
      "krc_rotor",
      description="Eccentric shaft and bearing stack (the bell and magnets live in the vendored motor core)",
    )
    .add_body(
      bearing_ring_body(
        "rotor_bearing_lower", 0.0, 0.0, 69.5, steel, bearing_color, bearing_part,
      ),
    )
    .add_body(
      bearing_ring_body(
        "rotor_bearing_disk1",
        DISK1_AXIS_X,
        DISK1_AXIS_Y,
        76.5,
        steel,
        bearing_color,
        bearing_part,
      ),
    )
    .add_body(
      bearing_ring_body(
        "rotor_bearing_disk2",
        DISK2_AXIS_X,
        DISK2_AXIS_Y,
        83.5,
        steel,
        bearing_color,
        bearing_part,
      ),
    )
    .add_body(
      bearing_ring_body(
        "rotor_bearing_upper", 0.0, 0.0, 90.5, steel, bearing_color, bearing_part,
      ),
    )
    .add_body(
      parametric_m3_screw_body(
        "m3x30_1",
        30.0,
        -SHAFT_SCREW_X,
        -SHAFT_SCREW_Y,
        90.5,
        true,
        screw_blue,
      ),
    )
    .add_body(
      parametric_m3_screw_body(
        "m3x30_2",
        30.0,
        SHAFT_SCREW_X,
        SHAFT_SCREW_Y,
        90.5,
        true,
        screw_blue,
      ),
    )
    .add_body(
      eccentric_shaft_body(
        steel,
        @step_cad.Rgb::new(0.72, 0.72, 0.78),
        shaft_part,
      ),
    )
    .add_mate_mm_deg("axis", z=ROTOR_AXIS_Z)
    .add_mate_mm_deg(
      "disk1_axis",
      x=DISK1_AXIS_X,
      y=DISK1_AXIS_Y,
      z=DISK1_AXIS_Z,
    )
    .add_mate_mm_deg(
      "disk2_axis",
      x=DISK2_AXIS_X,
      y=DISK2_AXIS_Y,
      z=DISK2_AXIS_Z,
    )

  let disk1_part = @cad.PartMeta::new(
    "KRC-DISK1",
    description="Nine-lobe cycloidal disk 1 (lower eccentric)",
    supplier="KRC Robot",
    supplier_url="https://github.com/KoshiroRobot/KRC-Actuator",
    material="hardened steel",
    process="CNC machined",
  )
  let disk2_part = @cad.PartMeta::new(
    "KRC-DISK2",
    description="Nine-lobe cycloidal disk 2 (upper eccentric)",
    supplier="KRC Robot",
    supplier_url="https://github.com/KoshiroRobot/KRC-Actuator",
    material="hardened steel",
    process="CNC machined",
  )
  // Nine lobes, ten ring pins, e = 2.4. The source outer crest sets are
  // 39.27 deg + 40k (disk 1) and 19.27 deg + 40k (disk 2); the library outline
  // places its crest at 180 + lobe_phase, hence 19.27 and 39.27 degrees.
  let disk1 = @cad.Component::new("krc_disk1", description="Cycloidal disk 1")
    .add_bodies(
      cycloidal_disk_bodies(
        "disk1",
        38.5,
        19.27,
        5.0,
        19.13,
        true,
        DISK1_AXIS_X,
        DISK1_AXIS_Y,
        76.5,
        steel,
        @step_cad.Rgb::new(0.95, 0.55, 0.15),
        disk1_part,
        16465.55,
      ),
    )
    .add_mate_mm_deg("axis", x=DISK1_AXIS_X, y=DISK1_AXIS_Y, z=DISK1_AXIS_Z)

  let disk2 = @cad.Component::new("krc_disk2", description="Cycloidal disk 2")
    .add_bodies(
      cycloidal_disk_bodies(
        "disk2",
        38.6,
        39.27,
        4.9,
        19.13,
        false,
        DISK2_AXIS_X,
        DISK2_AXIS_Y,
        82.5,
        steel,
        @step_cad.Rgb::new(0.15, 0.65, 0.95),
        disk2_part,
        16684.29,
      ),
    )
    .add_mate_mm_deg("axis", x=DISK2_AXIS_X, y=DISK2_AXIS_Y, z=DISK2_AXIS_Z)

  let pin_part = @cad.PartMeta::new(
    "KRC-RING-PIN",
    description="3 x 22 mm hardened steel ring pin",
    supplier="KRC Robot",
    supplier_url="https://github.com/KoshiroRobot/KRC-Actuator",
    material="hardened steel",
    process="purchased",
    unit_cost_usd=1.0,
  )
  let bushing_part = @cad.PartMeta::new(
    "BUSH-5-3-5",
    description="5 x 3 x 5 mm bronze bushing",
    supplier="KRC Robot",
    supplier_url="https://github.com/KoshiroRobot/KRC-Actuator",
    material="bronze",
    process="purchased",
    unit_cost_usd=0.4,
  )
  let pin_color = @step_cad.Rgb::new(0.72, 0.72, 0.78)
  let bush_color = @step_cad.Rgb::new(0.80, 0.55, 0.30)
  let out_bush_color = @step_cad.Rgb::new(0.72, 0.48, 0.26)
  let housing_in_part = @cad.PartMeta::new(
    "KRC-HOUSING-IN",
    description="CNC inner cycloidal ring housing: 108.6 mm cup with 92 mm bore, 65.08 mm output bearing seat, ten ring-pin holes, and six M3x45 clearance holes",
    supplier="KRC Robot",
    supplier_url="https://github.com/KoshiroRobot/KRC-Actuator",
    material="7075-T6 aluminum",
    process="CNC machined",
  )
  let housing_front_part = @cad.PartMeta::new(
    "KRC-HOUSING-FRONT",
    description="CNC front housing: 108.6 mm dish with toroidal rim, twelve-lobed stator cavity, 65.08 mm bearing seat, and six flat-sided M3x45 bosses",
    supplier="KRC Robot",
    supplier_url="https://github.com/KoshiroRobot/KRC-Actuator",
    material="7075-T6 aluminum",
    process="CNC machined",
  )
  let housing_color = @step_cad.Rgb::new(0.22, 0.24, 0.28)
  // The two Ø65 x Ø50 x 7 mm (6810) bearings from the sibling parametric
  // catalog. They seat on the front housing and inner housing shoulders.
  let bearing_in = @components.ball_bearing(
    name="bearing_50_65_in",
    designation="6810",
  )
  let bearing_front = @components.ball_bearing(
    name="bearing_50_65_front",
    designation="6810",
  )
  let housing_front = @cad.Component::new(
      "krc_housing_front",
      description="Front housing with the 65.08 mm output bearing seat",
    )
    .add_body(housing_front_body(alu, housing_color, housing_front_part))
    .add_mate_mm_deg("mount", z=75.5)
    .add_mate_mm_deg("bearing_front_center", z=93.5)
    .attach(
      "krc_bearing_front_joint",
      parent_mate="bearing_front_center",
      bearing_front,
      child_mate="center",
      spec=@cad.JointSpec::fixed(),
    )
  let mut ring_gear = @cad.Component::new(
      "krc_ring_gear",
      description="Cycloidal ring housing with ten ring pins and bearing seats",
    )
    .add_body(housing_in_body(alu, housing_color, housing_in_part))
    .add_mate_mm_deg("origin")
    .add_mate_mm_deg("bearing_in_center", z=70.5)
    .add_mate_mm_deg("housing_front_seat", z=75.5)
    .attach(
      "krc_bearing_in_joint",
      parent_mate="bearing_in_center",
      bearing_in,
      child_mate="center",
      spec=@cad.JointSpec::fixed(),
    )
    .attach(
      "krc_housing_front_joint",
      parent_mate="housing_front_seat",
      housing_front,
      child_mate="mount",
      spec=@cad.JointSpec::fixed(),
    )
  // Six M3 x 45 mm screws on a 50.65 mm circle at 60-degree spacing.
  let m3x45_seats : Array[(Double, Double)] = [
    (50.65, 0.0),
    (25.325, 43.864),
    (-25.325, 43.864),
    (-50.65, 0.0),
    (-25.325, -43.864),
    (25.325, -43.864),
  ]
  for i in 0..<6 {
    let (sx, sy) = m3x45_seats[i]
    ring_gear = ring_gear.add_body(
      parametric_m3_screw_body(
        "m3x45_\{i + 1}",
        45.0,
        sx,
        sy,
        85.0,
        true,
        screw_blue,
      ),
    )
  }
  // Ten 3 x 22 mm ring pins on a 38.5 mm circle. Each carries two 5 x 3 x 5 mm
  // bushings at z = 76.5..81.5 and 82.5..87.5.
  for i in 0..<10 {
    let angle = 2.0 * @math.PI * i.to_double() / 10.0
    let px = 38.5 * @math.cos(angle)
    let py = 38.5 * @math.sin(angle)
    ring_gear = ring_gear
      .add_body(
        hardware_cylinder_body(
          "ring_pin_\{i + 1}",
          3.0,
          22.0,
          px,
          py,
          83.0,
          steel,
          pin_color,
          pin_part,
        ),
      )
      .add_body(
        hardware_tube_body(
          "ring_bush_lower_\{i + 1}",
          5.0,
          3.0,
          5.0,
          px,
          py,
          79.0,
          bronze,
          bush_color,
          bushing_part,
        ),
      )
      .add_body(
        hardware_tube_body(
          "ring_bush_upper_\{i + 1}",
          5.0,
          3.0,
          5.0,
          px,
          py,
          85.0,
          bronze,
          bush_color,
          bushing_part,
        ),
      )
  }

  // The output hub is split into the two printable parts of the upstream
  // assembly: the lower carrier disc (printed as modeled) and the upper hub
  // (printed upside down, so the 54 mm flange sits on the bed and no support
  // is needed under the flange shoulder).
  let output_bottom_part = @cad.PartMeta::new(
    "KRC-OUTPUT-BOTTOM",
    description="FDM output carrier disc, 54 mm OD x 10 mm: 6x M3 shoulder-bolt counterbores with 0.2 mm zero-support bridge floors and a stepped 21/23.04/25.8 mm bore",
    material="carbon fiber nylon",
    process="3D print",
    notes="Print as modeled, 54 mm face down. The 0.2 mm floors over the six counterbores pop out with an M3 bolt.",
    print_bed_orient=@cad.PrintBedOrient::KeepAsIs,
  )
  let output_top_part = @cad.PartMeta::new(
    "KRC-OUTPUT-TOP",
    description="FDM output hub, 54 mm flange x 20 mm: six M3 heat-set insert bosses with blind clearance bores and a stepped 25.8/23.04/21 mm bore, printed upside down for zero supports",
    material="carbon fiber nylon",
    process="3D print",
    notes="Print upside down with the 54 mm flange on the bed: zero supports.",
    print_bed_orient=@cad.PrintBedOrient::RotateDeg(180.0, 0.0, 0.0),
  )
  let shoulder_seats = output_pin_centers()
  let output_bottom_cutters : Array[@step_cad.SceneNode] = []
  let output_top_cutters : Array[@step_cad.SceneNode] = []
  for i in 0..<6 {
    let (px, py) = shoulder_seats[i]
    // The Ø6 counterbore stops 0.2 mm below its shoulder so the printed bridge
    // layer seals it; an M3 bolt pops the diaphragm out through the Ø3.3 hole.
    output_bottom_cutters.push(
      cylinder_cutter("output_bottom_cbore_\{i + 1}", 6.0, 65.5, 71.3, px, py),
    )
    output_bottom_cutters.push(
      cylinder_cutter("output_bottom_hole_\{i + 1}", 3.3, 71.5, 75.5, px, py),
    )
    output_top_cutters.push(
      cylinder_cutter("output_top_cbore_\{i + 1}", 4.8, 88.5, 99.5, px, py),
    )
    output_top_cutters.push(
      cylinder_cutter("output_top_hole_\{i + 1}", 3.5, 99.5, 107.5, px, py),
    )
  }
  let output_color = @step_cad.Rgb::new(0.10, 0.72, 0.85)
  let mut output_hub = @cad.Component::new(
      "krc_output",
      description="Bolted cycloidal output hub, split into a printed carrier disc and a printed hub",
    )
    .add_body(
      printed_output_body(
        "output_body_bottom",
        output_bottom_profile(),
        output_bottom_cutters,
        14706.3775,
        65.5,
        75.5,
        10.5,
        27.0,
        @urdf.Density::carbon_fiber(),
        output_color,
        output_bottom_part,
      ),
    )
    .add_body(
      printed_output_body(
        "output_body_top",
        output_top_profile(),
        output_top_cutters,
        33678.0785,
        88.5,
        108.5,
        10.5,
        27.0,
        @urdf.Density::carbon_fiber(),
        output_color,
        output_top_part,
      ),
    )
  // Six shoulder bolts enter from below (head at z = 68.5..71.5) and run up
  // through the output carrier at the 20.5 mm pin circle.
  for i in 0..<6 {
    let (sx, sy) = shoulder_seats[i]
    output_hub = output_hub.add_body(
      parametric_m3_screw_body(
        "m3x17_21_\{i + 1}",
        35.0,
        sx,
        sy,
        71.5,
        false,
        screw_blue,
        part_override=Some(shoulder_part),
      ),
    )
  }
  // Six M3 heat-set inserts pressed into the top face of the output hub, at
  // the same 20.5 mm pin circle as the shoulder bolts.
  for i in 0..<6 {
    let (sx, sy) = shoulder_seats[i]
    output_hub = output_hub.add_body(
      insert_m3_body(
        "insert_m3_\{i + 1}",
        sx,
        sy,
        88.5,
        brass,
        insert_color,
        insert_part,
      ),
    )
  }
  // Six output pins on a 20.5 mm circle at 19.13 degrees, each with two
  // 5 x 3 x 5 mm bushings at z = 76.5..81.5 and 82.5..87.5 in the disk holes.
  for i in 0..<6 {
    let angle = (19.1301 + 60.0 * i.to_double()) * @math.PI / 180.0
    let px = 20.5 * @math.cos(angle)
    let py = 20.5 * @math.sin(angle)
    output_hub = output_hub
      .add_body(
        hardware_tube_body(
          "output_bush_lower_\{i + 1}",
          5.0,
          3.0,
          5.0,
          px,
          py,
          79.0,
          bronze,
          out_bush_color,
          bushing_part,
        ),
      )
      .add_body(
        hardware_tube_body(
          "output_bush_upper_\{i + 1}",
          5.0,
          3.0,
          5.0,
          px,
          py,
          85.0,
          bronze,
          out_bush_color,
          bushing_part,
        ),
      )
  }
  output_hub = output_hub.add_mate_mm_deg("axis", z=OUTPUT_AXIS_Z)

  // The cover is two physical parts: the dished lower cover body and the fan
  // retaining plate; the 40 mm fan is sandwiched between them.
  let cover_body_part = @cad.PartMeta::new(
    "KRC-COVER",
    description="CNC bottom cover, 108.6 mm dish with toroidal rim, 40.5 mm fan pocket, connector recess, wire slot, and three M3 insert bosses",
    supplier="KRC Robot",
    supplier_url="https://github.com/KoshiroRobot/KRC-Actuator",
    material="7075-T6 aluminum",
    process="CNC machined",
  )
  let fan_cover_part = @cad.PartMeta::new(
    "KRC-FAN-COVER",
    description="CNC fan retaining cover, 63.5 x 40 x 4 mm plate with 37.33 mm intake, two 9.5 mm locating bosses, and two M3 counterbores",
    supplier="KRC Robot",
    supplier_url="https://github.com/KoshiroRobot/KRC-Actuator",
    material="7075-T6 aluminum",
    process="CNC machined",
  )
  let mut cover = @cad.Component::new(
      "krc_cover",
      description="Bottom cover with 40 mm cooling fan and heat-set inserts",
    )
    .add_body(
      cover_body_body(
        alu,
        @step_cad.Rgb::new(0.22, 0.24, 0.28),
        cover_body_part,
      ),
    )
    .add_body(
      fan_cover_body(alu, @step_cad.Rgb::new(0.42, 0.42, 0.48), fan_cover_part),
    )
    .add_body(
      krc_body(
        "fan",
        "krc-fan",
        fan_text,
        "40 mm axial cooling fan",
        "PBT",
        @urdf.Density::g_per_cm3(1.3),
        @step_cad.Rgb::new(0.30, 0.30, 0.34),
        "FAN-40x40",
        process="purchased",
        supplier="generic",
        supplier_url="",
        unit_cost_usd=4.0,
        z_mm=-1.0,
      ),
    )
    .add_body(
      parametric_m3_screw_body(
        "m3x5_1",
        5.0,
        27.0,
        0.0,
        33.0,
        true,
        @step_cad.Rgb::new(0.20, 0.45, 0.90),
      ),
    )
    .add_body(
      parametric_m3_screw_body(
        "m3x5_2",
        5.0,
        -27.0,
        0.0,
        33.0,
        true,
        @step_cad.Rgb::new(0.20, 0.45, 0.90),
      ),
    )
  // Three 5 x 3 x 8 mm and two 4 x 3 x 5 mm heat-set inserts (exact tubes).
  // The cover link is authored in world coordinates, one mm below the local
  // cover frame.
  let insert_d5_part = @cad.PartMeta::new(
    "INSERT-M3-D5-L8",
    description="M3 heat-set insert, 5 mm OD x 8 mm",
    supplier="KRC Robot",
    supplier_url="https://github.com/KoshiroRobot/KRC-Actuator",
    material="brass",
    process="purchased",
    unit_cost_usd=0.08,
  )
  let insert_d4_part = @cad.PartMeta::new(
    "INSERT-M3-D4-L5",
    description="M3 heat-set insert, 4 mm OD x 5 mm",
    supplier="KRC Robot",
    supplier_url="https://github.com/KoshiroRobot/KRC-Actuator",
    material="brass",
    process="purchased",
    unit_cost_usd=0.06,
  )
  let insert_d5_xys : Array[(Double, Double)] = [
    (0.0, 50.45),
    (-43.691, -25.225),
    (43.691, -25.225),
  ]
  for i in 0..<3 {
    let (x, y) = insert_d5_xys[i]
    cover = cover.add_body(
      hardware_tube_body(
        "insert_d5_\{i + 1}",
        5.0,
        3.0,
        8.0,
        x,
        y,
        33.0,
        brass,
        insert_color,
        insert_d5_part,
      ),
    )
  }
  let insert_d4_xys : Array[(Double, Double)] = [(27.0, 0.0), (-27.0, 0.0)]
  for i in 0..<2 {
    let (x, y) = insert_d4_xys[i]
    cover = cover.add_body(
      hardware_tube_body(
        "insert_d4_\{i + 1}",
        4.0,
        3.0,
        5.0,
        x,
        y,
        28.5,
        brass,
        insert_color,
        insert_d4_part,
      ),
    )
  }

  // Seven gap-filler pads: one 38.6 x 6.0 x 0.35 mm strip under the power stage
  // and six 5.3 x 5.43 x 0.37 mm pads over the MOSFETs. All are exact boxes.
  let pad_part = @cad.PartMeta::new(
    "THERMAL-PAD",
    description="Silicone gap-filler thermal pads (1 strip + 6 power-stage pads)",
    supplier="generic",
    material="silicone",
    process="purchased",
    unit_cost_usd=1.0,
  )
  let pad_color = @step_cad.Rgb::new(0.45, 0.70, 0.95)
  let pad_density = @urdf.Density::g_per_cm3(2.0)
  let pad_box = fn(
    name : String,
    sx : Double,
    sy : Double,
    sz : Double,
    cx : Double,
    cy : Double,
    cz : Double,
    part : @cad.PartMeta,
  ) -> @cad.BodyPart {
    {
      ..@cad.BodyPart::box_mm(
        name,
        sx,
        sy,
        sz,
        density=pad_density,
        color=pad_color,
        x_mm=cx,
        y_mm=cy,
        z_mm=cz,
      ),
      part: Some(part),
    }
  }
  let thermal_pad = @cad.Component::new(
    "krc_thermal_pad",
    description="Silicone thermal pad between the controller and the housing",
  ).add_body(
    pad_box("thermal_pad_strip", 38.6, 6.0, 0.35, -1.3, -26.6, 39.725, pad_part),
  )
  let pad_xs : Array[Double] = [-17.78, -11.68, -4.32, 1.78, 9.14, 15.24]
  let thermal_pad = {
    let mut c = thermal_pad
    for i in 0..<6 {
      c = c.add_body(
        pad_box(
          "thermal_pad_mosfet_\{i + 1}",
          5.3,
          5.43,
          0.37,
          pad_xs[i],
          -26.485,
          42.815,
          pad_part.with_bom_quantity(0),
        ),
      )
    }
    c
  }

  let pcb = pcb_component()

  let mut assembly = housing
    .attach(
      "krc_custom_motor_joint",
      parent_mate="origin",
      custom_motor,
      child_mate="origin",
      spec=@cad.JointSpec::fixed(),
    )
    .attach(
      "krc_rotor_joint",
      parent_mate="rotor_axis",
      rotor,
      child_mate="axis",
      spec=@cad.JointSpec::continuous_limit(effort=3.0, velocity=300.0),
    )
    .attach(
      "krc_ring_gear_joint",
      parent_mate="origin",
      ring_gear,
      child_mate="origin",
      spec=@cad.JointSpec::fixed(),
    )
    .attach(
      "krc_output_joint",
      parent_mate="output_axis",
      output_hub,
      child_mate="axis",
      spec=@cad.JointSpec::continuous(
        limit=Some(@urdf.JointLimit::new(effort=30.0, velocity=40.0)),
        mimic=Some(
          @urdf.JointMimic::new("krc_rotor_joint", multiplier=OUTPUT_MIMIC),
        ),
      ),
    )
    .attach(
      "krc_cover_joint",
      parent_mate="origin",
      cover,
      child_mate="origin",
      spec=@cad.JointSpec::fixed(),
    )
    .attach(
      "krc_pcb_joint",
      parent_mate="origin",
      pcb,
      child_mate="origin",
      spec=@cad.JointSpec::fixed(),
    )
    .attach(
      "krc_thermal_pad_joint",
      parent_mate="origin",
      thermal_pad,
      child_mate="origin",
      spec=@cad.JointSpec::fixed(),
    )
    .attach_to(
      "krc_rotor",
      "krc_disk1_joint",
      parent_mate="disk1_axis",
      disk1,
      child_mate="axis",
      spec=@cad.JointSpec::continuous(
        limit=Some(@urdf.JointLimit::new(effort=30.0, velocity=40.0)),
        mimic=Some(
          @urdf.JointMimic::new("krc_rotor_joint", multiplier=DISK_MIMIC),
        ),
      ),
    )
    .attach_to(
      "krc_rotor",
      "krc_disk2_joint",
      parent_mate="disk2_axis",
      disk2,
      child_mate="axis",
      spec=@cad.JointSpec::continuous(
        limit=Some(@urdf.JointLimit::new(effort=30.0, velocity=40.0)),
        mimic=Some(
          @urdf.JointMimic::new("krc_rotor_joint", multiplier=DISK_MIMIC),
        ),
      ),
    )
  assembly = add_fasteners(assembly)
  assembly = assembly
    .add_control_binding(
      @cad.ControlBinding::new(
        "krc_rotor_joint",
        actuator="krc_pcb",
        channel="can0:1",
        gear_ratio=CYCLOIDAL_RATIO,
        soft_lower=Some(-10000.0),
        soft_upper=Some(10000.0),
      ),
    )
    .add_wire_run(
      @cad.WireRun::new(
        "motor_phases",
        from_component="krc_custom_motor",
        from_port="phases",
        to_component="krc_pcb",
        to_port="motor",
        gauge_awg=16,
        length_mm=40.0,
      ),
    )

  let positions : Map[String, Double] = Map([])

  // Build-package assembly/exploded STEPs bake boolean nodes into flat,
  // trimmed B-Rep so the animated glTF shows the real geometry.

  @common.write_output(
    assembly,
    output,
    joint_positions=positions,
    example_dir="examples/14-krc-actuator",
  )

  // The build package gets an exploded view; `--explode` also puts it in the
  // main --out file.
  let exploded_target = match output.build_package {
    Some(dir) => Some(dir + "/exploded.step")
    None =>
      if explode {
        Some("/tmp/14-krc-actuator-exploded.step")
      } else {
        None
      }
  }
  if exploded_target is Some(_) || explode {
    let design = assembly.to_design(
      joint_positions=positions,
      cap=output.assembly_detail_level(),
    )
    let stack = krc_explode_stack()
    let exploded = exploded_design(design, name="14-krc-actuator-exploded")
    let text = @common.baked_assembly_step_text(
      exploded,
      assembly_name="14-krc-actuator-exploded",
    )
    match exploded_target {
      Some(path) => @step_cad.write_text_file(text, Some(path))
      None => ()
    }
    if explode {
      match output.step {
        Some(path) => @step_cad.write_text_file(text, Some(path))
        None =>
          match output.view {
            Some(view_path) =>
              @common.write_view_artifact(
                exploded,
                view_path,
                output.json_errors,
              )
            None => ()
          }
      }
    }
    // Generated prose and machine-readable placement data live in the build
    // package, never in committed Markdown. `moon run scripts/check-explode --`
    // consumes these.
    match output.build_package {
      Some(dir) => {
        let declared = stack.to_offsets(design) catch {
          @cad.ExplodeError(msg) =>
            @common.report_failure(
              output.json_errors,
              @common.EXIT_FAILURE,
              "explode_failed",
              [msg],
            )
        }
        @step_cad.write_text_file(
          declared.to_json(),
          Some(dir + "/explode-offsets.json"),
        )
        @common.derive_explode_plan(dir, output.json_errors)
        if output.check_explode {
          let code = @process.run("moon", [
            "run", "scripts/check-explode", "--", dir,
          ])
          if code != 0 {
            @common.report_failure(
              output.json_errors,
              @common.EXIT_FAILURE,
              "explode_check_failed",
              ["explode plan validation failed"],
            )
          }
        }
      }
      None => ()
    }
  }
}
