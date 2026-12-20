///|
/// 13-home-blinds — Battery-powered ESP32 blind-tilt actuator for 2-inch
/// faux-wood Venetian blinds with cord tilt.
///
/// ## How it actually tilts the blind (100% Non-Destructive)
///
/// The tilt cord of a 2-inch blind hangs down from the headrail as two
/// parallel legs, each ending in a white plastic tassel. Pulling one leg
/// tilts the slats one way; pulling the other leg tilts them back.
///
/// This pod mounts flush to the flat drywall to the left of the window
/// (no headrail clip, no jamb interference) and drives both intact cords
/// via a **dual-tangent pinch-capstan drive**:
///
/// - **No cutting cords, no removing tassels**: pop off the magnetic front
///   cover, squeeze the two thumb-release tabs on the spring-loaded pinch
///   idler arms, lay both intact cords straight into the open-front U-slots
///   (top wall, bay divider, and floor), release the arms, and snap the cover
///   back on.
/// - Both hanging cords pass **straight down vertically** on opposite tangent
///   sides of the central `Ø26 mm` O-ring-tired drive wheel (`Y = ±13.9 mm`),
///   pinched into the V-groove by two `688-2RS` ball-bearing idler rollers
///   (`Y = ±22.5 mm`).
/// - Turning the drive wheel CW pulls the right cord (`+Y`) down while feeding
///   the left cord (`-Y`) up; turning CCW does the reverse. Both intact white
///   plastic tassels hang completely free below the pod and never wrap or tangle.
/// - Manual tilting still works with zero power: the DRV8313 driver sleeps in
///   Hi-Z and the 4:1 herringbone planetary (or 1:1 direct-drive 5010)
///   back-drives smoothly by hand.
///
/// ## Drivetrain & Stator-Only Motor Mounting
///
/// Every supported motor is an outrunner whose outer bell spins, so every
/// motor bolts strictly by its **stationary rear stator flange** to the
/// `chassis_backplate` with 4× M3 screws (no bell clamp!). Zero hardened
/// steel shaft drilling is required:
///
/// - `micro3ph` (default) & `a2212`: BLDC motor -> press-fit printed sun gear
///   inside the **print-in-place 4:1 herringbone planetary cartridge**
///   (module 1.0, 12T sun / 4× 12T planets / 36T ring, 4 elbows, from
///   `gmlewis/step/components/planetary`) -> printed carrier plate with
///   integral planet pins (`HB-CARRIER`) and a press-fit output hub
///   (`HB-CARRIER-HUB`) carrying the `Ø8 mm` bearing journal (riding in a
///   `688-2RS` bearing in the gear web) and the **6 mm hex drive nose** that
///   mates directly into `HB-DRIVE-WHEEL` (retained by 1× `M3×10` screw).
/// - `5010` (1:1 direct drive): skips the gearbox; `HB-DRIVE-WHEEL` has a
///   `Ø4.2 mm` centering bore and 4× `Ø3.2 mm` bolt holes on a `Ø12 mm` bolt
///   circle that bolt straight onto the 5010-360KV's 4-bolt rotor face.
///
/// ## Coordinate Frame (`X = 0` is the flat drywall to the left of the window)
///
/// - `+X`: into the room (away from the wall).
/// - `+Y`: rightward along the wall toward the window opening.
/// - `+Z`: vertically UP (`Z = 0` is the motor / drive-wheel axis).
///
/// All electronics are sleep-current only (<100 µA) between moves.

///|
fn matte_white() -> @step_cad.Rgb {
  @step_cad.Rgb::new(0.95, 0.95, 0.94)
}

///|
fn carrier_green() -> @step_cad.Rgb {
  @step_cad.Rgb::new(0.20, 0.75, 0.40)
}

///|
fn carrier_hub_lime() -> @step_cad.Rgb {
  @step_cad.Rgb::new(0.45, 0.85, 0.30)
}

///|
fn web_slate() -> @step_cad.Rgb {
  @step_cad.Rgb::new(0.48, 0.32, 0.72)
}

///|
fn wheel_cyan() -> @step_cad.Rgb {
  @step_cad.Rgb::new(0.15, 0.68, 0.85)
}

///|
fn idler_amber() -> @step_cad.Rgb {
  @step_cad.Rgb::new(0.90, 0.55, 0.15)
}

///|
fn clamp_orange() -> @step_cad.Rgb {
  @step_cad.Rgb::new(0.88, 0.45, 0.14)
}

///|
fn retainer_teal() -> @step_cad.Rgb {
  @step_cad.Rgb::new(0.25, 0.72, 0.72)
}

///|
fn soft_gray() -> @step_cad.Rgb {
  @step_cad.Rgb::new(0.76, 0.78, 0.80)
}

///|
fn alu_silver() -> @step_cad.Rgb {
  @step_cad.Rgb::new(0.80, 0.82, 0.85)
}

///|
fn steel_gray() -> @step_cad.Rgb {
  @step_cad.Rgb::new(0.58, 0.61, 0.65)
}

///|
fn rubber_black() -> @step_cad.Rgb {
  @step_cad.Rgb::new(0.10, 0.10, 0.11)
}

