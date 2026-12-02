///|
/// 13-home-blinds — Battery-powered ESP32 blind-tilt actuator for 2-inch
/// faux-wood Venetian blinds with cord tilt.
///
/// ## How it actually tilts the blind
///
/// The tilt cord of a 2-inch blind is one continuous loop that exits the
/// headrail as two parallel legs and is joined at the bottom by a breakaway
/// tassel. Pulling either leg rotates the tilt drum inside the headrail.
///
/// This pod replaces the pull-cord action: both legs are threaded through two
/// eyelets on the top of the pod, wrapped partway around a **dual-groove
/// capstan drum**, and each leg is anchored in its own groove (knotted through
/// a radial hole at the groove end). The two grooves wind in **opposite
/// senses**: rotating the drum one way reels leg A in while leg B pays out,
/// and reversing the motor does the opposite — exactly the motion a hand
/// would produce. The tassel is removed for the cords to anchor in the drum;
/// the exposed leg spans above the pod remain grippable and back-drive the
/// gearbox (it is fully backdrivable: a 4:1 herringbone planetary with a
/// low-resistance motor and a Hi-Z driver in sleep), so manual tilting works
/// with no power applied.
///
/// ## Drivetrain
///
/// BLDC motor -> steel sun shaft press-fit into the **print-in-place
/// herringbone planetary cartridge** (module 1.0, 12T sun / 4x 12T planets /
/// 36T ring, 4 elbows, straight from
/// `gmlewis/step/components/planetary`) -> printed carrier (integral planet
/// pins) -> DIN 7 steel Ø8 shaft -> 688-2RS bearing in the printed gear web ->
/// capstan drum clamped on the shaft. The ring gear is trapped between the
/// motor-side rib and the bolted gear web; a dab of CA on its outer diameter
/// anti-rotates it. 5010-360KV skips the gearbox (direct drive, 1:1).
///
/// ## Layout (X = into the room, +Y = left, Z up)
///
/// - Backplate against the jamb with two #8 wood screws; headrail clip on
///   top hooks over the headrail lip so the pod cannot swing.
/// - Drive bay (top): motor, gearbox, capstan, AS5600 magnet on the drum face.
/// - Electronics bay (bottom): battery cells, 2S BMS with USB-C exiting the
///   floor slot, ESP32-C3 + SimpleFOC Mini on standoffs, AS5600 in the cover.
///
/// ## Multi-motor support (`--motor micro3ph|a2212|5010`)
///
/// - `micro3ph` (default): CrocSee Micro 3-Phase generator (Ø30×14 mm) +
///   4:1 herringbone stage. Quietest; fine for typical faux-wood tilt torque.
/// - `a2212`: A2212 1000KV outrunner + 4:1 stage (deeper pod, more torque).
/// - `5010`: 5010-360KV pancake, direct drive (no gearbox), highest torque.
///
/// All electronics are sleep-current only (<100 µA) between moves.

///|
fn matte_white() -> @step_cad.Rgb {
  @step_cad.Rgb::new(0.95, 0.95, 0.94)
}

///|
fn soft_grey() -> @step_cad.Rgb {
  @step_cad.Rgb::new(0.76, 0.78, 0.80)
}

///|
fn alu_silver() -> @step_cad.Rgb {
  @step_cad.Rgb::new(0.80, 0.82, 0.85)
}

///|
fn steel_grey() -> @step_cad.Rgb {
  @step_cad.Rgb::new(0.58, 0.61, 0.65)
}

///|
fn copper_winding() -> @step_cad.Rgb {
  @step_cad.Rgb::new(0.78, 0.44, 0.16)
}

///|
fn gold_anodized() -> @step_cad.Rgb {
  @step_cad.Rgb::new(0.84, 0.66, 0.22)
}

///|
fn motor_black() -> @step_cad.Rgb {
  @step_cad.Rgb::new(0.14, 0.15, 0.17)
}

///|
fn cell_blue() -> @step_cad.Rgb {
  @step_cad.Rgb::new(0.18, 0.44, 0.78)
}

///|
fn pcb_green() -> @step_cad.Rgb {
  @step_cad.Rgb::new(0.12, 0.50, 0.26)
}

///|
fn pcb_purple() -> @step_cad.Rgb {
  @step_cad.Rgb::new(0.42, 0.22, 0.62)
}

///|
fn pcb_dark_blue() -> @step_cad.Rgb {
  @step_cad.Rgb::new(0.12, 0.24, 0.52)
}

///|
fn printed_part(
  part_number : String,
  description : String,
  material : String,
  cost_usd : Double,
) -> @cad.PartMeta {
  @cad.PartMeta::new(
    part_number,
    description~,
    supplier="in-house",
    material~,
    process="3D print",
    unit_cost_usd=cost_usd,
  )
}

///|
fn purchased_part(
  part_number : String,
  description : String,
  material : String,
  cost_usd : Double,
) -> @cad.PartMeta {
  @cad.PartMeta::new(
    part_number,
    description~,
    supplier="generic",
    material~,
    process="purchased",
    unit_cost_usd=cost_usd,
  )
}

///|
/// Supported brushless motor configurations from the user's on-hand motors.
#derive(Eq)
pub(all) enum BlindMotorKind {
  /// CrocSee Micro 3-Phase AC brushless generator (Ø30×14 mm, high-R low-KV).
  Micro3Ph
  /// QWinOut A2212 1000KV brushless outrunner (Ø27.5×26.5 mm).
  A2212
  /// 5010-360KV pancake brushless outrunner (Ø50×18 mm, direct-drive).
  Bldc5010
}

///|
/// Parses a CLI motor selector (`micro3ph`, `a2212`, or `5010`).
pub fn parse_motor_kind(s : String) -> BlindMotorKind? {
  match s.to_lower() {
    "micro3ph" | "micro" | "diy" | "generator" => Some(BlindMotorKind::Micro3Ph)
    "a2212" | "2212" => Some(BlindMotorKind::A2212)
    "5010" | "5010_360kv" | "5010-360kv" => Some(BlindMotorKind::Bldc5010)
    _ => None
  }
}

///|
/// Canonical CLI string for a motor kind.
pub fn motor_kind_name(kind : BlindMotorKind) -> String {
  match kind {
    Micro3Ph => "micro3ph"
    A2212 => "a2212"
    Bldc5010 => "5010"
  }
}

///|
/// Module (gear size) of the printed herringbone planetary stage.
let gear_module_mm : Double = 1.0

///|
/// Face width of the herringbone gear stage.
let gear_face_mm : Double = 6.5

///|
/// Tolerance applied to the herringbone flanks; 0.1 mm suits FDM PETG.
let gear_tolerance_mm : Double = 0.1

///|
/// Master parametric specification for the automated blind tilter.
///
/// Coordinate frame:
/// - `+X`: outward from the left window jamb (`X = 0` is the jamb plane).
/// - `+Y`: along the window (left +Y); the gear/capstan axis runs along X.
/// - `+Z`: vertical up.
pub(all) struct BlindsParams {
  /// Which on-hand brushless motor drives the tilter (selects the gearbox).
  motor : BlindMotorKind
  /// Pitch diameter of the cord drum that winds the tilt cords, in millimetres.
  capstan_pitch_diam_mm : Double
  /// Axial width of the drum barrel (cord grip width), excluding flanges.
  capstan_width_mm : Double
  /// Diameter of the blind tilt cord, in millimetres.
  cord_diam_mm : Double
  /// Total linear travel of each cord leg from one extreme of tilt to the other.
  cord_travel_mm : Double
  /// Spacing between the two cord legs where they enter the pod (the
  /// headrail tilt-cord exit spacing), in millimetres.
  cord_leg_spacing_mm : Double
  /// Wall thickness of the 3D-printed housing, in millimetres.
  wall_thickness_mm : Double
  /// When true, also attach a reference 2-inch blind headrail/slat assembly
  /// (context geometry, not part of the printed pod).
  show_blinds : Bool
  /// Level of detail used when compiling the pod geometry.
  detail : @step_common.DetailLevel
}

///|
/// Builds validated default parameters for the automated blind tilter.
pub fn BlindsParams::new(
  motor~ : BlindMotorKind = BlindMotorKind::Micro3Ph,
  capstan_pitch_diam_mm~ : Double = 24.0,
  capstan_width_mm~ : Double = 9.0,
  cord_diam_mm~ : Double = 1.8,
  cord_travel_mm~ : Double = 220.0,
  cord_leg_spacing_mm~ : Double = 30.0,
  wall_thickness_mm~ : Double = 3.0,
  show_blinds~ : Bool = false,
  detail~ : @step_common.DetailLevel = @step_common.DetailLevel::Simplified,
) -> BlindsParams {
  {
    motor,
    capstan_pitch_diam_mm,
    capstan_width_mm,
    cord_diam_mm,
    cord_travel_mm,
    cord_leg_spacing_mm,
    wall_thickness_mm,
    show_blinds,
    detail,
  }
}

///|
/// Whether the selected motor uses the 4:1 print-in-place planetary stage.
pub fn BlindsParams::uses_gearbox(self : BlindsParams) -> Bool {
  match self.motor {
    Bldc5010 => false
    Micro3Ph | A2212 => true
  }
}

///|
/// Overall gear reduction from motor rotor to cord drum.
pub fn BlindsParams::gear_ratio(self : BlindsParams) -> Double {
  if self.uses_gearbox() {
    // (sun + ring) / sun = (12 + 36) / 12
    4.0
  } else {
    1.0
  }
}

///|
/// Axial length of the selected motor body along +X (mm).
pub fn BlindsParams::motor_length_mm(self : BlindsParams) -> Double {
  match self.motor {
    Micro3Ph => 14.0
    A2212 => 26.5
    Bldc5010 => 18.0
  }
}

///|
/// Outer diameter of the selected motor rotor bell (mm).
pub fn BlindsParams::motor_od_mm(self : BlindsParams) -> Double {
  match self.motor {
    Micro3Ph => 30.0
    A2212 => 27.5
    Bldc5010 => 50.0
  }
}

///|
/// Motor output-shaft diameter in millimetres.
pub fn BlindsParams::motor_shaft_diam_mm(self : BlindsParams) -> Double {
  match self.motor {
    Micro3Ph => 3.0
    A2212 => 3.17
    Bldc5010 => 4.0
  }
}

///|
/// Width of the printed pod across Y (front-to-back), in millimetres.
pub fn BlindsParams::pod_width_mm(self : BlindsParams) -> Double {
  match self.motor {
    // The 44.5 mm herringbone ring OD + 2 x 3 mm walls + clearance.
    Micro3Ph | A2212 => 52.0
    // The Ø50 mm 5010 bell + walls.
    Bldc5010 => 58.0
  }
}

///|
/// Layout of the pod along X, derived from the motor selection. All X
/// positions are measured from the jamb face.
priv struct Layout {
  gear_x0 : Double
  gear_x1 : Double
  carrier_x0 : Double
  web_x0 : Double
  capstan_axis_x : Double
  cover_inner_x : Double
  pod_depth_mm : Double
}

