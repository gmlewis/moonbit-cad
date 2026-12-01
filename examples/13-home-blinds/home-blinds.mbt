///|
/// 13-home-blinds — Lightweight, unobtrusive, battery-powered ESP32 automated
/// Venetian blind tilter designed for standard 2-inch faux-wood blinds with
/// dual left-side tilt cords.
///
/// Key engineering features:
/// - **Zero interference with manual operation**: Uses a backdrivable
///   brushless outrunner + low-ratio (4:1) planetary stage (or 1:1 direct drive
///   with a 5010-360KV) riding on miniature ball bearings (688-2RS capstan +
///   623-2RS compliant idler). Between commands the ESP32-C3 enters deep sleep
///   and places the 3-phase BLDC driver in Hi-Z sleep mode, so pulling either
///   manual tilt-cord tassel spins the capstan freely with negligible drag.
/// - **No blind disassembly required**: Clips onto the headrail lip behind the
///   valance (or sticks to the inside left window jamb with a 3M Command strip)
///   and captures the existing tilt cord through an open side slot — tassels
///   stay intact.
/// - **Multi-motor parametric support** (`--motor micro3ph|a2212|5010`):
///   - `micro3ph` (default): CrocSee Micro 3-Phase brushless generator
///     (Ø30×14 mm, 30×30 mm flange, high-resistance ~18 Ω winding, < 0.8 A on a
///     tiny DRV8313 / SimpleFOC Mini driver, near-zero unpowered cogging).
///   - `a2212`: A2212 1000KV brushless outrunner (Ø27.5×26.5 mm, 16×19 mm M3
///     mount, low-resistance winding driven with voltage-limited FOC).
///   - `5010`: 5010-360KV pancake outrunner (Ø50×18 mm, 19 mm M3 mount,
///     direct-drive 1:1 capstan with zero gears).
/// - **Multi-month battery life**: Powered by a compact 2S 14500 (7.4 V,
///   900 mAh) Li-Ion pack with bottom USB-C charging and AS5600 magnetic
///   encoder feedback on the output capstan.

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
fn dark_silicone() -> @step_cad.Rgb {
  @step_cad.Rgb::new(0.18, 0.20, 0.22)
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
fn brass_insert() -> @step_cad.Rgb {
  @step_cad.Rgb::new(0.82, 0.68, 0.28)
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
  /// QWinOut A2212 1000KV RC brushless outrunner (Ø27.5×26.5 mm).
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
/// Master parametric specification for the home blinds tilter pod.
///
/// Coordinate frame:
/// - `+X`: outward from the left window jamb (`X = 0` is the wall/jamb plane).
/// - `+Y`: forward toward the room (`Y = 0` is the capstan & pod centerline).
/// - `+Z`: vertical up toward the headrail/valance (`Z = 0` is the capstan axis).
pub(all) struct BlindsParams {
  /// Which on-hand brushless motor drives the tilter (selects the gearbox and motor body in the assembly).
  motor : BlindMotorKind
  /// Pitch diameter of the capstan drum that winds the tilt cord, in millimetres.
  capstan_pitch_diam_mm : Double
  /// Axial width of the capstan drum, in millimetres.
  capstan_width_mm : Double
  /// Diameter of the blind tilt cord, in millimetres.
  cord_diam_mm : Double
  /// Total linear travel of the tilt cord from one extreme of tilt to the other, in millimetres.
  cord_travel_mm : Double
  /// Wall thickness of the 3D-printed pod housing, in millimetres.
  wall_thickness_mm : Double
  /// When true, also attach a reference 2-inch blind headrail/slat assembly around the pod (context geometry, not part of the printed pod).
  show_blinds : Bool
  /// Level of detail used when compiling the pod geometry.
  detail : @step_common.DetailLevel
}

///|
/// Builds validated default parameters for the automated blind tilter.
pub fn BlindsParams::new(
  motor~ : BlindMotorKind = BlindMotorKind::Micro3Ph,
  capstan_pitch_diam_mm~ : Double = 24.0,
  capstan_width_mm~ : Double = 12.0,
  cord_diam_mm~ : Double = 1.8,
  cord_travel_mm~ : Double = 220.0,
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
    wall_thickness_mm,
    show_blinds,
    detail,
  }
}

///|
/// Whether the selected motor uses the 4:1 backdrivable planetary stage.
pub fn BlindsParams::uses_gearbox(self : BlindsParams) -> Bool {
  match self.motor {
    Bldc5010 => false
    Micro3Ph | A2212 => true
  }
}

///|
/// Overall gear reduction from motor rotor to capstan drum.
pub fn BlindsParams::gear_ratio(self : BlindsParams) -> Double {
  if self.uses_gearbox() {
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
/// Outer diameter of the selected motor rotor (mm).
pub fn BlindsParams::motor_od_mm(self : BlindsParams) -> Double {
  match self.motor {
    Micro3Ph => 30.0
    A2212 => 27.5
    Bldc5010 => 50.0
  }
}

///|
/// Pod width along Y (front-to-back, fitting inside a 51 mm / 2-inch blind
/// recess for micro3ph & a2212, and 58 mm for the 5010 pancake).
pub fn BlindsParams::pod_width_mm(self : BlindsParams) -> Double {
  match self.motor {
    Bldc5010 => 58.0
    Micro3Ph | A2212 => 46.0
  }
}

///|
/// X position of the front face of the bearing bulkhead (mm from jamb plane).
pub fn BlindsParams::bulkhead_x_mm(self : BlindsParams) -> Double {
  let motor_end = self.wall_thickness_mm + self.motor_length_mm()
  let stage_len = if self.uses_gearbox() { 10.0 } else { 2.0 }
  motor_end + stage_len
}

///|
/// X position of the capstan drum center plane (mm from jamb plane).
pub fn BlindsParams::capstan_center_x_mm(self : BlindsParams) -> Double {
  self.bulkhead_x_mm() + 5.0 + 0.8 + self.capstan_width_mm / 2.0
}

///|
/// Total pod protrusion along +X from the window jamb wall (mm).
pub fn BlindsParams::pod_depth_mm(self : BlindsParams) -> Double {
  let capstan_front = self.capstan_center_x_mm() +
    self.capstan_width_mm / 2.0 +
    2.5
  // 1.5 mm magnet-to-AS5600 air gap + 1.6 mm PCB + 2.4 mm front cover wall.
  capstan_front + 5.5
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
/// Builds the main printable jamb-mount chassis (`HB-CHASSIS-01`), including
/// backplate, top headrail-lip clip, drive-bay cheeks, 688-2RS bearing
/// bulkhead, battery cradle walls, and four M3 corner insert bosses.
fn build_jamb_chassis(p : BlindsParams) -> @cad.Component {
  let w = p.pod_width_mm()
  let half_w = w / 2.0
  let wall = p.wall_thickness_mm
  let bh_x = p.bulkhead_x_mm()
  let bh_t = 5.0
  let z_top = 28.0
  let z_div = -22.0
  let z_bot = -84.0
  let h_total = z_top - z_bot
  let z_mid = (z_top + z_bot) / 2.0
  let lower_d = bh_x + bh_t
  let lower_h = z_div - z_bot
  let lower_z_mid = (z_div + z_bot) / 2.0

  let mut comp = @cad.Component::new(
      "jamb_chassis",
      description="White PETG window-jamb mounting chassis with headrail lip clip, bearing bulkhead, and electronics/battery bay",
    )
    .with_part(
      printed_part(
        "HB-CHASSIS-01", "Automated blind tilter jamb chassis (white PETG, 20% infill)",
        "PETG (Matte White)", 1.45,
      ).with_print_bed_orient(@cad.PrintBedOrient::RotateDeg(0.0, 90.0, 0.0)),
    )
    .with_param("motor", motor_kind_name(p.motor))
    .with_param("pod_width_mm", "\{w}")
    .with_param("pod_depth_mm", "\{p.pod_depth_mm()}")
    .with_param("gear_ratio", "\{p.gear_ratio()}")
    // Main vertical backplate flush against the left window jamb (X = 0..wall)
    .add_body(
      @cad.BodyPart::box_mm(
        "chassis_backplate",
        wall,
        w,
        h_total,
        density=@urdf.Density::petg(),
        color=matte_white(),
        x_mm=wall / 2.0,
        z_mm=z_mid,
      ),
    )
    // Top L-shaped headrail lip clip hooking behind the blind valance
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
        14.0,
        28.0,
        3.0,
        density=@urdf.Density::petg(),
        color=matte_white(),
        x_mm=7.0,
        z_mm=z_top + 9.5,
      ),
    )
    .add_body(
      @cad.BodyPart::box_mm(
        "headrail_clip_lip",
        3.0,
        28.0,
        6.0,
        density=@urdf.Density::petg(),
        color=matte_white(),
        x_mm=12.5,
        z_mm=z_top + 14.0,
      ),
    )
    // Horizontal divider shelf separating drive bay (Z > -22) from battery/MCU bay
    .add_body(
      @cad.BodyPart::box_mm(
        "bay_divider",
        lower_d - wall,
        w - 2.0 * wall,
        wall,
        density=@urdf.Density::petg(),
        color=matte_white(),
        x_mm=wall + (lower_d - wall) / 2.0,
        z_mm=z_div,
      ),
    )
    // Lower bay bottom floor (Z = -84..-81)
    .add_body(
      @cad.BodyPart::box_mm(
        "bay_floor",
        lower_d - wall,
        w,
        wall,
        density=@urdf.Density::petg(),
        color=matte_white(),
        x_mm=wall + (lower_d - wall) / 2.0,
        z_mm=z_bot + wall / 2.0,
      ),
    )
    // Lower bay side walls (front +Y and window-side -Y)
    .add_body(
      @cad.BodyPart::box_mm(
        "bay_wall_front",
        lower_d - wall,
        wall,
        lower_h - wall,
        density=@urdf.Density::petg(),
        color=matte_white(),
        x_mm=wall + (lower_d - wall) / 2.0,
        y_mm=half_w - wall / 2.0,
        z_mm=lower_z_mid + wall / 2.0,
      ),
    )
    .add_body(
      @cad.BodyPart::box_mm(
        "bay_wall_back",
        lower_d - wall,
        wall,
        lower_h - wall,
        density=@urdf.Density::petg(),
        color=matte_white(),
        x_mm=wall + (lower_d - wall) / 2.0,
        y_mm=-(half_w - wall / 2.0),
        z_mm=lower_z_mid + wall / 2.0,
      ),
    )
    // Upper drive-bay side cheeks supporting the bearing bulkhead
    .add_body(
      @cad.BodyPart::box_mm(
        "drive_cheek_back",
        bh_x - wall,
        wall,
        46.0,
        density=@urdf.Density::petg(),
        color=matte_white(),
        x_mm=wall + (bh_x - wall) / 2.0,
        y_mm=-(half_w - wall / 2.0),
        z_mm=3.0,
      ),
    )
    .add_body(
      @cad.BodyPart::box_mm(
        "drive_cheek_front",
        bh_x - wall,
        wall,
        46.0,
        density=@urdf.Density::petg(),
        color=matte_white(),
        x_mm=wall + (bh_x - wall) / 2.0,
        y_mm=half_w - wall / 2.0,
        z_mm=3.0,
      ),
    )
    // Output bearing bulkhead bridge (open center for Ø16 mm 688-2RS bearing)
    .add_body(
      @cad.BodyPart::box_mm(
        "bearing_bulkhead_top",
        bh_t,
        w,
        14.0,
        density=@urdf.Density::petg(),
        color=matte_white(),
        x_mm=bh_x + bh_t / 2.0,
        z_mm=19.0,
      ),
    )
    .add_body(
      @cad.BodyPart::box_mm(
        "bearing_bulkhead_bot",
        bh_t,
        w,
        10.0,
        density=@urdf.Density::petg(),
        color=matte_white(),
        x_mm=bh_x + bh_t / 2.0,
        z_mm=-17.0,
      ),
    )
    .add_body(
      @cad.BodyPart::tube_mm(
        "bearing_boss_ring",
        24.0,
        16.2,
        bh_t,
        density=@urdf.Density::petg(),
        color=matte_white(),
        x_mm=bh_x + bh_t / 2.0,
        ry_deg=90.0,
      ),
    )
    // Idler arm pivot boss on the front bulkhead face (flush to X = bh_x + bh_t + 2.0)
    .add_body(
      @cad.BodyPart::cylinder_mm(
        "idler_pivot_boss",
        7.5,
        2.0,
        density=@urdf.Density::petg(),
        color=matte_white(),
        x_mm=bh_x + bh_t + 1.0,
        y_mm=17.5,
        z_mm=-15.5,
        ry_deg=90.0,
      ),
    )

  // Four corner M3 heat-set insert bosses for the snap-on cover
  let corner_y = half_w - 4.5
  let corners = [
    ("tl", corner_y, 23.0),
    ("tr", -corner_y, 23.0),
    ("bl", corner_y, -78.0),
    ("br", -corner_y, -78.0),
  ]
  for c in corners {
    let (tag, cy, cz) = c
    comp = comp.add_body(
      @cad.BodyPart::tube_mm(
        "cover_insert_\{tag}",
        4.6,
        3.0,
        4.0,
        density=@urdf.Density::brass(),
        color=brass_insert(),
        x_mm=bh_x + bh_t - 2.0,
        y_mm=cy,
        z_mm=cz,
        ry_deg=90.0,
      ).with_part(
        purchased_part(
          "INSERT-M3x4", "M3 x 4 mm brass heat-set threaded insert for cover screws",
          "Brass", 0.06,
        ),
      ),
    )
  }

  // Named mates on exact contact planes
  comp
  .add_mate_mm_deg("motor_mount", x=wall, y=0.0, z=0.0, axis=(1.0, 0.0, 0.0))
  .add_mate_mm_deg(
    "gearbox_mount",
    x=wall + p.motor_length_mm() + 1.0,
    y=0.0,
    z=0.0,
    axis=(1.0, 0.0, 0.0),
  )
  .add_mate_mm_deg(
    "bearing_seat",
    x=bh_x + bh_t / 2.0,
    y=0.0,
    z=0.0,
    axis=(1.0, 0.0, 0.0),
  )
  .add_mate_mm_deg(
    "capstan_axis",
    x=p.capstan_center_x_mm(),
    y=0.0,
    z=0.0,
    axis=(1.0, 0.0, 0.0),
  )
  .add_mate_mm_deg(
    "idler_pivot",
    x=p.capstan_center_x_mm(),
    y=17.5,
    z=-15.5,
    axis=(1.0, 0.0, 0.0),
  )
  .add_mate_mm_deg(
    "battery_bay",
    x=wall + 7.5,
    y=0.0,
    z=-52.5,
    axis=(1.0, 0.0, 0.0),
  )
  .add_mate_mm_deg(
    "electronics_bay",
    x=wall + 17.5,
    y=0.0,
    z=-52.5,
    axis=(1.0, 0.0, 0.0),
  )
  .add_mate_mm_deg(
    "cover_mount",
    x=p.pod_depth_mm(),
    y=0.0,
    z=0.0,
    axis=(1.0, 0.0, 0.0),
  )
  .add_mate_mm_deg("blinds_context", x=0.0, y=0.0, z=0.0, axis=(1.0, 0.0, 0.0))
  .add_fit(
    @cad.Fit::new(
      "688_bearing_bore",
      @cad.FitClass::Transition,
      nominal_mm=16.0,
      min_mm=15.95,
      max_mm=16.15,
    ),
  )
  .add_fastener(
    @cad.Fastener::new(
      "cover_screws",
      @cad.FastenerKind::Screw,
      thread="M3",
      length_mm=8.0,
      engagement_mm=4.0,
      quantity=4,
      torque_nm=0.4,
      references=["jamb_chassis", "front_cover"],
    ).with_part(
      purchased_part(
        "ISO4762-M3x8", "ISO 4762 M3 x 8 mm socket-head cap screw for front cover",
        "Stainless Steel 304", 0.05,
      ),
    ),
  )
}

///|
/// Builds the selected brushless motor sub-assembly (`micro3ph`, `a2212`, or
/// `5010`) with its local origin at the rear mounting face (`X = 0`, shaft
/// pointing along `+X`).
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
/// Builds the compact, highly backdrivable 4:1 single-stage planetary gearset
/// (`m = 0.8 mm`, `12T sun`, `3 × 12T planets`, `36T ring`, `6.5 mm` face width)
/// used with `micro3ph` and `a2212`. Origin is at the motor-facing rear face
/// (`X = 0`), extending to `X = 8.5 mm`.
fn build_planetary_stage(p : BlindsParams) -> @cad.Component {
  let gear_w = 6.5
  let orbit_r = 9.6 // m * (Zs + Zp) / 2 = 0.8 * (12 + 12) / 2
  let mut stage = @cad.Component::new(
      "planetary_stage_4to1",
      description="Backdrivable 4:1 single-stage planetary reduction (m=0.8, 12/12/36T, PETG/Nylon)",
    )
    .with_part(
      printed_part(
        "HB-PLANETARY-4TO1", "4:1 backdrivable planetary gearset (sun 12T, 3x planet 12T, ring 36T, carrier; PETG)",
        "PETG", 0.55,
      ),
    )
    .with_param("ratio", "4.0")
    .with_param("module_mm", "0.8")
    .with_param("teeth", "12/12/36")
    // Fixed outer ring housing (Ø35 OD, Ø29.4 inner root, 6.5 mm wide)
    .add_body(
      @cad.BodyPart::tube_mm(
        "ring_gear_36t",
        35.0,
        29.4,
        gear_w,
        density=@urdf.Density::petg(),
        color=soft_grey(),
        x_mm=gear_w / 2.0,
        ry_deg=90.0,
      ),
    )
    // Sun pinion (12T, pitch Ø9.6 mm)
    .add_body(
      @cad.BodyPart::tube_mm(
        "sun_gear_12t",
        10.8,
        3.2,
        gear_w,
        density=@urdf.Density::petg(),
        color=dark_silicone(),
        x_mm=gear_w / 2.0,
        ry_deg=90.0,
      ),
    )
    // Output carrier plate driving the Ø8 mm capstan shaft
    .add_body(
      @cad.BodyPart::cylinder_mm(
        "planet_carrier",
        24.0,
        2.0,
        density=@urdf.Density::petg(),
        color=soft_grey(),
        x_mm=gear_w + 1.0,
        ry_deg=90.0,
      ),
    )

  for i in 0..<3 {
    let ang = i.to_double() * (2.0 * @math.PI / 3.0)
    let py = orbit_r * @math.cos(ang)
    let pz = orbit_r * @math.sin(ang)
    stage = stage
      .add_body(
        @cad.BodyPart::tube_mm(
          "planet_gear_\{i}",
          10.8,
          3.1,
          gear_w - 0.6,
          density=@urdf.Density::petg(),
          color=matte_white(),
          x_mm=gear_w / 2.0,
          y_mm=py,
          z_mm=pz,
          ry_deg=90.0,
        ),
      )
      .add_body(
        @cad.BodyPart::cylinder_mm(
          "planet_pin_\{i}",
          3.0,
          gear_w + 1.5,
          density=@urdf.Density::steel(),
          color=steel_grey(),
          x_mm=gear_w / 2.0 + 0.5,
          y_mm=py,
          z_mm=pz,
          ry_deg=90.0,
        ),
      )
  }

  let _ = p
  stage.add_mate_mm_deg("mount", x=0.0, y=0.0, z=0.0, axis=(1.0, 0.0, 0.0))
}

///|
/// Builds the silicone-grooved output capstan drum (`HB-CAPSTAN-24`) with
/// twin retaining flanges, silicone grip band, Ø8 mm bearing journal, and
/// front-mounted Ø6x2.5 mm diametric sense magnet for the AS5600 encoder.
fn build_capstan_drum(p : BlindsParams) -> @cad.Component {
  let d_pitch = p.capstan_pitch_diam_mm
  let d_flange = d_pitch + 4.5
  let w = p.capstan_width_mm
  let flange_t = 2.0
  let groove_w = w - 2.0 * flange_t

  @cad.Component::new(
    "capstan_drum",
    description="Silicone-lined Ø24 mm capstan drum with retaining flanges and AS5600 diametric sense magnet",
  )
  .with_part(
    printed_part(
      "HB-CAPSTAN-24", "Ø24 mm pitch capstan drum with twin flanges and Ø6 mm magnet pocket (PETG)",
      "PETG (Matte White)", 0.35,
    ),
  )
  .with_param("pitch_diam_mm", "\{d_pitch}")
  .with_param("width_mm", "\{w}")
  // Ø8 mm bearing journal neck extending rearward into the 688-2RS bearing
  .add_body(
    @cad.BodyPart::cylinder_mm(
      "capstan_shaft_neck",
      8.0,
      6.0,
      density=@urdf.Density::petg(),
      color=soft_grey(),
      x_mm=-(w / 2.0 + 3.0),
      ry_deg=90.0,
    ),
  )
  // Rear retaining flange
  .add_body(
    @cad.BodyPart::cylinder_mm(
      "capstan_flange_rear",
      d_flange,
      flange_t,
      density=@urdf.Density::petg(),
      color=matte_white(),
      x_mm=-(w / 2.0 - flange_t / 2.0),
      ry_deg=90.0,
    ),
  )
  // Inner PETG core beneath silicone grip sleeve
  .add_body(
    @cad.BodyPart::cylinder_mm(
      "capstan_core",
      d_pitch - 3.0,
      groove_w,
      density=@urdf.Density::petg(),
      color=matte_white(),
      x_mm=0.0,
      ry_deg=90.0,
    ),
  )
  // High-friction silicone / TPU grip sleeve (zero-slip cord engagement)
  .add_body(
    @cad.BodyPart::tube_mm(
      "capstan_silicone_sleeve",
      d_pitch,
      d_pitch - 3.0,
      groove_w - 0.4,
      density=@urdf.Density::tpu(),
      color=dark_silicone(),
      x_mm=0.0,
      ry_deg=90.0,
    ).with_part(
      purchased_part(
        "ORING-SIL-20x2.5", "Silicone grip band / O-ring sleeve (Ø20 ID x 2.5 mm CS, Shore 50A) for capstan groove",
        "Silicone Rubber", 0.25,
      ),
    ),
  )
  // Front retaining flange
  .add_body(
    @cad.BodyPart::cylinder_mm(
      "capstan_flange_front",
      d_flange,
      flange_t,
      density=@urdf.Density::petg(),
      color=matte_white(),
      x_mm=w / 2.0 - flange_t / 2.0,
      ry_deg=90.0,
    ),
  )
  // Ø6 x 2.5 mm diametric sense magnet centered on the front face
  .add_body(
    @cad.BodyPart::cylinder_mm(
      "capstan_sense_magnet",
      6.0,
      2.5,
      density=@urdf.Density::steel(),
      color=alu_silver(),
      x_mm=w / 2.0 + 1.25,
      ry_deg=90.0,
    ).with_part(
      purchased_part(
        "MAG-6x2.5-DIA", "Ø6 x 2.5 mm diametric magnetized neodymium disc magnet for AS5600 encoder",
        "NdFeB (Ni-plated)", 0.45,
      ),
    ),
  )
  .add_mate_mm_deg("axis", x=0.0, y=0.0, z=0.0, axis=(1.0, 0.0, 0.0))
}

///|
/// Builds the compliant spring-loaded idler arm (`HB-IDLER-ARM`) carrying a
/// 623-2RS miniature ball bearing roller that maintains cord wrap contact on
/// the capstan while rolling freely during manual cord pulls.
///
/// Local origin is at the pivot pin `(Y = +15.0, Z = -14.5)` in chassis frame.
fn build_idler_arm() -> @cad.Component {
  // Pivot at world (Y = +17.5, Z = -15.5); roller at local (dy = +0.7, dz = +13.5)
  // -> world (Y = +18.2, Z = -2.0), distance from capstan (0,0) = 18.31 mm
  // (capstan R=12.0 + 623-2RS R=5.0 + 1.31 mm cord pinch clearance).
  let arm_dy = 0.7
  let arm_dz = 13.5
  let arm_len = (arm_dy * arm_dy + arm_dz * arm_dz).sqrt()
  let arm_ang_deg = -@math.atan2(arm_dy, arm_dz) * 180.0 / @math.PI

  @cad.Component::new(
    "idler_arm",
    description="Compliant idler arm with 623-2RS miniature ball-bearing roller for zero-drag manual cord pulls",
  )
  .with_part(
    printed_part(
      "HB-IDLER-ARM", "Spring-loaded idler roller arm (white PETG)", "PETG (Matte White)",
      0.20,
    ),
  )
  // Pivot hub
  .add_body(
    @cad.BodyPart::tube_mm(
      "idler_pivot_hub",
      7.2,
      3.2,
      5.0,
      density=@urdf.Density::petg(),
      color=matte_white(),
      x_mm=0.0,
      ry_deg=90.0,
    ),
  )
  // Arm beam connecting pivot to roller pin
  .add_body(
    @cad.BodyPart::box_mm(
      "idler_beam",
      4.0,
      5.0,
      arm_len,
      density=@urdf.Density::petg(),
      color=matte_white(),
      x_mm=-3.0,
      y_mm=arm_dy / 2.0,
      z_mm=arm_dz / 2.0,
      rx_deg=arm_ang_deg,
    ),
  )
  // M3 roller axle pin
  .add_body(
    @cad.BodyPart::cylinder_mm(
      "idler_roller_pin",
      3.0,
      7.0,
      density=@urdf.Density::steel(),
      color=steel_grey(),
      x_mm=0.0,
      y_mm=arm_dy,
      z_mm=arm_dz,
      ry_deg=90.0,
    ),
  )
  // 623-2RS miniature ball bearing roller (3x10x4 mm)
  .add_body(
    @cad.BodyPart::tube_mm(
      "bearing_623_2rs",
      10.0,
      3.0,
      4.0,
      density=@urdf.Density::steel(),
      color=alu_silver(),
      x_mm=0.0,
      y_mm=arm_dy,
      z_mm=arm_dz,
      ry_deg=90.0,
    ).with_part(
      purchased_part(
        "BEARING-623-2RS", "623-2RS miniature deep-groove ball bearing (3x10x4 mm) for freewheeling cord idler",
        "Chrome Steel", 0.65,
      ),
    ),
  )
  .add_mate_mm_deg("pivot", x=0.0, y=0.0, z=0.0, axis=(1.0, 0.0, 0.0))
}

///|
/// Builds the 2S 14500 Li-Ion battery pack (7.4 V nominal, 900 mAh — over
/// 12 months of operation per charge at 2 blind cycles/day).
fn build_battery_pack() -> @cad.Component {
  @cad.Component::new(
    "battery_2s_14500",
    description="2S 14500 Li-Ion battery pack (7.4V 900mAh) for >12 months runtime between charges",
  )
  .with_part(
    purchased_part(
      "BAT-2S-14500", "2x 14500 Li-Ion cells (3.7V 900mAh each, 7.4V 2S pack, Ø14.5x50 mm)",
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
      y_mm=-7.8,
    ),
  )
  .add_body(
    @cad.BodyPart::cylinder_mm(
      "cell_14500_b",
      14.5,
      50.0,
      density=@urdf.Density::lipo_battery(),
      color=cell_blue(),
      y_mm=7.8,
    ),
  )
  .add_port(
    @cad.Port::new("vbat", @cad.PortKind::Power, spec="7.4V nom (6.0-8.4V), 2S"),
  )
  .add_mate_mm_deg("mount", x=0.0, y=0.0, z=0.0, axis=(1.0, 0.0, 0.0))
}

///|
/// Builds the lower electronics stack: ESP32-C3 SuperMini, DRV8313 / SimpleFOC
/// Mini 3-phase BLDC driver, and bottom USB-C 2S BMS/charger board.
fn build_electronics_stack() -> @cad.Component {
  let esp32_meta = purchased_part(
    "MCU-ESP32-C3-MINI", "ESP32-C3 SuperMini Wi-Fi/BLE/ESP-NOW MCU (~45 uA deep sleep, 22.5x18 mm)",
    "FR4/Silicon", 2.80,
  )
  let drv_meta = purchased_part(
    "DRV-SIMPLEFOC-MINI", "SimpleFOC Mini (DRV8313) 3-phase BLDC driver with Hi-Z nSLEEP pin (26x21 mm)",
    "FR4/Silicon", 4.50,
  )
  let bms_meta = purchased_part(
    "BMS-2S-USBC", "2S 8.4V USB-C Li-Ion boost charger & protection BMS breakout (18x12 mm)",
    "FR4/Silicon", 1.50,
  )
  @cad.Component::new(
    "electronics_stack",
    description="ESP32-C3 SuperMini + SimpleFOC Mini (DRV8313) 3-phase BLDC driver + USB-C 2S charger/BMS",
  )
  .with_pcb(
    @cad.PcbSpec::new(
      model="ESP32-C3 SuperMini + SimpleFOC Mini + 2S USB-C BMS",
      length_mm=56.0,
      width_mm=38.0,
      thickness_mm=1.6,
      mounting_holes=4,
      mounting_hole_diam_mm=2.2,
      max_component_height_mm=5.0,
      connectors=["USB-C", "JST-PH-2S", "BLDC-3PH", "I2C-AS5600"],
    ),
  )
  // ESP32-C3 SuperMini (22.5 x 18 x 1.6 mm PCB + RF shield)
  .add_body(
    @cad.BodyPart::box_mm(
      "esp32_c3_pcb",
      1.6,
      18.0,
      22.5,
      density=@urdf.Density::fr4_pcb(),
      color=pcb_dark_blue(),
      x_mm=1.0,
      y_mm=-9.5,
      z_mm=10.0,
    ).with_part(esp32_meta),
  )
  .add_body(
    @cad.BodyPart::box_mm(
      "esp32_c3_shield",
      2.2,
      12.0,
      12.0,
      density=@urdf.Density::aluminum_6061(),
      color=alu_silver(),
      x_mm=2.9,
      y_mm=-9.5,
      z_mm=12.0,
    ).with_part(esp32_meta),
  )
  // SimpleFOC Mini (DRV8313) 3-phase brushless driver (26 x 21 x 1.6 mm)
  .add_body(
    @cad.BodyPart::box_mm(
      "drv8313_pcb",
      1.6,
      21.0,
      26.0,
      density=@urdf.Density::fr4_pcb(),
      color=pcb_green(),
      x_mm=1.0,
      y_mm=10.5,
      z_mm=10.0,
    ).with_part(drv_meta),
  )
  .add_body(
    @cad.BodyPart::box_mm(
      "drv8313_ic",
      1.5,
      6.0,
      6.0,
      density=@urdf.Density::abs(),
      color=motor_black(),
      x_mm=2.55,
      y_mm=10.5,
      z_mm=10.0,
    ).with_part(drv_meta),
  )
  // Bottom 2S USB-C BMS / boost charger board (18 x 12 x 1.6 mm, clears bay floor)
  .add_body(
    @cad.BodyPart::box_mm(
      "bms_2s_usbc_pcb",
      1.6,
      18.0,
      12.0,
      density=@urdf.Density::fr4_pcb(),
      color=pcb_green(),
      x_mm=1.0,
      y_mm=0.0,
      z_mm=-20.0,
    ).with_part(bms_meta),
  )
  .add_body(
    @cad.BodyPart::box_mm(
      "usbc_receptacle",
      3.2,
      9.0,
      6.0,
      density=@urdf.Density::steel(),
      color=alu_silver(),
      x_mm=2.6,
      y_mm=0.0,
      z_mm=-24.5,
    ).with_part(bms_meta),
  )
  .add_port(
    @cad.Port::new("vbat_in", @cad.PortKind::Power, spec="7.4V 2S battery in"),
  )
  .add_port(
    @cad.Port::new("motor_out", @cad.PortKind::Power, spec="3-phase U/V/W out"),
  )
  .add_port(
    @cad.Port::new("i2c_enc", @cad.PortKind::Bus, spec="I2C 3.3V to AS5600"),
  )
  .add_mate_mm_deg("mount", x=0.0, y=0.0, z=0.0, axis=(1.0, 0.0, 0.0))
}

///|
/// Builds the matte-white snap-on front cover shell (`HB-COVER-01`) with its
/// internal AS5600 magnetic encoder PCB aligned directly over the capstan
/// sense magnet across a 1.5 mm air gap.
///
/// Local origin sits at the outer front face (`X = 0` in cover frame, extending
/// slightly inward in `-X`).
fn build_front_cover(p : BlindsParams) -> @cad.Component {
  let w = p.pod_width_mm()
  let half_w = w / 2.0
  let z_top = 28.0
  let z_bot = -84.0
  let h_total = z_top - z_bot
  let z_mid = (z_top + z_bot) / 2.0
  let cover_t = 2.4
  // Side shroud walls reach cleanly back to meet the chassis front face at X = bh_x + 5.0
  let skirt_d = p.pod_depth_mm() - (p.bulkhead_x_mm() + 5.0) - cover_t
  let wall = 2.4

  @cad.Component::new(
    "front_cover",
    description="Matte white snap-on cover shell with integrated AS5600 magnetic encoder boss and open cord-entry slot",
  )
  .with_part(
    printed_part(
      "HB-COVER-01", "Matte white front cover shell with AS5600 mount (PLA/PETG)",
      "PETG (Matte White)", 0.85,
    ).with_print_bed_orient(@cad.PrintBedOrient::RotateDeg(0.0, -90.0, 0.0)),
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
  // Smooth matte-white faceplate
  .add_body(
    @cad.BodyPart::box_mm(
      "cover_faceplate",
      cover_t,
      w,
      h_total,
      density=@urdf.Density::petg(),
      color=matte_white(),
      x_mm=-cover_t / 2.0,
      z_mm=z_mid,
    ),
  )
  // Upper & lower shroud walls closing cleanly onto the chassis
  .add_body(
    @cad.BodyPart::box_mm(
      "cover_skirt_top",
      skirt_d,
      w,
      wall,
      density=@urdf.Density::petg(),
      color=matte_white(),
      x_mm=-(cover_t + skirt_d / 2.0),
      z_mm=z_top - wall / 2.0,
    ),
  )
  .add_body(
    @cad.BodyPart::box_mm(
      "cover_skirt_bot",
      skirt_d,
      w,
      wall,
      density=@urdf.Density::petg(),
      color=matte_white(),
      x_mm=-(cover_t + skirt_d / 2.0),
      z_mm=z_bot + wall / 2.0,
    ),
  )
  // Window-side (-Y) full shroud wall + room-side (+Y) lower wall (leaving open cord-entry slot at capstan)
  .add_body(
    @cad.BodyPart::box_mm(
      "cover_wall_back",
      skirt_d,
      wall,
      h_total - 2.0 * wall,
      density=@urdf.Density::petg(),
      color=matte_white(),
      x_mm=-(cover_t + skirt_d / 2.0),
      y_mm=-(half_w - wall / 2.0),
      z_mm=z_mid,
    ),
  )
  .add_body(
    @cad.BodyPart::box_mm(
      "cover_wall_front_lower",
      skirt_d,
      wall,
      58.0,
      density=@urdf.Density::petg(),
      color=matte_white(),
      x_mm=-(cover_t + skirt_d / 2.0),
      y_mm=half_w - wall / 2.0,
      z_mm=-52.5,
    ),
  )
  // AS5600 magnetic encoder PCB mounted on inner face aligned with (Y=0, Z=0)
  .add_body(
    @cad.BodyPart::box_mm(
      "as5600_encoder_pcb",
      1.6,
      16.0,
      16.0,
      density=@urdf.Density::fr4_pcb(),
      color=pcb_purple(),
      x_mm=-(cover_t + 0.8),
      y_mm=0.0,
      z_mm=0.0,
    ).with_part(
      purchased_part(
        "ENC-AS5600", "AS5600 12-bit magnetic rotary encoder breakout (16x16 mm, I2C)",
        "FR4/Silicon", 1.80,
      ),
    ),
  )
  .add_port(@cad.Port::new("i2c", @cad.PortKind::Bus, spec="I2C 3.3V"))
  .add_mate_mm_deg("mount", x=0.0, y=0.0, z=0.0, axis=(1.0, 0.0, 0.0))
}

///|
/// Builds an optional visual reference context of the 2-inch faux-wood blind
/// headrail, decorative crown valance, slats, and dual tilt cords with tassels
/// (`bom_external=true` so it never affects the BOM or printable parts).
fn build_blinds_context(p : BlindsParams) -> @cad.Component {
  let cap_x = p.capstan_center_x_mm()
  let r_cap = p.capstan_pitch_diam_mm / 2.0
  let mut ctx = @cad.Component::new(
      "blinds_reference_context",
      description="Reference 2-inch faux-wood Venetian blind headrail, crown valance, slats, and dual tilt cords",
    )
    // Open-top steel U-channel headrail above the pod (Z = +37..+75 mm)
    .add_body(
      @cad.BodyPart::box_mm(
        "ref_headrail_bottom",
        180.0,
        51.0,
        2.0,
        density=@urdf.Density::steel(),
        color=soft_grey(),
        x_mm=90.0,
        z_mm=38.0,
      ),
    )
    .add_body(
      @cad.BodyPart::box_mm(
        "ref_headrail_back",
        180.0,
        2.0,
        36.0,
        density=@urdf.Density::steel(),
        color=soft_grey(),
        x_mm=90.0,
        y_mm=-24.5,
        z_mm=56.0,
      ),
    )
    // Decorative white crown valance clipped to the front (+Y) of the headrail
    .add_body(
      @cad.BodyPart::box_mm(
        "ref_crown_valance",
        192.0,
        5.0,
        66.0,
        density=@urdf.Density::abs(),
        color=matte_white(),
        x_mm=90.0,
        y_mm=28.0,
        z_mm=48.0,
      ),
    )
    // Left tilt cord descending from headrail around the capstan front to lower tassel
    .add_body(
      @cad.BodyPart::cylinder_mm(
        "ref_tilt_cord_front",
        p.cord_diam_mm,
        220.0,
        density=@urdf.Density::pla(),
        color=matte_white(),
        x_mm=cap_x,
        y_mm=r_cap + 0.9,
        z_mm=-72.0,
      ),
    )
    // Right tilt cord descending on the opposite side of the capstan to upper tassel
    .add_body(
      @cad.BodyPart::cylinder_mm(
        "ref_tilt_cord_back",
        p.cord_diam_mm,
        150.0,
        density=@urdf.Density::pla(),
        color=matte_white(),
        x_mm=cap_x,
        y_mm=-(r_cap + 0.9),
        z_mm=-37.0,
      ),
    )
    // Two white plastic bell tassels (offset vertically like blinds-1of3.jpg)
    .add_body(
      @cad.BodyPart::cylinder_mm(
        "ref_tassel_lower",
        9.0,
        18.0,
        density=@urdf.Density::abs(),
        color=matte_white(),
        x_mm=cap_x,
        y_mm=r_cap + 0.9,
        z_mm=-188.0,
      ),
    )
    .add_body(
      @cad.BodyPart::cylinder_mm(
        "ref_tassel_upper",
        9.0,
        18.0,
        density=@urdf.Density::abs(),
        color=matte_white(),
        x_mm=cap_x,
        y_mm=-(r_cap + 0.9),
        z_mm=-118.0,
      ),
    )

  // Six 2-inch faux-wood slats to the right of the pod (X = pod_depth + 8..180)
  let slat_start_x = p.pod_depth_mm() + 8.0
  let slat_len = 180.0 - slat_start_x
  for i in 0..<6 {
    let sz = 12.0 - i.to_double() * 38.0
    ctx = ctx.add_body(
      @cad.BodyPart::box_mm(
        "ref_slat_\{i}",
        slat_len,
        50.8,
        3.0,
        density=@urdf.Density::abs(),
        color=matte_white(),
        x_mm=slat_start_x + slat_len / 2.0,
        z_mm=sz,
        rx_deg=25.0,
      ),
    )
  }

  ctx.add_mate_mm_deg("mount", x=0.0, y=0.0, z=0.0, axis=(1.0, 0.0, 0.0))
}

///|
/// Builds the complete `13-home-blinds` automated blind tilter assembly.
///
/// Keep this function free of CLI concerns so other packages or tests can
/// import and inspect the `Component` directly.
pub fn build_home_blinds(
  params~ : BlindsParams = BlindsParams::new(),
) -> @cad.Component {
  let chassis = build_jamb_chassis(params)
  let motor = build_motor(params)
  let capstan = build_capstan_drum(params)
  let idler = build_idler_arm()
  let battery = build_battery_pack()
  let electronics = build_electronics_stack()
  let cover = build_front_cover(params)

  let bearing_688 = @cad.Component::new(
      "bearing_688_2rs",
      description="688-2RS thin-section ball bearing (8x16x5 mm) supporting the capstan shaft",
    )
    .with_part(
      purchased_part(
        "BEARING-688-2RS", "688-2RS shielded thin-section ball bearing (8x16x5 mm) for low-drag capstan freewheeling",
        "Chrome Steel", 0.85,
      ),
    )
    .add_body(
      @cad.BodyPart::tube_mm(
        "bearing_688_body",
        16.0,
        8.0,
        5.0,
        density=@urdf.Density::steel(),
        color=alu_silver(),
        ry_deg=90.0,
      ),
    )
    .add_mate_mm_deg("center", x=0.0, y=0.0, z=0.0, axis=(1.0, 0.0, 0.0))

  let travel_rad = params.capstan_travel_rad()
  let capstan_effort_nm = params.peak_cord_force_n() *
    (params.capstan_pitch_diam_mm / 2000.0)
  let motor_comp_name = match params.motor {
    Micro3Ph => "motor_micro3ph"
    A2212 => "motor_a2212"
    Bldc5010 => "motor_5010"
  }

  let mut root = chassis
    .with_robot_name("home_blinds_tilter")
    .attach(
      "motor_mount_joint",
      parent_mate="motor_mount",
      motor,
      child_mate="mount",
      spec=@cad.JointSpec::fixed(),
      explode=Some(@cad.ExplodeSpec::offset_mm(dx=-18.0, dy=0.0, dz=0.0)),
    )

  if params.uses_gearbox() {
    let stage = build_planetary_stage(params)
    root = root.attach(
      "planetary_stage_joint",
      parent_mate="gearbox_mount",
      stage,
      child_mate="mount",
      spec=@cad.JointSpec::fixed(),
      explode=Some(@cad.ExplodeSpec::offset_mm(dx=14.0, dy=0.0, dz=0.0)),
    )
  }

  root = root
    .attach(
      "bearing_688_joint",
      parent_mate="bearing_seat",
      bearing_688,
      child_mate="center",
      spec=@cad.JointSpec::fixed(),
      explode=Some(@cad.ExplodeSpec::offset_mm(dx=22.0, dy=0.0, dz=0.0)),
    )
    .attach(
      "capstan_joint",
      parent_mate="capstan_axis",
      capstan,
      child_mate="axis",
      spec=@cad.JointSpec::revolute(
        @urdf.JointLimit::new(
          lower=Some(-travel_rad / 2.0),
          upper=Some(travel_rad / 2.0),
          effort=capstan_effort_nm,
          velocity=8.0,
        ),
        dynamics=Some(@urdf.JointDynamics::new(damping=0.002, friction=0.005)),
        transmission_reduction=Some(params.gear_ratio()),
      ),
      explode=Some(@cad.ExplodeSpec::offset_mm(dx=34.0, dy=0.0, dz=0.0)),
    )
    .attach(
      "idler_pivot_joint",
      parent_mate="idler_pivot",
      idler,
      child_mate="pivot",
      spec=@cad.JointSpec::fixed(),
      explode=Some(@cad.ExplodeSpec::offset_mm(dx=34.0, dy=12.0, dz=-8.0)),
    )
    .attach(
      "battery_mount_joint",
      parent_mate="battery_bay",
      battery,
      child_mate="mount",
      spec=@cad.JointSpec::fixed(),
      explode=Some(@cad.ExplodeSpec::offset_mm(dx=16.0, dy=0.0, dz=-12.0)),
    )
    .attach(
      "electronics_mount_joint",
      parent_mate="electronics_bay",
      electronics,
      child_mate="mount",
      spec=@cad.JointSpec::fixed(),
      explode=Some(@cad.ExplodeSpec::offset_mm(dx=30.0, dy=0.0, dz=-12.0)),
    )
    .attach(
      "cover_mount_joint",
      parent_mate="cover_mount",
      cover,
      child_mate="mount",
      spec=@cad.JointSpec::fixed(),
      explode=Some(@cad.ExplodeSpec::offset_mm(dx=52.0, dy=0.0, dz=0.0)),
    )
    .add_wire_run(
      @cad.WireRun::new(
        "vbat_power",
        from_component="battery_2s_14500",
        from_port="vbat",
        to_component="electronics_stack",
        to_port="vbat_in",
        gauge_awg=22,
        length_mm=40.0,
      ),
    )
    .add_wire_run(
      @cad.WireRun::new(
        "bldc_3phase",
        from_component="electronics_stack",
        from_port="motor_out",
        to_component=motor_comp_name,
        to_port="phases",
        gauge_awg=24,
        length_mm=65.0,
      ),
    )
    .add_wire_run(
      @cad.WireRun::new(
        "as5600_i2c",
        from_component="electronics_stack",
        from_port="i2c_enc",
        to_component="front_cover",
        to_port="i2c",
        gauge_awg=28,
        length_mm=70.0,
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
      bom_external=true,
    )
  }

  root
}

///|
/// Runs the `13-home-blinds` CLI.
pub async fn run_cli() -> Unit {
  let base_spec = {
    "motor": @cli.opt_string(
      help="Motor preset: micro3ph (CrocSee generator, default), a2212 (1000KV), or 5010 (360KV direct-drive)",
    ),
    "capstanDiam": @cli.opt_double(
      24.0,
      help="Capstan pitch diameter in mm (default 24)",
      min=14.0,
      max=40.0,
    ),
    "cordTravel": @cli.opt_double(
      220.0,
      help="Total tilt-cord linear travel in mm (default 220)",
      min=60.0,
      max=400.0,
    ),
    "showBlinds": @cli.flag(
      help="Include reference 2-inch blind headrail, crown valance, slats, and tilt cords",
    ),
  }
  let spec = @common.with_output_args(base_spec)
  guard @cli.parse(
      spec,
      prog="13-home-blinds",
      description="Lightweight, battery-powered ESP32 automated Venetian blind tilter with zero-drag manual override.",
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
}