///|
fn wall_paint() -> @step_cad.Rgb {
  @step_cad.Rgb::new(0.92, 0.90, 0.86)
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
/// Example-local heat-set insert: a plain brass tube with `seat`/`top` mates.
fn heat_set_insert_comp(
  name : String,
  part_number : String,
  od_mm : Double,
  bore_mm : Double,
  length_mm : Double,
  cost_usd : Double,
) -> @cad.Component {
  let description = "Brass heat-set insert \{od_mm} mm OD x \{length_mm} mm long"
  @cad.Component::new(name, description~)
  .with_part(purchased_part(part_number, description, "Brass", cost_usd))
  .add_body(
    @cad.BodyPart::tube_mm(
      name + "_body",
      od_mm,
      bore_mm,
      length_mm,
      z_mm=length_mm / 2.0,
      density=@urdf.Density::brass(),
      color=gold_anodized(),
    ),
  )
  .add_mate_mm_deg("seat")
  .add_mate_mm_deg("top", z=length_mm)
}

///|
/// ISO 4762 socket-head cap screw with the existing `@components` helper.
fn shcs_screw(
  name : String,
  length_mm : Double,
  p : BlindsParams,
) -> @cad.Component {
  @components.iso_shcs_screw(
    name~,
    size=@step_standards.M3,
    length_mm~,
    detail=p.detail,
  )
}

///|
/// ISO 7049 M2 pan-head self-tapping screw (head extends along +Z, shank along -Z,
/// `head_seat` at z = 0 — matching `iso_shcs_screw`).
fn pan_head_m2_screw(name : String, length_mm : Double) -> @cad.Component {
  let screw_blue = @step_cad.Rgb::new(0.20, 0.45, 0.90)
  let part = purchased_part(
    "ISO7049-M2x4", "M2 x 4 mm self-tapping pan-head screw (BMS, ESP32, SimpleFOC, and AS5600 retention)",
    "Steel, zinc plated", 0.02,
  )
  @cad.Component::new(name, description="M2 x \{length_mm} mm pan-head screw")
  .with_part(part)
  .add_body(
    @cad.BodyPart::cylinder_mm(
      name + "_head",
      4.0,
      1.6,
      z_mm=0.8,
      density=@urdf.Density::steel(),
      color=screw_blue,
    ),
  )
  .add_body(
    @cad.BodyPart::cylinder_mm(
      name + "_shank",
      2.0,
      length_mm,
      z_mm=-length_mm / 2.0,
      density=@urdf.Density::steel(),
      color=screw_blue,
    ),
  )
  .add_mate_mm_deg("head_seat")
  .add_mate_mm_deg("tip", z=-length_mm)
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
/// Axial gap between the backplate and a motor's stator flange. The motor's
/// rear-facing phase wires need room to bend out from behind the stator;
/// a flush-mounted motor traps them against the backplate. The motor flange
/// therefore bolts to four printed standoff posts on the backplate.
let motor_standoff_mm : Double = 6.0

///|
/// Face width of the herringbone gear stage.
let gear_face_mm : Double = 6.5

///|
/// Tolerance applied to the herringbone flanks; 0.1 mm suits FDM PETG.
let gear_tolerance_mm : Double = 0.1

///|
/// Support-free hole geometry: a 45-degree teardrop's roof meets its circle at
/// `r/sqrt(2)` on each axis and peaks at `r*sqrt(2)` along the build direction.
const SUPPORT_FREE_TANGENT_FACTOR : Double = 0.7071067811865476

///|
const SUPPORT_FREE_PEAK_FACTOR : Double = 1.4142135623730951

///|
/// M3 self-tapping pilot diameter used by the printed screw bosses.
const M3_PILOT_DIAM_MM : Double = 2.6

///|
/// Chassis harness pass-through (bay divider) and USB-C floor slot.
const GROMMET_HOLE_DIAM_MM : Double = 12.0

///|
const GROMMET_HOLE_PROFILE_X_MM : Double = 7.5

///|
const GROMMET_HOLE_Y_GEARED_MM : Double = 14.5

///|
const GROMMET_HOLE_Y_DIRECT_MM : Double = 19.0

///|
const USB_SLOT_W_MM : Double = 9.0

///|
const USB_SLOT_H_MM : Double = 6.0

///|
const USB_SLOT_X_MM : Double = 9.5

///|
const USB_SLOT_Y_MM : Double = 15.0

///|
/// BMS USB-C board standoff bosses on the bay floor.
const BMS_BOSS_DIAM_MM : Double = 5.0

///|
const BMS_BOSS_PILOT_MM : Double = 2.1

///|
const BMS_BOSS_LEN_MM : Double = 1.5

///|
const BMS_BOSS_X_A_MM : Double = 6.0

///|
const BMS_BOSS_X_B_MM : Double = 18.5

///|
const BMS_BOSS_Y_MM : Double = 10.5

///|
/// Press-fit magnet collars (no adhesive): the pocket is slightly smaller
/// than the Ø8 x 1.5 mm magnet.
const MAGNET_COLLAR_DEPTH_MM : Double = 1.5

///|
const MAGNET_POCKET_DIAM_MM : Double = 7.95

///|
const MAGNET_GUSSET_RUN_MM : Double = 4.0

///|
const MAGNET_COLLAR_WIDTH_MM : Double = 10.5

///|
const MAGNET_COLLAR_HEIGHT_MM : Double = 12.0

///|
/// Chassis cover-magnet press-fit pads and the 45-degree gussets under them.
const MAGNET_PAD_DEPTH_MM : Double = 3.5

///|
const MAGNET_PAD_INNER_Y_MM : Double = 24.0

///|
const MAGNET_PAD_CENTER_Y_MM : Double = 29.0

///|
const MAGNET_PAD_WIDTH_MM : Double = 10.0

///|
const MAGNET_PAD_HEIGHT_MM : Double = 12.0

///|
const MAGNET_PAD_TOP_Z_MM : Double = 18.0

///|
const MAGNET_PAD_BOTTOM_Z_MM : Double = -70.0

///|
/// Chassis pinch-idler pivot bosses and their 45-degree support wedges.
const IDLER_PIVOT_Y_MM : Double = 25.0

///|
const IDLER_PIVOT_Z_MM : Double = -16.0

///|
/// World Z of the pinch-idler tension screws and compression springs, centered
/// vertically on the idler arms' thumb-release tabs (`Z ∈ [+12, +20 mm]`).
const IDLER_TENSION_Z_MM : Double = 16.0

///|
const IDLER_PIVOT_BOSS_DIAM_MM : Double = 7.5

///|
const IDLER_PIVOT_BOSS_LEN_MM : Double = 4.0

///|
const IDLER_PIVOT_BOSS_BACK_MM : Double = 7.5

///|
const IDLER_PIVOT_WEB_W_MM : Double = 4.0

///|
const IDLER_PIVOT_WEB_Y_MM : Double = 5.0

///|
const IDLER_PIVOT_WEB_H_MM : Double = 6.0

///|
const IDLER_PIVOT_WEB_CENTER_Y_MM : Double = 28.5

///|
/// Split planetary carrier: plate with 12.2 mm AF hex torque socket + rear
/// flush M3x10 countersunk steel bolt clamping into a brass HEATSET-M3-4
/// insert inside the 12.0 mm AF hex-keyed output hub (`HB-CARRIER-HUB`).
const CARRIER_PLATE_DIAM_MM : Double = 32.5

///|
const CARRIER_PLATE_THICK_MM : Double = 3.5

///|
const CARRIER_HEX_SOCKET_AF_MM : Double = 12.2

///|
const CARRIER_HUB_HEX_AF_MM : Double = 12.0

///|
const CARRIER_HEX_FLOOR_MM : Double = 1.8

///|
const CARRIER_BRIDGE_FILM_MM : Double = 0.2

///|
const CARRIER_SCREW_CLEAR_DIAM_MM : Double = 3.4

///|
const CARRIER_HUB_INSERT_BORE_MM : Double = 4.5

///|
const CARRIER_HUB_INSERT_DEPTH_MM : Double = 5.0

///|
const CARRIER_JOURNAL_DIAM_MM : Double = 7.95

///|
const CARRIER_HEX_AF_MM : Double = 6.0

///|
/// Planet carrier pins sized for MR74-2RS miniature ball bearings (4x7x2.5 mm),
/// with integral 0.6 mm standoff collars contacting only the stationary inner
/// race so the carrier plate never rubs against the sun or planet gear faces.
const CARRIER_PIN_DIAM_MM : Double = 3.95

///|
const CARRIER_PIN_LEN_MM : Double = 6.0

///|
const CARRIER_STANDOFF_DIAM_MM : Double = 5.2

///|
const CARRIER_STANDOFF_HEIGHT_MM : Double = 0.6

///|
const PLANET_BEARING_ID_MM : Double = 4.0

///|
const PLANET_BEARING_OD_MM : Double = 7.0

///|
const PLANET_BEARING_WIDTH_MM : Double = 2.5

///|
const PLANET_BORE_RADIUS_MM : Double = 3.525

///|
/// Inner diameter of the integral Z=0 bearing stop shoulder inside each planet
/// gear: clears the MR74-2RS inner race (Ø5.2 mm) and Ø3.95 mm carrier pin
/// while supporting the Ø7.0 mm outer race from Z = 0..4.0 mm (flush 2.5 mm
/// pocket at Z = 4.0..6.5 mm, 100% support-free on the build plate).
const PLANET_BEARING_STOP_ID_MM : Double = 5.4

///|
const CARRIER_PIN_RADIUS_MM : Double = 12.0

///|
const CARRIER_HEX_NOSE_CLEARANCE_MM : Double = 0.5

///|
/// Drive-wheel 45-degree print chamfers, magnet hub, and 5010 spacer.
const WHEEL_FLANGE_THICK_MM : Double = 1.8

///|
const WHEEL_CHEEK_THICK_MM : Double = 1.2

///|
const WHEEL_CHEEK_FLANGE_ZONE_MM : Double = WHEEL_FLANGE_THICK_MM +
  WHEEL_CHEEK_THICK_MM

///|
const WHEEL_CHAMFER_INSET_MM : Double = 1.0

///|
const WHEEL_CHAMFER_OUTER_MARGIN_MM : Double = 1.0

///|
const WHEEL_HEX_BORE_AF_MM : Double = 6.2

///|
const HEX_CIRCUMRADIUS_FACTOR : Double = 1.1547005383792515

///|
const WHEEL_5010_CENTER_BORE_MM : Double = 4.2

///|
const WHEEL_5010_BOLT_DIAM_MM : Double = 3.2

///|
const WHEEL_5010_BOLT_CIRCLE_MM : Double = 12.0

///|
const WHEEL_HUB_DIAM_MM : Double = 14.0

///|
/// Height of the geared drive-wheel front hub (`z = +5.0..+11.2 mm`): houses
/// a 45-degree hex-to-M3 print transition, a 90-degree countersink for the
/// flush M3x10 retainer screw (`head_top` at `z = +8.7`), and a Ø5.95 x 2.5 mm
/// press-fit magnet pocket in front of the screw head (zero glue).
const WHEEL_HUB_GEARED_HEIGHT_MM : Double = 6.2

///|
/// Height of the 5010 direct-drive front magnet collet (`z = +5.0..+8.0 mm`):
/// Ø10 mm 4-jaw press-fit collet with Ø5.95 x 2.5 mm coaxial magnet pocket
/// and 4x Ø5.8 mm flutes clearing the 4x M3x16 rotor bolts on Ø12 mm BCD.
const WHEEL_HUB_5010_HEIGHT_MM : Double = 3.0

///|
const WHEEL_HUB_5010_COLLET_DIAM_MM : Double = 10.0

///|
const SENSE_MAGNET_POCKET_DIAM_MM : Double = 5.95

///|
const SENSE_MAGNET_THICK_MM : Double = 2.5

///|
const WHEEL_HUB_BORE_MM : Double = 3.4

///|
/// Backplate PCB pocket rails and M2 edge-clamp bosses (zero VHB tape).
const PCB_CLAMP_BOSS_OD_MM : Double = 4.4

///|
const PCB_CLAMP_BOSS_PILOT_MM : Double = 1.7

///|
const PCB_CLAMP_BOSS_H_MM : Double = 1.7

///|
const SIMPLEFOC_CENTER_Y_MM : Double = 15.0

///|
const SIMPLEFOC_CENTER_Z_MM : Double = -39.8

///|
const ESP32_CENTER_Y_MM : Double = 15.0

///|
const ESP32_CENTER_Z_MM : Double = -65.5

///|
const WHEEL_5010_SPACER_HEIGHT_MM : Double = 3.0

///|
const WHEEL_NOOP_CUTTER_DIAM_MM : Double = 1.0

///|
const WHEEL_NOOP_CUTTER_HEIGHT_MM : Double = 1.0

///|
const WHEEL_NOOP_CUTTER_OFFSET_Z_MM : Double = 1000.0

///|
/// Cell-retainer plate: a flat bar on the cell tops, printed on its largest
/// face. Its footprint corners are filleted so the first layer does not warp.
const CELL_RETAINER_LEN_MM : Double = 16.0

///|
const CELL_RETAINER_WIDTH_MM : Double = 31.6

///|
const CELL_RETAINER_THICK_MM : Double = 4.5

///|
const CELL_RETAINER_CORNER_RADIUS_MM : Double = 3.0

///|
const CELL_RETAINER_BACK_X_MM : Double = 3.0

///|
const CELL_RETAINER_CENTER_Y_MM : Double = -15.0

///|
const CELL_RETAINER_BOTTOM_Z_MM : Double = -30.8

///|
/// Keyed anti-rotation cradle dimensions for `PGB-CARTRIDGE`'s outer ring gear
/// (`r_outer = 22.25 mm`). Two horizontal lugs on the ring slide into matching
/// U-channel rails on `HB-CHASSIS` (grown straight off the backplate, 100%
/// support-free) with a rear axial stop at `X = lay.gear_x0`.
const RING_OUTER_RADIUS_MM : Double = 22.25

///|
const RING_KEY_LUG_OUTER_Y_MM : Double = 27.0

///|
const RING_KEY_LUG_HEIGHT_MM : Double = 4.0

///|
const RING_KEY_RAIL_CLEARANCE_MM : Double = 0.2

///|
const RING_KEY_RAIL_INNER_Y_MM : Double = 22.6

///|
const RING_KEY_RAIL_THICK_MM : Double = 1.8

///|
/// Corner fillet radii on `PGB-CARTRIDGE` ring lugs, `HB-GEAR-WEB`, and
/// `HB-IDLER-ARM-L/R` so no 3D-printed part has sharp 90-deg bed corners.
const RING_KEY_LUG_FILLET_MM : Double = 1.5

///|
const RING_TOP_PAD_FILLET_MM : Double = 1.0

///|
const GEAR_WEB_CORNER_RADIUS_MM : Double = 3.0

///|
const IDLER_ARM_CORNER_RADIUS_MM : Double = 2.5

///|
/// Outer corner fillet radius on `HB-CHASSIS` (reduces first-layer bed
/// warping and matches `HB-COVER`'s 4.0 mm inner skirt fillet).
const CHASSIS_CORNER_RADIUS_MM : Double = 4.0

///|
/// Outer corner fillet radius on `HB-COVER` (2.0 mm skirt wall thickness
/// gives a 4.0 mm inner fillet matching `HB-CHASSIS`).
const COVER_CORNER_RADIUS_MM : Double = 6.0

///|
/// Print-only internal micro-fissure channel diameter (`print_cutters`, Ø0.5 mm
/// blind vertical voids) that force OrcaSlicer / Bambu Studio to wrap
/// continuous concentric solid perimeter walls across high-stress Z-layer seams.
const FISSURE_DIAM_MM : Double = 0.5

///|
/// Blind-end skin margin kept above and below each enclosed micro-fissure
/// channel so the void never breaks through an exterior face.
const FISSURE_END_MARGIN_MM : Double = 1.0

///|
/// Overlap used when fusing stepped bosses/pins into their base plate before
/// applying print-only micro-fissure cutters so OCCT produces one watertight
/// `BREP_WITH_VOIDS` solid.
const PRINT_FUSE_OVERLAP_MM : Double = 0.2

///|
/// Carrier plate mid-web fissure circle radius (midway between the 12.2 mm AF
/// central hex socket `r_corner = 7.04` and the Ø24 mm planet pin circle
/// `r = 12.0`).
const CARRIER_WEB_FISSURE_RADIUS_MM : Double = 9.0

///|
/// Carrier hub lower hex-base-to-journal seam fissure circle radius (clears
/// both the Ø4.5 mm M3 heat-set insert bore `r = 2.25` and the Ø7.95 mm
/// journal OD `r = 3.975`).
const CARRIER_HUB_LOWER_FISSURE_R_MM : Double = 3.1

///|
/// Carrier hub journal-to-hex-nose fissure circle radius (inside alternating
/// 6 mm hex corners `r_corner = 3.464`, clearing both the Ø2.6 mm M3 pilot
/// `r = 1.3` and the hex walls).
const CARRIER_HUB_FISSURE_RADIUS_MM : Double = 2.35

///|
/// Drive wheel core torque-ring fissure circle radius (clears the 6.2 mm hex
/// bore, the 5010 Ø3.2 mm bolt pattern at 45/135/225/315 deg, and the Ø22 mm
/// O-ring groove root `r = 11.0`).
const WHEEL_CORE_FISSURE_RADIUS_MM : Double = 7.5

///|
/// Drive wheel geared hub-seam fissure circle radius (clears the Ø5.95 mm
/// magnet pocket `r = 2.975` and the Ø14 mm hub OD `r = 7.0`).
const WHEEL_HUB_FISSURE_RADIUS_MM : Double = 5.0

///|
/// Top of the pod (the chassis top wall's outside face).
const POD_TOP_Z_MM : Double = 30.0

///|
/// Example-local heat-set insert standard. These are modeled as plain brass
/// tubes so the example needs no library changes; the printed bosses use the
/// matching hole diameters.
const M3_INSERT_OD_MM : Double = 4.6

///|
const M3_INSERT_BORE_MM : Double = 3.2

///|
const M3_INSERT_LEN_MM : Double = 4.0

///|
const M3_INSERT_SHORT_LEN_MM : Double = 3.0

///|
/// Motor-to-sun positive coupling: a `5.8 mm AF` hexagonal sun bore driven by
/// a heavy-duty `Ø18 x 6.8 mm` printed clamp hub (`HB-SUN-CLAMP`) with dual
/// opposed captive ISO 4032 M3 steel hex nuts and dual M3x8 steel SHCS.
const SUN_HEX_INRADIUS_MM : Double = 2.9

///|
/// Axial gap between motor front face and `PGB-CARTRIDGE` (`7.2 mm`): houses
/// `HB-SUN-CLAMP` while keeping `2.3..2.8 mm` of shaft inside the sun gear.
const MOTOR_GEAR_GAP_MM : Double = 7.2

///|
const SUN_CLAMP_HEX_AF_MM : Double = 5.6

///|
const SUN_CLAMP_BODY_DIAM_MM : Double = 18.0

///|
const SUN_CLAMP_BODY_LEN_MM : Double = 6.8

///|
const SUN_CLAMP_HEX_LEN_MM : Double = 6.0

///|
/// Integral sun-face standoff collar on `HB-SUN-CLAMP` (`Ø8.0 x 0.6 mm`,
/// `r = 4.0 mm`): contacts ONLY the sun gear's solid hub (`r = 3.35..4.75 mm`)
/// while clearing all four planet gears (`r >= 5.0 mm`) by 1.0 mm radially and
/// holding the `Ø18.0 mm` clamp collar 0.6 mm axially clear of the planet faces.
const SUN_CLAMP_STANDOFF_DIAM_MM : Double = 8.0

///|
const SUN_CLAMP_STANDOFF_HEIGHT_MM : Double = 0.6

///|
/// Captive ISO 4032 M3 steel hex nut pocket dimensions in `HB-SUN-CLAMP`.
const SUN_CLAMP_NUT_SLOT_W_MM : Double = 5.7

///|
const SUN_CLAMP_NUT_SLOT_D_MM : Double = 2.6

///|
const SUN_CLAMP_NUT_SLOT_H_MM : Double = 5.6

///|
const SUN_CLAMP_NUT_CENTER_Y_MM : Double = 5.4

///|
const SUN_CLAMP_FISSURE_X_MM : Double = 2.35

///|
/// Gear-web retention: two M3 screws through the web into side-wall bosses.
const GEAR_WEB_SCREW_Y_MM : Double = 28.0

///|
const GEAR_WEB_SCREW_Z_MM : Double = -8.0

///|
const GEAR_WEB_BOSS_OD_MM : Double = 8.0

///|
const GEAR_WEB_BOSS_LEN_MM : Double = 5.0

///|
/// Idler-arm bearing post and base pad (fills the post's underside crescent).
const IDLER_BEARING_POST_DIAM_MM : Double = 7.9

///|
const IDLER_BEARING_POST_LEN_MM : Double = 5.0

///|
const IDLER_BEARING_PAD_DIAM_MM : Double = 9.0

///|
const IDLER_ARM_PLATE_THICK_MM : Double = 3.0

///|
const IDLER_ARM_PLATE_BACK_X_MM : Double = -5.5

///|
/// Master parametric specification for the automated blind tilter.
///
/// Coordinate frame (`X = 0` is the flat drywall to the left of the window):
/// - `+X`: into the room (away from the wall).
/// - `+Y`: rightward along the wall toward the window opening.
/// - `+Z`: vertically UP (`Z = 0` is the motor / drive-wheel axis).
pub(all) struct BlindsParams {
  /// Which on-hand brushless motor drives the tilter (selects the gearbox).
  motor : BlindMotorKind
  /// Pitch diameter of the central O-ring-tired drive wheel, in millimeters.
  capstan_pitch_diam_mm : Double
  /// Axial width of the drive wheel, in millimeters.
  capstan_width_mm : Double
  /// Diameter of the blind tilt cord, in millimeters.
  cord_diam_mm : Double
  /// Total linear travel of each cord leg from one extreme of tilt to the other.
  cord_travel_mm : Double
  /// Center-to-center spacing between the two vertical cord runs in the pod,
  /// in millimeters (defaults to `capstan_pitch_diam_mm + cord_diam_mm = 27.8`).
  cord_leg_spacing_mm : Double
  /// Wall thickness of the 3D-printed housing, in millimeters.
  wall_thickness_mm : Double
  /// When true, also attach a reference flat wall + 2-inch blind headrail/slat
  /// assembly with intact cords and tassels (context geometry, not in BOM).
  show_blinds : Bool
  /// Level of detail used when compiling the pod geometry.
  detail : @step_common.DetailLevel
}

///|
/// Builds validated default parameters for the automated blind tilter.
pub fn BlindsParams::new(
  motor~ : BlindMotorKind = BlindMotorKind::Micro3Ph,
  capstan_pitch_diam_mm~ : Double = 26.0,
  capstan_width_mm~ : Double = 10.0,
  cord_diam_mm~ : Double = 1.8,
  cord_travel_mm~ : Double = 220.0,
  cord_leg_spacing_mm~ : Double = 27.8,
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
/// Overall gear reduction from motor rotor to central drive wheel.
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
/// Motor output-shaft diameter in millimeters.
pub fn BlindsParams::motor_shaft_diam_mm(self : BlindsParams) -> Double {
  match self.motor {
    Micro3Ph => 3.0
    A2212 => 3.17
    Bldc5010 => 4.0
  }
}

///|
/// Width of the printed pod across Y (along the wall), in millimeters.
/// Wide enough (`68.0 mm`, `Y ∈ [-34, +34]`) to house the central `Ø26 mm`
/// drive wheel (`Y ∈ [-13, +13]`) and both `688-2RS` pinch idler rollers
/// (`Ø16 mm` centered at `Y = ±22.5 mm`) cleanly inside the 3 mm side walls.
pub fn BlindsParams::pod_width_mm(self : BlindsParams) -> Double {
  let _ = self

  //
  68.0
}

///|
/// Y offset (±) of each vertical cord tangent to the central drive wheel.
fn BlindsParams::cord_tangent_y_mm(self : BlindsParams) -> Double {
  self.capstan_pitch_diam_mm / 2.0 + self.cord_diam_mm / 2.0
}

///|
/// Layout of the pod along X, derived from the motor selection. All X
/// positions are measured from the flat wall plane (`X = 0`).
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
/// Guarantees `capstan_axis_x >= 29.0 mm` (5010) and `>= 40.0 mm`
/// (micro3ph/a2212) so the battery and PCBs (`X ∈ [3.5, 22 mm]`) sit well
/// behind the two vertical tilt cords.
fn blinds_layout(p : BlindsParams) -> Layout {
  let wall = p.wall_thickness_mm
  // 6 mm standoff posts on the backplate give the motor's rear phase wires
  // room to escape from behind the stator before turning into the pod.
  let motor_face_x = wall + motor_standoff_mm + p.motor_length_mm()
  let half_wheel = p.capstan_width_mm / 2.0

  //
  if p.uses_gearbox() {
    // 0.6 mm clearance after motor rotor cap + 1.2 mm gear_rib + 1.0 mm float
    let gear_x0 = motor_face_x + MOTOR_GEAR_GAP_MM
    let gear_x1 = gear_x0 + gear_face_mm
    // 0.6 mm float between gear face and carrier plate.
    let carrier_x0 = gear_x1 + 0.6
    let carrier_x1 = carrier_x0 + 3.5
    // 1.5 mm gap so the 1.0 mm proud bearing lip on gear_web clears the carrier by 0.5 mm.
    let web_x0 = carrier_x1 + 1.5
    // 688-2RS bearing sits inside the web plate (5 mm wide); drive wheel clears it.
    let wheel_back_x = web_x0 + 5.0 + 0.8
    let axis_x = wheel_back_x + half_wheel
    // Front hub (+6.2 mm) houses recessed countersunk M3 + flush Ø6x2.5 mm
    // press-fit diametric sense magnet; + air gap (1.4) + AS5600 PCB (1.6)
    let magnet_front_x = axis_x + half_wheel + WHEEL_HUB_GEARED_HEIGHT_MM
    let cover_inner_x = magnet_front_x + 1.4 + 1.6
    {
      gear_x0,
      gear_x1,
      carrier_x0,
      web_x0,
      capstan_axis_x: axis_x,
      cover_inner_x,
      pod_depth_mm: cover_inner_x + 2.8,
    }
  } else {
    // Direct drive (5010): 3.0 mm integral rear spacer boss on HB-DRIVE-WHEEL
    // bolts straight to the 5010 rotor face at X = motor_face_x (27.0 mm).
    let wheel_back_x = motor_face_x + 3.0
    let axis_x = wheel_back_x + half_wheel
    // 5010 4-jaw coaxial press-fit magnet collet (+3.0 mm) holds the sense
    // magnet flush at axis_x + half_wheel + 3.0 mm while clearing 4x M3x16 bolts.
    let magnet_front_x = axis_x + half_wheel + WHEEL_HUB_5010_HEIGHT_MM
    let cover_inner_x = magnet_front_x + 1.4 + 1.6
    {
      gear_x0: 0.0,
      gear_x1: 0.0,
      carrier_x0: 0.0,
      web_x0: 0.0,
      capstan_axis_x: axis_x,
      cover_inner_x,
      pod_depth_mm: cover_inner_x + 2.8,
    }
  }
}

///|
/// X position of the drive wheel centerline (and vertical cord plane).
pub fn BlindsParams::capstan_center_x_mm(self : BlindsParams) -> Double {
  blinds_layout(self).capstan_axis_x
}

///|
/// Axial length and tip reach of the selected motor's output shaft, measured
/// from the motor's local origin (its stator mounting face). The exploded view
/// has to clear the whole motor, shaft included: the shaft reaches past the
/// rotor bell and into the gear cartridge.
priv struct MotorShaft {
  length_mm : Double
  tip_mm : Double
}

///|
/// The selected motor's output shaft in the motor's own frame. `build_motor`
/// places the shaft from these values, so the geometry and the exploded view
/// cannot drift apart.
fn BlindsParams::motor_shaft(self : BlindsParams) -> MotorShaft {
  match self.motor {
    Micro3Ph => { length_mm: 10.0, tip_mm: 23.5, }
    A2212 => { length_mm: 10.0, tip_mm: 36.5, }
    Bldc5010 => { length_mm: 12.0, tip_mm: 30.0, }
  }
}

///|
/// URDF link name of the selected motor sub-assembly.
fn motor_component_name(kind : BlindMotorKind) -> String {
  match kind {
    Micro3Ph => "motor_micro3ph"
    A2212 => "motor_a2212"
    Bldc5010 => "motor_5010"
  }
}

///|
/// Clearance between consecutive exploded-view stations, in millimeters.
let explode_gap_mm : Double = 8.0

///|
/// Air kept between the chassis front rim (and its latch magnets) and the first
/// exploded station, so the train reads as pulled out of the pod rather than
/// still sitting inside it.
let explode_rim_clear_mm : Double = 6.0

///|
/// +X exploded-view offsets (mm) for every serviceable link, keyed by link
/// name.
///
/// The pod is a closed box with exactly one opening — the front, behind the
/// magnet cover — so every serviceable part is installed and removed along +X.
/// The exploded view therefore spreads the parts along that one axis, in
/// assembly order, each station cleared of the one before it. Nothing is
/// exploded backwards into the drywall, sideways through a side wall, or down
/// through the bay floor.
///
/// The drive bay and the electronics bay are separated by the bay divider in Z,
/// so a part from one can never meet a part from the other; each bay is laid
/// out on its own, and the cover — which wraps both bays — goes last.
fn blinds_explode_offsets(p : BlindsParams) -> Map[String, Double] {
  let lay = blinds_layout(p)
  let geared = p.uses_gearbox()
  let wall = p.wall_thickness_mm
  let half_wheel = p.capstan_width_mm / 2.0
  let motor_rear = wall + motor_standoff_mm
  let shaft = p.motor_shaft()
  let axis_x = lay.capstan_axis_x

  //
  // Drive bay, deepest part first. The two pinch idler arms — and then the two
  // springs — are mirror-symmetric and sit at opposite Y, so each pair shares
  // one station.
  let drive : Array[(Array[String], Double, Double)] = [
    ([motor_component_name(p.motor)], motor_rear, motor_rear + shaft.tip_mm),
  ]
  if geared {
    // Sun clamp hub explodes cleanly off the motor shaft, ahead of the motor
    // and right behind the planetary gear cartridge.
    drive.push(
      (
        ["sun_clamp_hub"],
        lay.gear_x0 - SUN_CLAMP_BODY_LEN_MM,
        lay.gear_x0 + SUN_CLAMP_HEX_LEN_MM,
      ),
    )
    drive.push((["gear_cartridge"], lay.gear_x0, lay.gear_x1))
    drive.push(
      (["planet_bearings"], lay.gear_x1 - PLANET_BEARING_WIDTH_MM, lay.gear_x1),
    )
    // Carrier plate (with integral pins & 0.6 mm bearing-inner-race standoffs)
    // and its press-fit output hub explode as two distinct printed parts.
    let nose_local = axis_x -
      lay.carrier_x0 -
      half_wheel +
      (p.capstan_width_mm - 0.5)
    drive.push(
      (
        ["carrier"],
        lay.carrier_x0 - CARRIER_PIN_LEN_MM,
        lay.carrier_x0 + CARRIER_PLATE_THICK_MM,
      ),
    )
    drive.push(
      (
        ["carrier_hub"],
        lay.carrier_x0 + CARRIER_HEX_FLOOR_MM,
        lay.carrier_x0 + nose_local,
      ),
    )
    drive.push((["gear_web"], lay.web_x0 - 1.0, lay.web_x0 + 3.5))
    drive.push((["bearing_688_2rs"], lay.web_x0, lay.web_x0 + 5.0))
    drive.push(
      (
        ["drive_wheel"],
        axis_x - half_wheel,
        axis_x + half_wheel + WHEEL_HUB_GEARED_HEIGHT_MM,
      ),
    )
  } else {
    // Direct drive: the wheel carries a 3 mm rear spacer boss onto the rotor.
    drive.push(
      (
        ["drive_wheel"],
        axis_x - half_wheel - 3.0,
        axis_x + half_wheel + WHEEL_HUB_5010_HEIGHT_MM,
      ),
    )
  }
  drive.push((["idler_arm_l", "idler_arm_r"], axis_x - 5.5, axis_x + 3.0))

  //
  // Electronics bay: separate the backplate PCBs from the 14500 cells and the
  // cell retainer bar so every module and M2 clamp screw is clearly visible.
  let electronics : Array[(Array[String], Double, Double)] = [
    (["electronics_stack"], 3.0, 21.5),
    (["battery_2s_14500"], 4.25, 18.75),
    (["cell_retainer"], 3.0, 19.0),
  ]

  //
  // The cover wraps both bays, so it clears whichever train runs further out.
  let out : Map[String, Double] = Map([])
  let first_start = lay.cover_inner_x - 1.7 + explode_rim_clear_mm
  let drive_end = lay_explode_station(drive, first_start, out)
  let electronics_end = lay_explode_station(electronics, first_start, out)
  let cover_start = if drive_end > electronics_end {
    drive_end
  } else {
    electronics_end
  }
  out.set(
    "front_cover",
    cover_start + explode_gap_mm - (lay.cover_inner_x - 10.4),
  )

  //
  out
}

///|
/// Places one group's stations along +X so each clears the station before it,
/// and returns the group's exploded front face in millimeters.
fn lay_explode_station(
  stations : Array[(Array[String], Double, Double)],
  first_start : Double,
  out : Map[String, Double],
) -> Double {
  let mut cursor = first_start
  for i in 0..<stations.length() {
    let (links, x0, x1) = stations[i]
    let start = if i == 0 {
      first_start
    } else if cursor > x0 {
      cursor
    } else {
      x0
    }
    for link in links {
      out.set(link, start - x0)
    }

    //
    cursor = start + (x1 - x0) + explode_gap_mm
  }

  //
  cursor - explode_gap_mm
}

///|
/// Total pod depth from the wall face (`X = 0`) to the outside face of the cover.
pub fn BlindsParams::pod_depth_mm(self : BlindsParams) -> Double {
  blinds_layout(self).pod_depth_mm
}

///|
/// Required drive-wheel rotation in radians to achieve `cord_travel_mm`.
pub fn BlindsParams::capstan_travel_rad(self : BlindsParams) -> Double {
  self.cord_travel_mm / (self.capstan_pitch_diam_mm / 2.0)
}

///|
/// Estimated peak cord pull force (N) delivered at the drive-wheel rim.
pub fn BlindsParams::peak_cord_force_n(self : BlindsParams) -> Double {
  let rated_motor_nm = match self.motor {
    Micro3Ph => 0.045
    A2212 => 0.085
    Bldc5010 => 0.24
  }
  let eff = if self.uses_gearbox() { 0.86 } else { 0.98 }
  let capstan_nm = rated_motor_nm * self.gear_ratio() * eff
  let radius_m = self.capstan_pitch_diam_mm / 2000.0

  //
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

  //
  [
    @step_cad.SegmentArc((cx + r, cy), (cx, cy + r), c),
    @step_cad.SegmentArc((cx, cy + r), (cx - r, cy), c),
    @step_cad.SegmentArc((cx - r, cy), (cx, cy - r), c),
    @step_cad.SegmentArc((cx, cy - r), (cx + r, cy), c),
  ]
}

///|
/// Regular hexagon centered on the origin with the given across-flats width.
fn hex_segments(across_flats : Double) -> Array[@step_cad.ProfileSegment] {
  let r = across_flats / 1.7320508075688772
  let pts : Array[(Double, Double)] = []
  for i in 0..<6 {
    let a = i.to_double() * @math.PI / 3.0
    pts.push((r * @math.cos(a), r * @math.sin(a)))
  }
  let segs : Array[@step_cad.ProfileSegment] = []
  for i in 0..<6 {
    segs.push(@step_cad.SegmentLine(pts[i], pts[(i + 1) % 6]))
  }

  //
  segs
}

///|
/// Rebuilds a body around a transformed copy of its node, recomputing the
/// inertial and bounding box from the rotated/translated shape (the raw node
/// swap would leave a stale 1 mm³ placeholder inertia behind).
fn reframe_body(
  body : @cad.BodyPart,
  node : @step_cad.SceneNode,
) -> @cad.BodyPart {
  @cad.BodyPart::from_scene_node(node, density=body.density, part=body.part)
}

///|
fn with_translation(
  body : @cad.BodyPart,
  x~ : Double = 0.0,
  y~ : Double = 0.0,
  z~ : Double = 0.0,
) -> @cad.BodyPart {
  reframe_body(body, body.node.translate(x~, y~, z~))
}

///|
/// Rotate a Z-extruded plate so its thickness axis lies along +X.
/// Local `(u, v, w)` maps to world `(x_back + w, v, -u)`.
fn plate_facing_x(
  node : @step_cad.SceneNode,
  x_back : Double,
) -> @step_cad.SceneNode {
  node.rotate_y(90.0).translate(x=x_back)
}

///|
/// Plain rectangle outline in local XY.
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
/// Horizontal plate `[0, x_max] × [-y_half, +y_half]` with two open-front
/// cord-entry U-slots at `y = ±cord_y` extending from `x = slot_x_back` to
/// the front edge `x = x_max` (and an optional rear bell-clearance notch for
/// the Ø50 mm 5010 motor on `bay_divider`).
fn slotted_plate_segments(
  x_max : Double,
  y_half : Double,
  cord_y : Double,
  slot_half_w : Double,
  slot_x_back : Double,
  rear_notch_depth~ : Double = 0.0,
  rear_notch_half_y~ : Double = 0.0,
) -> Array[@step_cad.ProfileSegment] {
  let segs : Array[@step_cad.ProfileSegment] = [
    @step_cad.SegmentLine((0.0, -y_half), (x_max, -y_half)),
    @step_cad.SegmentLine((x_max, -y_half), (x_max, -cord_y - slot_half_w)),
    @step_cad.SegmentLine(
      (x_max, -cord_y - slot_half_w),
      (slot_x_back, -cord_y - slot_half_w),
    ),
    @step_cad.SegmentLine(
      (slot_x_back, -cord_y - slot_half_w),
      (slot_x_back, -cord_y + slot_half_w),
    ),
    @step_cad.SegmentLine(
      (slot_x_back, -cord_y + slot_half_w),
      (x_max, -cord_y + slot_half_w),
    ),
    @step_cad.SegmentLine(
      (x_max, -cord_y + slot_half_w),
      (x_max, cord_y - slot_half_w),
    ),
    @step_cad.SegmentLine(
      (x_max, cord_y - slot_half_w),
      (slot_x_back, cord_y - slot_half_w),
    ),
    @step_cad.SegmentLine(
      (slot_x_back, cord_y - slot_half_w),
      (slot_x_back, cord_y + slot_half_w),
    ),
    @step_cad.SegmentLine(
      (slot_x_back, cord_y + slot_half_w),
      (x_max, cord_y + slot_half_w),
    ),
    @step_cad.SegmentLine((x_max, cord_y + slot_half_w), (x_max, y_half)),
    @step_cad.SegmentLine((x_max, y_half), (0.0, y_half)),
  ]
  if rear_notch_depth > 0.0 && rear_notch_half_y > 0.0 {
    segs.push(@step_cad.SegmentLine((0.0, y_half), (0.0, rear_notch_half_y)))
    segs.push(
      @step_cad.SegmentLine(
        (0.0, rear_notch_half_y),
        (rear_notch_depth, rear_notch_half_y),
      ),
    )
    // The notch's front edge is a 45-degree gable rather than a flat lintel:
    // printed on the back face the notch is a doorway in a vertical plate, and
    // a flat lintel would be a 22 mm unsupported bridge.
    segs.push(
      @step_cad.SegmentLine(
        (rear_notch_depth, rear_notch_half_y),
        (rear_notch_depth + rear_notch_half_y, 0.0),
      ),
    )
    segs.push(
      @step_cad.SegmentLine(
        (rear_notch_depth + rear_notch_half_y, 0.0),
        (rear_notch_depth, -rear_notch_half_y),
      ),
    )
    segs.push(
      @step_cad.SegmentLine(
        (rear_notch_depth, -rear_notch_half_y),
        (0.0, -rear_notch_half_y),
      ),
    )
    segs.push(@step_cad.SegmentLine((0.0, -rear_notch_half_y), (0.0, -y_half)))
  } else {
    segs.push(@step_cad.SegmentLine((0.0, y_half), (0.0, -y_half)))
  }

  //
  segs
}

///|
/// Teardrop hole outline: a circle of `diameter` centered at `(cx, cy)` with a
/// 45-degree peak added on its +X side. Printed in the plate's plane, the peak
/// points along the build direction, so the hole's crown is self-supporting.
fn teardrop_segments(
  diameter : Double,
  cx : Double,
  cy : Double,
) -> Array[@step_cad.ProfileSegment] {
  let r = diameter / 2.0
  // 45-degree roof: the tangent points sit 45 degrees off +X, so the circle
  // meets the roof right at the 45-degree overhang limit and the peak is the
  // only surface at that limit.
  let t45 = SUPPORT_FREE_TANGENT_FACTOR * r
  let peak = (cx + SUPPORT_FREE_PEAK_FACTOR * r, cy)
  let upper = (cx + t45, cy + t45)
  let lower = (cx + t45, cy - t45)
  let c : (Double, Double) = (cx, cy)

  //
  [
    @step_cad.SegmentLine(peak, upper),
    @step_cad.SegmentArc(upper, (cx, cy + r), c),
    @step_cad.SegmentArc((cx, cy + r), (cx - r, cy), c),
    @step_cad.SegmentArc((cx - r, cy), (cx, cy - r), c),
    @step_cad.SegmentArc((cx, cy - r), lower, c),
    @step_cad.SegmentLine(lower, peak),
  ]
}

///|
/// Rounded slot with a 45-degree teardrop peak on its +X end, so the hole can
/// be printed in a vertical plate without a support under its crown.
fn teardrop_slot_segments(
  w : Double,
  h : Double,
  cx : Double,
  cy : Double,
) -> Array[@step_cad.ProfileSegment] {
  let r = h / 2.0
  let hx = w / 2.0 - r
  let rc = (cx + hx, cy)
  let lc = (cx - hx, cy)
  let t45 = SUPPORT_FREE_TANGENT_FACTOR * r
  let peak = (cx + hx + SUPPORT_FREE_PEAK_FACTOR * r, cy)
  let upper = (cx + hx + t45, cy + t45)
  let lower = (cx + hx + t45, cy - t45)

  //
  [
    @step_cad.SegmentLine((cx - hx, cy - r), (cx + hx, cy - r)),
    @step_cad.SegmentArc((cx + hx, cy - r), lower, rc),
    @step_cad.SegmentLine(lower, peak),
    @step_cad.SegmentLine(peak, upper),
    @step_cad.SegmentArc(upper, (cx + hx, cy + r), rc),
    @step_cad.SegmentLine((cx + hx, cy + r), (cx - hx, cy + r)),
    @step_cad.SegmentArc((cx - hx, cy + r), (cx - hx, cy - r), lc),
  ]
}

///|
/// Solid triangular prism: a counter-clockwise 2D triangle in the world X-Y
/// plane, extruded along +Z from `z0` by `thickness_mm`.
fn tri_prism(
  name : String,
  p0 : (Double, Double),
  p1 : (Double, Double),
  p2 : (Double, Double),
  z0 : Double,
  thickness_mm : Double,
  part : @cad.PartMeta?,
) -> @cad.BodyPart {
  arc_plate(
    name,
    [
      @step_cad.SegmentLine(p0, p1),
      @step_cad.SegmentLine(p1, p2),
      @step_cad.SegmentLine(p2, p0),
    ],
    thickness_mm,
    [],
    @urdf.Density::petg(),
    matte_white(),
    part,
  )
  |> with_translation(z=z0)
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

  //
  @cad.BodyPart::from_scene_node(node, density~, part~)
}

///|
/// Four cover-latch magnets, built in the pod frame. The chassis set presses
/// into the printed collars on the pod's front rim; the cover set presses into
/// the collars on the cover's inner face,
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
    for z in [18.0, -70.0] {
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

  //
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
/// The diametric sense magnet for the AS5600, press-fit coaxially into the
/// drive wheel's front magnet pocket (zero glue).
fn build_sense_magnet() -> @cad.Component {
  @cad.Component::new(
    "capstan_sense_magnet",
    description="Ø6 x 2.5 mm diametric magnetized sense magnet, press-fit coaxially into the drive wheel hub",
  )
  .with_part(
    purchased_part(
      "MAG-6x2.5-DIA", "Ø6 x 2.5 mm diametric magnetized disc magnet for AS5600 encoder (press-fit, zero glue)",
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
/// Standard Ø22 × 2.5 mm silicone/nitrile O-ring traction tire seated in the
/// central drive wheel's V-groove.
fn build_drive_wheel_oring() -> @cad.Component {
  @cad.Component::new(
    "drive_wheel_oring",
    description="Ø22 x 2.5 mm silicone/nitrile O-ring traction tire for the central drive wheel",
  )
  .with_part(
    purchased_part(
      "ORING-22x2.5", "Ø22 x 2.5 mm silicone/nitrile O-ring (drive wheel traction tire)",
      "Silicone / NBR rubber", 0.35,
    ),
  )
  .add_body(
    @cad.BodyPart::tube_mm(
      "drive_wheel_oring_body",
      27.0,
      22.0,
      2.5,
      density=@urdf.Density::g_per_cm3(1.2),
      color=rubber_black(),
      z_mm=0.0,
    ),
  )
  .add_mate_mm_deg("mount", x=0.0, y=0.0, z=0.0, axis=(0.0, 0.0, 1.0))
}

///|
/// Ø5 × 8 mm stainless compression spring (shown at its 4.5 mm installed
/// length) pressing a pinch idler arm inward toward the central drive wheel.
/// The spring seats between the side wall (inner face) and the arm's thumb-tab
/// outer edge, keeping it coaxial with the tab under preload.
fn build_idler_spring(
  name : String,
  _side : Double,
  _p : BlindsParams,
) -> @cad.Component {
  @cad.Component::new(
    name,
    description="Ø5 x 8 mm stainless compression spring applying constant pinch force to the idler roller",
  )
  .with_part(
    purchased_part(
      "SPRING-5x8", "Ø5 x 8 mm stainless compression spring (pinch idler tension, 2x)",
      "Stainless steel", 0.25,
    ),
  )
  .add_body(
    @cad.BodyPart::tube_mm(
      "\{name}_coil",
      5.0,
      3.6,
      4.5,
      density=@urdf.Density::steel(),
      color=steel_gray(),
      rx_deg=90.0,
    ),
  )
  .add_mate_mm_deg("mount", x=0.0, y=0.0, z=0.0, axis=(1.0, 0.0, 0.0))
}

///|
/// The flat-wall-mounted chassis shell: flush backplate (with stator-only M3
/// motor pattern and two #8 wall-anchor holes), side walls (with M3 idler
/// tension screw pilots), open-front U-slotted top wall, bay divider, and
/// floor (with USB-C charge slot), idler pivot bosses, and gear-bay rib.
/// Print flat on its back face, cover side up.
fn build_wall_chassis(p : BlindsParams) -> @cad.Component {
  let lay = blinds_layout(p)
  let w = p.pod_width_mm()
  let half_w = w / 2.0
  let wall = p.wall_thickness_mm
  let d_outer = lay.cover_inner_x - 3.2 // chassis front rim; leaves space for cover magnets & AS5600
  let inner_d = d_outer - wall
  let z_top = 30.0
  let z_bot = -84.0
  let h_total = z_top - z_bot
  let z_mid = (z_top + z_bot) / 2.0 // -27.0
  let geared = p.uses_gearbox()
  let cord_y = p.cord_tangent_y_mm()
  let slot_half_w = 2.5
  let slot_x_back = lay.capstan_axis_x - wall - 2.5

  let chassis_part = printed_part(
    "HB-CHASSIS", "Flat-wall pod chassis shell with open-front cord slots (white PETG, 20% infill). Print flat on back face",
    "PETG (Matte White)", 1.85,
  ).with_print_bed_orient(@cad.PrintBedOrient::RotateDeg(0.0, -90.0, 0.0))

  // Stator-only 4× mounting pattern (world y, world z) matched to the motor.
  let stator_pattern : Array[(Double, Double)] = match p.motor {
    // CrocSee 30×30 mm square base: 24×24 mm square pattern
    Micro3Ph => [(12.0, 12.0), (12.0, -12.0), (-12.0, 12.0), (-12.0, -12.0)]
    // A2212 X-mount cross bracket: ±12 mm at ±45° (Ø34 mm bolt circle)
    A2212 => [(12.0, 12.0), (12.0, -12.0), (-12.0, 12.0), (-12.0, -12.0)]
    // 5010-360KV stator base: ±6.7 mm at ±45° (Ø19 mm bolt circle)
    Bldc5010 => [(6.7, 6.7), (6.7, -6.7), (-6.7, 6.7), (-6.7, -6.7)]
  }
  // Backplate holes: local (u, v) = (z_mid - world_z, world_y).
  // 1) Two #8 wall-anchor/drywall screw holes near the top corners (Y = ±26, Z = +22),
  //    clear of all 3 motors (r = 34.1 mm > 25 mm 5010 bell) and side/top walls.
  // 2) Direct-drive 5010 only: Ø10 mm center stator/shaft clearance hole and
  //    4× Ø3.2 mm M3 rear-bolt clearance holes (5010 bolts from the rear into
  //    its M3-threaded stator base; geared variants bolt from the front into
  //    heat-set inserts in the 6 mm motor standoffs, so their backplate is solid).
  let backplate_holes : Array[Array[@step_cad.ProfileSegment]] = [
    circle_segments_at(4.4, z_mid - 22.0, 26.0),
    circle_segments_at(4.4, z_mid - 22.0, -26.0),
  ]
  if !geared {
    backplate_holes.push(circle_segments_at(10.0, z_mid, 0.0))
    for pair in stator_pattern {
      let (wy, wz) = pair
      backplate_holes.push(circle_segments_at(3.2, z_mid - wz, wy))
    }
  }

  let backplate = arc_plate(
    "chassis_backplate",
    rounded_rect_segments(h_total, w, CHASSIS_CORNER_RADIUS_MM),
    wall,
    backplate_holes,
    @urdf.Density::petg(),
    matte_white(),
    Some(chassis_part),
  )
  let backplate_node = plate_facing_x(backplate.node, 0.0).translate(z=z_mid)

  // Open-front U-slotted top wall (Z = +27..+30 mm), inset at Y corners to
  // meet the 4.0 mm filleted corner columns flush.
  let top_holes : Array[Array[@step_cad.ProfileSegment]] = []
  if geared {
    // M3 ring-gear anti-rotation set-screw pilot directly above the ring crown
    let rcx = (lay.gear_x0 + lay.gear_x1) / 2.0 - wall
    top_holes.push(teardrop_segments(M3_INSERT_OD_MM, rcx, 0.0))
  }
  let top_wall = arc_plate(
      "top_wall",
      slotted_plate_segments(
        inner_d,
        half_w - CHASSIS_CORNER_RADIUS_MM,
        cord_y,
        slot_half_w,
        slot_x_back,
      ),
      wall,
      top_holes,
      @urdf.Density::petg(),
      matte_white(),
      Some(chassis_part),
    )
    |> with_translation(x=wall, z=z_top - wall)

  // Open-front U-slotted bay divider (Z = -26..-23 mm).
  // For 5010 (Ø50 mm bell reaching world X = wall + 6 mm standoff + 18 mm motor
  // length = 27 mm), add a rear relief notch so the spinning rotor bell never
  // touches the divider. All variants need one Ø12 mm wire-grommet hole so the
  // power/I2C harness can pass from the electronics bay to the drive bay.
  let divider_outer = if geared {
    slotted_plate_segments(
      inner_d,
      half_w - wall,
      cord_y,
      slot_half_w,
      slot_x_back,
    )
  } else {
    slotted_plate_segments(
      inner_d,
      half_w - wall,
      cord_y,
      slot_half_w,
      slot_x_back,
      rear_notch_depth=24.5,
      rear_notch_half_y=11.0,
    )
  }
  // Ø12 mm wire-grommet hole (world X = 10.5 mm) for the power/I2C harnesses
  // between the electronics bay and the drive bay. The 5010's rear
  // bell-clearance notch removes |y| < 11 mm out to x = 24.5 mm, so its
  // grommet must sit high enough for the r = 6 mm circle to clear the notch
  // with a 2 mm ligament; the geared variants have no notch and keep the
  // lower position.
  let grommet_hole_y = if geared {
    GROMMET_HOLE_Y_GEARED_MM
  } else {
    GROMMET_HOLE_Y_DIRECT_MM
  }
  let divider_holes : Array[Array[@step_cad.ProfileSegment]] = [
    teardrop_segments(
      GROMMET_HOLE_DIAM_MM,
      GROMMET_HOLE_PROFILE_X_MM,
      grommet_hole_y,
    ),
    // Cell-retainer screws, from the divider's top face down into inserts in
    // the retainer bar (both positions clear the 5010 rear notch).
    teardrop_segments(M3_INSERT_OD_MM, 5.0, -25.0),
    teardrop_segments(M3_INSERT_OD_MM, 12.0, -18.0),
  ]
  let bay_divider = arc_plate(
      "bay_divider",
      divider_outer,
      wall,
      divider_holes,
      @urdf.Density::petg(),
      matte_white(),
      Some(chassis_part),
    )
    |> with_translation(x=wall, z=-26.0)

  // Open-front U-slotted bay floor (Z = -84..-81 mm) with rear USB-C charge slot,
  // inset at Y corners to meet the 4.0 mm filleted corner columns flush.
  let bay_floor = arc_plate(
      "bay_floor",
      slotted_plate_segments(
        inner_d,
        half_w - CHASSIS_CORNER_RADIUS_MM,
        cord_y,
        slot_half_w,
        slot_x_back,
      ),
      wall,
      [
        teardrop_slot_segments(
          USB_SLOT_W_MM,
          USB_SLOT_H_MM,
          USB_SLOT_X_MM,
          USB_SLOT_Y_MM,
        ),
      ],
      @urdf.Density::petg(),
      matte_white(),
      Some(chassis_part),
    )
    |> with_translation(x=wall, z=z_bot)

  // Side walls (inset at top/bottom corners by `CHASSIS_CORNER_RADIUS_MM` to
  // meet the 4.0 mm filleted corner columns flush) with M3 tension-screw pilot
  // holes at world (X = capstan_axis_x, Z = IDLER_TENSION_Z_MM = +16.0),
  // centered on the idler arms' thumb-release tabs. The plate is rotated with
  // rotate_x(-90), which maps local +v to world -z, so the local v coordinate
  // for a target world z is `z_mid - z_target`.
  let side_wall_tension_x = lay.capstan_axis_x - wall
  let side_wall_tension_v = z_mid - IDLER_TENSION_Z_MM
  let make_side_wall = fn(name : String, y_back : Double) -> @cad.BodyPart {
    let plate = arc_plate(
      name,
      rect_segments(
        0.0,
        -h_total / 2.0 + CHASSIS_CORNER_RADIUS_MM,
        inner_d,
        h_total / 2.0 - CHASSIS_CORNER_RADIUS_MM,
      ),
      wall,
      [
        teardrop_segments(
          M3_INSERT_OD_MM,
          side_wall_tension_x,
          side_wall_tension_v,
        ),
      ],
      @urdf.Density::petg(),
      matte_white(),
      Some(chassis_part),
    )
    // Plate is in local XY extruded along +Z; rotate -90 deg around X so
    // local (u, v, w) -> world (u + wall, w + y_back, z_mid - v).
    let node = plate.node.rotate_x(-90.0).translate(x=wall, y=y_back, z=z_mid)
    reframe_body(plate, node)
  }

  // Four quarter-round vertical corner columns (`r = CHASSIS_CORNER_RADIUS_MM`)
  // connecting the filleted backplate corners up to the front rim (`x = wall..d_outer`).
  let make_corner_col = fn(
    name : String,
    cu : Double,
    cv : Double,
    a0 : Double,
  ) -> @cad.BodyPart {
    let r = CHASSIS_CORNER_RADIUS_MM
    let a1 = a0 + @math.PI / 2.0
    let p0 = (cu + r * @math.cos(a0), cv + r * @math.sin(a0))
    let p1 = (cu + r * @math.cos(a1), cv + r * @math.sin(a1))
    let col = arc_plate(
      name,
      [
        @step_cad.SegmentLine((cu, cv), p0),
        @step_cad.SegmentArc(p0, p1, (cu, cv)),
        @step_cad.SegmentLine(p1, (cu, cv)),
      ],
      inner_d,
      [],
      @urdf.Density::petg(),
      matte_white(),
      Some(chassis_part),
    )
    let node = plate_facing_x(col.node, wall).translate(z=z_mid)
    reframe_body(col, node)
  }
  let cu_max = h_total / 2.0 - CHASSIS_CORNER_RADIUS_MM
  let cv_max = half_w - CHASSIS_CORNER_RADIUS_MM

  let mut comp = @cad.Component::new(
      "wall_chassis",
      description="Flat-wall pod chassis: flush backplate, stator-only motor mount, open-front cord U-slots, idler pivot bosses, USB-C floor slot",
    )
    .with_part(chassis_part)
    .with_param("motor", motor_kind_name(p.motor))
    .with_param("pod_width_mm", "\{w}")
    .with_param("pod_depth_mm", "\{p.pod_depth_mm()}")
    .with_param("gear_ratio", "\{p.gear_ratio()}")
    .add_body(reframe_body(backplate, backplate_node))
    .add_body(make_side_wall("side_wall_front", half_w - wall))
    .add_body(make_side_wall("side_wall_back", -half_w))
    .add_body(top_wall)
    .add_body(bay_divider)
    .add_body(bay_floor)
    .add_body(make_corner_col("chassis_corner_br", cu_max, cv_max, 0.0))
    .add_body(
      make_corner_col("chassis_corner_tr", -cu_max, cv_max, @math.PI / 2.0),
    )
    .add_body(make_corner_col("chassis_corner_tl", -cu_max, -cv_max, @math.PI))
    .add_body(
      make_corner_col(
        "chassis_corner_bl",
        cu_max,
        -cv_max,
        3.0 * @math.PI / 2.0,
      ),
    )

  //
  // Motor stator standoff posts: 6 mm tall so the motor's rear phase wires can
  // escape behind the stator flange and bend into the pod.
  // - Geared (`micro3ph`/`a2212`): Ø4.6 mm bore for M3 heat-set inserts;
  //   motor bolts from the front so it is serviceable on the wall.
  // - Direct-drive (`5010`): Ø3.2 mm through-clearance bore; 4x flush M3x12
  //   countersunk screws enter from the rear backplate into the 5010's
  //   M3-threaded aluminum stator base (inside its Ø50 mm rotor bell).
  let standoff_bore = if geared { M3_INSERT_OD_MM } else { 3.2 }
  let mut post_i = 0
  for pair in stator_pattern {
    let (wy, wz) = pair
    post_i = post_i + 1
    comp = comp.add_body(
      @cad.BodyPart::tube_mm(
        "motor_standoff_\{post_i}",
        9.0,
        standoff_bore,
        motor_standoff_mm,
        density=@urdf.Density::petg(),
        color=matte_white(),
        x_mm=wall + motor_standoff_mm / 2.0,
        y_mm=wy,
        z_mm=wz,
        ry_deg=90.0,
      ),
    )
  }

  //
  // Zero-VHB printed PCB pocket rails and M2 edge-clamp bosses on the backplate
  // for SimpleFOC Mini (`Y = 15, Z = -39.8`) and ESP32-C3 SuperMini
  // (`Y = 15, Z = -65.5`). All grow straight along +X off the backplate with
  // zero overhangs or supports.
  let rail_h = 2.0
  let rail_x = wall + rail_h / 2.0
  comp = comp
    // Shared horizontal divider rail separating SimpleFOC and ESP32
    .add_body(
      @cad.BodyPart::box_mm(
        "pcb_rail_mid",
        rail_h,
        21.0,
        1.2,
        density=@urdf.Density::petg(),
        color=matte_white(),
        x_mm=rail_x,
        y_mm=SIMPLEFOC_CENTER_Y_MM,
        z_mm=-53.5,
      ),
    )
    // Bottom stop rail under ESP32 (clears the horizontal BMS below)
    .add_body(
      @cad.BodyPart::box_mm(
        "pcb_rail_esp32_bot",
        rail_h,
        18.0,
        1.0,
        density=@urdf.Density::petg(),
        color=matte_white(),
        x_mm=rail_x,
        y_mm=ESP32_CENTER_Y_MM,
        z_mm=-77.3,
      ),
    )
    // SimpleFOC left/right M2 edge-clamp bosses
    .add_body(
      @cad.BodyPart::tube_mm(
        "simplefoc_clamp_boss_l",
        PCB_CLAMP_BOSS_OD_MM,
        PCB_CLAMP_BOSS_PILOT_MM,
        PCB_CLAMP_BOSS_H_MM,
        density=@urdf.Density::petg(),
        color=matte_white(),
        x_mm=wall + PCB_CLAMP_BOSS_H_MM / 2.0,
        y_mm=3.3,
        z_mm=SIMPLEFOC_CENTER_Z_MM,
        ry_deg=90.0,
      ),
    )
    .add_body(
      @cad.BodyPart::tube_mm(
        "simplefoc_clamp_boss_r",
        PCB_CLAMP_BOSS_OD_MM,
        PCB_CLAMP_BOSS_PILOT_MM,
        PCB_CLAMP_BOSS_H_MM,
        density=@urdf.Density::petg(),
        color=matte_white(),
        x_mm=wall + PCB_CLAMP_BOSS_H_MM / 2.0,
        y_mm=26.7,
        z_mm=SIMPLEFOC_CENTER_Z_MM,
        ry_deg=90.0,
      ),
    )
    // ESP32-C3 SuperMini left/right M2 edge-clamp bosses
    .add_body(
      @cad.BodyPart::tube_mm(
        "esp32_clamp_boss_l",
        PCB_CLAMP_BOSS_OD_MM,
        PCB_CLAMP_BOSS_PILOT_MM,
        PCB_CLAMP_BOSS_H_MM,
        density=@urdf.Density::petg(),
        color=matte_white(),
        x_mm=wall + PCB_CLAMP_BOSS_H_MM / 2.0,
        y_mm=4.8,
        z_mm=ESP32_CENTER_Z_MM,
        ry_deg=90.0,
      ),
    )
    .add_body(
      @cad.BodyPart::tube_mm(
        "esp32_clamp_boss_r",
        PCB_CLAMP_BOSS_OD_MM,
        PCB_CLAMP_BOSS_PILOT_MM,
        PCB_CLAMP_BOSS_H_MM,
        density=@urdf.Density::petg(),
        color=matte_white(),
        x_mm=wall + PCB_CLAMP_BOSS_H_MM / 2.0,
        y_mm=25.2,
        z_mm=ESP32_CENTER_Z_MM,
        ry_deg=90.0,
      ),
    )

  //
  // Magnet glue pads: small pads on the front rim plane so the four chassis-side
  // cover magnets have a full-face gluing surface (previously they overhung the
  // side-wall edge with barely 2 mm of bearing). Pads span y = ±[25, 34] so they
  // fuse with the side walls; x flush with the rim face at d_outer.
  let rim_face_x = lay.cover_inner_x - 3.2
  let pad_x_bottom = rim_face_x - MAGNET_PAD_DEPTH_MM
  let pad_y_inner = MAGNET_PAD_INNER_Y_MM
  let pad_y_wall = half_w - wall
  // 45-degree gusset under the pad's cantilevered half: its slope closes the
  // pad underside to the side wall so the pad prints without support.
  let pad_gusset_run = MAGNET_GUSSET_RUN_MM
  for side_sign in [-1.0, 1.0] {
    for
      (suffix, pad_z) in [
        ("top", MAGNET_PAD_TOP_Z_MM),
        ("bottom", MAGNET_PAD_BOTTOM_Z_MM),
      ] {
      let side_tag = if side_sign > 0.0 { "r" } else { "l" }
      comp = comp.add_body(
        @cad.BodyPart::box_mm(
          "magnet_pad_\{suffix}_\{side_tag}",
          MAGNET_PAD_DEPTH_MM,
          MAGNET_PAD_WIDTH_MM,
          MAGNET_PAD_HEIGHT_MM,
          density=@urdf.Density::petg(),
          color=matte_white(),
          x_mm=rim_face_x - MAGNET_PAD_DEPTH_MM / 2.0,
          y_mm=side_sign * MAGNET_PAD_CENTER_Y_MM,
          z_mm=pad_z,
        ),
      )
      let outer = (pad_x_bottom, side_sign * pad_y_inner)
      let wall_slope = (pad_x_bottom - pad_gusset_run, side_sign * pad_y_wall)
      let wall_top = (pad_x_bottom, side_sign * pad_y_wall)
      let gusset = if side_sign > 0.0 {
        tri_prism(
          "magnet_gusset_\{suffix}_\{side_tag}",
          outer,
          wall_top,
          wall_slope,
          pad_z - MAGNET_PAD_HEIGHT_MM / 2.0,
          MAGNET_PAD_HEIGHT_MM,
          Some(chassis_part),
        )
      } else {
        tri_prism(
          "magnet_gusset_\{suffix}_\{side_tag}",
          outer,
          wall_slope,
          wall_top,
          pad_z - MAGNET_PAD_HEIGHT_MM / 2.0,
          MAGNET_PAD_HEIGHT_MM,
          Some(chassis_part),
        )
      }
      comp = comp.add_body(gusset)
      // Press-fit magnet collar: a 1.5 mm-deep pocket keeps the magnet at the
      // same axial position as the previous glued pads, so the cover magnet
      // gap is unchanged.
      let collar = arc_plate(
        "magnet_collar_\{suffix}_\{side_tag}",
        rect_segments(
          -MAGNET_COLLAR_HEIGHT_MM / 2.0,
          -MAGNET_COLLAR_WIDTH_MM / 2.0,
          MAGNET_COLLAR_HEIGHT_MM / 2.0,
          MAGNET_COLLAR_WIDTH_MM / 2.0,
        ),
        MAGNET_COLLAR_DEPTH_MM,
        [circle_segments_at(MAGNET_POCKET_DIAM_MM, 0.0, 0.0)],
        @urdf.Density::petg(),
        matte_white(),
        Some(chassis_part),
      )
      comp = comp.add_body(
        reframe_body(
          collar,
          plate_facing_x(collar.node, rim_face_x).translate(
            y=side_sign * (half_w - 5.0),
            z=pad_z,
          ),
        ),
      )
    }
  }

  //
  let pivot_boss_x = lay.capstan_axis_x - IDLER_PIVOT_BOSS_BACK_MM
  let pivot_wall_y = half_w - wall
  comp = comp
    // Two M3 pinch-idler pivot bosses at Y = ±25 mm, Z = -16 mm (anchored to side walls)
    .add_body(
      @cad.BodyPart::tube_mm(
        "idler_pivot_boss_r",
        IDLER_PIVOT_BOSS_DIAM_MM,
        M3_INSERT_OD_MM,
        IDLER_PIVOT_BOSS_LEN_MM,
        density=@urdf.Density::petg(),
        color=matte_white(),
        x_mm=pivot_boss_x,
        y_mm=IDLER_PIVOT_Y_MM,
        z_mm=IDLER_PIVOT_Z_MM,
        ry_deg=90.0,
      ),
    )
    .add_body(
      @cad.BodyPart::box_mm(
        "idler_pivot_web_r",
        IDLER_PIVOT_WEB_W_MM,
        IDLER_PIVOT_WEB_Y_MM,
        IDLER_PIVOT_WEB_H_MM,
        density=@urdf.Density::petg(),
        color=matte_white(),
        x_mm=pivot_boss_x,
        y_mm=IDLER_PIVOT_WEB_CENTER_Y_MM,
        z_mm=IDLER_PIVOT_Z_MM,
      ),
    )
    .add_body(
      @cad.BodyPart::tube_mm(
        "idler_pivot_boss_l",
        IDLER_PIVOT_BOSS_DIAM_MM,
        M3_INSERT_OD_MM,
        IDLER_PIVOT_BOSS_LEN_MM,
        density=@urdf.Density::petg(),
        color=matte_white(),
        x_mm=pivot_boss_x,
        y_mm=-IDLER_PIVOT_Y_MM,
        z_mm=IDLER_PIVOT_Z_MM,
        ry_deg=90.0,
      ),
    )
    .add_body(
      @cad.BodyPart::box_mm(
        "idler_pivot_web_l",
        IDLER_PIVOT_WEB_W_MM,
        IDLER_PIVOT_WEB_Y_MM,
        IDLER_PIVOT_WEB_H_MM,
        density=@urdf.Density::petg(),
        color=matte_white(),
        x_mm=pivot_boss_x,
        y_mm=-IDLER_PIVOT_WEB_CENTER_Y_MM,
        z_mm=IDLER_PIVOT_Z_MM,
      ),
    )

  //
  // 45-degree wedges under the idler pivot bosses, tying them to the side
  // walls so their flat rear faces are not printed as support-needing shelves.
  let pivot_rear_x = pivot_boss_x - IDLER_PIVOT_BOSS_LEN_MM / 2.0
  let pivot_boss_outer_y = IDLER_PIVOT_Y_MM - IDLER_PIVOT_BOSS_DIAM_MM / 2.0
  let pivot_wedge_run = pivot_wall_y - pivot_boss_outer_y
  let pivot_wedge_z = IDLER_PIVOT_Z_MM - IDLER_PIVOT_BOSS_DIAM_MM / 2.0
  comp = comp
    .add_body(
      tri_prism(
        "idler_pivot_wedge_r",
        (pivot_rear_x, pivot_boss_outer_y),
        (pivot_rear_x, pivot_wall_y),
        (pivot_rear_x - pivot_wedge_run, pivot_wall_y),
        pivot_wedge_z,
        IDLER_PIVOT_BOSS_DIAM_MM,
        Some(chassis_part),
      ),
    )
    .add_body(
      tri_prism(
        "idler_pivot_wedge_l",
        (pivot_rear_x, -pivot_boss_outer_y),
        (pivot_rear_x - pivot_wedge_run, -pivot_wall_y),
        (pivot_rear_x, -pivot_wall_y),
        pivot_wedge_z,
        IDLER_PIVOT_BOSS_DIAM_MM,
        Some(chassis_part),
      ),
    )
  // USB-C receptacle cradle bosses (BMS screws to these, well behind cords).
  // In back-face print orientation (world +X = print +Z), each boss projects
  // sideways (world +Z) off `bay_floor`. Give each boss a flat bottom edge at
  // `x = boss_x - r` + top semicircle, backed by a 45-degree XZ ramp rising
  // from `bay_floor` (or straight from the backplate for `bms_boss_a`) so
  // neither boss has any unsupported overhang.
  let bms_r = BMS_BOSS_DIAM_MM / 2.0
  let bms_floor_z = z_bot + wall
  for item in [("a", BMS_BOSS_X_A_MM), ("b", BMS_BOSS_X_B_MM)] {
    let (btag, bx) = item
    let by = BMS_BOSS_Y_MM
    // U-shaped boss in world XY: flat bottom at x = bx - bms_r, top semicircle
    // around (bx, by), with Ø2.1 mm screw pilot hole.
    let boss_outer : Array[@step_cad.ProfileSegment] = [
      @step_cad.SegmentLine((bx - bms_r, by - bms_r), (bx, by - bms_r)),
      @step_cad.SegmentArc((bx, by - bms_r), (bx + bms_r, by), (bx, by)),
      @step_cad.SegmentArc((bx + bms_r, by), (bx, by + bms_r), (bx, by)),
      @step_cad.SegmentLine((bx, by + bms_r), (bx - bms_r, by + bms_r)),
      @step_cad.SegmentLine((bx - bms_r, by + bms_r), (bx - bms_r, by - bms_r)),
    ]
    let boss_body = arc_plate(
        "bms_boss_\{btag}",
        boss_outer,
        BMS_BOSS_LEN_MM,
        [teardrop_segments(BMS_BOSS_PILOT_MM, bx, by)],
        @urdf.Density::petg(),
        matte_white(),
        Some(chassis_part),
      )
      |> with_translation(z=bms_floor_z)
    comp = comp.add_body(boss_body)
    // 45-degree XZ support ramp under the boss's flat bottom edge `x = bx - bms_r`.
    // In local XY before rotate_x(-90): u -> world x, v -> world -z, w -> world +y.
    // Wait: rotate_x(90) maps (u, v, w) -> (u, -w, v), so:
    //   u = world x, v = world z, w = 0..BMS_BOSS_DIAM_MM -> world y = by + bms_r - w.
    let ramp_x_top = bx - bms_r
    let ramp_x_bot = if ramp_x_top - BMS_BOSS_LEN_MM < wall {
      wall
    } else {
      ramp_x_top - BMS_BOSS_LEN_MM
    }
    let ramp_segs : Array[@step_cad.ProfileSegment] = if ramp_x_top - wall <
      BMS_BOSS_LEN_MM {
      // Connects straight to the backplate (`x = wall`): full rectangular block
      // from backplate to boss bottom face, zero overhang.
      [
        @step_cad.SegmentLine((wall, bms_floor_z), (ramp_x_top, bms_floor_z)),
        @step_cad.SegmentLine(
          (ramp_x_top, bms_floor_z),
          (ramp_x_top, bms_floor_z + BMS_BOSS_LEN_MM),
        ),
        @step_cad.SegmentLine(
          (ramp_x_top, bms_floor_z + BMS_BOSS_LEN_MM),
          (wall, bms_floor_z + BMS_BOSS_LEN_MM),
        ),
        @step_cad.SegmentLine(
          (wall, bms_floor_z + BMS_BOSS_LEN_MM),
          (wall, bms_floor_z),
        ),
      ]
    } else {
      // 45-degree triangular ramp rising from `bay_floor` (`z = bms_floor_z`)
      // at `x = ramp_x_bot` up to `z = bms_floor_z + BMS_BOSS_LEN_MM` at `x = ramp_x_top`.
      [
        @step_cad.SegmentLine(
          (ramp_x_bot, bms_floor_z),
          (ramp_x_top, bms_floor_z),
        ),
        @step_cad.SegmentLine(
          (ramp_x_top, bms_floor_z),
          (ramp_x_top, bms_floor_z + BMS_BOSS_LEN_MM),
        ),
        @step_cad.SegmentLine(
          (ramp_x_top, bms_floor_z + BMS_BOSS_LEN_MM),
          (ramp_x_bot, bms_floor_z),
        ),
      ]
    }
    let ramp_plate = arc_plate(
      "bms_boss_ramp_\{btag}",
      ramp_segs,
      BMS_BOSS_DIAM_MM,
      [],
      @urdf.Density::petg(),
      matte_white(),
      Some(chassis_part),
    )
    let ramp_node = ramp_plate.node.rotate_x(90.0).translate(y=by + bms_r)
    comp = comp.add_body(reframe_body(ramp_plate, ramp_node))
  }

  // The old gear-bay back rib was a 62 mm-wide plate normal to the drive axis.
  // Printed on the back face it became a horizontal shelf with no support
  // beneath it, so it is removed; the closed drive-bay walls carry the load.

  //
  // Keyed anti-rotation cradle for `PGB-CARTRIDGE` (geared variants): two
  // U-channel guide rails on the left/right side walls plus a rear axial stop
  // at `X = lay.gear_x0`. Every rail grows straight up in print-Z (world +X)
  // from the backplate (`X = wall`), so the cradle is 100% support-free and
  // locks the ring gear coaxially against reaction torque and axial drift.
  if geared {
    let rail_len = lay.gear_x1 - wall
    let stop_len = lay.gear_x0 - wall
    let rail_w_y = pivot_wall_y - RING_KEY_RAIL_INNER_Y_MM
    let rail_cy = RING_KEY_RAIL_INNER_Y_MM + rail_w_y / 2.0
    let slot_half_z = RING_KEY_LUG_HEIGHT_MM / 2.0 + RING_KEY_RAIL_CLEARANCE_MM
    for i in 0..<2 {
      let side_sign = if i == 0 { 1.0 } else { -1.0 }
      let side_tag = if i == 0 { "r" } else { "l" }
      comp = comp
        .add_body(
          @cad.BodyPart::box_mm(
            "ring_cradle_rail_top_\{side_tag}",
            rail_len,
            rail_w_y,
            RING_KEY_RAIL_THICK_MM,
            density=@urdf.Density::petg(),
            color=matte_white(),
            x_mm=wall + rail_len / 2.0,
            y_mm=side_sign * rail_cy,
            z_mm=slot_half_z + RING_KEY_RAIL_THICK_MM / 2.0,
          ),
        )
        .add_body(
          @cad.BodyPart::box_mm(
            "ring_cradle_rail_bot_\{side_tag}",
            rail_len,
            rail_w_y,
            RING_KEY_RAIL_THICK_MM,
            density=@urdf.Density::petg(),
            color=matte_white(),
            x_mm=wall + rail_len / 2.0,
            y_mm=side_sign * rail_cy,
            z_mm=-(slot_half_z + RING_KEY_RAIL_THICK_MM / 2.0),
          ),
        )
        .add_body(
          @cad.BodyPart::box_mm(
            "ring_cradle_stop_\{side_tag}",
            stop_len,
            rail_w_y,
            2.0 * slot_half_z,
            density=@urdf.Density::petg(),
            color=matte_white(),
            x_mm=wall + stop_len / 2.0,
            y_mm=side_sign * rail_cy,
            z_mm=0.0,
          ),
        )
    }
  }

  //
  // Gear-web retention: two side-wall bosses anchored to the side walls with
  // 45-degree triangular wedges (zero mid-air apex in the back-face print) and
  // M3 heat-set inserts. The gear web screws through its front face into these.
  if geared {
    let boss_rear_x = lay.web_x0 - GEAR_WEB_BOSS_LEN_MM
    let boss_r = GEAR_WEB_BOSS_OD_MM / 2.0
    let boss_inner_y = GEAR_WEB_SCREW_Y_MM - boss_r
    let boss_wedge_run = pivot_wall_y - boss_inner_y
    let boss_wedge_z = GEAR_WEB_SCREW_Z_MM - boss_r
    for i in 0..<2 {
      let side_sign = if i == 0 { 1.0 } else { -1.0 }
      let side_tag = if i == 0 { "r" } else { "l" }
      let boss_y = side_sign * GEAR_WEB_SCREW_Y_MM
      comp = comp.add_body(
        @cad.BodyPart::tube_mm(
          "gear_web_boss_\{side_tag}",
          GEAR_WEB_BOSS_OD_MM,
          M3_INSERT_OD_MM,
          GEAR_WEB_BOSS_LEN_MM,
          density=@urdf.Density::petg(),
          color=matte_white(),
          x_mm=lay.web_x0 - GEAR_WEB_BOSS_LEN_MM / 2.0,
          y_mm=boss_y,
          z_mm=GEAR_WEB_SCREW_Z_MM,
          ry_deg=90.0,
        ),
      )
      // 45-degree side-wall wedge growing out of the side wall at `y = ±31 mm`
      // up to the boss rear face `x = boss_rear_x` (replaces the old conical
      // tail whose apex started printing in mid-air at layer 134).
      let wedge = if side_sign > 0.0 {
        tri_prism(
          "gear_web_boss_wedge_\{side_tag}",
          (boss_rear_x, boss_inner_y),
          (boss_rear_x, pivot_wall_y),
          (boss_rear_x - boss_wedge_run, pivot_wall_y),
          boss_wedge_z,
          GEAR_WEB_BOSS_OD_MM,
          Some(chassis_part),
        )
      } else {
        tri_prism(
          "gear_web_boss_wedge_\{side_tag}",
          (boss_rear_x, -boss_inner_y),
          (boss_rear_x - boss_wedge_run, -pivot_wall_y),
          (boss_rear_x, -pivot_wall_y),
          boss_wedge_z,
          GEAR_WEB_BOSS_OD_MM,
          Some(chassis_part),
        )
      }
      comp = comp.add_body(wedge)
    }
  }

  //
  // Heat-set inserts. Each printed boss above uses the matching hole size;
  // the inserts are separate purchased parts with their own BOM line.
  let insert_m3 = fn(name : String, length_mm : Double) -> @cad.Component {
    let pn = if length_mm == M3_INSERT_SHORT_LEN_MM {
      "HEATSET-M3x4.6x3.0"
    } else {
      "HEATSET-M3x4.6x4.0"
    }
    heat_set_insert_comp(
      name,
      pn,
      M3_INSERT_OD_MM,
      M3_INSERT_BORE_MM,
      length_mm,
      0.08,
    )
  }
  // Motor standoffs (geared variants bolt from the front into heat-set inserts;
  // 5010 bolts from the rear backplate straight into its M3-threaded stator).
  if geared {
    for i in 0..<stator_pattern.length() {
      let (wy, wz) = stator_pattern[i]
      let name = "motor_insert_\{i}"
      comp = comp.add_mate_mm_deg(
        name + "_seat",
        x=wall + motor_standoff_mm,
        y=wy,
        z=wz,
        ry_deg=-90.0,
        axis=(-1.0, 0.0, 0.0),
      )
      comp = comp.attach(
        name + "_merge",
        parent_mate=name + "_seat",
        insert_m3(name, M3_INSERT_LEN_MM),
        child_mate="seat",
        spec=@cad.JointSpec::merge_rigid(),
        bom_external=true,
      )
    }
  }
  // Idler pivot bosses
  for i in 0..<2 {
    let side_sign = if i == 0 { 1.0 } else { -1.0 }
    let name = "idler_pivot_insert_\{i}"
    comp = comp.add_mate_mm_deg(
      name + "_seat",
      x=pivot_boss_x + IDLER_PIVOT_BOSS_LEN_MM / 2.0,
      y=side_sign * IDLER_PIVOT_Y_MM,
      z=IDLER_PIVOT_Z_MM,
      ry_deg=-90.0,
      axis=(-1.0, 0.0, 0.0),
    )
    comp = comp.attach(
      name + "_merge",
      parent_mate=name + "_seat",
      insert_m3(name, M3_INSERT_LEN_MM),
      child_mate="seat",
      spec=@cad.JointSpec::merge_rigid(),
      bom_external=true,
    )
  }
  // Tension-screw inserts: flush with the side-wall inner face, centered on
  // the idler thumb tabs (`Z = IDLER_TENSION_Z_MM = +16.0`).
  for i in 0..<2 {
    let side_sign = if i == 0 { 1.0 } else { -1.0 }
    let name = "tension_insert_\{i}"
    comp = comp.add_mate_mm_deg(
      name + "_seat",
      x=lay.capstan_axis_x,
      y=side_sign * half_w,
      z=IDLER_TENSION_Z_MM,
      rx_deg=side_sign * 90.0,
      axis=(0.0, -side_sign, 0.0),
    )
    comp = comp.attach(
      name + "_merge",
      parent_mate=name + "_seat",
      insert_m3(name, M3_INSERT_SHORT_LEN_MM),
      child_mate="seat",
      spec=@cad.JointSpec::merge_rigid(),
      bom_external=true,
    )
  }
  // Ring anti-rotation screw insert (geared)
  if geared {
    let rcx = (lay.gear_x0 + lay.gear_x1) / 2.0 - wall
    comp = comp.add_mate_mm_deg(
      "ring_lock_insert_seat",
      x=rcx + wall,
      y=0.0,
      z=z_top,
      rx_deg=180.0,
      axis=(0.0, 0.0, -1.0),
    )
    comp = comp.attach(
      "ring_lock_insert_merge",
      parent_mate="ring_lock_insert_seat",
      insert_m3("ring_lock_insert", M3_INSERT_SHORT_LEN_MM),
      child_mate="seat",
      spec=@cad.JointSpec::merge_rigid(),
      bom_external=true,
    )
  }
  // Gear-web bosses (geared)
  if geared {
    for i in 0..<2 {
      let side_sign = if i == 0 { 1.0 } else { -1.0 }
      let name = "gear_web_insert_\{i}"
      comp = comp.add_mate_mm_deg(
        name + "_seat",
        x=lay.web_x0,
        y=side_sign * GEAR_WEB_SCREW_Y_MM,
        z=GEAR_WEB_SCREW_Z_MM,
        ry_deg=-90.0,
        axis=(-1.0, 0.0, 0.0),
      )
      comp = comp.attach(
        name + "_merge",
        parent_mate=name + "_seat",
        insert_m3(name, M3_INSERT_LEN_MM),
        child_mate="seat",
        spec=@cad.JointSpec::merge_rigid(),
        bom_external=true,
      )
    }
  }

  //
  comp
  .add_mate_mm_deg("magnet_seat", x=0.0, y=0.0, z=0.0, axis=(1.0, 0.0, 0.0))
  .add_mate_mm_deg(
    "cell_retainer_seat",
    x=0.0,
    y=0.0,
    z=0.0,
    axis=(1.0, 0.0, 0.0),
  )
}

///|
/// The gear-web plate: carries the 688-2RS output bearing and closes the
/// front of the gear bay. Local frame: +Z is the drive axis; the plate spans
/// local z = 0..3.5, with a 1.0 mm bearing-retaining lip proud of the z = 0 face.
fn build_gear_web(p : BlindsParams) -> @cad.Component {
  let w = p.pod_width_mm()
  let inner_half = w / 2.0 - p.wall_thickness_mm
  // Flip the plate so its flat bearing face lies on the build plate and the
  // 1.0 mm retaining lip prints upward: no support under the plate.
  let part = printed_part(
    "HB-GEAR-WEB", "Gear-bay web plate with 688-2RS bearing bore and retaining lip (PETG)",
    "PETG (Matte White)", 0.45,
  ).with_print_bed_orient(@cad.PrintBedOrient::RotateDeg(180.0, 0.0, 0.0))

  //
  @cad.Component::new(
    "gear_web",
    description="Gear-web plate: closes the gear bay and seats the 688-2RS output bearing",
  )
  .with_part(part)
  .add_body(
    // `gear_web` is mounted with `ry_deg = 90.0`, which maps local `(x, y, z)`
    // to world `(web_x0 + z, y, -x)`. Negate `GEAR_WEB_SCREW_Z_MM` so the
    // holes, countersinks, and screws land at world `Z = -8.0` on the bosses.
    {
      let web_screw_local_x = -GEAR_WEB_SCREW_Z_MM
      let web = arc_plate(
        "gear_web_plate",
        rounded_rect_segments(25.0, 2.0 * inner_half, GEAR_WEB_CORNER_RADIUS_MM),
        3.5,
        [
          circle_segments_at(16.1, 0.0, 0.0),
          circle_segments_at(3.3, web_screw_local_x, GEAR_WEB_SCREW_Y_MM),
          circle_segments_at(3.3, web_screw_local_x, -GEAR_WEB_SCREW_Y_MM),
        ],
        @urdf.Density::petg(),
        web_slate(),
        Some(part),
      )
      // Print-only 90-degree countersinks for the flush ISO 10642 web screws.
      // Countersunk heads keep the heads out of the idler-arm sweep.
      let countersink = fn(name : String, y : Double) -> @step_cad.SceneNode {
        @step_cad.RevolvedProfile::frustum(1.35, 3.05, 1.7)
        .as_shape()
        .with_name(name)
        .translate(x=web_screw_local_x, y~, z=1.8)
      }
      {
        ..web,
        print_cutters: [
          countersink("gear_web_countersink_r", GEAR_WEB_SCREW_Y_MM),
          countersink("gear_web_countersink_l", -GEAR_WEB_SCREW_Y_MM),
        ],
      }
    },
  )
  .add_body(
    {
      let lip = @cad.BodyPart::tube_mm(
        "gear_web_lip",
        18.2,
        16.1,
        1.0,
        density=@urdf.Density::petg(),
        color=web_slate(),
        z_mm=-0.5,
      )
      // Disjoint no-op cutter so the CSG print exporter keeps the lip body
      // alongside the boolean-cut `gear_web_plate`.
      let noop = @step_cad.Cylinder::new(1.0, 1.0)
        .with_name("gear_web_lip_noop_cutter")
        .translate(z=1000.0)
      { ..lip, print_cutters: [noop], }
    },
  )
  // The web is a separate fixed plate; these two countersunk screws through
  // its front face into the chassis side-wall bosses give it positive axial
  // retention. The flush heads clear the idler-arm sweep.
  .add_mate_mm_deg(
    "web_screw_r",
    x=-GEAR_WEB_SCREW_Z_MM,
    y=GEAR_WEB_SCREW_Y_MM,
    z=3.5,
    axis=(0.0, 0.0, 1.0),
  )
  .add_mate_mm_deg(
    "web_screw_l",
    x=-GEAR_WEB_SCREW_Z_MM,
    y=-GEAR_WEB_SCREW_Y_MM,
    z=3.5,
    axis=(0.0, 0.0, 1.0),
  )
  .attach(
    "web_screw_r_joint",
    parent_mate="web_screw_r",
    @components.iso_cs_screw(
      name="gear_web_screw_r",
      size=@step_standards.M3,
      length_mm=8.0,
      detail=p.detail,
    ),
    child_mate="head_top",
    spec=@cad.JointSpec::fixed(),
    bom_external=false,
    explode=Some(@cad.ExplodeSpec::offset_mm(dx=0.0, dy=0.0, dz=14.0)),
  )
  .attach(
    "web_screw_l_joint",
    parent_mate="web_screw_l",
    @components.iso_cs_screw(
      name="gear_web_screw_l",
      size=@step_standards.M3,
      length_mm=8.0,
      detail=p.detail,
    ),
    child_mate="head_top",
    spec=@cad.JointSpec::fixed(),
    bom_external=false,
    explode=Some(@cad.ExplodeSpec::offset_mm(dx=0.0, dy=0.0, dz=14.0)),
  )
  .add_mate_mm_deg("mount", x=0.0, y=0.0, z=0.0, axis=(0.0, 0.0, 1.0))
}

///|
/// The printed planetary carrier (zero steel drilling, zero glue!), split into
/// two 100% support-free prints bolted together in steel-to-brass compression:
/// - `HB-CARRIER`: the carrier plate with four integral planet pins, a
///   12.2 mm AF hexagonal torque socket (`z = 1.8..3.5 mm`), and a flush
///   rear 90-degree M3 countersink (`z = 0..1.8 mm`, with a 0.2 mm single-layer
///   sacrificial bridge film so the hex socket ceiling prints support-free).
/// - `HB-CARRIER-HUB`: the 12.0 mm AF hex drive base (`z = 1.8..3.5 mm`),
///   Ø7.95 mm bearing journal (`z = 3.5..10.8 mm`), and 6 mm hex drive nose
///   (`z = 10.8..20.3 mm`), printed base-down with every step going inward
///   (zero overhangs). A brass `HEATSET-M3-4` insert melts into its base; a
///   flush rear `ISO 10642 M3x10` steel countersunk bolt clamps both parts
///   together and reinforces the Z-layer seam like a steel rebar core.
fn build_carrier(p : BlindsParams) -> @cad.Component {
  let lay = blinds_layout(p)
  let wheel_center_local_z = lay.capstan_axis_x - lay.carrier_x0
  let plate_part = printed_part(
    "HB-CARRIER", "Planetary carrier plate with four integral planet pins, 12.2 mm AF hex torque socket, and flush rear M3 countersink (PETG). Print pins-up; poke through the 0.2 mm bridge film and bolt to HB-CARRIER-HUB with M3x10 CSK",
    "PETG (Matte White)", 0.28,
  ).with_print_bed_orient(@cad.PrintBedOrient::RotateDeg(180.0, 0.0, 0.0))

  // Rear solid plate (`z = 0.0..1.6 mm`): has the Ø3.4 mm M3 bolt hole
  // natively so it is clearly visible in the exploded view, followed by a
  // 0.2 mm sacrificial bridge disc (`z = 1.6..1.8 mm`) so the hex socket
  // ceiling prints support-free.
  let rear_plate = arc_plate(
    "carrier_plate_rear",
    circle_segments_at(CARRIER_PLATE_DIAM_MM, 0.0, 0.0),
    CARRIER_HEX_FLOOR_MM - CARRIER_BRIDGE_FILM_MM,
    [circle_segments_at(CARRIER_SCREW_CLEAR_DIAM_MM, 0.0, 0.0)],
    @urdf.Density::petg(),
    carrier_green(),
    Some(plate_part),
  )
  let bridge_film = arc_plate(
      "carrier_bridge_film",
      circle_segments_at(CARRIER_PLATE_DIAM_MM, 0.0, 0.0),
      CARRIER_BRIDGE_FILM_MM + PRINT_FUSE_OVERLAP_MM,
      [],
      @urdf.Density::petg(),
      carrier_green(),
      Some(plate_part),
    )
    |> with_translation(
      z=CARRIER_HEX_FLOOR_MM - CARRIER_BRIDGE_FILM_MM - PRINT_FUSE_OVERLAP_MM,
    )
  // Front hex-socket ring (`z = 1.8..3.5 mm`, overlapping 0.2 mm into the rear
  // plate for a clean OCCT union): 12.2 mm AF positive hexagonal torque lock.
  let front_hex_h = CARRIER_PLATE_THICK_MM -
    CARRIER_HEX_FLOOR_MM +
    PRINT_FUSE_OVERLAP_MM
  let front_plate = arc_plate(
      "carrier_plate_front",
      circle_segments_at(CARRIER_PLATE_DIAM_MM, 0.0, 0.0),
      front_hex_h,
      [hex_segments(CARRIER_HEX_SOCKET_AF_MM)],
      @urdf.Density::petg(),
      carrier_green(),
      Some(plate_part),
    )
    |> with_translation(z=CARRIER_HEX_FLOOR_MM - PRINT_FUSE_OVERLAP_MM)
  let carrier_nodes : Array[@step_cad.SceneNode] = [
    rear_plate.node,
    bridge_film.node,
    front_plate.node,
  ]
  let carrier_inertials : Array[@urdf.Inertial] = [
    rear_plate.inertial,
    bridge_film.inertial,
    front_plate.inertial,
  ]
  let carrier_collisions : Array[@urdf.Collision] = []
  for c in rear_plate.collisions {
    carrier_collisions.push(c)
  }
  for c in front_plate.collisions {
    carrier_collisions.push(c)
  }
  // Print-only internal micro-fissure channels (`print_cutters`):
  // - 4 coaxial pin-to-plate seam fissures spanning from inside each planet pin
  //   (`z = -5.0 mm`) across the `z = 0` Z-layer seam deep into the plate.
  // - 4 mid-web torque fissures at 45/135/225/315 deg on `r = 9.0 mm`.
  let carrier_countersink = @step_cad.RevolvedProfile::frustum(3.25, 1.7, 1.55)
    .as_shape()
    .with_name("carrier_hub_bolt_countersink")
    .translate(z=-0.2)
  let carrier_fissures : Array[@step_cad.SceneNode] = []
  let pin_fissure_h = CARRIER_PIN_LEN_MM +
    CARRIER_PLATE_THICK_MM -
    2.0 * FISSURE_END_MARGIN_MM
  let web_fissure_h = CARRIER_PLATE_THICK_MM - 2.0 * FISSURE_END_MARGIN_MM
  for i in 0..<4 {
    let a = i.to_double() * (@math.PI / 2.0)
    let px = CARRIER_PIN_RADIUS_MM * @math.cos(a)
    let py = CARRIER_PIN_RADIUS_MM * @math.sin(a)
    // Integral 0.6 mm standoff collar at each pin base: contacts ONLY the
    // stationary MR74-2RS inner race (Ø4..5.2 mm) so the carrier plate keeps
    // its 0.6 mm axial clearance from the sun and planet gear faces.
    // Overlap 0.2 mm into the plate (`z = 0..+0.2`) so OCCT fuses cleanly.
    let standoff_len = CARRIER_STANDOFF_HEIGHT_MM + PRINT_FUSE_OVERLAP_MM
    let standoff_body = @cad.BodyPart::cylinder_mm(
      "carrier_pin_standoff_\{i}",
      CARRIER_STANDOFF_DIAM_MM,
      standoff_len,
      density=@urdf.Density::petg(),
      color=carrier_green(),
      x_mm=px,
      y_mm=py,
      z_mm=-CARRIER_STANDOFF_HEIGHT_MM + standoff_len / 2.0,
    )
    let pin_len = CARRIER_PIN_LEN_MM + PRINT_FUSE_OVERLAP_MM
    let pin_body = @cad.BodyPart::cylinder_mm(
      "carrier_pin_\{i}",
      CARRIER_PIN_DIAM_MM,
      pin_len,
      density=@urdf.Density::petg(),
      color=carrier_green(),
      x_mm=px,
      y_mm=py,
      z_mm=-CARRIER_PIN_LEN_MM + pin_len / 2.0,
    )
    carrier_nodes.push(standoff_body.node)
    carrier_nodes.push(pin_body.node)
    carrier_inertials.push(standoff_body.inertial)
    carrier_inertials.push(pin_body.inertial)
    for c in pin_body.collisions {
      carrier_collisions.push(c)
    }
    carrier_fissures.push(
      @step_cad.Cylinder::new(FISSURE_DIAM_MM, pin_fissure_h)
      .with_name("carrier_fissure_pin_\{i}")
      .translate(x=px, y=py, z=-CARRIER_PIN_LEN_MM + FISSURE_END_MARGIN_MM),
    )
    let wa = (45.0 + 90.0 * i.to_double()) * @math.PI / 180.0
    carrier_fissures.push(
      @step_cad.Cylinder::new(FISSURE_DIAM_MM, web_fissure_h)
      .with_name("carrier_fissure_web_\{i}")
      .translate(
        x=CARRIER_WEB_FISSURE_RADIUS_MM * @math.cos(wa),
        y=CARRIER_WEB_FISSURE_RADIUS_MM * @math.sin(wa),
        z=FISSURE_END_MARGIN_MM,
      ),
    )
  }
  // Cut the flush 90-degree M3 countersink directly into the carrier monolith
  // so BOTH the exploded view and the printable STEP show the exact chamfered
  // seat for `carrier_hub_bolt`.
  let carrier_base = @step_cad.union_all(
    carrier_nodes,
    name="carrier_plate_raw",
  )
  let carrier_monolith : @cad.BodyPart = {
    ..rear_plate,
    node: @step_cad.difference(
      carrier_base,
      [carrier_countersink],
      name="carrier_plate",
    ).with_color(carrier_green()),
    inertial: @urdf.Inertial::combine(carrier_inertials),
    collisions: carrier_collisions,
    print_cutters: carrier_fissures,
  }.with_part(plate_part)
  let comp = @cad.Component::new(
      "carrier",
      description="Printed planet carrier plate with integral pins, 12.2 mm AF hex torque socket, and flush rear M3x10 bolt clamping the output hub",
    )
    .with_part(plate_part)
    .add_body(carrier_monolith)
    // Flush rear ISO 10642 M3x10 steel countersunk bolt: `rx_deg = 180.0`
    // turns `hub_bolt_seat` to face `-Z` (world `-X`) so `iso_cs_screw`'s
    // `head_top` sits flush at `z = 0.0` and the M3x10 shank extends along
    // carrier `+Z` (world `+X`, `X = 37.3..47.3 mm`) straight through
    // `HB-CARRIER` into `HB-CARRIER-HUB`'s brass heat-set insert.
    .add_mate_mm_deg(
      "hub_bolt_seat",
      x=0.0,
      y=0.0,
      z=0.0,
      rx_deg=180.0,
      axis=(0.0, 0.0, -1.0),
    )
    .attach(
      "carrier_hub_bolt_joint",
      parent_mate="hub_bolt_seat",
      @components.iso_cs_screw(
        name="carrier_hub_bolt",
        size=@step_standards.M3,
        length_mm=10.0,
        detail=p.detail,
      ),
      child_mate="head_top",
      spec=@cad.JointSpec::fixed(),
      bom_external=false,
      explode=Some(@cad.ExplodeSpec::offset_mm(dx=0.0, dy=0.0, dz=-16.0)),
    )

  // `HB-CARRIER-HUB` is attached in `build_home_blinds` as its own child
  // link so the exploded view separates the hex-keyed hub from the plate.
  comp
  .add_mate_mm_deg("mount", x=0.0, y=0.0, z=0.0, axis=(0.0, 0.0, 1.0))
  .add_mate_mm_deg(
    "capstan_seat",
    x=0.0,
    y=0.0,
    z=wheel_center_local_z,
    axis=(0.0, 0.0, 1.0),
  )
}

///|
/// Adds two features to `PGB-CARTRIDGE` (both the assembly view and the
/// standalone printable `PGB-CARTRIDGE.step`, all printing flat on the build
/// plate with zero supports):
/// 1. Integral bearing stop shoulders (`Z = 0..4.0 mm`, `Ø5.4 mm` ID) inside
///    each of the four planet gears so each `MR74-2RS` bearing seats flush at
///    `Z = 4.0..6.5 mm` and cannot slide through.
/// 2. Two horizontal anti-rotation key lugs (`Y = ±21.25..±27.0 mm`,
///    `X_local ∈ [-2.0, +2.0]`) that slide into `HB-CHASSIS`'s keyed cradle
///    rails, plus a flat top screw-landing pad at `X_local = -22.5 mm`
///    (world `Z = +22.5 mm`) where the M3×8 top `ring_lock_screw` bears.
fn with_planet_bearing_stops(cartridge : @cad.Component) -> @cad.Component {
  let stop_h = gear_face_mm - PLANET_BEARING_WIDTH_MM
  let stop_od = PLANET_BORE_RADIUS_MM * 2.0 + 0.5
  let mut out = cartridge
  let attach_body = fn(
    c : @cad.Component,
    body : @cad.BodyPart,
  ) -> @cad.Component {
    c.add_body(
      match cartridge.part {
        Some(part) => body.with_part(part)
        None => body
      },
    )
  }
  for i in 0..<4 {
    let a = i.to_double() * (@math.PI / 2.0)
    let px = CARRIER_PIN_RADIUS_MM * @math.cos(a)
    let py = CARRIER_PIN_RADIUS_MM * @math.sin(a)
    let body = @cad.BodyPart::tube_mm(
      "planet_\{i}_bearing_stop",
      stop_od,
      PLANET_BEARING_STOP_ID_MM,
      stop_h,
      x_mm=px,
      y_mm=py,
      z_mm=stop_h / 2.0,
      density=@urdf.Density::petg(),
      color=@step_cad.Rgb::new(0.15, 0.65, 0.95),
    )
    out = attach_body(out, body)
  }
  // Left & right anti-rotation key lugs with rounded 1.5 mm corners (zero sharp
  // Z=0 bed corners), fusing 1.0 mm into the outer ring.
  let lug_inner_y = RING_OUTER_RADIUS_MM - 1.0
  let lug_len_y = RING_KEY_LUG_OUTER_Y_MM - lug_inner_y
  let lug_cy = lug_inner_y + lug_len_y / 2.0
  let lug_profile = rounded_rect_segments(
    RING_KEY_LUG_HEIGHT_MM,
    lug_len_y,
    RING_KEY_LUG_FILLET_MM,
  )
  for i in 0..<2 {
    let side_sign = if i == 0 { 1.0 } else { -1.0 }
    let side_tag = if i == 0 { "r" } else { "l" }
    let lug = arc_plate(
        "ring_key_lug_\{side_tag}",
        lug_profile,
        gear_face_mm,
        [],
        @urdf.Density::petg(),
        @step_cad.Rgb::new(0.15, 0.65, 0.95),
        cartridge.part,
      )
      |> with_translation(y=side_sign * lug_cy)
    out = attach_body(out, lug)
  }
  // Flat top retention pad with rounded 1.0 mm corners (cartridge local -X =
  // world +Z, outer face at world Z = +22.5 mm so the M3x8 top `ring_lock_screw`
  // bears squarely on it without sharp bed corners).
  let pad_h = 2.4
  let top_pad = arc_plate(
      "ring_top_lock_pad",
      rounded_rect_segments(pad_h, 6.0, RING_TOP_PAD_FILLET_MM),
      gear_face_mm,
      [],
      @urdf.Density::petg(),
      @step_cad.Rgb::new(0.15, 0.65, 0.95),
      cartridge.part,
    )
    |> with_translation(x=-(22.5 - pad_h / 2.0))
  attach_body(out, top_pad)
}

///|
/// Four MR74-2RS (4x7x2.5 mm) miniature ball bearings pressed into the four
/// planet gears on the Ø24 mm planet circle (`r = 12.0 mm`). Local +Z is the
/// drive axis, with the bearings centered on `z = 0`.
fn build_planet_bearings(p : BlindsParams) -> @cad.Component {
  let part = purchased_part(
    "BEARING-MR74-2RS", "MR74-2RS miniature shielded ball bearing (4x7x2.5 mm, planet gears, 4x)",
    "Bearing steel", 0.55,
  ).with_bom_quantity(4)
  let mut comp = @cad.Component::new(
      "planet_bearings",
      description="Four MR74-2RS (4x7x2.5 mm) planet gear ball bearings",
    )
    .with_part(part)
    .add_mate_mm_deg("mount", x=0.0, y=0.0, z=0.0, axis=(0.0, 0.0, 1.0))
  for i in 0..<4 {
    let a = i.to_double() * (@math.PI / 2.0)
    let px = CARRIER_PIN_RADIUS_MM * @math.cos(a)
    let py = CARRIER_PIN_RADIUS_MM * @math.sin(a)
    let b = @components.ball_bearing(
      name="planet_bearing_\{i}",
      outer_diam_mm=PLANET_BEARING_OD_MM,
      inner_diam_mm=PLANET_BEARING_ID_MM,
      width_mm=PLANET_BEARING_WIDTH_MM,
      detail=p.detail,
    )
    let mate = "planet_bearing_seat_\{i}"
    comp = comp
      .add_mate_mm_deg(mate, x=px, y=py, z=0.0, axis=(0.0, 0.0, 1.0))
      .attach(
        "planet_bearing_merge_\{i}",
        parent_mate=mate,
        b,
        child_mate="origin",
        spec=@cad.JointSpec::merge_rigid(),
        bom_external=false,
      )
  }
  comp
}

///|
/// `HB-CARRIER-HUB`: the carrier's 12.0 mm AF hex drive base, Ø7.95 mm bearing
/// journal, and 6 mm hex drive nose. Printed base-down (`z = 1.8 mm` on the
/// build plate), stepping strictly inward going upward (`12.0 mm AF` hex ->
/// `Ø7.95 mm` journal -> `6.0 mm AF` hex nose) so it needs zero supports.
/// A `HEATSET-M3-4` brass insert presses into the bottom bore; the rear flush
/// `ISO 10642 M3x10` bolt through `HB-CARRIER` clamps the two parts solidly
/// together while the 12 mm hex base carries all drive torque without slip.
fn build_carrier_hub(p : BlindsParams) -> @cad.Component {
  let lay = blinds_layout(p)
  let wheel_center_local_z = lay.capstan_axis_x - lay.carrier_x0
  let wheel_back_local_z = wheel_center_local_z - p.capstan_width_mm / 2.0
  let hex_nose_len = p.capstan_width_mm - CARRIER_HEX_NOSE_CLEARANCE_MM
  let hub_base_bottom_z = CARRIER_HEX_FLOOR_MM
  let hub_base_h = CARRIER_PLATE_THICK_MM - hub_base_bottom_z
  let hub_part = printed_part(
    "HB-CARRIER-HUB", "Carrier output hub: 12.0 mm AF hex drive base with M3x4 brass heat-set insert bore, Ø7.95 mm bearing journal, and 6 mm hex drive nose (PETG). Print base-down",
    "PETG (Matte White)", 0.16,
  ).with_print_bed_orient(@cad.PrintBedOrient::KeepAsIs)
  // 12.0 mm AF hex drive base (`z = 1.8..3.5 mm`, overlapping +0.2 mm into the
  // journal for a clean OCCT union) with native Ø4.5 mm brass-insert bore so
  // the insert pocket is visible in BOTH the exploded view and printable STEP.
  let hex_base = arc_plate(
      "carrier_hub_hex_base",
      hex_segments(CARRIER_HUB_HEX_AF_MM),
      hub_base_h + PRINT_FUSE_OVERLAP_MM,
      [circle_segments_at(CARRIER_HUB_INSERT_BORE_MM, 0.0, 0.0)],
      @urdf.Density::petg(),
      carrier_hub_lime(),
      Some(hub_part),
    )
    |> with_translation(z=hub_base_bottom_z)
  let insert_top_z = hub_base_bottom_z + CARRIER_HUB_INSERT_DEPTH_MM
  let journal_insert_h = insert_top_z - CARRIER_PLATE_THICK_MM
  let journal_clear_h = wheel_back_local_z - insert_top_z
  let journal_insert_body = @cad.BodyPart::tube_mm(
    "carrier_bearing_journal",
    CARRIER_JOURNAL_DIAM_MM,
    CARRIER_HUB_INSERT_BORE_MM,
    journal_insert_h + PRINT_FUSE_OVERLAP_MM,
    density=@urdf.Density::petg(),
    color=carrier_hub_lime(),
    z_mm=CARRIER_PLATE_THICK_MM + journal_insert_h / 2.0,
  ).with_part(hub_part)
  let journal_clear_body = @cad.BodyPart::tube_mm(
    "carrier_bearing_journal_upper",
    CARRIER_JOURNAL_DIAM_MM,
    CARRIER_SCREW_CLEAR_DIAM_MM,
    journal_clear_h + PRINT_FUSE_OVERLAP_MM,
    density=@urdf.Density::petg(),
    color=carrier_hub_lime(),
    z_mm=insert_top_z + journal_clear_h / 2.0,
  ).with_part(hub_part)
  let hex_nose = arc_plate(
      "carrier_hex_nose",
      hex_segments(CARRIER_HEX_AF_MM),
      hex_nose_len + PRINT_FUSE_OVERLAP_MM,
      [circle_segments_at(M3_PILOT_DIAM_MM, 0.0, 0.0)],
      @urdf.Density::petg(),
      carrier_hub_lime(),
      Some(hub_part),
    )
    |> with_translation(z=wheel_back_local_z - PRINT_FUSE_OVERLAP_MM)
  // Print-only cutouts + internal micro-fissure channels (`print_cutters`):
  // - 45-degree conical transition from Ø4.5 mm insert pocket to Ø3.4 mm bolt
  //   clearance bore so the ceiling prints 100% support-free with zero overhang.
  // - 3 lower-seam fissures at 0/120/240 deg on r = 3.1 mm spanning from
  //   inside the 12 mm hex base across the z = 3.5 mm step-down Z-layer seam
  //   into the Ø7.95 mm journal.
  // - 3 upper-seam fissures at 60/180/300 deg on r = 2.35 mm spanning from
  //   above the insert pocket across the z = 10.8 mm journal-to-hex-nose seam.
  let cone_h = (CARRIER_HUB_INSERT_BORE_MM - CARRIER_SCREW_CLEAR_DIAM_MM) / 2.0 +
    0.1
  let hub_fissures : Array[@step_cad.SceneNode] = [
    @step_cad.RevolvedProfile::frustum(
      CARRIER_HUB_INSERT_BORE_MM / 2.0,
      CARRIER_SCREW_CLEAR_DIAM_MM / 2.0,
      cone_h,
    )
    .as_shape()
    .with_name("carrier_hub_insert_cone")
    .translate(z=insert_top_z - 0.05),
  ]
  let lower_seam_z0 = hub_base_bottom_z + FISSURE_END_MARGIN_MM
  let lower_seam_h = wheel_back_local_z - FISSURE_END_MARGIN_MM - lower_seam_z0
  if lower_seam_h > 2.0 {
    for i in 0..<3 {
      let a = i.to_double() * (2.0 * @math.PI / 3.0)
      hub_fissures.push(
        @step_cad.Cylinder::new(FISSURE_DIAM_MM, lower_seam_h)
        .with_name("carrier_hub_fissure_lower_\{i}")
        .translate(
          x=CARRIER_HUB_LOWER_FISSURE_R_MM * @math.cos(a),
          y=CARRIER_HUB_LOWER_FISSURE_R_MM * @math.sin(a),
          z=lower_seam_z0,
        ),
      )
    }
  }
  let upper_seam_z0 = insert_top_z + FISSURE_END_MARGIN_MM
  let upper_seam_h = wheel_back_local_z +
    hex_nose_len -
    FISSURE_END_MARGIN_MM -
    upper_seam_z0
  if upper_seam_h > 2.0 {
    for i in 0..<3 {
      let a = (60.0 + 120.0 * i.to_double()) * @math.PI / 180.0
      hub_fissures.push(
        @step_cad.Cylinder::new(FISSURE_DIAM_MM, upper_seam_h)
        .with_name("carrier_hub_fissure_seam_\{i}")
        .translate(
          x=CARRIER_HUB_FISSURE_RADIUS_MM * @math.cos(a),
          y=CARRIER_HUB_FISSURE_RADIUS_MM * @math.sin(a),
          z=upper_seam_z0,
        ),
      )
    }
  }
  let hub_collisions : Array[@urdf.Collision] = []
  for c in hex_base.collisions {
    hub_collisions.push(c)
  }
  for c in journal_insert_body.collisions {
    hub_collisions.push(c)
  }
  for c in journal_clear_body.collisions {
    hub_collisions.push(c)
  }
  for c in hex_nose.collisions {
    hub_collisions.push(c)
  }
  let hub_monolith : @cad.BodyPart = {
    ..journal_insert_body,
    node: @step_cad.union_all(
      [
        hex_base.node,
        journal_insert_body.node,
        journal_clear_body.node,
        hex_nose.node,
      ],
      name="carrier_bearing_journal",
    ).with_color(carrier_hub_lime()),
    inertial: @urdf.Inertial::combine([
      hex_base.inertial,
      journal_insert_body.inertial,
      journal_clear_body.inertial,
      hex_nose.inertial,
    ]),
    collisions: hub_collisions,
    print_cutters: hub_fissures,
  }.with_part(hub_part)

  //
  @cad.Component::new(
    "carrier_hub",
    description="Carrier output hub: 12 mm hex torque base with brass M3 heat-set insert, Ø7.95 mm bearing journal, and 6 mm hex drive nose",
  )
  .with_part(hub_part)
  .add_body(hub_monolith)
  .add_mate_mm_deg(
    "insert_seat",
    x=0.0,
    y=0.0,
    z=hub_base_bottom_z,
    axis=(0.0, 0.0, 1.0),
  )
  .attach(
    "carrier_hub_insert_joint",
    parent_mate="insert_seat",
    heat_set_insert_comp(
      "carrier_hub_insert",
      "HEATSET-M3-4",
      M3_INSERT_OD_MM,
      M3_INSERT_BORE_MM,
      M3_INSERT_LEN_MM,
      0.08,
    ),
    child_mate="seat",
    spec=@cad.JointSpec::fixed(),
    bom_external=false,
    explode=Some(@cad.ExplodeSpec::offset_mm(dx=0.0, dy=0.0, dz=-8.0)),
  )
  .add_mate_mm_deg("mount", x=0.0, y=0.0, z=0.0, axis=(0.0, 0.0, 1.0))
}

///|
/// Central O-ring-tired drive wheel (`HB-DRIVE-WHEEL`): Ø26 mm pitch
/// diameter, 10 mm axial width, deep V-groove cradling a Ø22×2.5 mm rubber
/// O-ring (`ORING-22x2.5`), and front AS5600 sense magnet hub.
/// - Geared (`micro3ph`/`a2212`): 6 mm hex bore mating directly onto the
///   press-fit carrier hub's hex nose, retained axially by 1× M3×10 screw.
/// - Direct-drive (`5010`): Ø4.2 mm centering bore + 4× Ø3.2 mm bolt holes
///   on a Ø12 mm bolt circle bolting straight onto the 5010 rotor face.
fn build_drive_wheel(p : BlindsParams) -> @cad.Component {
  let w = p.capstan_width_mm
  let half_w = w / 2.0
  let d_pitch = p.capstan_pitch_diam_mm
  let d_flange = d_pitch + 4.0
  let d_cheek = d_pitch + 0.5
  let d_groove = d_pitch - 4.0
  let geared = p.uses_gearbox()

  let part = printed_part(
    "HB-DRIVE-WHEEL",
    if geared {
      "Ø26 mm V-groove pinch drive wheel with 6 mm hex bore for Ø22x2.5 O-ring tire (PETG)"
    } else {
      "Ø26 mm V-groove pinch drive wheel with 5010 4-bolt Ø12 mm rotor pattern for Ø22x2.5 O-ring tire (PETG)"
    },
    "PETG (Matte White)",
    0.45,
  ).with_print_bed_orient(@cad.PrintBedOrient::RotateDeg(0.0, 0.0, 0.0))

  let bore_holes : Array[Array[@step_cad.ProfileSegment]] = if geared {
    [hex_segments(WHEEL_HEX_BORE_AF_MM)]
  } else {
    let holes : Array[Array[@step_cad.ProfileSegment]] = [
      circle_segments_at(WHEEL_5010_CENTER_BORE_MM, 0.0, 0.0),
    ]
    let r_bc = WHEEL_5010_BOLT_CIRCLE_MM / 2.0 // rotor bolt circle
    for i in 0..<4 {
      let a = (i.to_double() * 90.0 + 45.0) * @math.PI / 180.0
      holes.push(
        circle_segments_at(
          WHEEL_5010_BOLT_DIAM_MM,
          r_bc * @math.cos(a),
          r_bc * @math.sin(a),
        ),
      )
    }
    holes
  }

  // Print-only 45-degree V-groove chamfers. The nominal spool keeps its rim
  // flanges for the assembly view; the printed wheel's two front steps are
  // cut back to one continuous 45-degree cone (and the rear mirrored), so no
  // annular ledge overhangs the build plate.
  let r_core = d_groove / 2.0
  let r_peak = d_flange / 2.0 - WHEEL_CHAMFER_INSET_MM
  let r_cut = d_flange / 2.0 + WHEEL_CHAMFER_OUTER_MARGIN_MM
  let z_front = half_w - WHEEL_CHEEK_FLANGE_ZONE_MM
  let z_front_out = half_w
  let z_rear = -half_w + WHEEL_CHEEK_FLANGE_ZONE_MM
  let z_rear_out = -half_w
  let front_chamfer = @step_cad.RevolvedProfile::new([
    @step_cad.RevLine((r_core, z_front), (r_cut, z_front)),
    @step_cad.RevLine((r_cut, z_front), (r_cut, z_front_out)),
    @step_cad.RevLine((r_cut, z_front_out), (r_peak, z_front_out)),
    @step_cad.RevLine((r_peak, z_front_out), (r_core, z_front)),
  ])
  let rear_chamfer = @step_cad.RevolvedProfile::new([
    @step_cad.RevLine((r_core, z_rear), (r_peak, z_rear_out)),
    @step_cad.RevLine((r_peak, z_rear_out), (r_cut, z_rear_out)),
    @step_cad.RevLine((r_cut, z_rear_out), (r_cut, z_rear)),
    @step_cad.RevLine((r_cut, z_rear), (r_core, z_rear)),
  ])
  // Print-only internal micro-fissure channels (`print_cutters`, Ø0.5 mm blind
  // vertical voids):
  // - 4 axial wheel-core torque fissures at 0/90/180/270 deg on r = 7.5 mm
  //   spanning z = -half_w+1 .. +half_w-1, forcing solid perimeter rings around
  //   the hex drive bore (and clearing the 5010 bolts at 45/135/225/315 deg).
  // - Geared variant: 4 hub-seam fissures at 45/135/225/315 deg on r = 5.0 mm
  //   spanning z = +half_w-2.5 .. +half_w+hub_h-1.0 across the wheel-to-hub
  //   Z-layer seam.
  let wheel_core_fissures : Array[@step_cad.SceneNode] = []
  let wheel_core_fissure_h = w - 2.0 * FISSURE_END_MARGIN_MM
  for i in 0..<4 {
    let a = i.to_double() * (@math.PI / 2.0)
    wheel_core_fissures.push(
      @step_cad.Cylinder::new(FISSURE_DIAM_MM, wheel_core_fissure_h)
      .with_name("wheel_fissure_core_\{i}")
      .translate(
        x=WHEEL_CORE_FISSURE_RADIUS_MM * @math.cos(a),
        y=WHEEL_CORE_FISSURE_RADIUS_MM * @math.sin(a),
        z=-half_w + FISSURE_END_MARGIN_MM,
      ),
    )
  }
  let wheel_hub_fissures : Array[@step_cad.SceneNode] = []
  if geared {
    let hub_fissure_z0 = half_w - 2.5
    let hub_fissure_h = half_w +
      WHEEL_HUB_GEARED_HEIGHT_MM -
      FISSURE_END_MARGIN_MM -
      hub_fissure_z0
    for i in 0..<4 {
      let a = (45.0 + 90.0 * i.to_double()) * @math.PI / 180.0
      wheel_hub_fissures.push(
        @step_cad.Cylinder::new(FISSURE_DIAM_MM, hub_fissure_h)
        .with_name("wheel_fissure_hub_\{i}")
        .translate(
          x=WHEEL_HUB_FISSURE_RADIUS_MM * @math.cos(a),
          y=WHEEL_HUB_FISSURE_RADIUS_MM * @math.sin(a),
          z=hub_fissure_z0,
        ),
      )
    }
  }
  let front_cutters : Array[@step_cad.SceneNode] = [
    front_chamfer.as_shape().with_name("wheel_front_chamfer"),
  ]
  for f in wheel_core_fissures {
    front_cutters.push(f)
  }
  for f in wheel_hub_fissures {
    front_cutters.push(f)
  }
  let rear_cutters : Array[@step_cad.SceneNode] = [
    rear_chamfer.as_shape().with_name("wheel_rear_chamfer"),
  ]
  for f in wheel_core_fissures {
    rear_cutters.push(f)
  }
  let core_cutters : Array[@step_cad.SceneNode] = wheel_core_fissures
  // Bodies that need no material removed still carry a disjoint cutter: the
  // CSG print exporter emits only boolean roots, so every body in this part
  // must be one for the core, hub, and spacer to reach the printed STEP.
  let noop_cutters : Array[@step_cad.SceneNode] = [
    @step_cad.Cylinder::new(
      WHEEL_NOOP_CUTTER_DIAM_MM,
      WHEEL_NOOP_CUTTER_HEIGHT_MM,
    )
    .with_name("wheel_noop_cutter")
    .translate(z=WHEEL_NOOP_CUTTER_OFFSET_Z_MM),
  ]
  // Geared hub only: a 45-degree transition from the hex bore's corners down
  // to the M3 clearance hole (bottom), plus a 90-degree countersink (top) for
  // the flush ISO 10642 M3x10 retainer screw (`head_top` at `z = half_w + 3.7`).
  let hex_corner_r = WHEEL_HEX_BORE_AF_MM / 2.0 * HEX_CIRCUMRADIUS_FACTOR
  let hub_bore_r = WHEEL_HUB_BORE_MM / 2.0
  let hub_countersink_drop = hex_corner_r - hub_bore_r
  let hub_countersink = @step_cad.RevolvedProfile::new([
    @step_cad.RevLine(
      (hex_corner_r, half_w),
      (hub_bore_r, half_w + hub_countersink_drop),
    ),
    @step_cad.RevLine(
      (hub_bore_r, half_w + hub_countersink_drop),
      (hub_bore_r, half_w),
    ),
    @step_cad.RevLine((hub_bore_r, half_w), (hex_corner_r, half_w)),
  ])
  let geared_cs_z0 = half_w +
    WHEEL_HUB_GEARED_HEIGHT_MM -
    SENSE_MAGNET_THICK_MM -
    1.7
  let geared_screw_cs = @step_cad.RevolvedProfile::frustum(1.35, 3.05, 1.7)
    .as_shape()
    .with_name("wheel_hub_retainer_cs")
    .translate(z=geared_cs_z0)
  // 5010 direct-drive hub: 4x Ø5.8 mm bolt-head clearance flutes on Ø12 mm BCD
  // carve the Ø10 mm hub into a sturdy 4-jaw press-fit magnet collet at
  // 0/90/180/270 deg while leaving unobstructed access for the 4x M3x16 bolts.
  let collet_flutes : Array[@step_cad.SceneNode] = []
  if !geared {
    let r_bc = WHEEL_5010_BOLT_CIRCLE_MM / 2.0
    for i in 0..<4 {
      let a = (i.to_double() * 90.0 + 45.0) * @math.PI / 180.0
      collet_flutes.push(
        @step_cad.Cylinder::new(5.8, WHEEL_HUB_5010_HEIGHT_MM + 1.0)
        .with_name("wheel_5010_bolt_flute_\{i}")
        .translate(
          x=r_bc * @math.cos(a),
          y=r_bc * @math.sin(a),
          z=half_w + WHEEL_HUB_5010_HEIGHT_MM / 2.0,
        ),
      )
    }
  }
  let hub_base_cutters : Array[@step_cad.SceneNode] = if geared {
    let out : Array[@step_cad.SceneNode] = [
      hub_countersink.as_shape().with_name("wheel_hub_countersink"),
      geared_screw_cs,
    ]
    for f in wheel_hub_fissures {
      out.push(f)
    }
    out
  } else {
    collet_flutes
  }
  let hub_collar_cutters : Array[@step_cad.SceneNode] = if geared {
    wheel_hub_fissures
  } else {
    collet_flutes
  }
  let hub_diam = if geared {
    WHEEL_HUB_DIAM_MM
  } else {
    WHEEL_HUB_5010_COLLET_DIAM_MM
  }
  let hub_base_h = if geared {
    WHEEL_HUB_GEARED_HEIGHT_MM - SENSE_MAGNET_THICK_MM
  } else {
    WHEEL_HUB_5010_HEIGHT_MM - SENSE_MAGNET_THICK_MM
  }
  let magnet_pocket_z0 = half_w + hub_base_h

  let mut comp = @cad.Component::new(
      "drive_wheel",
      description="Central Ø26 mm V-groove pinch drive wheel with Ø22x2.5 O-ring traction tire and AS5600 sense magnet",
    )
    .with_part(part)
    // Rear rim flange (z = -5.0..-3.2)
    .add_body(
      {
        let body = arc_plate(
            "wheel_flange_rear",
            circle_segments_at(d_flange, 0.0, 0.0),
            WHEEL_FLANGE_THICK_MM,
            bore_holes,
            @urdf.Density::petg(),
            wheel_cyan(),
            Some(part),
          )
          |> with_translation(z=-half_w)
        { ..body, print_cutters: rear_cutters, }
      },
    )
    // Rear V-groove cheek (z = -3.2..-2.0)
    .add_body(
      {
        let body = arc_plate(
            "wheel_cheek_rear",
            circle_segments_at(d_cheek, 0.0, 0.0),
            WHEEL_CHEEK_THICK_MM,
            bore_holes,
            @urdf.Density::petg(),
            wheel_cyan(),
            Some(part),
          )
          |> with_translation(z=-half_w + WHEEL_FLANGE_THICK_MM)
        { ..body, print_cutters: rear_cutters, }
      },
    )
    // Central O-ring groove core (z = -2.0..+2.0)
    .add_body(
      {
        let body = arc_plate(
            "wheel_groove_core",
            circle_segments_at(d_groove, 0.0, 0.0),
            w - 2.0 * WHEEL_CHEEK_FLANGE_ZONE_MM,
            bore_holes,
            @urdf.Density::petg(),
            wheel_cyan(),
            Some(part),
          )
          |> with_translation(z=-half_w + WHEEL_CHEEK_FLANGE_ZONE_MM)
        { ..body, print_cutters: core_cutters, }
      },
    )
    // Front V-groove cheek (z = +2.0..+3.2)
    .add_body(
      {
        let body = arc_plate(
            "wheel_cheek_front",
            circle_segments_at(d_cheek, 0.0, 0.0),
            WHEEL_CHEEK_THICK_MM,
            bore_holes,
            @urdf.Density::petg(),
            wheel_cyan(),
            Some(part),
          )
          |> with_translation(z=half_w - WHEEL_CHEEK_FLANGE_ZONE_MM)
        { ..body, print_cutters: front_cutters, }
      },
    )
    // Front rim flange (z = +3.2..+5.0)
    .add_body(
      {
        let body = arc_plate(
            "wheel_flange_front",
            circle_segments_at(d_flange, 0.0, 0.0),
            WHEEL_FLANGE_THICK_MM,
            bore_holes,
            @urdf.Density::petg(),
            wheel_cyan(),
            Some(part),
          )
          |> with_translation(z=half_w - WHEEL_FLANGE_THICK_MM)
        { ..body, print_cutters: front_cutters, }
      },
    )
    // Front magnet hub base (below the press-fit magnet pocket)
    .add_body(
      {
        let body = arc_plate(
            "wheel_magnet_hub_base",
            circle_segments_at(hub_diam, 0.0, 0.0),
            hub_base_h,
            if geared {
              [circle_segments_at(WHEEL_HUB_BORE_MM, 0.0, 0.0)]
            } else {
              []
            },
            @urdf.Density::petg(),
            wheel_cyan(),
            Some(part),
          )
          |> with_translation(z=half_w)
        { ..body, print_cutters: hub_base_cutters, }
      },
    )
    // Front press-fit magnet collar (Ø5.95 x 2.5 mm coaxial pocket, zero glue)
    .add_body(
      {
        let body = arc_plate(
            "wheel_magnet_hub_collar",
            circle_segments_at(hub_diam, 0.0, 0.0),
            SENSE_MAGNET_THICK_MM,
            [circle_segments_at(SENSE_MAGNET_POCKET_DIAM_MM, 0.0, 0.0)],
            @urdf.Density::petg(),
            wheel_cyan(),
            Some(part),
          )
          |> with_translation(z=magnet_pocket_z0)
        { ..body, print_cutters: hub_collar_cutters, }
      },
    )

  // For 5010 direct drive, add a 3.0 mm rear spacer disc seating directly on
  // the rotor face. Its diameter matches the printed wheel's 45-degree rear
  // cone (Ø28), so the two form one flush rear face on the build plate.
  if !geared {
    let body = arc_plate(
        "wheel_5010_spacer",
        circle_segments_at(2.0 * r_peak, 0.0, 0.0),
        WHEEL_5010_SPACER_HEIGHT_MM,
        bore_holes,
        @urdf.Density::petg(),
        wheel_cyan(),
        Some(part),
      )
      |> with_translation(z=-half_w - WHEEL_5010_SPACER_HEIGHT_MM)
    comp = comp.add_body({ ..body, print_cutters: noop_cutters, })
  }

  // Model the drive wheel retention screw(s):
  // - Geared: 1x flush countersunk ISO 10642 M3x10 screw seated at the floor
  //   of the magnet pocket (`z = magnet_pocket_z0`), behind the press-fit magnet.
  // - 5010: 4x ISO 4762 M3x16 SHCS on Ø12 mm BCD seated on the front face
  //   (`z = half_w`), clearing the 4-jaw coaxial magnet collet.
  if geared {
    comp = comp
      .add_mate_mm_deg(
        "retainer_screw_seat",
        x=0.0,
        y=0.0,
        z=magnet_pocket_z0,
        axis=(0.0, 0.0, 1.0),
      )
      .attach(
        "drive_wheel_retainer_merge",
        parent_mate="retainer_screw_seat",
        @components.iso_cs_screw(
          name="drive_wheel_retainer_screw",
          size=@step_standards.M3,
          length_mm=10.0,
          detail=p.detail,
        ),
        child_mate="head_top",
        spec=@cad.JointSpec::merge_rigid(),
        bom_external=false,
      )
  } else {
    let r_bc = WHEEL_5010_BOLT_CIRCLE_MM / 2.0
    for i in 0..<4 {
      let a = (i.to_double() * 90.0 + 45.0) * @math.PI / 180.0
      let mate = "rotor_screw_\{i}"
      comp = comp
        .add_mate_mm_deg(
          mate,
          x=r_bc * @math.cos(a),
          y=r_bc * @math.sin(a),
          z=half_w,
          axis=(0.0, 0.0, 1.0),
        )
        .attach(
          mate + "_merge",
          parent_mate=mate,
          shcs_screw("drive_wheel_rotor_screw_\{i}", 16.0, p),
          child_mate="head_seat",
          spec=@cad.JointSpec::merge_rigid(),
          bom_external=false,
        )
    }
  }

  //
  comp
  .add_mate_mm_deg("axis", x=0.0, y=0.0, z=0.0, axis=(0.0, 0.0, 1.0))
  .add_mate_mm_deg("oring_seat", x=0.0, y=0.0, z=0.0, axis=(0.0, 0.0, 1.0))
  .add_mate_mm_deg(
    "magnet_seat",
    x=0.0,
    y=0.0,
    z=magnet_pocket_z0 + SENSE_MAGNET_THICK_MM / 2.0,
    axis=(0.0, 0.0, 1.0),
  )
  .attach(
    "oring_merge",
    parent_mate="oring_seat",
    build_drive_wheel_oring(),
    child_mate="mount",
    spec=@cad.JointSpec::merge_rigid(),
    bom_external=true,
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
/// Mirror-symmetric spring-loaded pinch idler lever arm (`HB-IDLER-ARM-L` for
/// `side = -1.0`, `HB-IDLER-ARM-R` for `side = +1.0`).
///
/// Local origin sits at the M3 pivot center (`world X = capstan_axis_x`,
/// `Y = side * 25.0`, `Z = -16.0`):
/// - Carries a `688-2RS` ball bearing (`Ø16×5 mm`) at local `(0, -side*2.5, +16.0)`
///   -> world `(capstan_axis_x, side * 22.5, 0.0)` so its outer race presses
///   the vertical 1.8 mm tilt cord firmly into the central wheel's O-ring groove.
/// - Extends upward into a thumb-release tab at local `z ∈ [+28, +36]`
///   (`world Z ∈ [+12, +20 mm]`) so you can release tension to load/unload cords.
fn build_idler_arm(side : Double, p : BlindsParams) -> @cad.Component {
  let is_right = side > 0.0
  let tag = if is_right { "r" } else { "l" }
  let pn = if is_right { "HB-IDLER-ARM-R" } else { "HB-IDLER-ARM-L" }
  let part = printed_part(
    pn, "Spring-loaded pinch idler lever arm with integral 688-2RS post and thumb-release tab (PETG)",
    "PETG (Matte White)", 0.25,
  ).with_print_bed_orient(@cad.PrintBedOrient::RotateDeg(0.0, -90.0, 0.0))

  // Main lever plate behind the bearing (local X ∈ [-5.5, -2.5], thickness 3.0 mm).
  // Plate local u maps to world -z, local v maps to world +y via plate_facing_x.
  // Pivot is at (u = 0, v = 0); bearing post at (u = -16, v = -side * 2.5);
  // thumb tab at u ∈ [-36, -28] (world Z ∈ [+12, +20]).
  let arm_plate_profile = rounded_rect_segments(
    40.5,
    9.0,
    IDLER_ARM_CORNER_RADIUS_MM,
  ).map(fn(seg) {
    let dx = -15.75
    match seg {
      @step_cad.SegmentLine((x0, y0), (x1, y1)) =>
        @step_cad.SegmentLine((x0 + dx, y0), (x1 + dx, y1))
      @step_cad.SegmentArc((x0, y0), (x1, y1), (cx, cy)) =>
        @step_cad.SegmentArc((x0 + dx, y0), (x1 + dx, y1), (cx + dx, cy))
    }
  })
  let arm_plate = arc_plate(
    "idler_arm_plate_\{tag}",
    arm_plate_profile,
    IDLER_ARM_PLATE_THICK_MM,
    [circle_segments_at(3.3, 0.0, 0.0)],
    @urdf.Density::petg(),
    idler_amber(),
    Some(part),
  )
  let arm_plate_node = plate_facing_x(arm_plate.node, IDLER_ARM_PLATE_BACK_X_MM)

  let bearing = @components.ball_bearing(
    name="idler_bearing_\{tag}",
    designation="688",
    detail=p.detail,
  )

  let arm_plate_reframed = reframe_body(arm_plate, arm_plate_node)
  // Integral Ø7.9 mm bearing post for the 688-2RS roller (spans X = -2.5..+2.5),
  // overlapped 0.2 mm into the lever plate for clean OCCT fusion.
  let post_len = IDLER_BEARING_POST_LEN_MM + PRINT_FUSE_OVERLAP_MM
  let bearing_post = @cad.BodyPart::cylinder_mm(
    "idler_bearing_post_\{tag}",
    IDLER_BEARING_POST_DIAM_MM,
    post_len,
    density=@urdf.Density::petg(),
    color=idler_amber(),
    x_mm=-PRINT_FUSE_OVERLAP_MM / 2.0,
    y_mm=-side * 2.5,
    z_mm=16.0,
    ry_deg=90.0,
  )
  // Bearing-post base pad: fills the crescent where the post overhangs the
  // lever plate's edge, so the post's whole underside rests on the build plate.
  let bearing_pad = @cad.BodyPart::cylinder_mm(
    "idler_bearing_pad_\{tag}",
    IDLER_BEARING_PAD_DIAM_MM,
    IDLER_ARM_PLATE_THICK_MM,
    density=@urdf.Density::petg(),
    color=idler_amber(),
    x_mm=IDLER_ARM_PLATE_BACK_X_MM + IDLER_ARM_PLATE_THICK_MM / 2.0,
    y_mm=-side * 2.5,
    z_mm=16.0,
    ry_deg=90.0,
  )
  // Top thumb-release tab (world Z = +12..+20 mm, protruding forward for finger grip),
  // overlapped 0.2 mm into the lever plate for clean OCCT fusion.
  let tab_x_len = 5.5 + PRINT_FUSE_OVERLAP_MM
  let thumb_tab = @cad.BodyPart::box_mm(
    "idler_thumb_tab_\{tag}",
    tab_x_len,
    5.0,
    8.0,
    density=@urdf.Density::petg(),
    color=idler_amber(),
    x_mm=0.25 - PRINT_FUSE_OVERLAP_MM / 2.0,
    y_mm=-side * 1.0,
    z_mm=32.0,
  )
  // Print-only internal micro-fissure channels (`print_cutters`, Ø0.5 mm blind
  // vertical voids along local +X, which is print +Z):
  // - Bearing-post seam fissure spanning x = -4.5..+1.5 across the x = -2.5
  //   Z-layer seam so spring pinch load cannot shear off the 688 bearing post.
  // - Thumb-tab seam fissure spanning x = -4.5..+2.0 across the x = -2.5 seam.
  let post_fissure_len = IDLER_ARM_PLATE_THICK_MM +
    IDLER_BEARING_POST_LEN_MM -
    2.0 * FISSURE_END_MARGIN_MM
  let tab_fissure_len = IDLER_ARM_PLATE_THICK_MM +
    5.5 -
    2.0 * FISSURE_END_MARGIN_MM
  let idler_fissures : Array[@step_cad.SceneNode] = [
    @step_cad.Cylinder::new(FISSURE_DIAM_MM, post_fissure_len)
    .with_name("idler_fissure_post_\{tag}")
    .rotate_y(90.0)
    .translate(
      x=IDLER_ARM_PLATE_BACK_X_MM + FISSURE_END_MARGIN_MM,
      y=-side * 2.5,
      z=16.0,
    ),
    @step_cad.Cylinder::new(FISSURE_DIAM_MM, tab_fissure_len)
    .with_name("idler_fissure_tab_\{tag}")
    .rotate_y(90.0)
    .translate(
      x=IDLER_ARM_PLATE_BACK_X_MM + FISSURE_END_MARGIN_MM,
      y=-side * 1.0,
      z=32.0,
    ),
  ]
  let idler_collisions : Array[@urdf.Collision] = []
  for b in [arm_plate_reframed, bearing_post, bearing_pad, thumb_tab] {
    for c in b.collisions {
      idler_collisions.push(c)
    }
  }
  let idler_monolith : @cad.BodyPart = {
    ..arm_plate_reframed,
    node: @step_cad.union_all(
      [
        arm_plate_reframed.node,
        bearing_post.node,
        bearing_pad.node,
        thumb_tab.node,
      ],
      name="idler_arm_plate_\{tag}",
    ).with_color(idler_amber()),
    inertial: @urdf.Inertial::combine([
      arm_plate_reframed.inertial,
      bearing_post.inertial,
      bearing_pad.inertial,
      thumb_tab.inertial,
    ]),
    collisions: idler_collisions,
    print_cutters: idler_fissures,
  }.with_part(part)

  //
  @cad.Component::new(
    "idler_arm_\{tag}",
    description="Spring-loaded pinch idler arm carrying a 688-2RS roller at Y = ±22.5 mm, Z = 0",
  )
  .with_part(part)
  .add_body(idler_monolith)
  .add_mate_mm_deg("pivot", x=0.0, y=0.0, z=0.0, axis=(1.0, 0.0, 0.0))
  // Pivot screw head on the lever plate's front face, through the 3 mm plate
  // into the 4 mm chassis boss heat-set insert.
  .add_mate_mm_deg(
    "pivot_screw",
    x=-2.5,
    y=0.0,
    z=0.0,
    ry_deg=90.0,
    axis=(1.0, 0.0, 0.0),
  )
  .attach(
    "idler_pivot_screw_merge_\{tag}",
    parent_mate="pivot_screw",
    shcs_screw("idler_pivot_screw_\{tag}", 8.0, p),
    child_mate="head_seat",
    spec=@cad.JointSpec::merge_rigid(),
    bom_external=false,
  )
  .add_mate_mm_deg(
    "bearing_seat",
    x=0.0,
    y=-side * 2.5,
    z=16.0,
    ry_deg=90.0,
    axis=(0.0, 0.0, 1.0),
  )
  .attach(
    "idler_bearing_merge_\{tag}",
    parent_mate="bearing_seat",
    bearing,
    child_mate="origin",
    spec=@cad.JointSpec::merge_rigid(),
    bom_external=true,
  )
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

  //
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
/// breakout over the drive-wheel sense magnet. Its top and bottom skirts sit
/// cleanly in front of `capstan_axis_x`, closing the open-front cord U-slots
/// without touching the vertical tilt cords.
fn build_front_cover(p : BlindsParams) -> @cad.Component {
  let w = p.pod_width_mm()
  let half_w = w / 2.0
  let lay = blinds_layout(p)
  let cover_inner = lay.cover_inner_x
  let cover_t = 2.8
  let z_top = 30.0
  let z_bot = -84.0
  let h_total = z_top - z_bot
  let z_mid = (z_top + z_bot) / 2.0
  let over = 2.6
  let skirt_back = cover_inner - 10.4
  // Print faceplate-down: the flat outer face is on the build plate and the
  // four skirt walls rise vertically, so the shell needs no support.
  let part = printed_part(
    "HB-COVER", "Magnetic snap-on front cover shell with AS5600 mount (PETG)", "PETG (Matte White)",
    0.95,
  ).with_print_bed_orient(@cad.PrintBedOrient::RotateDeg(0.0, 90.0, 0.0))

  //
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
  // Face plate: rounded rectangle (6 mm corner fillets prevent bed warping), no holes
  .add_body(
    {
      let face = arc_plate(
        "cover_faceplate",
        rounded_rect_segments(
          h_total + 2.0 * over,
          w + 2.0 * over,
          COVER_CORNER_RADIUS_MM,
        ),
        cover_t,
        [],
        @urdf.Density::petg(),
        matte_white(),
        Some(part),
      )
      let node = plate_facing_x(face.node, cover_inner).translate(z=z_mid)
      reframe_body(face, node)
    },
  )
  // Rounded-corner skirt frame overlapping the chassis rim (6 mm outer / 4 mm
  // inner fillet matching `HB-CHASSIS`, all clear of vertical cords).
  .add_body(
    {
      let skirt_wall = 2.0
      let skirt_len = cover_inner - skirt_back
      let skirt = arc_plate(
        "cover_skirt",
        rounded_rect_segments(
          h_total + 2.0 * over,
          w + 2.0 * over,
          COVER_CORNER_RADIUS_MM,
        ),
        skirt_len,
        [
          rounded_rect_segments(
            h_total + 2.0 * over - 2.0 * skirt_wall,
            w + 2.0 * over - 2.0 * skirt_wall,
            COVER_CORNER_RADIUS_MM - skirt_wall,
          ),
        ],
        @urdf.Density::petg(),
        matte_white(),
        Some(part),
      )
      let node = plate_facing_x(skirt.node, skirt_back).translate(z=z_mid)
      reframe_body(skirt, node)
    },
  )
  // Press-fit magnet collars on the cover inner face: same axial magnet
  // position as the previous glue, but a 7.95 mm pocket retains the magnet.
  .add_body(
    {
      let collar = arc_plate(
        "cover_magnet_collar_top_r",
        rect_segments(
          -MAGNET_COLLAR_HEIGHT_MM / 2.0,
          -MAGNET_COLLAR_WIDTH_MM / 2.0,
          MAGNET_COLLAR_HEIGHT_MM / 2.0,
          MAGNET_COLLAR_WIDTH_MM / 2.0,
        ),
        MAGNET_COLLAR_DEPTH_MM,
        [circle_segments_at(MAGNET_POCKET_DIAM_MM, 0.0, 0.0)],
        @urdf.Density::petg(),
        matte_white(),
        Some(part),
      )
      reframe_body(
        collar,
        plate_facing_x(collar.node, cover_inner - MAGNET_COLLAR_DEPTH_MM).translate(
          y=half_w - 5.0,
          z=MAGNET_PAD_TOP_Z_MM,
        ),
      )
    },
  )
  .add_body(
    {
      let collar = arc_plate(
        "cover_magnet_collar_top_l",
        rect_segments(
          -MAGNET_COLLAR_HEIGHT_MM / 2.0,
          -MAGNET_COLLAR_WIDTH_MM / 2.0,
          MAGNET_COLLAR_HEIGHT_MM / 2.0,
          MAGNET_COLLAR_WIDTH_MM / 2.0,
        ),
        MAGNET_COLLAR_DEPTH_MM,
        [circle_segments_at(MAGNET_POCKET_DIAM_MM, 0.0, 0.0)],
        @urdf.Density::petg(),
        matte_white(),
        Some(part),
      )
      reframe_body(
        collar,
        plate_facing_x(collar.node, cover_inner - MAGNET_COLLAR_DEPTH_MM).translate(
          y=-(half_w - 5.0),
          z=MAGNET_PAD_TOP_Z_MM,
        ),
      )
    },
  )
  .add_body(
    {
      let collar = arc_plate(
        "cover_magnet_collar_bottom_r",
        rect_segments(
          -MAGNET_COLLAR_HEIGHT_MM / 2.0,
          -MAGNET_COLLAR_WIDTH_MM / 2.0,
          MAGNET_COLLAR_HEIGHT_MM / 2.0,
          MAGNET_COLLAR_WIDTH_MM / 2.0,
        ),
        MAGNET_COLLAR_DEPTH_MM,
        [circle_segments_at(MAGNET_POCKET_DIAM_MM, 0.0, 0.0)],
        @urdf.Density::petg(),
        matte_white(),
        Some(part),
      )
      reframe_body(
        collar,
        plate_facing_x(collar.node, cover_inner - MAGNET_COLLAR_DEPTH_MM).translate(
          y=half_w - 5.0,
          z=MAGNET_PAD_BOTTOM_Z_MM,
        ),
      )
    },
  )
  .add_body(
    {
      let collar = arc_plate(
        "cover_magnet_collar_bottom_l",
        rect_segments(
          -MAGNET_COLLAR_HEIGHT_MM / 2.0,
          -MAGNET_COLLAR_WIDTH_MM / 2.0,
          MAGNET_COLLAR_HEIGHT_MM / 2.0,
          MAGNET_COLLAR_WIDTH_MM / 2.0,
        ),
        MAGNET_COLLAR_DEPTH_MM,
        [circle_segments_at(MAGNET_POCKET_DIAM_MM, 0.0, 0.0)],
        @urdf.Density::petg(),
        matte_white(),
        Some(part),
      )
      reframe_body(
        collar,
        plate_facing_x(collar.node, cover_inner - MAGNET_COLLAR_DEPTH_MM).translate(
          y=-(half_w - 5.0),
          z=MAGNET_PAD_BOTTOM_Z_MM,
        ),
      )
    },
  )
  // Zero-glue AS5600 PCB pocket rails and M2 edge-clamp bosses on the cover
  // inner face (`X = cover_inner`). Printed faceplate-down, these grow straight
  // upward along `-X` with zero supports; bottom edge stays open for the 4-pin
  // I2C harness.
  .add_body(
    @cad.BodyPart::box_mm(
      "as5600_rail_top",
      2.0,
      16.4,
      1.5,
      density=@urdf.Density::petg(),
      color=matte_white(),
      x_mm=cover_inner - 1.0,
      y_mm=0.0,
      z_mm=8.9,
    ),
  )
  .add_body(
    @cad.BodyPart::box_mm(
      "as5600_rail_bot_l",
      2.0,
      3.0,
      1.5,
      density=@urdf.Density::petg(),
      color=matte_white(),
      x_mm=cover_inner - 1.0,
      y_mm=-6.7,
      z_mm=-8.9,
    ),
  )
  .add_body(
    @cad.BodyPart::box_mm(
      "as5600_rail_bot_r",
      2.0,
      3.0,
      1.5,
      density=@urdf.Density::petg(),
      color=matte_white(),
      x_mm=cover_inner - 1.0,
      y_mm=6.7,
      z_mm=-8.9,
    ),
  )
  .add_body(
    @cad.BodyPart::tube_mm(
      "as5600_clamp_boss_l",
      PCB_CLAMP_BOSS_OD_MM,
      PCB_CLAMP_BOSS_PILOT_MM,
      PCB_CLAMP_BOSS_H_MM,
      density=@urdf.Density::petg(),
      color=matte_white(),
      x_mm=cover_inner - PCB_CLAMP_BOSS_H_MM / 2.0,
      y_mm=-9.2,
      z_mm=0.0,
      ry_deg=90.0,
    ),
  )
  .add_body(
    @cad.BodyPart::tube_mm(
      "as5600_clamp_boss_r",
      PCB_CLAMP_BOSS_OD_MM,
      PCB_CLAMP_BOSS_PILOT_MM,
      PCB_CLAMP_BOSS_H_MM,
      density=@urdf.Density::petg(),
      color=matte_white(),
      x_mm=cover_inner - PCB_CLAMP_BOSS_H_MM / 2.0,
      y_mm=9.2,
      z_mm=0.0,
      ry_deg=90.0,
    ),
  )
  .add_mate_mm_deg(
    "as5600_screw_l",
    x=cover_inner - PCB_CLAMP_BOSS_H_MM,
    y=-9.2,
    z=0.0,
    ry_deg=-90.0,
    axis=(-1.0, 0.0, 0.0),
  )
  .add_mate_mm_deg(
    "as5600_screw_r",
    x=cover_inner - PCB_CLAMP_BOSS_H_MM,
    y=9.2,
    z=0.0,
    ry_deg=-90.0,
    axis=(-1.0, 0.0, 0.0),
  )
  .attach(
    "as5600_screw_l_merge",
    parent_mate="as5600_screw_l",
    pan_head_m2_screw("as5600_clamp_screw_l", 4.0),
    child_mate="head_seat",
    spec=@cad.JointSpec::merge_rigid(),
    bom_external=false,
  )
  .attach(
    "as5600_screw_r_merge",
    parent_mate="as5600_screw_r",
    pan_head_m2_screw("as5600_clamp_screw_r", 4.0),
    child_mate="head_seat",
    spec=@cad.JointSpec::merge_rigid(),
    bom_external=false,
  )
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
/// ESP32-C3 SuperMini with its RF shield can, mounted flush on the backplate
/// (`X ∈ [3.0, 6.8 mm]`, well behind the vertical cords). Retained by integral
/// printed pocket rails and 2x M2x5 pan-head edge-clamp screws (zero VHB tape).
fn build_esp32() -> @cad.Component {
  let meta = purchased_part(
    "MCU-ESP32-C3-MINI", "ESP32-C3 SuperMini Wi-Fi/BLE/ESP-NOW MCU (~45 uA deep sleep, 22.5x18 mm)",
    "FR4/Silicon", 2.80,
  )

  //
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
      x_mm=3.8,
      y_mm=ESP32_CENTER_Y_MM,
      z_mm=ESP32_CENTER_Z_MM,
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
      x_mm=5.7,
      y_mm=ESP32_CENTER_Y_MM,
      z_mm=ESP32_CENTER_Z_MM + 3.5,
    ),
  )
  .add_mate_mm_deg(
    "clamp_screw_l",
    x=3.0 + PCB_CLAMP_BOSS_H_MM,
    y=4.8,
    z=ESP32_CENTER_Z_MM,
    ry_deg=90.0,
    axis=(1.0, 0.0, 0.0),
  )
  .add_mate_mm_deg(
    "clamp_screw_r",
    x=3.0 + PCB_CLAMP_BOSS_H_MM,
    y=25.2,
    z=ESP32_CENTER_Z_MM,
    ry_deg=90.0,
    axis=(1.0, 0.0, 0.0),
  )
  .attach(
    "esp32_clamp_screw_l_merge",
    parent_mate="clamp_screw_l",
    pan_head_m2_screw("esp32_clamp_screw_l", 4.0),
    child_mate="head_seat",
    spec=@cad.JointSpec::merge_rigid(),
    bom_external=false,
  )
  .attach(
    "esp32_clamp_screw_r_merge",
    parent_mate="clamp_screw_r",
    pan_head_m2_screw("esp32_clamp_screw_r", 4.0),
    child_mate="head_seat",
    spec=@cad.JointSpec::merge_rigid(),
    bom_external=false,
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
/// SimpleFOC Mini (DRV8313) 3-phase driver, mounted flush on the backplate
/// (`X ∈ [3.0, 6.1 mm]`, well behind the vertical cords). Retained by integral
/// printed pocket rails and 2x M2x5 pan-head edge-clamp screws (zero VHB tape).
fn build_simplefoc() -> @cad.Component {
  let meta = purchased_part(
    "DRV-SIMPLEFOC-MINI", "SimpleFOC Mini (DRV8313) 3-phase BLDC driver with Hi-Z nSLEEP pin (26x21 mm)",
    "FR4/Silicon", 4.50,
  )

  //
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
      x_mm=3.8,
      y_mm=SIMPLEFOC_CENTER_Y_MM,
      z_mm=SIMPLEFOC_CENTER_Z_MM,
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
      x_mm=5.35,
      y_mm=SIMPLEFOC_CENTER_Y_MM,
      z_mm=SIMPLEFOC_CENTER_Z_MM,
    ),
  )
  .add_mate_mm_deg(
    "clamp_screw_l",
    x=3.0 + PCB_CLAMP_BOSS_H_MM,
    y=3.3,
    z=SIMPLEFOC_CENTER_Z_MM,
    ry_deg=90.0,
    axis=(1.0, 0.0, 0.0),
  )
  .add_mate_mm_deg(
    "clamp_screw_r",
    x=3.0 + PCB_CLAMP_BOSS_H_MM,
    y=26.7,
    z=SIMPLEFOC_CENTER_Z_MM,
    ry_deg=90.0,
    axis=(1.0, 0.0, 0.0),
  )
  .attach(
    "simplefoc_clamp_screw_l_merge",
    parent_mate="clamp_screw_l",
    pan_head_m2_screw("simplefoc_clamp_screw_l", 4.0),
    child_mate="head_seat",
    spec=@cad.JointSpec::merge_rigid(),
    bom_external=false,
  )
  .attach(
    "simplefoc_clamp_screw_r_merge",
    parent_mate="clamp_screw_r",
    pan_head_m2_screw("simplefoc_clamp_screw_r", 4.0),
    child_mate="head_seat",
    spec=@cad.JointSpec::merge_rigid(),
    bom_external=false,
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
/// 2S USB-C BMS / charger board (`X ∈ [3.5, 21.5 mm]`, well behind the
/// vertical cords). USB-C receptacle sits over the rear floor slot; retained
/// by 2x M2x5 pan-head screws into the bay-floor bosses.
fn build_bms() -> @cad.Component {
  let meta = purchased_part(
    "BMS-2S-USBC", "2S 8.4V USB-C Li-Ion boost charger & protection BMS breakout (18x12 mm)",
    "FR4/Silicon", 1.50,
  )

  //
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
      x_mm=12.5,
      y_mm=15.0,
      z_mm=-78.7,
    ),
  )
  // Vertical-entry USB-C receptacle mounted cleanly underneath `bms_pcb`
  // (`Z ∈ [-82.75, -79.55 mm]`, 0.05 mm clear of `bms_pcb`'s bottom face at
  // `Z = -79.5 mm` so there is zero Z-fighting), projecting downward into the
  // `bay_floor` USB-C charge slot (`USB_SLOT_W_MM = 9.0` along X).
  .add_body(
    @cad.BodyPart::box_mm(
      "bms_usbc_receptacle",
      8.4,
      3.2,
      3.2,
      density=@urdf.Density::steel(),
      color=alu_silver(),
      x_mm=12.5,
      y_mm=15.0,
      z_mm=-81.15,
    ),
  )
  .add_mate_mm_deg(
    "bms_screw_a",
    x=BMS_BOSS_X_A_MM,
    y=BMS_BOSS_Y_MM,
    z=-77.9,
    axis=(0.0, 0.0, 1.0),
  )
  .add_mate_mm_deg(
    "bms_screw_b",
    x=BMS_BOSS_X_B_MM,
    y=BMS_BOSS_Y_MM,
    z=-77.9,
    axis=(0.0, 0.0, 1.0),
  )
  .attach(
    "bms_screw_a_merge",
    parent_mate="bms_screw_a",
    pan_head_m2_screw("bms_screw_a", 4.0),
    child_mate="head_seat",
    spec=@cad.JointSpec::merge_rigid(),
    bom_external=false,
  )
  .attach(
    "bms_screw_b_merge",
    parent_mate="bms_screw_b",
    pan_head_m2_screw("bms_screw_b", 4.0),
    child_mate="head_seat",
    spec=@cad.JointSpec::merge_rigid(),
    bom_external=false,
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
/// Electronics bay: the three purchased modules grouped cleanly in the rear
/// right of the electronics bay (`X ∈ [3.5, 21.5 mm]`), completely clear of
/// the vertical cords at `X = capstan_axis_x`.
fn build_electronics_stack() -> @cad.Component {
  @cad.Component::new(
    "electronics_stack",
    description="ESP32-C3 SuperMini + SimpleFOC Mini (DRV8313) + 2S USB-C BMS, rear-bay mount clear of cords",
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
/// The 2S 14500 pack: two bare cells standing in the rear-left of the
/// electronics bay (`X ∈ [4.25, 18.75 mm]`, `Y ∈ [-29.75, +0.25 mm]`), well
/// behind the vertical cords at `X = capstan_axis_x >= 29 mm`.
fn build_battery_pack() -> @cad.Component {
  @cad.Component::new(
    "battery_2s_14500",
    description="2x 14500 3.7V 900 mAh cells in series (7.4V nominal, rear-bay mount clear of cords)",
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
      x_mm=11.5,
      y_mm=-22.5,
      z_mm=-56.0,
    ),
  )
  .add_body(
    @cad.BodyPart::cylinder_mm(
      "cell_14500_b",
      14.5,
      50.0,
      density=@urdf.Density::lipo_battery(),
      color=cell_blue(),
      x_mm=11.5,
      y_mm=-7.0,
      z_mm=-56.0,
    ),
  )
  .add_port(
    @cad.Port::new("vbat", @cad.PortKind::Power, spec="7.4V nom (6.0-8.4V), 2S"),
  )
  .add_mate_mm_deg("mount", x=0.0, y=0.0, z=0.0, axis=(1.0, 0.0, 0.0))
}

///|
/// Retainer bar holding the two upright 14500 cells so they cannot walk out
/// of the pod. The bar rests on the cell tops with a small clearance and is
/// screwed from the bay divider down into two M3 heat-set inserts.
fn build_cell_retainer(p : BlindsParams) -> @cad.Component {
  let part = printed_part(
    "HB-CELL-RETAINER", "Retainer bar for the two 14500 cells (PETG); screwed from the bay divider into M3 inserts",
    "PETG (Matte White)", 0.20,
  )

  // Extrude the rounded footprint along +Z (the 4.5 mm thickness), so the four
  // corners on the build plate are 3 mm radius arcs instead of sharp corners.
  // The two Ø4.6 holes take the M3 heat-set inserts for the divider screws.
  let plate = arc_plate(
    "cell_retainer_plate",
    rounded_rect_segments(
      CELL_RETAINER_LEN_MM,
      CELL_RETAINER_WIDTH_MM,
      CELL_RETAINER_CORNER_RADIUS_MM,
    ),
    CELL_RETAINER_THICK_MM,
    [
      circle_segments_at(M3_INSERT_OD_MM, -3.0, -10.0),
      circle_segments_at(M3_INSERT_OD_MM, 4.0, -3.0),
    ],
    @urdf.Density::petg(),
    retainer_teal(),
    Some(part),
  )

  //
  // The plate sits at world x = 3..19, y centered on the two cells,
  // z = -30.8..-26.3 (just above the cell tops and below the bay divider).
  let node = plate.node.translate(
    x=CELL_RETAINER_BACK_X_MM + CELL_RETAINER_LEN_MM / 2.0,
    y=CELL_RETAINER_CENTER_Y_MM,
    z=CELL_RETAINER_BOTTOM_Z_MM,
  )

  //
  let mut comp = @cad.Component::new(
      "cell_retainer",
      description="Retainer bar holding the two 14500 cells in place (screwed to the bay divider, 2 cells)",
    )
    .with_part(part)
    .add_body(reframe_body(plate, node))
  for
    (name, sx, sy) in [
      ("cell_screw_l", 8.0, -25.0),
      ("cell_screw_r", 15.0, -18.0),
    ] {
    comp = comp
      .add_mate_mm_deg(
        name + "_insert_seat",
        x=sx,
        y=sy,
        z=-26.3,
        rx_deg=180.0,
        axis=(0.0, 0.0, -1.0),
      )
      .add_mate_mm_deg(
        name + "_washer_seat",
        x=sx,
        y=sy,
        z=-23.0,
        axis=(0.0, 0.0, 1.0),
      )
      .add_mate_mm_deg(
        name + "_head",
        x=sx,
        y=sy,
        z=-22.5,
        axis=(0.0, 0.0, 1.0),
      )
      .attach(
        name + "_insert_merge",
        parent_mate=name + "_insert_seat",
        heat_set_insert_comp(
          name + "_insert",
          "HEATSET-M3x4.6x3.0",
          M3_INSERT_OD_MM,
          M3_INSERT_BORE_MM,
          M3_INSERT_SHORT_LEN_MM,
          0.07,
        ),
        child_mate="seat",
        spec=@cad.JointSpec::merge_rigid(),
        bom_external=true,
      )
      .attach(
        name + "_washer_joint",
        parent_mate=name + "_washer_seat",
        @components.iso_flat_washer(
          name=name + "_washer",
          size=@step_standards.M3,
          detail=p.detail,
        ),
        child_mate="bottom",
        spec=@cad.JointSpec::fixed(),
        bom_external=true,
        explode=Some(@cad.ExplodeSpec::offset_mm(dx=0.0, dy=0.0, dz=8.0)),
      )
      .attach(
        name + "_joint",
        parent_mate=name + "_head",
        shcs_screw(name, 8.0, p),
        child_mate="head_seat",
        spec=@cad.JointSpec::fixed(),
        bom_external=false,
        explode=Some(@cad.ExplodeSpec::offset_mm(dx=0.0, dy=0.0, dz=16.0)),
      )
  }

  //
  comp.add_mate_mm_deg("mount", x=0.0, y=0.0, z=0.0, axis=(1.0, 0.0, 0.0))
}

///|
/// ISO 4032 M3 steel hex nut (captive inside `HB-SUN-CLAMP` so the radial M3x8
/// clamp screws thread into steel, never bare PETG).
fn build_m3_hex_nut(name : String) -> @cad.Component {
  let nut_part = purchased_part(
    "ISO4032-M3", "ISO 4032 M3 stainless steel hex nut (2x captive in HB-SUN-CLAMP)",
    "Steel", 0.03,
  )
  let body = arc_plate(
      name + "_body",
      hex_segments(5.5),
      2.4,
      [circle_segments_at(3.0, 0.0, 0.0)],
      @urdf.Density::steel(),
      steel_gray(),
      Some(nut_part),
    )
    |> with_translation(z=-1.2)
  @cad.Component::new(name, description="ISO 4032 M3 steel hex nut")
  .with_part(nut_part)
  .add_body(body)
  .add_mate_mm_deg("mount", x=0.0, y=0.0, z=0.0, axis=(0.0, 0.0, 1.0))
}

///|
/// Heavy-duty printed sun clamp hub (`HB-SUN-CLAMP`), shared by both `micro3ph`
/// (`Ø3.0 mm` shaft) and `a2212` (`Ø3.17 mm` shaft).
///
/// Features:
/// - `Ø18.0 x 6.8 mm` clamp collar with two opposed bottom-entry captive
///   `ISO4032-M3` steel hex nut pockets and two opposed `ISO4762-M3x8` steel
///   SHCS clamping straight onto the steel motor shaft (zero plastic threads;
///   a filed flat on one side of the shaft makes it 100% positive-keyed).
/// - `5.6 mm AF x 6.0 mm` hex drive boss keying `PGB-CARTRIDGE`'s sun gear.
/// - Two print-only Ø0.5 mm internal micro-fissures crossing the collar-to-hex
///   Z-layer seam so the hex drive boss cannot shear off under stall torque.
fn build_sun_clamp_hub(p : BlindsParams) -> @cad.Component {
  let shaft_bore = p.motor_shaft_diam_mm() + 0.1
  let part = printed_part(
    "HB-SUN-CLAMP", "Heavy-duty sun clamp hub: Ø18 mm collar with dual captive M3 steel nuts, dual M3x8 clamp screws, and 5.6 mm hex sun driver (PETG). Print collar-down",
    "PETG (Matte White)", 0.25,
  ).with_print_bed_orient(@cad.PrintBedOrient::KeepAsIs)
  // Solid 0.6 mm collar floor (`z = -6.8 .. -6.2 mm`) sits flat on the build
  // plate with a pure circular Z=0 footprint (zero sharp first-layer corners).
  let collar_top_z = -SUN_CLAMP_STANDOFF_HEIGHT_MM
  let floor_h = SUN_CLAMP_BODY_LEN_MM -
    SUN_CLAMP_STANDOFF_HEIGHT_MM -
    SUN_CLAMP_NUT_SLOT_H_MM
  let floor_body = arc_plate(
      "sun_clamp_floor",
      circle_segments_at(SUN_CLAMP_BODY_DIAM_MM, 0.0, 0.0),
      floor_h,
      [circle_segments_at(shaft_bore, 0.0, 0.0)],
      @urdf.Density::petg(),
      clamp_orange(),
      Some(part),
    )
    |> with_translation(z=-SUN_CLAMP_BODY_LEN_MM)
  // Upper 5.6 mm slotted collar (`z = -6.2 .. -0.6 mm`, overlapping 0.2 mm into
  // the floor for a clean OCCT union): carries the two top-entry captive M3
  // hex nut pockets natively in BOTH the exploded view and the printable STEP,
  // stopping 0.6 mm short of `PGB-CARTRIDGE` so it never rubs the planet gears.
  let nut_half_w = SUN_CLAMP_NUT_SLOT_W_MM / 2.0
  let nut_half_d = SUN_CLAMP_NUT_SLOT_D_MM / 2.0
  let collar_body = arc_plate(
      "sun_clamp_body",
      circle_segments_at(SUN_CLAMP_BODY_DIAM_MM, 0.0, 0.0),
      SUN_CLAMP_NUT_SLOT_H_MM + PRINT_FUSE_OVERLAP_MM,
      [
        circle_segments_at(shaft_bore, 0.0, 0.0),
        rect_segments(
          -nut_half_w,
          SUN_CLAMP_NUT_CENTER_Y_MM - nut_half_d,
          nut_half_w,
          SUN_CLAMP_NUT_CENTER_Y_MM + nut_half_d,
        ),
        rect_segments(
          -nut_half_w,
          -SUN_CLAMP_NUT_CENTER_Y_MM - nut_half_d,
          nut_half_w,
          -SUN_CLAMP_NUT_CENTER_Y_MM + nut_half_d,
        ),
      ],
      @urdf.Density::petg(),
      clamp_orange(),
      Some(part),
    )
    |> with_translation(
      z=collar_top_z - SUN_CLAMP_NUT_SLOT_H_MM - PRINT_FUSE_OVERLAP_MM,
    )
  // Integral Ø8.0 x 0.6 mm sun standoff collar (`z = -0.6 .. 0.0 mm`): steps
  // strictly inward from the Ø18 mm collar (zero overhangs), clears both M3
  // nut slots (`y >= 4.1 mm`) and all four planet gears (`r >= 5.0 mm`), and
  // contacts only the sun gear face so the clamp never rubs the planets.
  let standoff_body = arc_plate(
      "sun_clamp_standoff",
      circle_segments_at(SUN_CLAMP_STANDOFF_DIAM_MM, 0.0, 0.0),
      SUN_CLAMP_STANDOFF_HEIGHT_MM + PRINT_FUSE_OVERLAP_MM,
      [circle_segments_at(shaft_bore, 0.0, 0.0)],
      @urdf.Density::petg(),
      clamp_orange(),
      Some(part),
    )
    |> with_translation(z=collar_top_z - PRINT_FUSE_OVERLAP_MM)
  let hex = arc_plate(
      "sun_clamp_hex",
      hex_segments(SUN_CLAMP_HEX_AF_MM),
      SUN_CLAMP_HEX_LEN_MM + PRINT_FUSE_OVERLAP_MM,
      [circle_segments_at(shaft_bore, 0.0, 0.0)],
      @urdf.Density::petg(),
      clamp_orange(),
      Some(part),
    )
    |> with_translation(z=-PRINT_FUSE_OVERLAP_MM)

  // Print-only cutters evaluated by OCCT into one monolithic solid:
  // 1. Two opposed radial Ø3.4 mm teardrop through-holes for the M3x8 steel
  //    clamp screws (45-deg roof peak in +Z -> zero overhang walls).
  // 2. Two Ø0.5 mm blind vertical micro-fissures spanning the collar-to-hex seam.
  let r_out = SUN_CLAMP_BODY_DIAM_MM / 2.0
  let screw_z = collar_top_z - SUN_CLAMP_NUT_SLOT_H_MM / 2.0
  // Build the 45-deg teardrop with its peak in +Y (rotate 2D coords 90 deg CCW:
  // `(u, v) -> (-v, u)`), extrude symmetrically `z = -(r_out+1)..+(r_out+1)`,
  // then apply ONE single `rotate_x(90.0)` so:
  //   - local `+Y` peak -> `+Z` (pointing straight UP in print-Z, zero overhang)
  //   - local `Z ∈ [-10, +10]` -> `Y ∈ [-10, +10]` (piercing both sides of the
  //     Ø18 mm collar, both captive M3 nut slots, and the central shaft bore).
  let bore_half = r_out + 1.0
  let teardrop_y_up = teardrop_segments(3.4, 0.0, 0.0).map(fn(seg) {
    match seg {
      @step_cad.SegmentLine((x0, y0), (x1, y1)) =>
        @step_cad.SegmentLine((-y0, x0), (-y1, x1))
      @step_cad.SegmentArc((x0, y0), (x1, y1), (cx, cy)) =>
        @step_cad.SegmentArc((-y0, x0), (-y1, x1), (-cy, cx))
    }
  })
  let m3_teardrop_bore = @step_cad.ExtrudedArcProfile::new(
      teardrop_y_up,
      2.0 * bore_half,
    )
    .as_shape()
    .with_name("sun_clamp_m3_bore")
    .rotate_x(90.0)
    .translate(y=bore_half, z=screw_z)
  let clamp_cutters : Array[@step_cad.SceneNode] = []
  for i in 0..<2 {
    let side_sign = if i == 0 { 1.0 } else { -1.0 }
    let tag = if i == 0 { "pos" } else { "neg" }
    // Internal Ø0.5 mm micro-fissure tying the hex nose deep into the collar
    let fiss_z0 = -SUN_CLAMP_BODY_LEN_MM + FISSURE_END_MARGIN_MM
    let fiss_h = SUN_CLAMP_BODY_LEN_MM +
      SUN_CLAMP_HEX_LEN_MM -
      2.0 * FISSURE_END_MARGIN_MM
    clamp_cutters.push(
      @step_cad.Cylinder::new(FISSURE_DIAM_MM, fiss_h)
      .with_name("sun_clamp_fissure_\{tag}")
      .translate(x=side_sign * SUN_CLAMP_FISSURE_X_MM, y=0.0, z=fiss_z0),
    )
  }
  let clamp_collisions : Array[@urdf.Collision] = []
  for c in floor_body.collisions {
    clamp_collisions.push(c)
  }
  for c in collar_body.collisions {
    clamp_collisions.push(c)
  }
  for c in hex.collisions {
    clamp_collisions.push(c)
  }
  // Cut the radial Ø3.4 mm teardrop M3 screw through-hole directly into the
  // monolith node so BOTH the exploded view and the printable STEP show the
  // exact side-entry holes for the two opposed M3x8 clamping screws.
  let base_solid = @step_cad.union_all(
    [floor_body.node, collar_body.node, standoff_body.node, hex.node],
    name="sun_clamp_raw",
  )
  let monolith : @cad.BodyPart = {
    ..collar_body,
    node: @step_cad.difference(
      base_solid,
      [m3_teardrop_bore],
      name="sun_clamp_body",
    ).with_color(clamp_orange()),
    inertial: @urdf.Inertial::combine([
      floor_body.inertial,
      collar_body.inertial,
      standoff_body.inertial,
      hex.inertial,
    ]),
    collisions: clamp_collisions,
    print_cutters: clamp_cutters,
  }.with_part(part)

  let mut comp = @cad.Component::new(
      "sun_clamp_hub",
      description="Heavy-duty printed sun clamp hub with dual captive M3 steel nuts and M3x8 clamp screws",
    )
    .with_part(part)
    .add_body(monolith)
    .add_mate_mm_deg("mount", x=0.0, y=0.0, z=0.0, axis=(0.0, 0.0, 1.0))
  for i in 0..<2 {
    let side_sign = if i == 0 { 1.0 } else { -1.0 }
    let tag = if i == 0 { "pos" } else { "neg" }
    // Attach each captive M3 hex nut and each radial M3x8 screw as its own
    // distinct child link so every part has a unique name in the exploded view:
    // - Nuts explode axially along +Z (world +X, to the right of HB-SUN-CLAMP)
    //   straight out of the two top-entry nut pockets.
    // - Screws explode radially outward along ±Y on both sides of the collar.
    comp = comp
      .add_mate_mm_deg(
        "clamp_nut_seat_\{tag}",
        x=0.0,
        y=side_sign * SUN_CLAMP_NUT_CENTER_Y_MM,
        z=screw_z,
        rx_deg=90.0,
        axis=(0.0, side_sign, 0.0),
      )
      .attach(
        "sun_clamp_nut_joint_\{tag}",
        parent_mate="clamp_nut_seat_\{tag}",
        build_m3_hex_nut("sun_clamp_nut_\{tag}"),
        child_mate="mount",
        spec=@cad.JointSpec::fixed(),
        bom_external=true,
        explode=Some(@cad.ExplodeSpec::offset_mm(dx=0.0, dy=0.0, dz=12.0)),
      )
      .add_mate_mm_deg(
        "clamp_screw_seat_\{tag}",
        x=0.0,
        y=side_sign * r_out,
        z=screw_z,
        rx_deg=side_sign * -90.0,
        axis=(0.0, side_sign, 0.0),
      )
      .attach(
        "sun_clamp_screw_joint_\{tag}",
        parent_mate="clamp_screw_seat_\{tag}",
        shcs_screw("sun_clamp_screw_\{tag}", 8.0, p),
        child_mate="head_seat",
        spec=@cad.JointSpec::fixed(),
        bom_external=true,
        explode=Some(
          @cad.ExplodeSpec::offset_mm(dx=0.0, dy=side_sign * 14.0, dz=0.0),
        ),
      )
  }
  comp
}

///|
/// Adds the four modeled motor mounting screws to a motor component.
/// - Geared (`micro3ph`/`a2212`): M3x8 SHCS heads sit on the stator flange's
///   front face (`+X`) and shanks run `-X` into the chassis standoff inserts.
/// - Direct-drive (`5010`): flush countersunk M3x12 screws enter from the
///   chassis backplate rear (`X = 0`) and run `+X` through the 6 mm standoffs
///   into the 5010's M3-threaded aluminum stator base.
fn with_motor_screws(
  comp : @cad.Component,
  p : BlindsParams,
  flange_x : Double,
  pattern : Array[(Double, Double)],
) -> @cad.Component {
  let mut out = comp
  let geared = p.uses_gearbox()
  for i in 0..<pattern.length() {
    let (py, pz) = pattern[i]
    let mate = "motor_screw_\{i}"
    if geared {
      out = out.add_mate_mm_deg(
        mate,
        x=flange_x,
        y=py,
        z=pz,
        ry_deg=90.0,
        axis=(1.0, 0.0, 0.0),
      )
      out = out.attach(
        mate + "_joint",
        parent_mate=mate,
        shcs_screw("motor_screw_\{i}", 8.0, p),
        child_mate="head_seat",
        spec=@cad.JointSpec::fixed(),
        bom_external=false,
        explode=Some(@cad.ExplodeSpec::offset_mm(dx=14.0, dy=0.0, dz=0.0)),
      )
    } else {
      out = out.add_mate_mm_deg(
        mate,
        x=-(p.wall_thickness_mm + motor_standoff_mm),
        y=py,
        z=pz,
        ry_deg=-90.0,
        axis=(-1.0, 0.0, 0.0),
      )
      out = out.attach(
        mate + "_joint",
        parent_mate=mate,
        @components.iso_cs_screw(
          name="motor_screw_\{i}",
          size=@step_standards.M3,
          length_mm=12.0,
          detail=p.detail,
        ),
        child_mate="head_top",
        spec=@cad.JointSpec::fixed(),
        bom_external=false,
        explode=Some(@cad.ExplodeSpec::offset_mm(dx=-14.0, dy=0.0, dz=0.0)),
      )
    }
  }

  //
  out
}

///|
/// Builds the selected brushless motor sub-assembly with its local origin at
/// the rear stationary stator mounting face (`X = 0`, shaft pointing along `+X`).
/// Every motor is an outrunner bolted strictly by its stationary rear base.
fn build_motor(p : BlindsParams) -> @cad.Component {
  let shaft = p.motor_shaft()
  match p.motor {
    Micro3Ph =>
      with_motor_screws(
        @cad.Component::new(
          "motor_micro3ph",
          description="CrocSee Micro 3-Phase brushless generator/motor (Ø30x14 mm, 30x30 mm stator flange)",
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
            encoder="AS5600 12-bit magnetic (drive wheel)",
          ),
        )
        // 30x30x1.5 mm square aluminum stator mounting flange (4x M3 on 24x24 mm square)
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
        // Ø28x12.5 mm spinning silver outrunner magnet bell (clears the 4x M3
        // corner screws on the 24x24 mm flange pattern)
        .add_body(
          @cad.BodyPart::tube_mm(
            "micro3ph_rotor_bell",
            28.0,
            23.5,
            12.0,
            density=@urdf.Density::steel(),
            color=soft_gray(),
            x_mm=8.0,
            ry_deg=90.0,
          ),
        )
        .add_body(
          @cad.BodyPart::cylinder_mm(
            "micro3ph_rotor_cap",
            28.0,
            1.5,
            density=@urdf.Density::steel(),
            color=soft_gray(),
            x_mm=13.25,
            ry_deg=90.0,
          ),
        )
        // Ø3.0 mm stainless output shaft
        .add_body(
          @cad.BodyPart::cylinder_mm(
            "micro3ph_shaft",
            3.0,
            shaft.length_mm,
            density=@urdf.Density::steel(),
            color=steel_gray(),
            x_mm=shaft.tip_mm - shaft.length_mm / 2.0,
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
        .add_mate_mm_deg("mount", x=0.0, y=0.0, z=0.0, axis=(1.0, 0.0, 0.0)),
        p,
        1.5,
        [(12.0, 12.0), (12.0, -12.0), (-12.0, 12.0), (-12.0, -12.0)],
      )
    A2212 =>
      with_motor_screws(
        @cad.Component::new(
          "motor_a2212",
          description="QWinOut A2212 1000KV brushless outrunner (Ø27.5x26.5 mm, X-mount stator bracket)",
        )
        .with_part(
          purchased_part(
            "BLDC-A2212-1000KV", "A2212 1000KV 13T brushless outrunner motor (Ø27.5 mm, 3.17 mm shaft, X-mount M3 bracket)",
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
            encoder="AS5600 12-bit magnetic (drive wheel)",
          ),
        )
        // Cross mounting plate rotated ±45 deg to align with ±12 mm bolt pattern
        .add_body(
          @cad.BodyPart::box_mm(
            "a2212_xmount_a",
            1.8,
            40.0,
            7.0,
            density=@urdf.Density::aluminum_6061(),
            color=alu_silver(),
            x_mm=0.9,
            rx_deg=45.0,
          ),
        )
        .add_body(
          @cad.BodyPart::box_mm(
            "a2212_xmount_b",
            1.8,
            40.0,
            7.0,
            density=@urdf.Density::aluminum_6061(),
            color=alu_silver(),
            x_mm=0.9,
            rx_deg=-45.0,
          ),
        )
        // Black stationary stator base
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
        // Gold anodized Ø27.5 mm spinning rotor bell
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
            shaft.length_mm,
            density=@urdf.Density::steel(),
            color=steel_gray(),
            x_mm=shaft.tip_mm - shaft.length_mm / 2.0,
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
        .add_mate_mm_deg("mount", x=0.0, y=0.0, z=0.0, axis=(1.0, 0.0, 0.0)),
        p,
        1.8,
        [(12.0, 12.0), (12.0, -12.0), (-12.0, 12.0), (-12.0, -12.0)],
      )
    Bldc5010 =>
      with_motor_screws(
        @cad.Component::new(
          "motor_5010",
          description="5010-360KV pancake brushless outrunner (Ø50x18 mm, 19 mm stator base, direct-drive)",
        )
        .with_part(
          purchased_part(
            "BLDC-5010-360KV", "5010-360KV pancake brushless outrunner (Ø50x18 mm, 4 mm shaft, 19 mm M3 stator mount)",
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
            encoder="AS5600 12-bit magnetic (drive wheel)",
          ),
        )
        // Stationary stator base hub (4x M3 on Ø19 mm bolt circle)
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
        // Matte black Ø50 mm spinning pancake rotor bell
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
        // Ø4.0 mm stainless centering shaft
        .add_body(
          @cad.BodyPart::cylinder_mm(
            "m5010_shaft",
            4.0,
            shaft.length_mm,
            density=@urdf.Density::steel(),
            color=steel_gray(),
            x_mm=shaft.tip_mm - shaft.length_mm / 2.0,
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
        .add_mate_mm_deg("mount", x=0.0, y=0.0, z=0.0, axis=(1.0, 0.0, 0.0)),
        p,
        4.0,
        [(6.7, 6.7), (6.7, -6.7), (-6.7, 6.7), (-6.7, -6.7)],
      )
  }
}

///|
/// Builds the complete `13-home-blinds` flat-wall-mounted, non-destructive
/// automated blind tilter assembly.
///
/// Keep this function free of CLI concerns so other packages or tests can
/// import and inspect the `Component` directly.
pub fn build_home_blinds(
  params~ : BlindsParams = BlindsParams::new(),
) -> @cad.Component {
  let lay = blinds_layout(params)
  let chassis = build_wall_chassis(params)
  let motor = build_motor(params)
  let battery = build_battery_pack()
  let electronics = build_electronics_stack()
  let retainer = build_cell_retainer(params)
  let cover = build_front_cover(params)
  let idler_l = build_idler_arm(-1.0, params)
  let idler_r = build_idler_arm(1.0, params)
  let spring_l = build_idler_spring("idler_spring_l", -1.0, params)
  let spring_r = build_idler_spring("idler_spring_r", 1.0, params)

  // 688-2RS output bearing (geared variants only)
  let bearing_688 = @components.ball_bearing(
    name="bearing_688_2rs",
    designation="688",
    detail=params.detail,
  )

  let web_plate = if params.uses_gearbox() {
    Some(build_gear_web(params))
  } else {
    None
  }
  let drive_wheel = build_drive_wheel(params)

  let travel_rad = params.capstan_travel_rad()
  let capstan_effort_nm = params.peak_cord_force_n() *
    (params.capstan_pitch_diam_mm / 2000.0)
  let motor_comp_name = motor_component_name(params.motor)
  //
  // Every serviceable part is removed along +X, the pod's only opening; these
  // are the per-link distances that lay the exploded view out in that order.
  let ex = blinds_explode_offsets(params)
  let bearing_center_x = lay.web_x0 + 2.5
  let wall = params.wall_thickness_mm
  let d_outer = lay.cover_inner_x - 3.2

  let mut root = chassis
    .with_robot_name("home_blinds")
    // Motor stationary stator flange bolts straight to chassis_backplate
    // Motor stationary stator flange bolts to the chassis backplate through
    // the 6 mm standoff posts (wire clearance behind the stator).
    .add_mate_mm_deg(
      "motor_mount",
      x=wall + motor_standoff_mm,
      y=0.0,
      z=0.0,
      axis=(1.0, 0.0, 0.0),
    )
    // Sun clamp hub seat (explodes off the motor shaft, ahead of the motor)
    .add_mate_mm_deg(
      "sun_clamp_seat",
      x=lay.gear_x0,
      y=0.0,
      z=0.0,
      ry_deg=90.0,
      axis=(0.0, 0.0, 1.0),
    )
    // Gear cartridge seat (cartridge axis along X)
    .add_mate_mm_deg(
      "gear_seat",
      x=lay.gear_x0,
      y=0.0,
      z=0.0,
      ry_deg=90.0,
      axis=(0.0, 0.0, 1.0),
    )
    // Four MR74-2RS planet bearings seated in the carrier-side end of each planet
    .add_mate_mm_deg(
      "planet_bearings_seat",
      x=lay.gear_x1 - PLANET_BEARING_WIDTH_MM / 2.0,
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
    // Gear web plate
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
    // Direct-drive wheel seat (5010 only)
    .add_mate_mm_deg(
      "capstan_direct_seat",
      x=lay.capstan_axis_x,
      y=0.0,
      z=0.0,
      ry_deg=90.0,
      axis=(0.0, 0.0, 1.0),
    )
    // Left and right spring-loaded pinch idler pivot seats (Y = ±25 mm, Z = -16 mm)
    .add_mate_mm_deg(
      "idler_pivot_l",
      x=lay.capstan_axis_x,
      y=-25.0,
      z=-16.0,
      axis=(1.0, 0.0, 0.0),
    )
    .add_mate_mm_deg(
      "idler_pivot_r",
      x=lay.capstan_axis_x,
      y=25.0,
      z=-16.0,
      axis=(1.0, 0.0, 0.0),
    )
    // Left and right pinch compression springs seated between the side walls
    // (inner face at |y| = 31) and the idler thumb tabs (outer face at |y| = 26.5)
    .add_mate_mm_deg(
      "idler_spring_seat_l",
      x=lay.capstan_axis_x,
      y=-28.75,
      z=IDLER_TENSION_Z_MM,
      axis=(1.0, 0.0, 0.0),
    )
    .add_mate_mm_deg(
      "idler_spring_seat_r",
      x=lay.capstan_axis_x,
      y=28.75,
      z=IDLER_TENSION_Z_MM,
      axis=(1.0, 0.0, 0.0),
    )
    // Cover, context, battery, and electronics mounts (world-aligned)
    .add_mate_mm_deg("cover_mount", x=0.0, y=0.0, z=0.0, axis=(1.0, 0.0, 0.0))
    .add_mate_mm_deg(
      "blinds_context",
      x=0.0,
      y=0.0,
      z=0.0,
      axis=(1.0, 0.0, 0.0),
    )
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
    build_magnet_set("chassis_magnets", d_outer + 0.75, params.pod_width_mm()),
    child_mate="mount",
    spec=@cad.JointSpec::merge_rigid(),
    bom_external=true,
  )

  // Fastener schedule: wall mounting, stator-only motor mounting, pinch idlers,
  // drive wheel retention, and electronics. Zero hardened steel dowels!
  root = root
    .add_fastener(
      @cad.Fastener::new(
        "wall_mount_screws",
        @cad.FastenerKind::Screw,
        thread="#8",
        length_mm=19.0,
        engagement_mm=15.0,
        quantity=2,
        torque_nm=1.2,
        references=["wall_chassis"],
        part=Some(
          purchased_part(
            "WOODSCREW-8x0.75", "#8 x 3/4 in pan-head wall/anchor screw (flat-wall mount, 2x)",
            "Steel", 0.10,
          ),
        ),
      ),
    )
    .add_fastener(
      @cad.Fastener::new(
        "motor_stator_screws",
        @cad.FastenerKind::Screw,
        thread="M3",
        length_mm=if params.uses_gearbox() { 8.0 } else { 12.0 },
        engagement_mm=if params.uses_gearbox() { 4.0 } else { 3.0 },
        quantity=4,
        torque_nm=0.6,
        references=[motor_comp_name, "wall_chassis"],
        part=Some(
          if params.uses_gearbox() {
            purchased_part(
              "ISO4762-M3x8", "ISO 4762 M3 x 8 mm socket-head cap screw (motor stator mount 4x; ring anti-rotation 1x on geared)",
              "Steel 8.8", 0.05,
            )
          } else {
            purchased_part(
              "ISO10642-M3x12", "ISO 10642 M3 x 12 mm countersunk socket-head cap screw (5010 rear stator mount, flush with drywall, 4x)",
              "Steel 8.8", 0.06,
            )
          },
        ),
      ),
    )
    .add_fastener(
      @cad.Fastener::new(
        "idler_pivot_screws",
        @cad.FastenerKind::Screw,
        thread="M3",
        length_mm=8.0,
        engagement_mm=4.0,
        quantity=2,
        torque_nm=0.4,
        references=["wall_chassis", "idler_arm_l", "idler_arm_r"],
        part=Some(
          purchased_part(
            "ISO4762-M3x8", "ISO 4762 M3 x 8 mm socket-head cap screw (pinch idler arm pivots 2x)",
            "Steel 8.8", 0.05,
          ),
        ),
      ),
    )
    .add_fastener(
      @cad.Fastener::new(
        "idler_tension_screws",
        @cad.FastenerKind::Screw,
        thread="M3",
        length_mm=8.0,
        engagement_mm=3.0,
        quantity=2,
        torque_nm=0.3,
        references=["wall_chassis", "idler_spring_l", "idler_spring_r"],
        part=Some(
          purchased_part(
            "ISO4762-M3x8", "ISO 4762 M3 x 8 mm socket-head cap screw (pinch spring tension adjusters with M3 washers, 2x)",
            "Steel 8.8", 0.05,
          ),
        ),
      ),
    )
    .add_fastener(
      @cad.Fastener::new(
        "pcb_clamp_screws",
        @cad.FastenerKind::Screw,
        thread="M2",
        length_mm=4.0,
        engagement_mm=2.3,
        quantity=8,
        torque_nm=0.2,
        references=["electronics_stack", "front_cover"],
        part=Some(
          purchased_part(
            "ISO7049-M2x4", "M2 x 4 mm self-tapping pan-head screw (2x BMS, 2x SimpleFOC, 2x ESP32, 2x AS5600)",
            "Steel, zinc plated", 0.02,
          ),
        ),
      ),
    )

  root = root.add_fastener(
    @cad.Fastener::new(
      "cell_retainer_screws",
      @cad.FastenerKind::Screw,
      thread="M3",
      length_mm=8.0,
      engagement_mm=3.0,
      quantity=2,
      torque_nm=0.4,
      references=["wall_chassis", "cell_retainer"],
      part=Some(
        purchased_part(
          "ISO4762-M3x8", "ISO 4762 M3 x 8 mm socket-head cap screw (cell retainer to bay divider, 2x, with washers)",
          "Steel 8.8", 0.05,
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
          references=["wall_chassis", "gear_cartridge"],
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
          "gear_web_screws",
          @cad.FastenerKind::Screw,
          thread="M3",
          length_mm=8.0,
          engagement_mm=3.5,
          quantity=2,
          torque_nm=0.4,
          references=["wall_chassis", "gear_web"],
          part=Some(
            purchased_part(
              "ISO10642-M3x8", "ISO 10642 M3 x 8 mm countersunk socket-head cap screw (gear-web positive retention, 2x)",
              "Steel 8.8", 0.05,
            ),
          ),
        ),
      )
      .add_mate_mm_deg(
        "ring_lock_washer_seat",
        x=(lay.gear_x0 + lay.gear_x1) / 2.0,
        y=0.0,
        z=POD_TOP_Z_MM,
        axis=(0.0, 0.0, 1.0),
      )
      .add_mate_mm_deg(
        "ring_lock_screw_seat",
        x=(lay.gear_x0 + lay.gear_x1) / 2.0,
        y=0.0,
        z=POD_TOP_Z_MM + 0.5,
        axis=(0.0, 0.0, 1.0),
      )
      .attach(
        "ring_lock_washer_merge",
        parent_mate="ring_lock_washer_seat",
        @components.iso_flat_washer(
          name="ring_lock_washer",
          size=@step_standards.M3,
          detail=params.detail,
        ),
        child_mate="bottom",
        spec=@cad.JointSpec::merge_rigid(),
        bom_external=true,
      )
      .attach(
        "ring_lock_screw_link",
        parent_mate="ring_lock_screw_seat",
        shcs_screw("ring_lock_screw", 8.0, params),
        child_mate="head_seat",
        spec=@cad.JointSpec::fixed(),
        explode=Some(@cad.ExplodeSpec::offset_mm(dx=0.0, dy=0.0, dz=20.0)),
      )
      .add_fastener(
        @cad.Fastener::new(
          "drive_wheel_retainer",
          @cad.FastenerKind::Screw,
          thread="M3",
          length_mm=10.0,
          engagement_mm=5.8,
          quantity=1,
          torque_nm=0.5,
          references=["drive_wheel", "carrier"],
          part=Some(
            purchased_part(
              "ISO10642-M3x10", "ISO 10642 M3 x 10 mm countersunk socket-head cap screw (recessed drive-wheel retainer behind press-fit sense magnet)",
              "Stainless A2", 0.07,
            ),
          ),
        ),
      )
  } else {
    // 5010 direct-drive: 4x M3x16 screws bolt HB-DRIVE-WHEEL straight to the 5010 rotor face
    root = root.add_fastener(
      @cad.Fastener::new(
        "drive_wheel_rotor_screws",
        @cad.FastenerKind::Screw,
        thread="M3",
        length_mm=16.0,
        engagement_mm=3.0,
        quantity=4,
        torque_nm=0.6,
        references=["drive_wheel", "motor_5010"],
        part=Some(
          purchased_part(
            "ISO4762-M3x16", "ISO 4762 M3 x 16 mm socket-head cap screw (drive wheel to 5010 rotor face, 4x)",
            "Steel 8.8", 0.07,
          ),
        ),
      ),
    )
  }

  // Motor: stationary stator base bolted to chassis_backplate
  root = root.attach(
    "motor_mount_joint",
    parent_mate="motor_mount",
    motor,
    child_mate="mount",
    spec=@cad.JointSpec::fixed(),
    explode=Some(
      @cad.ExplodeSpec::offset_mm(
        dx=ex.get(motor_comp_name).unwrap_or(0.0),
        dy=0.0,
        dz=0.0,
      ),
    ),
  )

  if params.uses_gearbox() {
    // Printed sun clamp hub (`HB-SUN-CLAMP`, with M2x2.5 radial set screw)
    // attached as its own link so it explodes cleanly off the motor shaft.
    root = root.attach(
      "sun_clamp_joint",
      parent_mate="sun_clamp_seat",
      build_sun_clamp_hub(params),
      child_mate="mount",
      spec=@cad.JointSpec::fixed(),
      explode=Some(
        @cad.ExplodeSpec::offset_mm(
          dx=ex.get("sun_clamp_hub").unwrap_or(0.0),
          dy=0.0,
          dz=0.0,
        ),
      ),
    )
    // Assembly/exploded view uses straight extruded involute teeth
    // (`num_elbows: 0, resolution: 2`) so assembly.step / exploded.step stay
    // compact and render in seconds in SolidCraft; `run_cli` exports the full
    // 4-elbow herringbone `PGB-CARTRIDGE.step` (`num_elbows: 4, resolution: 6`)
    // into `printable/` for 3D printing.
    let cartridge_params : @components.PlanetaryGearboxParams = {
      gear_module: gear_module_mm,
      gear_length_mm: gear_face_mm,
      helix_angle_deg: 0.0,
      sun_teeth: 12,
      planet_teeth: 12,
      num_planets: 4,
      pressure_angle_deg: 20.0,
      num_elbows: 0,
      resolution: 2,
      bore_radius_mm: SUN_HEX_INRADIUS_MM,
      planet_bore_radius_mm: PLANET_BORE_RADIUS_MM,
      carrier_pin_diam_mm: CARRIER_PIN_DIAM_MM,
      carrier_bearing_designation: "",
      output_shaft_diam_mm: 8.0,
      output_shaft_length_mm: 0.0,
      carrier_thickness_mm: 3.5,
      tolerance_mm: gear_tolerance_mm,
      outer_thickness_mm: 3.0,
      include_carrier: false,
    }
    let cartridge = with_planet_bearing_stops(
      @components.planetary_print_in_place(
        name="gear_cartridge",
        params=cartridge_params,
        detail=@step_common.DetailLevel::Detailed,
        sun_hole_type="Hexagonal",
      ),
    )
    // The cartridge is a separate printed part that seats over the shaft, so it
    // is its own link (not merged) and the exploded view can show it removed.
    root = root.attach(
      "cartridge_merge",
      parent_mate="gear_seat",
      cartridge,
      child_mate="mount",
      spec=@cad.JointSpec::fixed(),
      explode=Some(
        @cad.ExplodeSpec::offset_mm(
          dx=ex.get("gear_cartridge").unwrap_or(0.0),
          dy=0.0,
          dz=0.0,
        ),
      ),
    )
    // Four MR74-2RS (4x7x2.5 mm) planet bearings pressed into the planet bores
    root = root.attach(
      "planet_bearings_joint",
      parent_mate="planet_bearings_seat",
      build_planet_bearings(params),
      child_mate="mount",
      spec=@cad.JointSpec::fixed(),
      explode=Some(
        @cad.ExplodeSpec::offset_mm(
          dx=ex.get("planet_bearings").unwrap_or(0.0),
          dy=0.0,
          dz=0.0,
        ),
      ),
    )
    // Carrier plate (`HB-CARRIER`) is the revolute output link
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
      explode=Some(
        @cad.ExplodeSpec::offset_mm(
          dx=ex.get("carrier").unwrap_or(0.0),
          dy=0.0,
          dz=0.0,
        ),
      ),
    )
    // Press-fit output hub (`HB-CARRIER-HUB`) explodes cleanly out of
    // `HB-CARRIER`'s central socket along carrier local +Z (world +X).
    root = root.attach_to(
      "carrier",
      "carrier_hub_joint",
      parent_mate="mount",
      build_carrier_hub(params),
      child_mate="mount",
      spec=@cad.JointSpec::fixed(),
      explode=Some(
        @cad.ExplodeSpec::offset_mm(
          dx=0.0,
          dy=0.0,
          dz=ex.get("carrier_hub").unwrap_or(0.0) -
            ex.get("carrier").unwrap_or(0.0),
        ),
      ),
    )
    // Gear web and 688-2RS output bearing. Both are separate installed parts,
    // so they are their own links and the exploded view can show them removed.
    match web_plate {
      Some(web) =>
        root = root
          .attach(
            "web_merge",
            parent_mate="web_mount",
            web,
            child_mate="mount",
            spec=@cad.JointSpec::fixed(),
            explode=Some(
              @cad.ExplodeSpec::offset_mm(
                dx=ex.get("gear_web").unwrap_or(0.0),
                dy=0.0,
                dz=0.0,
              ),
            ),
          )
          .attach(
            "bearing_688_merge",
            parent_mate="bearing_mount",
            bearing_688,
            child_mate="origin",
            spec=@cad.JointSpec::fixed(),
            explode=Some(
              @cad.ExplodeSpec::offset_mm(
                dx=ex.get("bearing_688_2rs").unwrap_or(0.0),
                dy=0.0,
                dz=0.0,
              ),
            ),
          )
      None => ()
    }
    // Central drive wheel slides onto the carrier's 6 mm hex nose and is held
    // by its own screw, so it is a separate link that explodes on its own. The
    // carrier's frame is turned 90 deg about Y, so its local +Z is world +X:
    // the wheel's separation is written as `dz` to land on the +X axis.
    root = root.attach_to(
      "carrier",
      "drive_wheel_merge",
      parent_mate="capstan_seat",
      drive_wheel,
      child_mate="axis",
      spec=@cad.JointSpec::fixed(),
      explode=Some(
        @cad.ExplodeSpec::offset_mm(
          dx=0.0,
          dy=0.0,
          dz=ex.get("drive_wheel").unwrap_or(0.0) -
            ex.get("carrier").unwrap_or(0.0),
        ),
      ),
    )
  } else {
    // 5010 direct drive: central drive wheel bolts straight onto the 4-bolt rotor face
    root = root.attach(
      "capstan_joint",
      parent_mate="capstan_direct_seat",
      drive_wheel,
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
      explode=Some(
        @cad.ExplodeSpec::offset_mm(
          dx=ex.get("drive_wheel").unwrap_or(0.0),
          dy=0.0,
          dz=0.0,
        ),
      ),
    )
  }

  // Left and right spring-loaded pinch idler arms + compression springs
  root = root
    .attach(
      "idler_arm_l_joint",
      parent_mate="idler_pivot_l",
      idler_l,
      child_mate="pivot",
      spec=@cad.JointSpec::fixed(),
      explode=Some(
        @cad.ExplodeSpec::offset_mm(
          dx=ex.get("idler_arm_l").unwrap_or(0.0),
          dy=0.0,
          dz=0.0,
        ),
      ),
    )
    .attach(
      "idler_arm_r_joint",
      parent_mate="idler_pivot_r",
      idler_r,
      child_mate="pivot",
      spec=@cad.JointSpec::fixed(),
      explode=Some(
        @cad.ExplodeSpec::offset_mm(
          dx=ex.get("idler_arm_r").unwrap_or(0.0),
          dy=0.0,
          dz=0.0,
        ),
      ),
    )
    .attach(
      "idler_spring_l_joint",
      parent_mate="idler_spring_seat_l",
      spring_l,
      child_mate="mount",
      spec=@cad.JointSpec::fixed(),
      explode=Some(
        @cad.ExplodeSpec::offset_mm(
          dx=ex.get("idler_arm_l").unwrap_or(0.0),
          dy=0.0,
          dz=0.0,
        ),
      ),
    )
    .attach(
      "idler_spring_r_joint",
      parent_mate="idler_spring_seat_r",
      spring_r,
      child_mate="mount",
      spec=@cad.JointSpec::fixed(),
      explode=Some(
        @cad.ExplodeSpec::offset_mm(
          dx=ex.get("idler_arm_r").unwrap_or(0.0),
          dy=0.0,
          dz=0.0,
        ),
      ),
    )
  // Left & right idler tension M3x8 screws + washers enter from the OUTSIDE of
  // `HB-CHASSIS`'s side walls (`|y| = 34.0 mm`), so they explode radially
  // outward from the side walls with dotted trace lines into the wall holes.
  for ts in [("l", -1.0), ("r", 1.0)] {
    let (tag, side) = ts
    root = root
      .add_mate_mm_deg(
        "idler_tension_washer_seat_\{tag}",
        x=lay.capstan_axis_x,
        y=side * (params.pod_width_mm() / 2.0),
        z=IDLER_TENSION_Z_MM,
        rx_deg=-side * 90.0,
        axis=(0.0, side, 0.0),
      )
      .add_mate_mm_deg(
        "idler_tension_screw_seat_\{tag}",
        x=lay.capstan_axis_x,
        y=side * (params.pod_width_mm() / 2.0 + 0.5),
        z=IDLER_TENSION_Z_MM,
        rx_deg=-side * 90.0,
        axis=(0.0, side, 0.0),
      )
      .attach(
        "idler_tension_washer_joint_\{tag}",
        parent_mate="idler_tension_washer_seat_\{tag}",
        @components.iso_flat_washer(
          name="idler_tension_washer_\{tag}",
          size=@step_standards.M3,
          detail=params.detail,
        ),
        child_mate="bottom",
        spec=@cad.JointSpec::fixed(),
        bom_external=true,
        explode=Some(
          @cad.ExplodeSpec::offset_mm(dx=0.0, dy=side * 12.0, dz=0.0),
        ),
      )
      .attach(
        "idler_tension_screw_joint_\{tag}",
        parent_mate="idler_tension_screw_seat_\{tag}",
        shcs_screw("idler_tension_screw_\{tag}", 8.0, params),
        child_mate="head_seat",
        spec=@cad.JointSpec::fixed(),
        bom_external=false,
        explode=Some(
          @cad.ExplodeSpec::offset_mm(dx=0.0, dy=side * 22.0, dz=0.0),
        ),
      )
  }
  root = root
    .attach(
      "battery_mount_joint",
      parent_mate="battery_bay",
      battery,
      child_mate="mount",
      spec=@cad.JointSpec::fixed(),
      explode=Some(
        @cad.ExplodeSpec::offset_mm(
          dx=ex.get("battery_2s_14500").unwrap_or(0.0),
          dy=0.0,
          dz=0.0,
        ),
      ),
    )
    .attach(
      "electronics_mount_joint",
      parent_mate="electronics_bay",
      electronics,
      child_mate="mount",
      spec=@cad.JointSpec::fixed(),
      explode=Some(
        @cad.ExplodeSpec::offset_mm(
          dx=ex.get("electronics_stack").unwrap_or(0.0),
          dy=0.0,
          dz=0.0,
        ),
      ),
    )
    .attach(
      "cell_retainer_joint",
      parent_mate="cell_retainer_seat",
      retainer,
      child_mate="mount",
      spec=@cad.JointSpec::fixed(),
      explode=Some(
        @cad.ExplodeSpec::offset_mm(
          dx=ex.get("cell_retainer").unwrap_or(0.0),
          dy=0.0,
          dz=0.0,
        ),
      ),
    )
    .attach(
      "cover_mount_joint",
      parent_mate="cover_mount",
      cover,
      child_mate="mount",
      spec=@cad.JointSpec::fixed(),
      explode=Some(
        @cad.ExplodeSpec::offset_mm(
          dx=ex.get("front_cover").unwrap_or(0.0),
          dy=0.0,
          dz=0.0,
        ),
      ),
    )
    .add_wire_run(
      @cad.WireRun::new(
        "vbat_power",
        from_component="battery_2s_14500",
        from_port="vbat",
        to_component="bms_2s_usbc",
        to_port="vbat_in",
        gauge_awg=22,
        length_mm=45.0,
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
        length_mm=40.0,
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
        length_mm=30.0,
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
        length_mm=140.0,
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

  //
  root.with_motions(home_blinds_motions(params))
}

///|
/// Builds the optional reference context (`--showBlinds`):
/// - Flat drywall wall (`X = 0`, `Y ∈ [-55, +42]`) to the left of the window.
/// - Window headrail + white decorative valance to the right (`Y = +42..+220`,
///   `Z = +110..+155 mm`).
/// - Faux-wood 2-inch slats hanging cleanly to the right of the pod (`Y ≥ +46`,
///   zero collision with the pod at `Y ∈ [-34, +34]`).
/// - Two intact tilt cords dropping from the headrail into the pod's open-front
///   top slots (`Y = ±13.9 mm`), passing straight down vertically between the
///   central drive wheel and pinch idler rollers, exiting out the bottom slots,
///   and ending in **two white plastic tassels** hanging freely below the pod.
///
/// Not part of the product and never enters the BOM.
fn build_blinds_context(p : BlindsParams) -> @cad.Component {
  let lay = blinds_layout(p)
  let ctx_x = lay.capstan_axis_x
  let cord_y = p.cord_tangent_y_mm()
  let cord_d = p.cord_diam_mm
  let cord_color = @step_cad.Rgb::new(0.88, 0.88, 0.86)

  let mut ctx = @cad.Component::new(
      "blinds_reference_context",
      description="Reference flat wall, 2-inch faux-wood venetian blind headrail/valance, slats, intact tilt cords, and hanging tassels (not in BOM)",
    )
    // Flat drywall wall to the left of the window opening (X ∈ [-12, 0], Y ∈ [-55, +42])
    .add_body(
      @cad.BodyPart::box_mm(
        "ref_flat_wall",
        12.0,
        97.0,
        360.0,
        density=@urdf.Density::abs(),
        color=wall_paint(),
        x_mm=-6.0,
        y_mm=-6.5,
        z_mm=0.0,
      ),
    )
    // Steel headrail U-channel to the right of the wall edge (Y = +42..+220, Z = +112..+150)
    .add_body(
      @cad.BodyPart::box_mm(
        "ref_headrail",
        50.0,
        178.0,
        38.0,
        density=@urdf.Density::steel(),
        color=soft_gray(),
        x_mm=ctx_x,
        y_mm=131.0,
        z_mm=131.0,
      ),
    )
    // White decorative crown valance across the front of the headrail (Z = +110..+155)
    .add_body(
      @cad.BodyPart::box_mm(
        "ref_valance",
        8.0,
        182.0,
        45.0,
        density=@urdf.Density::abs(),
        color=matte_white(),
        x_mm=ctx_x + 29.0,
        y_mm=131.0,
        z_mm=132.5,
      ),
    )

  // Two intact tilt cords:
  // - Upper lead-in from the headrail's left tilt-cord exit (Y ≈ +48, Z = +110)
  //   to the pod's open-front top slots (Y = ±cord_y, Z = +30).
  // - Straight vertical run through the pod (Z = +30..-84) and hanging freely
  //   below the pod to two intact white plastic tassels (Z = -138 and -158).
  for side in [-1.0, 1.0] {
    let tag = if side > 0.0 { "r" } else { "l" }
    let target_y = side * cord_y
    let exit_y = if side > 0.0 { 52.0 } else { 44.0 }
    let dy = target_y - exit_y
    let dz = 30.0 - 110.0
    let upper_len = (dy * dy + dz * dz).sqrt()
    let upper_ang_deg = @math.atan2(dy, -dz) * 180.0 / @math.PI
    // Upper span from headrail underside to pod top slot
    ctx = ctx.add_body(
      @cad.BodyPart::cylinder_mm(
        "ref_tilt_cord_upper_\{tag}",
        cord_d,
        upper_len,
        density=@urdf.Density::pla(),
        color=cord_color,
        x_mm=ctx_x,
        y_mm=(exit_y + target_y) / 2.0,
        z_mm=70.0,
        rx_deg=upper_ang_deg,
      ),
    )
    let tassel_z = if side > 0.0 { -138.0 } else { -158.0 }
    let vert_top = 30.0
    let vert_bot = tassel_z + 12.0
    let vert_len = vert_top - vert_bot
    // Straight vertical pass through top slot, pinch roller, divider, floor, and below pod
    ctx = ctx.add_body(
      @cad.BodyPart::cylinder_mm(
        "ref_tilt_cord_vert_\{tag}",
        cord_d,
        vert_len,
        density=@urdf.Density::pla(),
        color=cord_color,
        x_mm=ctx_x,
        y_mm=target_y,
        z_mm=(vert_top + vert_bot) / 2.0,
      ),
    )
    // Intact white plastic tassel hanging freely below the pod
    ctx = ctx.add_body(
      @cad.BodyPart::cylinder_mm(
        "ref_tassel_body_\{tag}",
        11.0,
        24.0,
        density=@urdf.Density::abs(),
        color=matte_white(),
        x_mm=ctx_x,
        y_mm=target_y,
        z_mm=tassel_z,
      ),
    )
    ctx = ctx.add_body(
      @cad.BodyPart::cylinder_mm(
        "ref_tassel_neck_\{tag}",
        6.5,
        6.0,
        density=@urdf.Density::abs(),
        color=matte_white(),
        x_mm=ctx_x,
        y_mm=target_y,
        z_mm=tassel_z + 14.0,
      ),
    )
  }

  // Eight 2-inch faux-wood slats hanging cleanly to the right of the pod (Y ∈ [+46, +218])
  for i in 0..<8 {
    let sz = 88.0 - i.to_double() * 32.0
    ctx = ctx.add_body(
      @cad.BodyPart::box_mm(
        "ref_slat_\{i}",
        46.0,
        172.0,
        3.0,
        density=@urdf.Density::abs(),
        color=matte_white(),
        x_mm=ctx_x,
        y_mm=132.0,
        z_mm=sz,
        ry_deg=25.0,
      ),
    )
  }

  //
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
      26.0,
      help="Central drive-wheel pitch diameter in mm (default 26)",
      min=20.0,
      max=36.0,
    ),
    "cordTravel": @cli.opt_double(
      220.0,
      help="Total tilt-cord linear travel per leg in mm (default 220)",
      min=60.0,
      max=400.0,
    ),
    "cordSpacing": @cli.opt_double(
      27.8,
      help="Center-to-center spacing between the two vertical cord runs in mm (default 27.8)",
      min=16.0,
      max=50.0,
    ),
    "showBlinds": @cli.flag(
      help="Include reference flat wall, 2-inch blind headrail/valance, slats, intact cords, and tassels",
    ),
  }
  let spec = @common.with_output_args(base_spec)
  let args = @common.parse_args(
    spec,
    prog="13-home-blinds",
    description="Flat-wall-mounted, non-destructive ESP32 tilt controller for 2-inch faux-wood Venetian blinds (dual-tangent pinch-capstan drive).",
  )
  let motor_str = args.string_opt("motor").unwrap_or("micro3ph")
  let motor = match parse_motor_kind(motor_str) {
    Some(m) => m
    None =>
      @common.report_failure(
        @common.json_errors_flag(),
        @common.EXIT_USAGE,
        "invalid_value",
        ["Unknown --motor '\{motor_str}'; expected micro3ph, a2212, or 5010"],
      )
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

  // Export the flat print-in-place gear cartridge STEP into the build package.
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
          bore_radius_mm: SUN_HEX_INRADIUS_MM,
          planet_bore_radius_mm: PLANET_BORE_RADIUS_MM,
          carrier_pin_diam_mm: CARRIER_PIN_DIAM_MM,
          carrier_bearing_designation: "",
          output_shaft_diam_mm: 8.0,
          output_shaft_length_mm: 0.0,
          carrier_thickness_mm: 3.5,
          tolerance_mm: gear_tolerance_mm,
          outer_thickness_mm: 3.0,
          include_carrier: false,
        }
        let cartridge = with_planet_bearing_stops(
          @components.planetary_print_in_place(
            name="gear_cartridge",
            params=cartridge_params,
            detail=@step_common.DetailLevel::Detailed,
            sun_hole_type="Hexagonal",
          ),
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