///|
/// Computes the X-axis layout of every functional plane in the pod.
fn blinds_layout(p : BlindsParams) -> Layout {
  let wall = p.wall_thickness_mm
  let motor_face_x = wall + p.motor_length_mm()
  if p.uses_gearbox() {
    let gear_x0 = motor_face_x + 1.0
    let gear_x1 = gear_x0 + gear_face_mm
    // 0.6 mm float between gear face and carrier plate.
    let carrier_x0 = gear_x1 + 0.6
    let carrier_x1 = carrier_x0 + 3.5
    // 0.6 mm float between carrier face and gear-web plate.
    let web_x0 = carrier_x1 + 0.6
    // 688 bearing sits inside the web plate (5 mm wide); capstan clears it.
    let capstan_back_x = web_x0 + 5.0 + 0.8
    let drum = p.capstan_width_mm + 3.0 // barrel + 2 x 1.5 mm flanges
    // Local frame: barrel z in [-drum/2, +drum/2]; rear flange outer face is
    // the datum the layout is built around.
    let axis_x = capstan_back_x + drum / 2.0 + 1.5
    let hub_front_x = axis_x + drum / 2.0 + 6.0 // hub front = barrel/2 + 1.5 flange + 4.5 hub
    let magnet_front_x = hub_front_x + 2.5
    // 1.4 mm air gap to the AS5600 face, plus the 1.6 mm board, then the cover
    let cover_inner_x = magnet_front_x + 1.4 + 1.6
    {
      gear_x0,
      gear_x1,
      carrier_x0,
      web_x0,
      capstan_axis_x: axis_x,
      cover_inner_x,
      pod_depth_mm: cover_inner_x + 2.4,
    }
  } else {
    // Direct drive: the capstan clamps straight onto the motor shaft.
    let capstan_back_x = motor_face_x + 2.0
    let drum = p.capstan_width_mm + 3.0
    let axis_x = capstan_back_x + drum / 2.0 + 1.5
    let hub_front_x = axis_x + drum / 2.0 + 6.0
    let magnet_front_x = hub_front_x + 2.5
    let cover_inner_x = magnet_front_x + 1.4 + 1.6
    {
      gear_x0: 0.0,
      gear_x1: 0.0,
      carrier_x0: 0.0,
      web_x0: 0.0,
      capstan_axis_x: axis_x,
      cover_inner_x,
      pod_depth_mm: cover_inner_x + 2.4,
    }
  }
}

///|
/// X position of the capstan axis (the revolute output joint).
pub fn BlindsParams::capstan_center_x_mm(self : BlindsParams) -> Double {
  blinds_layout(self).capstan_axis_x
}

///|
/// Total pod depth from the jamb face to the outside face of the cover.
pub fn BlindsParams::pod_depth_mm(self : BlindsParams) -> Double {
  blinds_layout(self).pod_depth_mm
}

///|
/// Required capstan rotation in radians to achieve `cord_travel_mm`.
pub fn BlindsParams::capstan_travel_rad(self : BlindsParams) -> Double {
  self.cord_travel_mm / (self.capstan_pitch_diam_mm / 2.0)
}

///|
/// Estimated peak cord pull force (N) delivered at the capstan rim.
pub fn BlindsParams::peak_cord_force_n(self : BlindsParams) -> Double {
  let rated_motor_nm = match self.motor {
    Micro3Ph => 0.045
    A2212 => 0.085
    Bldc5010 => 0.24
  }
  let eff = if self.uses_gearbox() { 0.86 } else { 0.98 }
  let capstan_nm = rated_motor_nm * self.gear_ratio() * eff
  let radius_m = self.capstan_pitch_diam_mm / 2000.0
  capstan_nm / radius_m
}

///|
/// Circle as four quarter arcs (counter-clockwise).
fn circle_segments_at(
  diameter : Double,
  cx : Double,
  cy : Double,
) -> Array[@step_cad.ProfileSegment] {
  let r = diameter / 2.0
  let c : (Double, Double) = (cx, cy)
  [
    @step_cad.SegmentArc((cx + r, cy), (cx, cy + r), c),
    @step_cad.SegmentArc((cx, cy + r), (cx - r, cy), c),
    @step_cad.SegmentArc((cx - r, cy), (cx, cy - r), c),
    @step_cad.SegmentArc((cx, cy - r), (cx + r, cy), c),
  ]
}

///|
fn with_translation(
  body : @cad.BodyPart,
  x~ : Double = 0.0,
  y~ : Double = 0.0,
  z~ : Double = 0.0,
) -> @cad.BodyPart {
  { ..body, node: body.node.translate(x~, y~, z~), }
}

///|
/// Rotate a Z-extruded plate so its thickness axis lies along +X.
fn plate_facing_x(
  node : @step_cad.SceneNode,
  x_back : Double,
) -> @step_cad.SceneNode {
  node.rotate_y(90.0).translate(x=x_back)
}

///|
/// Rounded-rectangle-ish outline (plain rectangle) in local XY.
fn rect_segments(
  x0 : Double,
  y0 : Double,
  x1 : Double,
  y1 : Double,
) -> Array[@step_cad.ProfileSegment] {
  [
    @step_cad.SegmentLine((x0, y0), (x1, y0)),
    @step_cad.SegmentLine((x1, y0), (x1, y1)),
    @step_cad.SegmentLine((x1, y1), (x0, y1)),
    @step_cad.SegmentLine((x0, y1), (x0, y0)),
  ]
}

///|
/// Rounded slot outline (stadium) centered at (cx, cy), width w along X.
fn slot_segments(
  w : Double,
  h : Double,
  cx : Double,
  cy : Double,
) -> Array[@step_cad.ProfileSegment] {
  let r = h / 2.0
  let hx = w / 2.0 - r
  [
    @step_cad.SegmentLine((cx - hx, cy - r), (cx + hx, cy - r)),
    @step_cad.SegmentArc((cx + hx, cy - r), (cx + hx, cy + r), (cx + hx, cy)),
    @step_cad.SegmentLine((cx + hx, cy + r), (cx - hx, cy + r)),
    @step_cad.SegmentArc((cx - hx, cy + r), (cx - hx, cy - r), (cx - hx, cy)),
  ]
}

///|
/// Extruded plate body with holes, built from arc segments.
/// Local frame: extrudes along +Z from z=0 to `thickness_mm`.
fn arc_plate(
  name : String,
  outer : Array[@step_cad.ProfileSegment],
  thickness_mm : Double,
  holes : Array[Array[@step_cad.ProfileSegment]],
  density : @urdf.Density,
  color : @step_cad.Rgb,
  part : @cad.PartMeta?,
) -> @cad.BodyPart {
  let node = @step_cad.ExtrudedArcProfile::new(outer, thickness_mm, holes~)
    .as_shape()
    .with_name(name)
    .with_color(color)
  let base = @cad.BodyPart::box_mm(name, 1.0, 1.0, 1.0, density~, color~)
  let base = { ..base, node, }
  match part {
    Some(meta) => base.with_part(meta)
    None => base
  }
}

///|
/// Four cover-latch magnets, built in the pod frame. The chassis set glues on
/// the pod's front rim; the cover set glues onto the cover's inner face,
/// centered on the chassis set. Each set carries the shared part number, so
/// the BOM merges them into one 8-piece line.
fn build_magnet_set(name : String, x_mm : Double, w : Double) -> @cad.Component {
  let half_w = w / 2.0
  let part = purchased_part(
    "MAG-8x1.5-N42", "Ø8 x 1.5 mm N42 neodymium disc magnet (cover retention, 4 pairs)",
    "NdFeB (Ni-plated)", 0.18,
  ).with_bom_quantity(4)
  let mut comp = @cad.Component::new(
    name,
    description="Four N42 disc magnets for the cover latch",
  ).with_part(part)
  let mut i = 0
  for y in [half_w - 5.0, -(half_w - 5.0)] {
    for z in [14.0, -70.0] {
      i = i + 1
      comp = comp.add_body(
        @cad.BodyPart::cylinder_mm(
          "\{name}_magnet_\{i}",
          8.0,
          1.5,
          density=@urdf.Density::g_per_cm3(7.5),
          color=alu_silver(),
          x_mm~,
          y_mm=y,
          z_mm=z,
          ry_deg=90.0,
        ),
      )
    }
  }
  comp.add_mate_mm_deg("mount", x=0.0, y=0.0, z=0.0, axis=(1.0, 0.0, 0.0))
}

///|
/// The AS5600 breakout, as its own component so the BOM counts it once.
fn build_as5600() -> @cad.Component {
  @cad.Component::new(
    "as5600_encoder",
    description="AS5600 12-bit magnetic rotary encoder breakout (16x16 mm, I2C)",
  )
  .with_part(
    purchased_part(
      "ENC-AS5600", "AS5600 12-bit magnetic rotary encoder breakout (16x16 mm, I2C)",
      "FR4/Silicon", 1.80,
    ),
  )
  .with_sensor(
    @cad.SensorSpec::new(
      @cad.SensorKind::Encoder,
      model="AS5600 12-bit contactless magnetic encoder",
      interface="I2C (0x36)",
      voltage_v=3.3,
      current_ma=6.5,
      range="0-360 deg (multi-turn tracked in NVS)",
      resolution="0.088 deg (12-bit)",
    ),
  )
  .add_body(
    @cad.BodyPart::box_mm(
      "as5600_board",
      1.6,
      16.0,
      16.0,
      density=@urdf.Density::fr4_pcb(),
      color=pcb_purple(),
      x_mm=0.0,
      z_mm=0.0,
    ),
  )
  .add_port(@cad.Port::new("i2c", @cad.PortKind::Bus, spec="I2C 3.3V"))
  .add_mate_mm_deg("mount", x=0.0, y=0.0, z=0.0, axis=(1.0, 0.0, 0.0))
}

///|
/// The Ø8 steel carrier dowel (DIN 7), as its own component for the BOM.
fn build_carrier_shaft() -> @cad.Component {
  @cad.Component::new(
    "carrier_shaft",
    description="Ø8 x 20 mm dowel output shaft, pressed into the carrier",
  )
  .with_part(
    purchased_part(
      "DOWEL-8x20", "DIN 7 / ISO 2338 hardened dowel Ø8 x 20 mm (carrier output shaft)",
      "Steel", 0.35,
    ),
  )
  .add_body(
    @cad.BodyPart::cylinder_mm(
      "carrier_shaft_body",
      8.0,
      21.0,
      density=@urdf.Density::steel_mild(),
      color=steel_grey(),
      z_mm=2.0 + 21.0 / 2.0,
    ),
  )
  .add_mate_mm_deg("mount", x=0.0, y=0.0, z=0.0, axis=(0.0, 0.0, 1.0))
}

///|
/// The diametric sense magnet for the AS5600, glued to the capstan hub face.
fn build_sense_magnet() -> @cad.Component {
  @cad.Component::new(
    "capstan_sense_magnet",
    description="Ø6 x 2.5 mm diametric magnetized sense magnet, glued to the capstan hub",
  )
  .with_part(
    purchased_part(
      "MAG-6x2.5-DIA", "Ø6 x 2.5 mm diametric magnetized disc magnet for AS5600 encoder",
      "NdFeB (Ni-plated)", 0.45,
    ),
  )
  .add_body(
    @cad.BodyPart::cylinder_mm(
      "capstan_sense_magnet_body",
      6.0,
      2.5,
      density=@urdf.Density::g_per_cm3(7.5),
      color=alu_silver(),
      z_mm=0.0,
    ),
  )
  .add_mate_mm_deg("mount", x=0.0, y=0.0, z=0.0, axis=(0.0, 0.0, 1.0))
}

///|
/// The jamb-mounted chassis shell: backplate, headrail clip, side walls,
/// floor (with USB-C charge slot), bay divider, cord slots in the top wall,
/// gear-bay rib, and jamb mounting pilots. Print flat on its back face,
/// cover side up.
fn build_jamb_chassis(p : BlindsParams) -> @cad.Component {
  let lay = blinds_layout(p)
  let w = p.pod_width_mm()
  let half_w = w / 2.0
  let wall = p.wall_thickness_mm
  let d_outer = p.pod_depth_mm() - 5.6 // chassis front face; cover gap + cover
  let inner_d = d_outer - wall // x span available inside
  let z_top = 26.0
  let z_bot = -84.0
  let h_total = z_top - z_bot
  let z_mid = (z_top + z_bot) / 2.0
  let geared = p.uses_gearbox()

  let chassis_part = printed_part(
    "HB-CHASSIS-01", "Pod chassis shell (white PETG, 20% infill). Print flat on its back face, cover side up",
    "PETG (Matte White)", 1.60,
  ).with_print_bed_orient(@cad.PrintBedOrient::RotateDeg(0.0, -90.0, 0.0))

  // Backplate mounting pilots: two #8 jamb screws always, plus the
  // 5010 direct-drive flange pattern when the gearbox is bypassed.
  let z_off = z_mid // world z center of the backplate
  // Two #8 jamb screws near the top corners: clear of the 5010 motor bell
  // (r=25 mm about z=0), the 14500 cells (y in ±16 mm) and the top wall.
  // Plus the 5010 direct-drive flange pattern when the gearbox is bypassed.
  // The plate's local u maps to world -z (see plate_facing_x), so
  // local (u, v) = (z_mid - world_z, world_y). z_mid = -29.
  let backplate_holes : Array[Array[@step_cad.ProfileSegment]] = [
    circle_segments_at(3.0, -50.0, 20.0), // y = +20, world z = +21
    circle_segments_at(3.0, -50.0, -20.0), // y = -20, world z = +21
  ]
  if !geared {
    let b = @math.cos(@math.PI / 4.0) * 9.5
    let u_top = z_mid - b // world z = +b
    let u_bot = z_mid + b // world z = -b
    for u in [u_top, u_bot] {
      for v in [b, -b] {
        backplate_holes.push(circle_segments_at(2.5, u, v))
      }
    }
  }
  let backplate = arc_plate(
    "chassis_backplate",
    rect_segments(-h_total / 2.0, -half_w, h_total / 2.0, half_w),
    wall,
    backplate_holes,
    @urdf.Density::petg(),
    matte_white(),
    Some(chassis_part),
  )
  let backplate_node = plate_facing_x(backplate.node, 0.0).translate(z=z_off)

  let mut comp = @cad.Component::new(
      "jamb_chassis",
      description="Pod chassis: jamb backplate, headrail clip, drive and electronics bays, cord slots, USB-C floor slot",
    )
    .with_part(chassis_part)
    .with_param("motor", motor_kind_name(p.motor))
    .with_param("pod_width_mm", "\{w}")
    .with_param("pod_depth_mm", "\{p.pod_depth_mm()}")
    .with_param("gear_ratio", "\{p.gear_ratio()}")
    .add_body({ ..backplate, node: backplate_node, })
    // Headrail clip: neck, shelf and retention lip hooking the headrail.
    .add_body(
      @cad.BodyPart::box_mm(
        "headrail_clip_neck",
        wall,
        28.0,
        8.0,
        density=@urdf.Density::petg(),
        color=matte_white(),
        x_mm=wall / 2.0,
        z_mm=z_top + 4.0,
      ),
    )
    .add_body(
      @cad.BodyPart::box_mm(
        "headrail_clip_shelf",
        16.0,
        28.0,
        3.0,
        density=@urdf.Density::petg(),
        color=matte_white(),
        x_mm=8.0,
        z_mm=z_top + 9.5,
      ),
    )
    .add_body(
      @cad.BodyPart::box_mm(
        "headrail_clip_lip",
        3.0,
        28.0,
        7.0,
        density=@urdf.Density::petg(),
        color=matte_white(),
        x_mm=14.5,
        z_mm=z_top + 15.0,
      ),
    )
    // 45-degree gussets stiffening the clip shelf
    .add_body(
      @cad.BodyPart::box_mm(
        "headrail_clip_rib_l",
        12.0,
        2.0,
        12.0,
        density=@urdf.Density::petg(),
        color=matte_white(),
        x_mm=8.0,
        y_mm=9.0,
        z_mm=z_top + 2.5,
        rx_deg=45.0,
      ),
    )
    .add_body(
      @cad.BodyPart::box_mm(
        "headrail_clip_rib_r",
        12.0,
        2.0,
        12.0,
        density=@urdf.Density::petg(),
        color=matte_white(),
        x_mm=8.0,
        y_mm=-9.0,
        z_mm=z_top + 2.5,
        rx_deg=-45.0,
      ),
    )
    // Side walls (full height)
    .add_body(
      @cad.BodyPart::box_mm(
        "side_wall_front",
        inner_d,
        wall,
        h_total,
        density=@urdf.Density::petg(),
        color=matte_white(),
        x_mm=wall + inner_d / 2.0,
        y_mm=half_w - wall / 2.0,
        z_mm=z_mid,
      ),
    )
    .add_body(
      @cad.BodyPart::box_mm(
        "side_wall_back",
        inner_d,
        wall,
        h_total,
        density=@urdf.Density::petg(),
        color=matte_white(),
        x_mm=wall + inner_d / 2.0,
        y_mm=-half_w + wall / 2.0,
        z_mm=z_mid,
      ),
    )
    // Floor with the USB-C charge slot (plug enters from below)
    .add_body(
      arc_plate(
        "bay_floor",
        rect_segments(0.0, -(half_w - wall), inner_d, half_w - wall),
        wall,
        [slot_segments(9.0, 6.0, 4.5, 0.0)],
        @urdf.Density::petg(),
        matte_white(),
        Some(chassis_part),
      )
      |> with_translation(x=wall, z=z_bot),
    )
    // Divider between drive bay (top) and electronics bay (bottom)
    .add_body(
      @cad.BodyPart::box_mm(
        "bay_divider",
        inner_d,
        w - 2.0 * wall,
        wall,
        density=@urdf.Density::petg(),
        color=matte_white(),
        x_mm=wall + inner_d / 2.0,
        z_mm=-24.5,
      ),
    )
  // Top wall plate: cord pass-through slots, plus one M3 anti-rotation
  // set-screw pilot for the ring gear (geared variants only).
  let top_holes = [
    circle_segments_at(
      7.2,
      lay.capstan_axis_x - wall,
      p.cord_leg_spacing_mm / 2.0,
    ),
    circle_segments_at(
      7.2,
      lay.capstan_axis_x - wall,
      -p.cord_leg_spacing_mm / 2.0,
    ),
  ]
  if geared {
    // Anti-rotation set screw: bears on the ring crown (contact is at y=0,
    // where the ring is 0.75 mm below the top wall) and brakes the ring's
    // rotation via friction. Tighten until the ring cannot be turned by
    // hand, then back off an eighth of a turn.
    let rcx = (lay.gear_x0 + lay.gear_x1) / 2.0 - wall
    top_holes.push(circle_segments_at(2.5, rcx, 0.0))
  }
  comp = comp
    .add_body(
      arc_plate(
        "top_wall",
        rect_segments(0.0, -half_w, inner_d, half_w),
        wall,
        top_holes,
        @urdf.Density::petg(),
        matte_white(),
        Some(chassis_part),
      )
      |> with_translation(x=wall, z=z_top - wall),
    )
    // USB-C receptacle cradle bosses (BMS screws to these)
    .add_body(
      @cad.BodyPart::tube_mm(
        "bms_boss_a",
        5.0,
        2.1,
        3.0,
        density=@urdf.Density::petg(),
        color=matte_white(),
        x_mm=6.0,
        y_mm=-4.5,
        z_mm=z_bot + wall + 1.5,
      ),
    )
    .add_body(
      @cad.BodyPart::tube_mm(
        "bms_boss_b",
        5.0,
        2.1,
        3.0,
        density=@urdf.Density::petg(),
        color=matte_white(),
        x_mm=18.5,
        y_mm=-4.5,
        z_mm=z_bot + wall + 1.5,
      ),
    )
  // Gear-bay back rib with the motor-shaft pass-through (geared variants)
  if geared {
    comp = comp.add_body(
      {
        let plate = arc_plate(
          "gear_rib",
          rect_segments(-13.0, -(half_w - wall), 13.0, half_w - wall),
          1.2,
          [circle_segments_at(4.6, 0.0, 0.0)],
          @urdf.Density::petg(),
          matte_white(),
          Some(chassis_part),
        )
        { ..plate, node: plate_facing_x(plate.node, lay.gear_x0 - 2.2), }
      },
    )
  }
  // Magnet pads for the snap-on cover: matching magnets live on the cover
  // (see build_front_cover); both halves share one part number.
  comp.add_mate_mm_deg("magnet_seat", x=0.0, y=0.0, z=0.0, axis=(1.0, 0.0, 0.0))
}

///|
/// The gear-web plate: carries the 688-2RS output bearing and closes the
/// front of the gear bay. The print-in-place cartridge drops in from the
/// front and seats against the chassis rib; this plate closes the bay and
/// holds the bearing. Local frame: +Z is the drive axis; the plate spans
/// local z = 0..3.5, with a 1.0 mm bearing-retaining lip proud of the z = 0
/// face.
fn build_gear_web(p : BlindsParams) -> @cad.Component {
  let _ = blinds_layout(p)
  let w = p.pod_width_mm()
  let inner_half = w / 2.0 - p.wall_thickness_mm
  let part = printed_part(
    "HB-GEAR-WEB-01", "Gear-bay web plate with 688-2RS bearing bore and retaining lip (PETG)",
    "PETG (Matte White)", 0.45,
  )
  @cad.Component::new(
    "gear_web",
    description="Gear-web plate: closes the gear bay and seats the 688-2RS output bearing",
  )
  .with_part(part)
  .add_body(
    arc_plate(
      "gear_web_plate",
      rect_segments(-12.5, -inner_half, 12.5, inner_half),
      3.5,
      [circle_segments_at(16.1, 0.0, 0.0)],
      @urdf.Density::petg(),
      matte_white(),
      Some(part),
    ),
  )
  .add_body(
    @cad.BodyPart::tube_mm(
      "gear_web_lip",
      18.2,
      16.1,
      1.0,
      density=@urdf.Density::petg(),
      color=matte_white(),
      z_mm=-0.5,
    ),
  )
  .add_mate_mm_deg("mount", x=0.0, y=0.0, z=0.0, axis=(0.0, 0.0, 1.0))
}

///|
/// The printed carrier: carrier plate with four integral planet pins and a
/// pressed-in Ø8 DIN 7 dowel that couples to the capstan. Planets ride the
/// pins on their printed bores; the plate floats axially with 0.6 mm end
/// clearance. Local frame: +Z is the drive axis; the gear side faces -Z and
/// the plate face sits at z = 0..3.5.
fn build_carrier(p : BlindsParams) -> @cad.Component {
  let _ = p
  let part = printed_part(
    "HB-CARRIER-01", "Planetary carrier plate with integral pins (PETG). Press the Ø8 dowel in from the front face",
    "PETG (Matte White)", 0.30,
  )
  let mut comp = @cad.Component::new(
      "carrier",
      description="Printed planet carrier with integral pins and pressed-in Ø8 output shaft",
    )
    .with_part(part)
    .add_body(
      @cad.BodyPart::tube_mm(
        "carrier_plate",
        32.5,
        7.6,
        3.5,
        density=@urdf.Density::petg(),
        color=matte_white(),
        z_mm=1.75,
      ),
    )
  for i in 0..<4 {
    let a = i.to_double() * (@math.PI / 2.0)
    let px = 12.0 * @math.cos(a)
    let py = 12.0 * @math.sin(a)
    comp = comp.add_body(
      @cad.BodyPart::cylinder_mm(
        "carrier_pin_\{i}",
        4.9,
        7.5,
        density=@urdf.Density::petg(),
        color=matte_white(),
        x_mm=px,
        y_mm=py,
        z_mm=-3.75,
      ),
    )
  }
  comp
  .attach(
    "carrier_shaft_merge",
    parent_mate="mount",
    build_carrier_shaft(),
    child_mate="mount",
    spec=@cad.JointSpec::merge_rigid(),
    bom_external=true,
  )
  .add_mate_mm_deg("mount", x=0.0, y=0.0, z=0.0, axis=(0.0, 0.0, 1.0))
  .add_mate_mm_deg(
    "capstan_seat",
    x=0.0,
    y=0.0,
    z=blinds_layout(p).capstan_axis_x - blinds_layout(p).carrier_x0,
    axis=(0.0, 0.0, 1.0),
  )
}

///|
/// The capstan drum: barrel, centre cord-separation fin, twin flanges, front
/// clamp hub and the AS5600 sense magnet. Two cord grooves (one per cord leg)
/// wind in opposite senses; each leg is knotted through a radial Ø2.4 mm
/// anchor hole near its groove end (hole drilled at assembly; not shown).
fn build_capstan_drum(p : BlindsParams) -> @cad.Component {
  let drum_len = p.capstan_width_mm
  let part = printed_part(
    "HB-CAPSTAN-01", "Twin-groove cord drum with clamp hub (PETG). Print standing on the rim; drill Ø3 mm cross-pin hole at assembly",
    "PETG (Matte White)", 0.45,
  ).with_print_bed_orient(@cad.PrintBedOrient::RotateDeg(0.0, 0.0, 0.0))
  // Geared variants ride on the Ø8 carrier dowel; direct drive rides on the motor shaft.
  let bore = if p.uses_gearbox() { 8.9 } else { p.motor_shaft_diam_mm() + 0.9 }
  @cad.Component::new(
    "capstan_drum",
    description="Dual-groove capstan drum; each blind cord leg anchors in its own groove and winds in opposite senses",
  )
  .with_part(part)
  // Barrel
  .add_body(
    @cad.BodyPart::tube_mm(
      "capstan_barrel",
      p.capstan_pitch_diam_mm,
      bore,
      drum_len,
      density=@urdf.Density::petg(),
      color=matte_white(),
      z_mm=0.0,
    ),
  )
  // Centre fin separating the two cord grooves
  .add_body(
    @cad.BodyPart::tube_mm(
      "capstan_fin",
      p.capstan_pitch_diam_mm + 0.8,
      bore,
      1.6,
      density=@urdf.Density::petg(),
      color=matte_white(),
      z_mm=0.0,
    ),
  )
  // Front and rear flanges
  .add_body(
    @cad.BodyPart::tube_mm(
      "capstan_flange_front",
      p.capstan_pitch_diam_mm + 4.4,
      bore,
      1.5,
      density=@urdf.Density::petg(),
      color=matte_white(),
      z_mm=drum_len / 2.0 + 0.75,
    ),
  )
  .add_body(
    @cad.BodyPart::tube_mm(
      "capstan_flange_rear",
      p.capstan_pitch_diam_mm + 4.4,
      bore,
      1.5,
      density=@urdf.Density::petg(),
      color=matte_white(),
      z_mm=-drum_len / 2.0 - 0.75,
    ),
  )
  // Front clamp hub the AS5600 magnet sits on
  .add_body(
    @cad.BodyPart::tube_mm(
      "capstan_hub",
      16.5,
      bore,
      4.5,
      density=@urdf.Density::petg(),
      color=matte_white(),
      z_mm=drum_len / 2.0 + 1.5 + 2.25,
    ),
  )
  .add_mate_mm_deg("axis", x=0.0, y=0.0, z=0.0, axis=(0.0, 0.0, 1.0))
  .add_mate_mm_deg(
    "magnet_seat",
    x=0.0,
    y=0.0,
    z=drum_len / 2.0 + 1.5 + 4.5 + 1.25,
    axis=(0.0, 0.0, 1.0),
  )
  .attach(
    "sense_magnet_merge",
    parent_mate="magnet_seat",
    build_sense_magnet(),
    child_mate="mount",
    spec=@cad.JointSpec::merge_rigid(),
    bom_external=true,
  )
}

///|
/// Split-collar motor clamp: a C-band wrapping the motor bell with two lugs
/// bridged by one M3x12 screw and a nyloc nut. Printed as one piece; it flexes
/// open for motor insertion and clamps the bell to resist torque and pull-out.
fn build_motor_clamp(p : BlindsParams) -> @cad.Component {
  let od = p.motor_od_mm()
  let r_out = od / 2.0 + 1.75
  let r_in = od / 2.0 + 0.3
  let band_z0 = 0.0
  let band_h = 7.0
  let gap_half_deg = 20.0
  let part = printed_part(
    "HB-MOTOR-CLAMP-01", "Split clamp collar for the motor bell, one M3 x 12 screw and nyloc nut (PETG)",
    "PETG (Matte White)", 0.15,
  )
  let pt = fn(r : Double, deg : Double) -> (Double, Double) {
    let a = deg * @math.PI / 180.0
    (r * @math.cos(a), r * @math.sin(a))
  }
  // C-band outline: outer arc CCW from gap_half to 360-gap_half, radial step
  // in, inner arc back, close.
  let arc = fn(
    r : Double,
    a0 : Double,
    a1 : Double,
    n : Int32,
  ) -> Array[@step_cad.ProfileSegment] {
    let segs : Array[@step_cad.ProfileSegment] = []
    for i in 0..<n {
      let a_a = a0 + (a1 - a0) * i.to_double() / n.to_double()
      let a_b = a0 + (a1 - a0) * (i + 1).to_double() / n.to_double()
      segs.push(@step_cad.SegmentArc(pt(r, a_a), pt(r, a_b), (0.0, 0.0)))
    }
    segs
  }
  let inner_arc = fn(
    r : Double,
    a0 : Double,
    a1 : Double,
    n : Int32,
  ) -> Array[@step_cad.ProfileSegment] {
    let segs : Array[@step_cad.ProfileSegment] = []
    for i in 0..<n {
      let a_a = a0 + (a1 - a0) * i.to_double() / n.to_double()
      let a_b = a0 + (a1 - a0) * (i + 1).to_double() / n.to_double()
      segs.push(@step_cad.SegmentArc(pt(r, a_a), pt(r, a_b), (0.0, 0.0)))
    }
    segs
  }
  let g = gap_half_deg
  let outer = arc(r_out, g, 360.0 - g, 10)
  let inner = inner_arc(r_in, 360.0 - g, g, 10) // reversed traversal
  let band_outline = outer +
    [@step_cad.SegmentLine(pt(r_out, 360.0 - g), pt(r_in, 360.0 - g))] +
    inner +
    [@step_cad.SegmentLine(pt(r_in, g), pt(r_out, g))]
  let mut clamp = @cad.Component::new(
      "motor_clamp",
      description="Split clamp collar locking the motor bell against rotation and pull-out",
    )
    .with_part(part)
    .add_body(
      arc_plate(
        "motor_clamp_band",
        band_outline,
        band_h,
        [],
        @urdf.Density::petg(),
        matte_white(),
        Some(part),
      )
      |> with_translation(z=band_z0),
    )
  // Two ears bridging the gap, each with an M3 clearance hole (axis = local Y).
  for sign in [1.0, -1.0] {
    let ang = sign * g * @math.PI / 180.0
    let r_lug = (r_out + r_in) / 2.0 + 0.8
    let lx = r_lug * @math.cos(ang)
    let ly = r_lug * @math.sin(ang)
    let lug = arc_plate(
      "motor_clamp_lug_\{if sign > 0.0 { "top" } else { "bot" }}",
      rect_segments(-3.0, -3.5, 3.0, 3.5),
      4.0,
      [circle_segments_at(3.3, 0.0, 0.0)],
      @urdf.Density::petg(),
      matte_white(),
      Some(part),
    )
    // Plate is extruded along local Z; rotate so the hole axis lies along Y.
    let node = lug.node.rotate_x(90.0).translate(x=lx, y=ly, z=band_h / 2.0)
    clamp = clamp.add_body({ ..lug, node, })
  }
  clamp.add_mate_mm_deg("clamp_axis", x=0.0, y=0.0, z=0.0, axis=(0.0, 0.0, 1.0))
}

///|
/// The two cord guide eyelets bolted to the top wall, directly above the
/// capstan grooves. They funnel the cords from the headrail exits down onto
/// the drum and take the side load off the vertical cord spans.
fn build_eyelet(name : String) -> @cad.Component {
  let part = printed_part(
    "HB-EYELET-01", "Cord guide eyelet (PETG). M3 x 8 screw and heat-set insert, one per cord leg",
    "PETG (Matte White)", 0.08,
  )
  @cad.Component::new(
    name,
    description="Cord guide eyelet funneling a cord leg onto the capstan groove",
  )
  .with_part(part)
  .add_body(
    @cad.BodyPart::tube_mm(
      "eyelet_body",
      7.0,
      3.0,
      6.0,
      density=@urdf.Density::petg(),
      color=matte_white(),
      z_mm=3.0,
    ),
  )
  .add_body(
    @cad.BodyPart::tube_mm(
      "eyelet_flange",
      11.0,
      3.0,
      1.6,
      density=@urdf.Density::petg(),
      color=matte_white(),
      z_mm=0.8,
    ),
  )
  .add_mate_mm_deg("mount", x=0.0, y=0.0, z=0.0, axis=(0.0, 0.0, 1.0))
}

///|
/// Rounded-rectangle outline centered on the origin (arcs at the corners).
fn rounded_rect_segments(
  w : Double,
  h : Double,
  r : Double,
) -> Array[@step_cad.ProfileSegment] {
  let hw = w / 2.0
  let hh = h / 2.0
  let a = hw - r
  let b = hh - r
  [
    @step_cad.SegmentLine((-a, -hh), (a, -hh)),
    @step_cad.SegmentArc((a, -hh), (hw, -b), (a, -b)),
    @step_cad.SegmentLine((hw, -b), (hw, b)),
    @step_cad.SegmentArc((hw, b), (a, hh), (a, b)),
    @step_cad.SegmentLine((a, hh), (-a, hh)),
    @step_cad.SegmentArc((-a, hh), (-hw, b), (-a, b)),
    @step_cad.SegmentLine((-hw, b), (-hw, -b)),
    @step_cad.SegmentArc((-hw, -b), (-a, -hh), (-a, -b)),
  ]
}

///|
/// The snap-on maintenance cover: a clean shell latched by four neodymium
/// magnet pairs (no fasteners, no holes in the face), carrying the AS5600
/// breakout over the capstan sense magnet.
fn build_front_cover(p : BlindsParams) -> @cad.Component {
  let w = p.pod_width_mm()
  let half_w = w / 2.0
  let lay = blinds_layout(p)
  let cover_inner = lay.cover_inner_x
  let cover_t = 2.4
  let z_top = 26.0
  let z_bot = -84.0
  let h_total = z_top - z_bot
  let z_mid = (z_top + z_bot) / 2.0
  let over = 2.6 // cover overhang past the chassis walls
  let skirt_back = cover_inner - 10.4 // skirt laps over the chassis face
  let skirt_d = cover_inner + cover_t - skirt_back
  let skirt_x = (skirt_back + cover_inner + cover_t) / 2.0
  let part = printed_part(
    "HB-COVER-01", "Front cover shell with AS5600 mount; snaps on with four Ø8 magnet pairs (PETG)",
    "PETG (Matte White)", 0.85,
  ).with_print_bed_orient(@cad.PrintBedOrient::RotateDeg(0.0, -90.0, 0.0))
  @cad.Component::new(
    "front_cover",
    description="Front cover: magnet snap-fit, AS5600 mount, clean cord-free face",
  )
  .with_part(part)
  .with_sensor(
    @cad.SensorSpec::new(
      @cad.SensorKind::Encoder,
      model="AS5600 12-bit contactless magnetic encoder",
      interface="I2C (0x36)",
      voltage_v=3.3,
      current_ma=6.5,
      range="0-360 deg (multi-turn tracked in NVS)",
      resolution="0.088 deg (12-bit)",
    ),
  )
  // Face plate: rounded rectangle, no holes
  .add_body(
    {
      let face = arc_plate(
        "cover_faceplate",
        rounded_rect_segments(h_total + 2.0 * over, w + 2.0 * over, 6.0),
        cover_t,
        [],
        @urdf.Density::petg(),
        matte_white(),
        Some(part),
      )
      let node = plate_facing_x(face.node, cover_inner).translate(z=z_mid)
      { ..face, node, }
    },
  )
  // Skirt walls overlapping the chassis rim
  .add_body(
    @cad.BodyPart::box_mm(
      "cover_skirt_top",
      skirt_d,
      w + 2.0 * over,
      2.0,
      density=@urdf.Density::petg(),
      color=matte_white(),
      x_mm=skirt_x,
      z_mm=z_top + over - 1.0,
    ),
  )
  .add_body(
    @cad.BodyPart::box_mm(
      "cover_skirt_bottom",
      skirt_d,
      w + 2.0 * over,
      2.0,
      density=@urdf.Density::petg(),
      color=matte_white(),
      x_mm=skirt_x,
      z_mm=z_bot - over + 1.0,
    ),
  )
  .add_body(
    @cad.BodyPart::box_mm(
      "cover_skirt_front",
      skirt_d,
      2.0,
      h_total + 2.0 * over,
      density=@urdf.Density::petg(),
      color=matte_white(),
      x_mm=skirt_x,
      y_mm=half_w + over - 1.0,
      z_mm=z_mid,
    ),
  )
  .add_body(
    @cad.BodyPart::box_mm(
      "cover_skirt_back",
      skirt_d,
      2.0,
      h_total + 2.0 * over,
      density=@urdf.Density::petg(),
      color=matte_white(),
      x_mm=skirt_x,
      y_mm=-(half_w + over - 1.0),
      z_mm=z_mid,
    ),
  )
  // Matching magnets + AS5600 are attached as child components below
  .attach(
    "cover_magnets_merge",
    parent_mate="mount",
    build_magnet_set("cover_magnets", cover_inner - 0.75, w),
    child_mate="mount",
    spec=@cad.JointSpec::merge_rigid(),
    bom_external=true,
  )
  .add_mate_mm_deg(
    "as5600_seat",
    x=cover_inner - 0.8,
    y=0.0,
    z=0.0,
    axis=(1.0, 0.0, 0.0),
  )
  .attach(
    "as5600_merge",
    parent_mate="as5600_seat",
    build_as5600(),
    child_mate="mount",
    spec=@cad.JointSpec::merge_rigid(),
    bom_external=true,
  )
  .add_port(@cad.Port::new("i2c", @cad.PortKind::Bus, spec="I2C 3.3V"))
  .add_mate_mm_deg("mount", x=0.0, y=0.0, z=0.0, axis=(1.0, 0.0, 0.0))
}

///|
/// ESP32-C3 SuperMini with its RF shield can, as a purchased module.
fn build_esp32() -> @cad.Component {
  let meta = purchased_part(
    "MCU-ESP32-C3-MINI", "ESP32-C3 SuperMini Wi-Fi/BLE/ESP-NOW MCU (~45 uA deep sleep, 22.5x18 mm)",
    "FR4/Silicon", 2.80,
  )
  @cad.Component::new(
    "esp32_c3_supermini",
    description="ESP32-C3 SuperMini Wi-Fi/BLE MCU module",
  )
  .with_part(meta)
  .add_body(
    @cad.BodyPart::box_mm(
      "esp32_c3_pcb",
      1.6,
      18.0,
      22.5,
      density=@urdf.Density::fr4_pcb(),
      color=pcb_dark_blue(),
      x_mm=4.0,
      y_mm=-11.5,
      z_mm=-40.0,
    ),
  )
  .add_body(
    @cad.BodyPart::box_mm(
      "esp32_c3_shield",
      2.2,
      12.0,
      12.0,
      density=@urdf.Density::aluminum_6061(),
      color=alu_silver(),
      x_mm=5.9,
      y_mm=-11.5,
      z_mm=-36.0,
    ),
  )
  .add_port(
    @cad.Port::new(
      "vin",
      @cad.PortKind::Power,
      spec="5 V (from SimpleFOC regulator)",
    ),
  )
  .add_port(
    @cad.Port::new("i2c_enc", @cad.PortKind::Bus, spec="I2C 3.3V to AS5600"),
  )
  .add_mate_mm_deg("mount", x=0.0, y=0.0, z=0.0, axis=(1.0, 0.0, 0.0))
}

///|
/// SimpleFOC Mini (DRV8313) 3-phase driver, as a purchased module.
fn build_simplefoc() -> @cad.Component {
  let meta = purchased_part(
    "DRV-SIMPLEFOC-MINI", "SimpleFOC Mini (DRV8313) 3-phase BLDC driver with Hi-Z nSLEEP pin (26x21 mm)",
    "FR4/Silicon", 4.50,
  )
  @cad.Component::new(
    "simplefoc_mini",
    description="SimpleFOC Mini DRV8313 3-phase BLDC driver",
  )
  .with_part(meta)
  .add_body(
    @cad.BodyPart::box_mm(
      "simplefoc_pcb",
      1.6,
      21.0,
      26.0,
      density=@urdf.Density::fr4_pcb(),
      color=pcb_green(),
      x_mm=4.0,
      y_mm=10.5,
      z_mm=-42.0,
    ),
  )
  .add_body(
    @cad.BodyPart::box_mm(
      "simplefoc_ic",
      1.5,
      6.0,
      6.0,
      density=@urdf.Density::abs(),
      color=motor_black(),
      x_mm=5.6,
      y_mm=10.5,
      z_mm=-42.0,
    ),
  )
  .add_port(@cad.Port::new("vm", @cad.PortKind::Power, spec="7.4V VM input"))
  .add_port(
    @cad.Port::new("v5", @cad.PortKind::Power, spec="5 V regulated output"),
  )
  .add_port(
    @cad.Port::new("motor_out", @cad.PortKind::Power, spec="3-phase U/V/W out"),
  )
  .add_mate_mm_deg("mount", x=0.0, y=0.0, z=0.0, axis=(1.0, 0.0, 0.0))
}

///|
/// 2S USB-C BMS / charger board. USB-C receptacle sits over the floor slot so
/// the pack can be charged from underneath the pod.
fn build_bms() -> @cad.Component {
  let meta = purchased_part(
    "BMS-2S-USBC", "2S 8.4V USB-C Li-Ion boost charger & protection BMS breakout (18x12 mm)",
    "FR4/Silicon", 1.50,
  )
  @cad.Component::new(
    "bms_2s_usbc",
    description="2S 8.4V USB-C charge/protection board",
  )
  .with_part(meta)
  .add_body(
    @cad.BodyPart::box_mm(
      "bms_pcb",
      18.0,
      12.0,
      1.6,
      density=@urdf.Density::fr4_pcb(),
      color=pcb_green(),
      x_mm=13.5,
      y_mm=0.0,
      z_mm=-80.2,
    ),
  )
  .add_body(
    @cad.BodyPart::box_mm(
      "bms_usbc_receptacle",
      8.4,
      4.5,
      3.2,
      density=@urdf.Density::steel(),
      color=alu_silver(),
      x_mm=7.2,
      y_mm=0.0,
      z_mm=-80.2,
    ),
  )
  .add_port(
    @cad.Port::new("vbat_in", @cad.PortKind::Power, spec="7.4V 2S battery in"),
  )
  .add_port(
    @cad.Port::new(
      "vbat_out",
      @cad.PortKind::Power,
      spec="7.4V switched out (to driver)",
    ),
  )
  .add_mate_mm_deg("mount", x=0.0, y=0.0, z=0.0, axis=(1.0, 0.0, 0.0))
}

///|
/// Electronics bay: the three purchased modules as one grouped assembly
/// (foam-tape mounted to the pod; no fasteners).
fn build_electronics_stack() -> @cad.Component {
  @cad.Component::new(
    "electronics_stack",
    description="ESP32-C3 SuperMini + SimpleFOC Mini (DRV8313) + 2S USB-C BMS, non-conductive standoff mount",
  )
  .with_pcb(
    @cad.PcbSpec::new(
      model="ESP32-C3 SuperMini + SimpleFOC Mini + 2S USB-C BMS",
      length_mm=48.0,
      width_mm=23.0,
      thickness_mm=1.6,
      mounting_holes=0,
      mounting_hole_diam_mm=0.0,
      max_component_height_mm=5.0,
      connectors=["USB-C", "JST-PH-2S", "BLDC-3PH", "I2C-AS5600"],
    ),
  )
  .add_mate_mm_deg("mount", x=0.0, y=0.0, z=0.0, axis=(1.0, 0.0, 0.0))
  .attach(
    "esp32_mount",
    parent_mate="mount",
    build_esp32(),
    child_mate="mount",
    spec=@cad.JointSpec::fixed(),
    bom_external=true,
  )
  .attach(
    "simplefoc_mount",
    parent_mate="mount",
    build_simplefoc(),
    child_mate="mount",
    spec=@cad.JointSpec::fixed(),
    bom_external=true,
  )
  .attach(
    "bms_mount",
    parent_mate="mount",
    build_bms(),
    child_mate="mount",
    spec=@cad.JointSpec::fixed(),
    bom_external=true,
  )
}

///|
/// The 2S 14500 pack: two bare cells standing in the bay. No holder needed;
/// the bay walls and floor restrain them once the cover is on. Keep polarity
/// straight and use matched cells (see README).
fn build_battery_pack() -> @cad.Component {
  @cad.Component::new(
    "battery_2s_14500",
    description="2x 14500 3.7V 900 mAh cells in series (7.4V nominal, 1800 mAh)",
  )
  .with_part(
    purchased_part(
      "BAT-2S-14500", "2x 14500 Li-Ion cells, 900 mAh each (bare cells + 2S wiring)",
      "Li-Ion", 6.50,
    ),
  )
  .add_body(
    @cad.BodyPart::cylinder_mm(
      "cell_14500_a",
      14.5,
      50.0,
      density=@urdf.Density::lipo_battery(),
      color=cell_blue(),
      x_mm=33.0,
      y_mm=-8.6,
      z_mm=-55.5,
    ),
  )
  .add_body(
    @cad.BodyPart::cylinder_mm(
      "cell_14500_b",
      14.5,
      50.0,
      density=@urdf.Density::lipo_battery(),
      color=cell_blue(),
      x_mm=33.0,
      y_mm=8.6,
      z_mm=-55.5,
    ),
  )
  .add_port(
    @cad.Port::new("vbat", @cad.PortKind::Power, spec="7.4V nom (6.0-8.4V), 2S"),
  )
  .add_mate_mm_deg("mount", x=0.0, y=0.0, z=0.0, axis=(1.0, 0.0, 0.0))
}

///|
/// Builds the selected brushless motor sub-assembly with its local origin at
/// the rear mounting face (`X = 0`, shaft pointing along `+X`).
fn build_motor(p : BlindsParams) -> @cad.Component {
  match p.motor {
    Micro3Ph =>
      @cad.Component::new(
        "motor_micro3ph",
        description="CrocSee Micro 3-Phase brushless generator/motor (Ø30x14 mm, high-R low-KV)",
      )
      .with_part(
        purchased_part(
          "BLDC-MICRO3PH-3014", "Micro 3-Phase AC brushless motor/generator (Ø30 mm bell, 30x30 mm flange, 3 mm shaft, 3-24V 0.1-1A)",
          "Aluminum/Steel/Copper", 9.99,
        ),
      )
      .with_actuator(
        @cad.ActuatorSpec::new(
          @cad.ActuatorKind::Bldc,
          model="CrocSee Micro 3-Phase 3014 (high-R ~18 Ohm)",
          voltage_v=7.4,
          current_rated_a=0.45,
          current_stall_a=0.80,
          torque_rated_nm=0.045,
          driver="SimpleFOC Mini (DRV8313) / TMC6300",
          interface="3-Phase Sinusoidal FOC (Hi-Z sleep)",
          encoder="AS5600 12-bit magnetic (output capstan)",
        ),
      )
      // 30x30x1.5 mm square aluminum mounting flange
      .add_body(
        @cad.BodyPart::box_mm(
          "micro3ph_flange",
          1.5,
          30.0,
          30.0,
          density=@urdf.Density::aluminum_6061(),
          color=alu_silver(),
          x_mm=0.75,
        ),
      )
      // 9-slot copper stator visible inside bell
      .add_body(
        @cad.BodyPart::cylinder_mm(
          "micro3ph_stator",
          23.0,
          8.5,
          density=@urdf.Density::steel(),
          color=copper_winding(),
          x_mm=5.75,
          ry_deg=90.0,
        ),
      )
      // Ø30x12.5 mm silver outrunner magnet bell
      .add_body(
        @cad.BodyPart::tube_mm(
          "micro3ph_rotor_bell",
          30.0,
          25.0,
          12.0,
          density=@urdf.Density::steel(),
          color=soft_grey(),
          x_mm=8.0,
          ry_deg=90.0,
        ),
      )
      .add_body(
        @cad.BodyPart::cylinder_mm(
          "micro3ph_rotor_cap",
          30.0,
          1.5,
          density=@urdf.Density::steel(),
          color=soft_grey(),
          x_mm=13.25,
          ry_deg=90.0,
        ),
      )
      // Ø3.0 mm stainless output shaft
      .add_body(
        @cad.BodyPart::cylinder_mm(
          "micro3ph_shaft",
          3.0,
          10.0,
          density=@urdf.Density::steel(),
          color=steel_grey(),
          x_mm=18.5,
          ry_deg=90.0,
        ),
      )
      .add_port(
        @cad.Port::new(
          "phases",
          @cad.PortKind::Power,
          spec="3-phase U/V/W, 7.4V, 0.45A nom",
        ),
      )
      .add_mate_mm_deg("mount", x=0.0, y=0.0, z=0.0, axis=(1.0, 0.0, 0.0))
      .add_mate_mm_deg(
        "clamp_seat",
        x=14.0 - 6.5,
        y=0.0,
        z=0.0,
        ry_deg=90.0,
        axis=(0.0, 0.0, 1.0),
      )
    A2212 =>
      @cad.Component::new(
        "motor_a2212",
        description="QWinOut A2212 1000KV brushless outrunner (Ø27.5x26.5 mm)",
      )
      .with_part(
        purchased_part(
          "BLDC-A2212-1000KV", "A2212 1000KV 13T brushless outrunner motor (Ø27.5 mm, 3.17 mm shaft, 16x19 mm M3 mount)",
          "Aluminum/Steel/Copper", 7.31,
        ),
      )
      .with_actuator(
        @cad.ActuatorSpec::new(
          @cad.ActuatorKind::Bldc,
          model="QWinOut A2212 1000KV 13T",
          voltage_v=7.4,
          current_rated_a=1.2,
          current_stall_a=2.5,
          torque_rated_nm=0.085,
          driver="SimpleFOC Mini (DRV8313) voltage-limited FOC",
          interface="3-Phase Sinusoidal FOC (Hi-Z sleep)",
          encoder="AS5600 12-bit magnetic (output capstan)",
        ),
      )
      // Cross mounting plate
      .add_body(
        @cad.BodyPart::box_mm(
          "a2212_xmount_a",
          1.8,
          34.0,
          8.0,
          density=@urdf.Density::aluminum_6061(),
          color=alu_silver(),
          x_mm=0.9,
        ),
      )
      .add_body(
        @cad.BodyPart::box_mm(
          "a2212_xmount_b",
          1.8,
          8.0,
          34.0,
          density=@urdf.Density::aluminum_6061(),
          color=alu_silver(),
          x_mm=0.9,
        ),
      )
      // Black stator base
      .add_body(
        @cad.BodyPart::cylinder_mm(
          "a2212_base",
          27.5,
          5.0,
          density=@urdf.Density::aluminum_6061(),
          color=motor_black(),
          x_mm=4.3,
          ry_deg=90.0,
        ),
      )
      // Gold anodized Ø27.5 mm rotor bell
      .add_body(
        @cad.BodyPart::cylinder_mm(
          "a2212_bell",
          27.5,
          19.7,
          density=@urdf.Density::aluminum_6061(),
          color=gold_anodized(),
          x_mm=16.65,
          ry_deg=90.0,
        ),
      )
      // Ø3.17 mm output shaft
      .add_body(
        @cad.BodyPart::cylinder_mm(
          "a2212_shaft",
          3.17,
          10.0,
          density=@urdf.Density::steel(),
          color=steel_grey(),
          x_mm=31.5,
          ry_deg=90.0,
        ),
      )
      .add_port(
        @cad.Port::new(
          "phases",
          @cad.PortKind::Power,
          spec="3-phase U/V/W, voltage-limited FOC",
        ),
      )
      .add_mate_mm_deg("mount", x=0.0, y=0.0, z=0.0, axis=(1.0, 0.0, 0.0))
      .add_mate_mm_deg(
        "clamp_seat",
        x=26.5 - 6.5,
        y=0.0,
        z=0.0,
        ry_deg=90.0,
        axis=(0.0, 0.0, 1.0),
      )
    Bldc5010 =>
      @cad.Component::new(
        "motor_5010",
        description="5010-360KV pancake brushless outrunner (Ø50x18 mm, direct-drive)",
      )
      .with_part(
        purchased_part(
          "BLDC-5010-360KV", "5010-360KV pancake brushless outrunner (Ø50x18 mm, 4 mm shaft, 19 mm M3 mount)",
          "Aluminum/Steel/Copper", 19.99,
        ),
      )
      .with_actuator(
        @cad.ActuatorSpec::new(
          @cad.ActuatorKind::Bldc,
          model="5010-360KV Pancake Outrunner (direct-drive)",
          voltage_v=7.4,
          current_rated_a=2.0,
          current_stall_a=4.5,
          torque_rated_nm=0.24,
          driver="SimpleFOC Mini / B-G431B-ESC1",
          interface="3-Phase Sinusoidal FOC (Hi-Z sleep)",
          encoder="AS5600 12-bit magnetic (output capstan)",
        ),
      )
      // Stator base hub
      .add_body(
        @cad.BodyPart::cylinder_mm(
          "m5010_base",
          28.0,
          4.0,
          density=@urdf.Density::aluminum_6061(),
          color=alu_silver(),
          x_mm=2.0,
          ry_deg=90.0,
        ),
      )
      // Visible copper stator ring
      .add_body(
        @cad.BodyPart::cylinder_mm(
          "m5010_stator",
          41.0,
          10.0,
          density=@urdf.Density::steel(),
          color=copper_winding(),
          x_mm=9.0,
          ry_deg=90.0,
        ),
      )
      // Matte black Ø50 mm pancake rotor bell
      .add_body(
        @cad.BodyPart::tube_mm(
          "m5010_bell_ring",
          50.0,
          44.0,
          14.0,
          density=@urdf.Density::aluminum_6061(),
          color=motor_black(),
          x_mm=11.0,
          ry_deg=90.0,
        ),
      )
      .add_body(
        @cad.BodyPart::cylinder_mm(
          "m5010_bell_cap",
          50.0,
          2.0,
          density=@urdf.Density::aluminum_6061(),
          color=alu_silver(),
          x_mm=17.0,
          ry_deg=90.0,
        ),
      )
      // Ø4.0 mm stainless direct-drive shaft
      .add_body(
        @cad.BodyPart::cylinder_mm(
          "m5010_shaft",
          4.0,
          12.0,
          density=@urdf.Density::steel(),
          color=steel_grey(),
          x_mm=24.0,
          ry_deg=90.0,
        ),
      )
      .add_port(
        @cad.Port::new(
          "phases",
          @cad.PortKind::Power,
          spec="3-phase U/V/W, 7.4V direct-drive",
        ),
      )
      .add_mate_mm_deg("mount", x=0.0, y=0.0, z=0.0, axis=(1.0, 0.0, 0.0))
  }
}

///|
/// Builds the complete `13-home-blinds` automated blind tilter assembly.
///
/// Keep this function free of CLI concerns so other packages or tests can
/// import and inspect the `Component` directly.
pub fn build_home_blinds(
  params~ : BlindsParams = BlindsParams::new(),
) -> @cad.Component {
  let lay = blinds_layout(params)
  let chassis = build_jamb_chassis(params)
  let motor = build_motor(params)
  let clamp = build_motor_clamp(params)
  let battery = build_battery_pack()
  let electronics = build_electronics_stack()
  let cover = build_front_cover(params)
  let eyelet_l = build_eyelet("cord_eyelet_front")
  let eyelet_r = build_eyelet("cord_eyelet_back")

  // 688-2RS output bearing (geared variants only)
  let bearing_688 = @components.ball_bearing(
    name="bearing_688_2rs",
    designation="688",
    detail=params.detail,
  )

  // Chess of mates on the chassis, then consume the chassis.
  let web_plate = if params.uses_gearbox() {
    Some(build_gear_web(params))
  } else {
    None
  }
  let capstan = build_capstan_drum(params)

  let travel_rad = params.capstan_travel_rad()
  let capstan_effort_nm = params.peak_cord_force_n() *
    (params.capstan_pitch_diam_mm / 2000.0)
  let motor_comp_name = match params.motor {
    Micro3Ph => "motor_micro3ph"
    A2212 => "motor_a2212"
    Bldc5010 => "motor_5010"
  }
  let bearing_center_x = lay.web_x0 + 2.5

  let wall = params.wall_thickness_mm
  let mut root = chassis
    // Motor seats against the backplate
    .add_mate_mm_deg("motor_mount", x=wall, y=0.0, z=0.0, axis=(1.0, 0.0, 0.0))
    // Gear cartridge seat (cartridge axis along X)
    .add_mate_mm_deg(
      "gear_seat",
      x=lay.gear_x0,
      y=0.0,
      z=0.0,
      ry_deg=90.0,
      axis=(0.0, 0.0, 1.0),
    )
    // Carrier (output link) seat
    .add_mate_mm_deg(
      "carrier_seat",
      x=lay.carrier_x0,
      y=0.0,
      z=0.0,
      ry_deg=90.0,
      axis=(0.0, 0.0, 1.0),
    )
    // Gear web plate (slides in from the front, trapped by shelf ribs/cover)
    .add_mate_mm_deg(
      "web_mount",
      x=lay.web_x0,
      y=0.0,
      z=0.0,
      ry_deg=90.0,
      axis=(0.0, 0.0, 1.0),
    )
    // Output bearing
    .add_mate_mm_deg(
      "bearing_mount",
      x=bearing_center_x,
      y=0.0,
      z=0.0,
      ry_deg=90.0,
      axis=(0.0, 0.0, 1.0),
    )
    // Direct-drive capstan seat (5010 only)
    .add_mate_mm_deg(
      "capstan_direct_seat",
      x=lay.capstan_axis_x,
      y=0.0,
      z=0.0,
      ry_deg=90.0,
      axis=(0.0, 0.0, 1.0),
    )
    // Capstan axis (revolute output)
    .add_mate_mm_deg(
      "capstan_axis",
      x=lay.capstan_axis_x,
      y=0.0,
      z=0.0,
      axis=(1.0, 0.0, 0.0),
    )
    // Cord eyelets above the drum
    .add_mate_mm_deg(
      "eyelet_front_mount",
      x=lay.capstan_axis_x,
      y=params.cord_leg_spacing_mm / 2.0,
      z=26.0,
      axis=(0.0, 0.0, 1.0),
    )
    .add_mate_mm_deg(
      "eyelet_back_mount",
      x=lay.capstan_axis_x,
      y=-params.cord_leg_spacing_mm / 2.0,
      z=26.0,
      axis=(0.0, 0.0, 1.0),
    )
    // Cover mount (identity frame; the cover is authored in world coordinates)
    .add_mate_mm_deg("cover_mount", x=0.0, y=0.0, z=0.0, axis=(1.0, 0.0, 0.0))
    .add_mate_mm_deg(
      "blinds_context",
      x=0.0,
      y=0.0,
      z=0.0,
      axis=(1.0, 0.0, 0.0),
    )
    // Battery + electronics bays (child frames coincide with world)
    .add_mate_mm_deg("battery_bay", x=0.0, y=0.0, z=0.0, axis=(1.0, 0.0, 0.0))
    .add_mate_mm_deg(
      "electronics_bay",
      x=0.0,
      y=0.0,
      z=0.0,
      axis=(1.0, 0.0, 0.0),
    )

  // Chassis-side cover-latch magnets (merge into the chassis link)
  root = root.attach(
    "chassis_magnets_merge",
    parent_mate="magnet_seat",
    build_magnet_set(
      "chassis_magnets",
      params.pod_depth_mm() - 5.6 + 0.75,
      params.pod_width_mm(),
    ),
    child_mate="mount",
    spec=@cad.JointSpec::merge_rigid(),
    bom_external=true,
  )

  // Fastener schedule: everything the assembly doc tells the builder to have.
  root = root
    .add_fastener(
      @cad.Fastener::new(
        "jamb_screws",
        @cad.FastenerKind::Screw,
        thread="#8",
        length_mm=19.0,
        engagement_mm=15.0,
        quantity=2,
        torque_nm=1.2,
        references=["jamb_chassis"],
        part=Some(
          purchased_part(
            "WOODSCREW-8x0.75", "#8 x 3/4 in pan-head wood screw (jamb mount, 2x)",
            "Steel", 0.10,
          ),
        ),
      ),
    )
    .add_fastener(
      @cad.Fastener::new(
        "capstan_pin",
        @cad.FastenerKind::Bolt,
        thread="Ø3 mm dowel",
        length_mm=16.0,
        engagement_mm=6.0,
        quantity=1,
        torque_nm=0.5,
        references=["capstan_drum", "carrier_shaft"],
        part=Some(
          purchased_part(
            "DOWEL-3x16", "DIN 7 / ISO 2338 hardened dowel Ø3 x 16 mm (capstan cross pin)",
            "Steel", 0.10,
          ),
        ),
      ),
    )
    .add_fastener(
      @cad.Fastener::new(
        "bms_screws",
        @cad.FastenerKind::Screw,
        thread="M2",
        length_mm=5.0,
        engagement_mm=3.0,
        quantity=2,
        torque_nm=0.2,
        references=["electronics_stack"],
        part=Some(
          purchased_part(
            "ISO7049-M2x5", "M2 x 5 mm self-tapping pan-head screw (BMS board)",
            "Steel, zinc plated", 0.02,
          ),
        ),
      ),
    )

  if params.uses_gearbox() {
    root = root
      .add_fastener(
        @cad.Fastener::new(
          "ring_lock_screw",
          @cad.FastenerKind::Screw,
          thread="M3",
          length_mm=8.0,
          engagement_mm=5.0,
          quantity=1,
          torque_nm=0.5,
          references=["jamb_chassis", "gear_cartridge"],
          part=Some(
            purchased_part(
              "ISO4762-M3x8", "ISO 4762 M3 x 8 mm socket-head cap screw (ring anti-rotation)",
              "Steel 8.8", 0.05,
            ),
          ),
        ),
      )
      .add_fastener(
        @cad.Fastener::new(
          "clamp_screw",
          @cad.FastenerKind::Screw,
          thread="M3",
          length_mm=12.0,
          engagement_mm=4.0,
          quantity=1,
          torque_nm=0.5,
          references=["motor_clamp", "motor_clamp_nut"],
          part=Some(
            purchased_part(
              "ISO4762-M3x12", "ISO 4762 M3 x 12 mm socket-head cap screw (clamp collar)",
              "Steel 8.8", 0.06,
            ),
          ),
        ),
      )
      .add_fastener(
        @cad.Fastener::new(
          "clamp_nut",
          @cad.FastenerKind::Nut,
          thread="M3",
          length_mm=2.4,
          engagement_mm=2.4,
          quantity=1,
          torque_nm=0.5,
          references=["motor_clamp"],
          part=Some(
            purchased_part(
              "NUT-M3-DIN985", "DIN 985 M3 nyloc nut", "Steel, zinc plated", 0.04,
            ),
          ),
        ),
      )
  }
  if !params.uses_gearbox() {
    // 5010 bolts straight to the backplate with four M3 self-tappers
    root = root.add_fastener(
      @cad.Fastener::new(
        "motor_mount_screws",
        @cad.FastenerKind::Screw,
        thread="M3",
        length_mm=10.0,
        engagement_mm=3.0,
        quantity=4,
        torque_nm=0.6,
        references=["motor_5010", "jamb_chassis"],
        part=Some(
          purchased_part(
            "ISO7049-M3x10", "M3 x 10 mm self-tapping pan-head screw (5010 flange)",
            "Steel, zinc plated", 0.03,
          ),
        ),
      ),
    )
  }

  // Motor: fixed to the chassis backplate
  root = root.attach(
    "motor_mount_joint",
    parent_mate="motor_mount",
    motor,
    child_mate="mount",
    spec=@cad.JointSpec::fixed(),
    explode=Some(@cad.ExplodeSpec::offset_mm(dx=-28.0, dy=0.0, dz=0.0)),
  )

  if params.uses_gearbox() {
    // Motor clamp ring over the bell
    root = root.attach_to(
      motor_comp_name,
      "motor_clamp_merge",
      parent_mate="clamp_seat",
      clamp,
      child_mate="clamp_axis",
      spec=@cad.JointSpec::merge_rigid(),
    )
    // Print-in-place 4-elbow herringbone cartridge (sun + planets + ring)
    let cartridge_params : @components.PlanetaryGearboxParams = {
      gear_module: gear_module_mm,
      gear_length_mm: gear_face_mm,
      helix_angle_deg: 30.0,
      sun_teeth: 12,
      planet_teeth: 12,
      num_planets: 4,
      pressure_angle_deg: 20.0,
      num_elbows: 4,
      resolution: 6,
      bore_radius_mm: match params.motor {
        Micro3Ph => 1.55
        A2212 => 1.65
        Bldc5010 => 2.1
      },
      planet_bore_radius_mm: 2.65,
      carrier_pin_diam_mm: 4.9,
      carrier_bearing_designation: "",
      output_shaft_diam_mm: 8.0,
      output_shaft_length_mm: 0.0,
      carrier_thickness_mm: 3.5,
      tolerance_mm: gear_tolerance_mm,
      outer_thickness_mm: 3.0,
      include_carrier: false,
    }
    let cartridge = @components.planetary_print_in_place(
      name="gear_cartridge",
      params=cartridge_params,
      detail=@step_common.DetailLevel::Detailed,
    )
    root = root.attach(
      "cartridge_merge",
      parent_mate="gear_seat",
      cartridge,
      child_mate="mount",
      spec=@cad.JointSpec::merge_rigid(),
      explode=Some(@cad.ExplodeSpec::offset_mm(dx=42.0, dy=0.0, dz=0.0)),
    )
    // The carrier is PART OF THE OUTPUT (revolute link), not the chassis.
    let carrier = build_carrier(params)
    root = root.attach(
      "capstan_joint",
      parent_mate="carrier_seat",
      carrier,
      child_mate="mount",
      spec=@cad.JointSpec::revolute(
        @urdf.JointLimit::new(
          lower=Some(-travel_rad / 2.0),
          upper=Some(travel_rad / 2.0),
          effort=capstan_effort_nm,
          velocity=6.0,
        ),
        dynamics=Some(@urdf.JointDynamics::new(damping=0.002, friction=0.005)),
        transmission_reduction=Some(params.gear_ratio()),
      ),
      explode=Some(@cad.ExplodeSpec::offset_mm(dx=66.0, dy=0.0, dz=0.0)),
    )
    // Gear web (captive, no fasteners) and 688 bearing pressed into it
    match web_plate {
      Some(web) =>
        root = root
          .attach(
            "web_merge",
            parent_mate="web_mount",
            web,
            child_mate="mount",
            spec=@cad.JointSpec::merge_rigid(),
            explode=Some(@cad.ExplodeSpec::offset_mm(dx=50.0, dy=0.0, dz=0.0)),
          )
          .attach(
            "bearing_688_merge",
            parent_mate="bearing_mount",
            bearing_688,
            child_mate="origin",
            spec=@cad.JointSpec::merge_rigid(),
            explode=Some(@cad.ExplodeSpec::offset_mm(dx=56.0, dy=0.0, dz=0.0)),
          )
      None => ()
    }
    // Capstan clamped onto the carrier dowel (emerges from inside the carrier link)
    root = root.attach_to(
      "carrier",
      "capstan_capstan_merge",
      parent_mate="capstan_seat",
      capstan,
      child_mate="axis",
      spec=@cad.JointSpec::merge_rigid(),
      explode=Some(@cad.ExplodeSpec::offset_mm(dx=10.0, dy=0.0, dz=0.0)),
    )
  } else {
    // Direct drive: capstan pins directly onto the motor shaft
    root = root.attach(
      "capstan_joint",
      parent_mate="capstan_direct_seat",
      capstan,
      child_mate="axis",
      spec=@cad.JointSpec::revolute(
        @urdf.JointLimit::new(
          lower=Some(-travel_rad / 2.0),
          upper=Some(travel_rad / 2.0),
          effort=capstan_effort_nm,
          velocity=6.0,
        ),
        dynamics=Some(@urdf.JointDynamics::new(damping=0.002, friction=0.005)),
        transmission_reduction=Some(1.0),
      ),
      explode=Some(@cad.ExplodeSpec::offset_mm(dx=10.0, dy=0.0, dz=0.0)),
    )
  }

  root = root
    .attach(
      "eyelet_front_merge",
      parent_mate="eyelet_front_mount",
      eyelet_l,
      child_mate="mount",
      spec=@cad.JointSpec::fixed(),
      explode=Some(@cad.ExplodeSpec::offset_mm(dx=0.0, dy=0.0, dz=14.0)),
    )
    .attach(
      "eyelet_back_merge",
      parent_mate="eyelet_back_mount",
      eyelet_r,
      child_mate="mount",
      spec=@cad.JointSpec::fixed(),
      explode=Some(@cad.ExplodeSpec::offset_mm(dx=0.0, dy=0.0, dz=26.0)),
    )
    .attach(
      "battery_mount_joint",
      parent_mate="battery_bay",
      battery,
      child_mate="mount",
      spec=@cad.JointSpec::fixed(),
      explode=Some(@cad.ExplodeSpec::offset_mm(dx=80.0, dy=0.0, dz=-6.0)),
    )
    .attach(
      "electronics_mount_joint",
      parent_mate="electronics_bay",
      electronics,
      child_mate="mount",
      spec=@cad.JointSpec::fixed(),
      explode=Some(@cad.ExplodeSpec::offset_mm(dx=66.0, dy=0.0, dz=10.0)),
    )
    .attach(
      "cover_mount_joint",
      parent_mate="cover_mount",
      cover,
      child_mate="mount",
      spec=@cad.JointSpec::fixed(),
      explode=Some(@cad.ExplodeSpec::offset_mm(dx=96.0, dy=0.0, dz=0.0)),
    )
    .add_wire_run(
      @cad.WireRun::new(
        "vbat_power",
        from_component="battery_2s_14500",
        from_port="vbat",
        to_component="bms_2s_usbc",
        to_port="vbat_in",
        gauge_awg=22,
        length_mm=40.0,
      ),
    )
    .add_wire_run(
      @cad.WireRun::new(
        "vbat_switched",
        from_component="bms_2s_usbc",
        from_port="vbat_out",
        to_component="simplefoc_mini",
        to_port="vm",
        gauge_awg=22,
        length_mm=30.0,
      ),
    )
    .add_wire_run(
      @cad.WireRun::new(
        "logic_5v",
        from_component="simplefoc_mini",
        from_port="v5",
        to_component="esp32_c3_supermini",
        to_port="vin",
        gauge_awg=26,
        length_mm=25.0,
      ),
    )
    .add_wire_run(
      @cad.WireRun::new(
        "bldc_3phase",
        from_component="simplefoc_mini",
        from_port="motor_out",
        to_component=motor_comp_name,
        to_port="phases",
        gauge_awg=24,
        length_mm=70.0,
      ),
    )
    .add_wire_run(
      @cad.WireRun::new(
        "as5600_i2c",
        from_component="esp32_c3_supermini",
        from_port="i2c_enc",
        to_component="as5600_encoder",
        to_port="i2c",
        gauge_awg=28,
        length_mm=90.0,
      ),
    )
    .add_control_binding(
      @cad.ControlBinding::new(
        "capstan_joint",
        actuator=motor_comp_name,
        channel="FOC0",
        mcu_pins="GPIO2/GPIO3/GPIO4 (PWM U/V/W), GPIO5 (nSLEEP Hi-Z), GPIO8/GPIO9 (I2C AS5600)",
        direction="normal",
        gear_ratio=params.gear_ratio(),
        soft_lower=Some(-travel_rad / 2.0),
        soft_upper=Some(travel_rad / 2.0),
      ),
    )

  if params.show_blinds {
    let ctx = build_blinds_context(params)
    root = root.attach(
      "blinds_context_joint",
      parent_mate="blinds_context",
      ctx,
      child_mate="mount",
      spec=@cad.JointSpec::fixed(),
      bom_external=false,
    )
  }
  root
}

///|
/// Builds the optional reference context: the 2-inch faux-wood headrail at
/// the left end of the blind, the two tilt cords dropping into the pod's
/// top slots and wrapping onto the capstan drum, and a stack of tilting
/// slats extending to the right. Marked `bom_external` — it is not part of
/// the product and never enters the BOM.
fn build_blinds_context(p : BlindsParams) -> @cad.Component {
  let lay = blinds_layout(p)
  let ctx_x = lay.capstan_axis_x
  let cord_y = p.cord_leg_spacing_mm / 2.0
  let tangent_y = p.capstan_pitch_diam_mm / 2.0
  let cord_d = p.cord_diam_mm
  let cord_color = @step_cad.Rgb::new(0.08, 0.08, 0.08)

  let mut ctx = @cad.Component::new(
      "blinds_reference_context",
      description="Reference 2-inch faux-wood venetian blind: headrail, tilt cords, slats (not part of the product)",
    )
    // Headrail body (steel U-channel): left end cap just behind the pod,
    // running right, away from the jamb.
    .add_body(
      @cad.BodyPart::box_mm(
        "ref_headrail",
        51.0,
        178.0,
        38.0,
        density=@urdf.Density::steel(),
        color=soft_grey(),
        x_mm=25.0,
        y_mm=61.0,
        z_mm=59.0,
      ),
    )
    .add_body(
      @cad.BodyPart::box_mm(
        "ref_headrail_endcap",
        51.0,
        2.5,
        38.0,
        density=@urdf.Density::abs(),
        color=matte_white(),
        x_mm=25.0,
        y_mm=-27.2,
        z_mm=59.0,
      ),
    )

  // The two tilt cords: from the headrail bottom, through the pod top
  // slots, and into the capstan tangent point.
  for side in [1.0, -1.0] {
    let tag = if side > 0.0 { "front" } else { "back" }
    // Vertical drop from the headrail underside to just above the pod top
    ctx = ctx.add_body(
      @cad.BodyPart::cylinder_mm(
        "ref_tilt_cord_drop_\{tag}",
        cord_d,
        14.0,
        density=@urdf.Density::pla(),
        color=cord_color,
        x_mm=ctx_x,
        y_mm=side * cord_y,
        z_mm=33.0,
      ),
    )
    // Inside the pod: from the top slot down to the drum tangent.
    ctx = ctx.add_body(
      @cad.BodyPart::cylinder_mm(
        "ref_tilt_cord_run_\{tag}",
        cord_d,
        27.0,
        density=@urdf.Density::pla(),
        color=cord_color,
        x_mm=ctx_x,
        y_mm=side * (cord_y + tangent_y) / 2.0,
        z_mm=12.0,
        rx_deg=if side > 0.0 { -7.0 } else { 7.0 },
      ),
    )
  }

  // Six 2-inch slats to the right of the pod, tilted 25 degrees
  for i in 0..<6 {
    let sz = 6.0 - i.to_double() * 32.0
    ctx = ctx.add_body(
      @cad.BodyPart::box_mm(
        "ref_slat_\{i}",
        46.0,
        138.0,
        3.0,
        density=@urdf.Density::abs(),
        color=matte_white(),
        x_mm=25.0,
        y_mm=97.0,
        z_mm=sz,
        ry_deg=25.0,
      ),
    )
  }

  ctx.add_mate_mm_deg("mount", x=0.0, y=0.0, z=0.0, axis=(1.0, 0.0, 0.0))
}

///|
/// Runs the `13-home-blinds` CLI.
pub async fn run_cli() -> Unit {
  let base_spec = {
    "motor": @cli.opt_string(
      help="Motor preset: micro3ph (CrocSee generator + 4:1 print-in-place planetary, default), a2212 (1000KV + same gearbox), 5010 (360KV direct drive)",
    ),
    "capstanDiam": @cli.opt_double(
      24.0,
      help="Capstan pitch diameter in mm (default 24)",
      min=16.0,
      max=36.0,
    ),
    "cordTravel": @cli.opt_double(
      220.0,
      help="Total tilt-cord linear travel per leg in mm (default 220)",
      min=60.0,
      max=400.0,
    ),
    "cordSpacing": @cli.opt_double(
      30.0,
      help="Spacing between the two cord legs where they enter the pod (mm, default 30)",
      min=16.0,
      max=80.0,
    ),
    "showBlinds": @cli.flag(
      help="Include reference 2-inch blind headrail, slats, and tilt cords",
    ),
  }
  let spec = @common.with_output_args(base_spec)
  guard @cli.parse(
      spec,
      prog="13-home-blinds",
      description="Battery-powered ESP32 tilt controller for 2-inch faux-wood Venetian blinds (cord-drum drive).",
    )
    is Some(args) else {
    return
  }
  let motor_str = args.string_opt("motor").unwrap_or("micro3ph")
  let motor = match parse_motor_kind(motor_str) {
    Some(m) => m
    None => {
      @cli.eprintln(
        "Unknown --motor '\{motor_str}'; expected micro3ph, a2212, or 5010",
      )
      abort("")
    }
  }
  let output = @common.output_paths(args)
  let detail = output.print_detail_level()
  let params = BlindsParams::new(
    motor~,
    capstan_pitch_diam_mm=args.double("capstanDiam"),
    cord_travel_mm=args.double("cordTravel"),
    cord_leg_spacing_mm=args.double("cordSpacing"),
    show_blinds=args.flag("showBlinds"),
    detail~,
  )
  let links_text = @fs.read_file("examples/13-home-blinds/supplier-links.txt").text() catch {
    _ => ""
  }
  let comp = build_home_blinds(params~).with_supplier_links(
    @cad.parse_supplier_links(links_text),
  )
  @common.write_output(comp, output, example_dir="examples/13-home-blinds")

  // The print-in-place gear cartridge prints best flat on the bed, so the
  // build package gets a dedicated flat STEP (the same pattern as example
  // 02/08); the assembled one inside the assembly keeps its mounted pose.
  if params.uses_gearbox() {
    match output.build_package {
      Some(dir) => {
        let cartridge_params : @components.PlanetaryGearboxParams = {
          gear_module: gear_module_mm,
          gear_length_mm: gear_face_mm,
          helix_angle_deg: 30.0,
          sun_teeth: 12,
          planet_teeth: 12,
          num_planets: 4,
          pressure_angle_deg: 20.0,
          num_elbows: 4,
          resolution: 6,
          bore_radius_mm: match params.motor {
            Micro3Ph => 1.55
            A2212 => 1.65
            Bldc5010 => 2.1
          },
          planet_bore_radius_mm: 2.65,
          carrier_pin_diam_mm: 4.9,
          carrier_bearing_designation: "",
          output_shaft_diam_mm: 8.0,
          output_shaft_length_mm: 0.0,
          carrier_thickness_mm: 3.5,
          tolerance_mm: gear_tolerance_mm,
          outer_thickness_mm: 3.0,
          include_carrier: false,
        }
        let cartridge = @components.planetary_print_in_place(
          name="gear_cartridge",
          params=cartridge_params,
          detail=@step_common.DetailLevel::Detailed,
        )
        @step_cad.write_text_file(
          @cad.orient_print_design(cartridge.to_design()).to_step_file(),
          Some(dir + "/printable/PGB-CARTRIDGE.step"),
        )
      }
      None => ()
    }
  }
}
