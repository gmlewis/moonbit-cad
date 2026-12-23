///|
/// Actuator & Gearbox Studio — native GPU-rendered interactive designer for
/// `gmlewis/cad/components::motorized_gearbox` with ISO 10303-21 STEP,
/// OrcaSlicer-ready 3MF, and standalone MoonBit export. Supports all 6 gearbox
/// topologies (Planetary, Stepped Planetary, Wolfrom 3K, Cycloidal, Cup
/// Harmonic, Flat Harmonic), all 6 BLDC motor presets (five low-KV outrunners
/// plus the measured A12 8318 100KV outrunner), and the 8 common NEMA stepper
/// presets (NEMA8 through NEMA42).

///|
const ANIM_TIMER_ID : Int64 = 101L

///|
/// Repeated 5 Hz layout tick. It repaints while the animation is paused so the
/// canvas picks up new window bounds after a resize.
const LAYOUT_TIMER_ID : Int64 = 208L

///|
const CANVAS_BOX_ID : String = "actuator-canvas-box"

///|
/// Window-coordinate bounds of the sidebar's unconstrained content column.
/// The capture pipeline measures this node to size the window to the full UI.
const SIDEBAR_CONTENT_ID : String = "actuator-sidebar-content"

///|
/// Window-coordinate bounds of the status row at the bottom of the main pane.
/// The capture pipeline checks it alongside the sidebar to avoid clipping the
/// main pane when its layout changes.
const STATUS_ROW_ID : String = "actuator-status-row"

///|
const MAIN_PANE_ID : String = "actuator-main-pane"

///|
const LEGEND_ROW_ID : String = "actuator-legend-row"

///|
const TRANSPORT_ROW_ID : String = "actuator-transport-row"

///|
const MAIN_PANE_PADDING : Int32 = 16

///|
const MAIN_PANE_GAP : Int32 = 10

///|
const SIDEBAR_WIDTH : Int32 = 400

///|
const SIDEBAR_PADDING : Int32 = 15

///|
/// Default Studio window size. Wide enough for the full NEMA preset row and
/// tall enough for the complete sidebar, including the export buttons, with
/// no extra vertical padding between the canvas and its controls.
const DEFAULT_WINDOW_WIDTH : Int32 = 1120

///|
const DEFAULT_WINDOW_HEIGHT : Int32 = 980

///|
const SAVE_STEP_ID : Int64 = 202L

///|
const SAVE_3MF_ID : Int64 = 209L

///|
const SAVE_EXPLODED_ID : Int64 = 203L

///|
const SAVE_GEARBOX_ID : Int64 = 205L

///|
const SAVE_MBT_ID : Int64 = 204L

///|
const SAVE_CARTRIDGE_ID : Int64 = 206L

///|
priv struct ActuatorState {
  mut motor_preset : String
  mut kind : @components.GearboxStageKind
  mut num_stages : Int32
  /// Herringbone elbows for the planetary, stepped planetary, and Wolfrom
  /// stages; `0` builds straight gears.
  mut num_elbows : Int32
  // Planetary params
  mut plan_module_mm : Double
  mut plan_sun_teeth : Int32
  mut plan_planet_teeth : Int32
  mut plan_planet_count : Int32
  mut plan_gear_len_mm : Double
  // Stepped planetary params
  mut step_module_mm : Double
  mut step_sun_teeth : Int32
  mut step_p1_teeth : Int32
  mut step_p2_teeth : Int32
  mut step_planet_count : Int32
  // Wolfrom 3K params
  mut wolf_module_mm : Double
  mut wolf_sun_teeth : Int32
  mut wolf_planet_teeth : Int32
  mut wolf_ring_diff : Int32
  mut wolf_planet_count : Int32
  // Cycloidal params
  mut cyc_lobes : Int32
  mut cyc_pin_circle_mm : Double
  mut cyc_ring_pin_mm : Double
  mut cyc_ecc_mm : Double
  mut cyc_disks : Int32
  // Cup Harmonic params
  mut harm_module_mm : Double
  mut harm_flex_teeth : Int32
  mut harm_tooth_diff : Int32
  mut harm_gear_len_mm : Double
  mut harm_wall_mm : Double
  // Flat Harmonic params
  mut fharm_module_mm : Double
  mut fharm_flex_teeth : Int32
  mut fharm_tooth_diff : Int32
  mut fharm_ring_len_mm : Double
  mut fharm_wall_mm : Double
  // Actuator options
  mut output_hub : Bool
  mut heat_set_inserts : Bool
  mut moteus_shroud : Bool
  // Goal ratio search
  mut goal_text : String
  mut recommendations : Array[@components.StageRecommendation]
  // Playback & UI state
  mut playing : Bool
  mut speed_mult : Double
  mut input_angle_rad : Double
  mut status : String
  mut repo_dir : String
  /// Last directory used for a successful file export dialog.
  mut export_dir : String
  /// In-flight background export, `None` when idle.
  mut export_job : ExportJob?
}

///|
fn ActuatorState::new() -> ActuatorState {
  {
    motor_preset: "5010_360kv",
    kind: @components.GearboxStageKind::Planetary,
    num_stages: 1,
    num_elbows: 4,
    plan_module_mm: 2.0,
    plan_sun_teeth: 12,
    plan_planet_teeth: 20,
    plan_planet_count: 4,
    plan_gear_len_mm: 10.0,
    step_module_mm: 1.5,
    step_sun_teeth: 12,
    // 12/24/10 with 3 planets assembles and meshes; the library's default.
    step_p1_teeth: 24,
    step_p2_teeth: 10,
    step_planet_count: 3,
    wolf_module_mm: 1.5,
    wolf_sun_teeth: 12,
    wolf_planet_teeth: 18,
    wolf_ring_diff: 3,
    wolf_planet_count: 3,
    cyc_lobes: 11,
    cyc_pin_circle_mm: 42.0,
    cyc_ring_pin_mm: 3.0,
    cyc_ecc_mm: 1.5,
    cyc_disks: 2,
    harm_module_mm: 1.0,
    harm_flex_teeth: 60,
    harm_tooth_diff: 2,
    harm_gear_len_mm: 12.0,
    harm_wall_mm: 1.2,
    fharm_module_mm: 1.0,
    fharm_flex_teeth: 60,
    fharm_tooth_diff: 2,
    fharm_ring_len_mm: 10.0,
    fharm_wall_mm: 1.2,
    output_hub: true,
    heat_set_inserts: true,
    moteus_shroud: false,
    goal_text: "1000",
    recommendations: [],
    playing: true,
    speed_mult: 1.0,
    input_angle_rad: 0.0,
    status: "Ready — choose motor & gearbox topology or export STEP",
    repo_dir: "",
    export_dir: "",
    export_job: None,
  }
}

///|
fn fmt1(v : Double) -> String {
  let scaled = (v * 10.0).round().to_int()
  let neg = scaled < 0
  let abs_s = if neg { -scaled } else { scaled }
  let whole = abs_s / 10
  let frac = abs_s % 10
  let prefix = if neg { "-" } else { "" }
  "\{prefix}\{whole}.\{frac}"
}

///|
fn fmt2(v : Double) -> String {
  let scaled = (v * 100.0).round().to_int()
  let neg = scaled < 0
  let abs_s = if neg { -scaled } else { scaled }
  let whole = abs_s / 100
  let frac = abs_s % 100
  let prefix = if neg { "-" } else { "" }
  let frac_str = if frac < 10 { "0\{frac}" } else { "\{frac}" }
  "\{prefix}\{whole}.\{frac_str}"
}

///|
fn ActuatorState::stage_spec(
  self : ActuatorState,
) -> @components.MotorizedStageSpec {
  self.spec_for(self.kind)
}

///|
/// The stage of topology `kind` with the settings currently shown for it.
fn ActuatorState::spec_for(
  self : ActuatorState,
  kind : @components.GearboxStageKind,
) -> @components.MotorizedStageSpec {
  match kind {
    @components.GearboxStageKind::Planetary =>
      @components.MotorizedStageSpec::new(
        module_mm=self.plan_module_mm,
        sun_teeth=self.plan_sun_teeth,
        planet_teeth=self.plan_planet_teeth,
        planet_count=self.plan_planet_count,
        gear_length_mm=self.plan_gear_len_mm,
        num_elbows=self.num_elbows,
      )
    @components.GearboxStageKind::SteppedPlanetary =>
      @components.MotorizedStageSpec::stepped_planetary(
        module_mm=self.step_module_mm,
        sun_teeth=self.step_sun_teeth,
        planet_sun_teeth=self.step_p1_teeth,
        planet_ring_teeth=self.step_p2_teeth,
        planet_count=self.step_planet_count,
        num_elbows=self.num_elbows,
      )
    @components.GearboxStageKind::Wolfrom =>
      @components.MotorizedStageSpec::wolfrom(
        module_mm=self.wolf_module_mm,
        sun_teeth=self.wolf_sun_teeth,
        planet_teeth=self.wolf_planet_teeth,
        ring_tooth_diff=self.wolf_ring_diff,
        planet_count=self.wolf_planet_count,
        num_elbows=self.num_elbows,
      )
    @components.GearboxStageKind::Cycloidal =>
      @components.MotorizedStageSpec::cycloidal(
        num_lobes=self.cyc_lobes,
        pin_circle_radius_mm=self.cyc_pin_circle_mm,
        ring_pin_radius_mm=self.cyc_ring_pin_mm,
        eccentricity_mm=self.cyc_ecc_mm,
        num_disks=self.cyc_disks,
        output_pin_circle_radius_mm=self.cyc_pin_circle_mm * 0.56,
        output_pin_radius_mm=(self.cyc_pin_circle_mm * 0.072).max(2.0),
      )
    @components.GearboxStageKind::Harmonic =>
      @components.MotorizedStageSpec::harmonic(
        module_mm=self.harm_module_mm,
        flexspline_teeth=self.harm_flex_teeth,
        tooth_diff=self.harm_tooth_diff,
        gear_length_mm=self.harm_gear_len_mm,
        flex_wall_mm=self.harm_wall_mm,
      )
    @components.GearboxStageKind::FlatHarmonic =>
      @components.MotorizedStageSpec::flat_harmonic(
        module_mm=self.fharm_module_mm,
        flexspline_teeth=self.fharm_flex_teeth,
        tooth_diff=self.fharm_tooth_diff,
        ring_length_mm=self.fharm_ring_len_mm,
        flex_wall_mm=self.fharm_wall_mm,
      )
  }
}

///|
/// Searches for stages close to the goal ratio typed in the "Goal ratio"
/// field and stores the result for the recommendation buttons.
fn ActuatorState::refresh_recommendations(self : ActuatorState) -> Unit {
  match @components.parse_goal_ratio(self.goal_text) {
    Some(goal) =>
      self.recommendations = @components.recommend_motorized_stages(
        goal_ratio=goal,
        base=[
          self.spec_for(@components.GearboxStageKind::Planetary),
          self.spec_for(@components.GearboxStageKind::SteppedPlanetary),
          self.spec_for(@components.GearboxStageKind::Wolfrom),
          self.spec_for(@components.GearboxStageKind::Cycloidal),
          self.spec_for(@components.GearboxStageKind::Harmonic),
          self.spec_for(@components.GearboxStageKind::FlatHarmonic),
        ],
        motor_shaft_radius=match @components.bldc_preset(self.motor_preset) {
          Some(p) => p.shaft_diameter_mm / 2.0
          None =>
            match @components.nema_preset(self.motor_preset) {
              Some(n) => n.shaft_diameter_mm / 2.0
              None => 2.0
            }
        },
      )
    None => self.recommendations = []
  }
}

///|
/// Loads a recommendation: its topology, tooth counts, ring tooth
/// difference and number of stages become the studio's settings.
fn ActuatorState::apply_recommendation(
  self : ActuatorState,
  rec : @components.StageRecommendation,
) -> Unit {
  let spec = rec.spec
  self.kind = spec.kind
  self.num_stages = rec.stages
  match spec.kind {
    @components.GearboxStageKind::Planetary => {
      self.plan_module_mm = spec.module_mm
      self.plan_sun_teeth = spec.sun_teeth
      self.plan_planet_teeth = spec.planet_teeth
      self.plan_planet_count = spec.planet_count
      self.plan_gear_len_mm = spec.gear_length_mm
    }
    @components.GearboxStageKind::SteppedPlanetary => {
      let s = spec.stepped.unwrap()
      self.step_module_mm = s.module_mm
      self.step_sun_teeth = s.sun_teeth
      self.step_p1_teeth = s.planet_sun_teeth
      self.step_p2_teeth = s.planet_ring_teeth
      self.step_planet_count = s.planet_count
    }
    @components.GearboxStageKind::Wolfrom => {
      let w = spec.wolfrom.unwrap()
      self.wolf_module_mm = w.module_mm
      self.wolf_sun_teeth = w.sun_teeth
      self.wolf_planet_teeth = w.planet_teeth
      self.wolf_ring_diff = w.ring_tooth_diff
      self.wolf_planet_count = w.planet_count
    }
    @components.GearboxStageKind::Cycloidal => {
      let c = spec.cycloidal.unwrap()
      self.cyc_lobes = c.num_lobes
      self.cyc_ecc_mm = c.eccentricity_mm
    }
    @components.GearboxStageKind::Harmonic => {
      let h = spec.harmonic.unwrap()
      self.harm_module_mm = h.module_mm
      self.harm_flex_teeth = h.flexspline_teeth
      self.harm_tooth_diff = h.tooth_diff
    }
    @components.GearboxStageKind::FlatHarmonic => {
      let f = spec.flat_harmonic.unwrap()
      self.fharm_module_mm = f.module_mm
      self.fharm_flex_teeth = f.flexspline_teeth
      self.fharm_tooth_diff = f.tooth_diff
    }
  }
  self.status = "Loaded \{rec.label()}: \{rec.stages} stage(s)"
}

///|
/// The "Enter Goal Ratio…" button of the main window. It opens the goal
/// window, a separate mode: pick a reduction there and the main window's
/// settings are set to match.
fn goal_button(state : ActuatorState) -> @gpui.Node {
  pill_button("Enter Goal Ratio…", false, fn() {
    state.refresh_recommendations()
    @gpui.open_window(
      @gpui.RunOptions::new()
      .title("Goal Ratio")
      .size(760, 620)
      .min_size(520, 360)
      .kind(@gpui.WindowKind::Dialog)
      .tag("goal"),
    )
  })
}

///|
/// Contents of the goal window: the goal field, one button per
/// recommendation, and a close button. Choosing a recommendation sets the
/// main window's settings and closes this window.
fn render_goal_window(state : ActuatorState) -> @gpui.Node {
  let hint = match @components.parse_goal_ratio(state.goal_text) {
    Some(_) =>
      if state.recommendations.is_empty() {
        "No actuator type comes within 10% of that ratio."
      } else {
        "Click a button to load all of its settings. Each shows its reduction; two equal stages are used when that is the closest match."
      }
    None => "Enter a reduction such as 1000 or 1000:1."
  }
  let buttons = @gpui.div().flex_row().flex_wrap().gap(5).w_full()
  let current = state.current_ratio()
  for rec in state.recommendations {
    let loaded = rec.spec.kind == state.kind &&
      (current - rec.ratio).abs() < 0.05
    buttons.child(
      pill_button(rec.label(), loaded, fn() {
        state.apply_recommendation(rec)
        @gpui.close_window()
      }),
    )
    |> ignore
  }
  @gpui.div()
  .flex_col()
  .gap(8)
  .p(12)
  .child(section_header("GOAL RATIO"))
  .child(
    @gpui.input(
      state.goal_text,
      "1000 or 1000:1",
      on_change=Some(fn(event) {
        state.goal_text = event.value
        state.refresh_recommendations()
      }),
    )
    .px(11)
    .py(7)
    .bg("#0b1220")
    .border(1, "#334155")
    .rounded(8),
  )
  .child(@gpui.text_view(hint).text_size(10).text_color("#94a3b8"))
  .child(buttons)
  .child(pill_button("Cancel", false, fn() { @gpui.close_window() }))
}

///|
/// Reduction of the stages currently set, as a positive number.
fn ActuatorState::current_ratio(self : ActuatorState) -> Double {
  let one = self.stage_spec().signed_reduction().abs()
  if self.num_stages >= 2 {
    one * one
  } else {
    one
  }
}

///|
/// Extracts the canonical bearing key prefix (up through `_bearing`) so all
/// sub-bodies of one bearing (races, balls, flange) produce a single dashed
/// insertion line.
fn bearing_group_key(name : String) -> String {
  let parts = name.split("_bearing").collect()
  if parts.length() >= 2 {
    parts[0].to_owned() + "_bearing"
  } else {
    name
  }
}

///|
/// Vertical dashed CAD insertion line segments along `(cx, cy)` from `z_start`
/// to `z_end`, showing how an external manufactured bearing presses into its
/// 3D-printed seat.
fn bearing_insertion_dashes(
  key : String,
  cx : Double,
  cy : Double,
  z_start : Double,
  z_end : Double,
) -> Array[@step_cad.SceneNode] {
  let out : Array[@step_cad.SceneNode] = []
  let lo = if z_start < z_end { z_start } else { z_end }
  let hi = if z_start < z_end { z_end } else { z_start }
  let span = hi - lo
  if span < 5.0 {
    return out
  }
  let margin = 2.0
  let dash = 4.0
  let gap = 3.0
  let mut s = lo + margin
  let mut i = 0
  while s + dash <= hi - margin {
    out.push(
      @step_cad.Cylinder::new(0.7, dash)
      .with_name("insertion_line_\{key}_\{i}")
      .with_color(@step_cad.Rgb::new(0.32, 0.36, 0.44))
      .translate(x=cx, y=cy, z=s),
    )
    s = s + dash + gap
    i = i + 1
  }
  out
}

///|
/// The actuator with its parts separated along the actuator axis:
/// - **Planetary (herringbone)**: 1-piece print-in-place cartridge (sun +
///   planets + ring) stays anchored together; planet bearings explode above
///   with dashed CAD insertion lines.
/// - **Stepped Planetary (herringbone)**: 2-piece print-in-place split —
///   bottom printed layer (`ring_sleeve`, `sun`, Tier-1 planets) stays anchored
///   while the top printed layer (Tier-2 `ring`, Tier-2 planets) explodes
///   separately above it.
/// - **Wolfrom 3K (herringbone)**: 2-piece print-in-place split — bottom
///   printed layer (fixed `ring`, `sun`, fixed planets + necks) stays anchored
///   while the top printed layer (`wolfrom_ring_output`, output planets)
///   explodes separately above it.
/// - All gearbox mechanisms stay **below** `top_flange` and `output_cap`.
/// - External manufactured bearings always explode away from 3D-printed parts
///   with dashed CAD insertion lines.
/// - Below the anchor: `motor_cap`, `motor_rotor`, `motor_stator`, and
///   `motor_housing` outermost.
fn explode_design(
  design : @step_cad.Design,
  kind~ : @components.GearboxStageKind = @components.GearboxStageKind::Planetary,
  herringbone_pip~ : Bool = false,
) -> Result[@step_cad.Design, String] {
  let nodes = design.nodes()
  let gear = [
    "_sun", "_planet", "wolfrom_planet", "eccentric_cam", "cycloid_disk", "wave_gen",
    "flexspline",
  ]
  let carrier = ["_carrier_", "out_pin"]
  let is_two_piece_stepped = herringbone_pip &&
    kind == @components.GearboxStageKind::SteppedPlanetary
  let is_two_piece_wolfrom = herringbone_pip &&
    kind == @components.GearboxStageKind::Wolfrom

  // Anchor the lower housing/bottom flange and lower ring (never top_flange,
  // which sits above the gearbox mechanisms).
  let mut stack = @cad.ExplodeStack::z_axis(anchor="casing_shell", gap_mm=16.0)
    .with_anchor("_bottom_flange")
    .with_anchor("_bottom_insert")

  if is_two_piece_stepped {
    // Stepped 2-piece print-in-place: bottom half anchored (ring_sleeve + sun + Tier-1 planets + female sockets),
    // top half (fixed Tier-2 ring + Tier-2 planets + male snap pins) explodes as its own layer.
    stack = stack.with_anchor("_ring_sleeve").with_anchor("_snap_female_")
    for n in nodes {
      if (n.name.contains("_sun") || n.name.contains("_t1")) &&
        !n.name.contains("bearing") {
        stack = stack.with_anchor_exact(n.name)
      }
    }
    stack = stack.group(
      @cad.ExplodeLayer::new(label="top print cartridge", patterns=[
        "_ring", "_t2", "_snap_male_",
      ]).with_predicate(fn(n) { !n.name.contains("_ring_sleeve") }),
    )
  } else if is_two_piece_wolfrom {
    // Wolfrom 2-piece print-in-place: bottom half anchored (fixed ring + sun + fixed/neck planets + female sockets),
    // top half (rotating output ring + output planets + male snap pins) explodes as its own layer.
    stack = stack.with_anchor("_snap_female_")
    for n in nodes {
      let is_fixed_ring = n.name.contains("_ring") &&
        !n.name.contains("wolfrom_ring_output")
      let is_bot_gear = (
          n.name.contains("_sun") ||
          n.name.contains("_fixed") ||
          n.name.contains("_neck")
        ) &&
        !n.name.contains("bearing")
      if is_fixed_ring || is_bot_gear {
        stack = stack.with_anchor_exact(n.name)
      }
    }
    stack = stack.group(
      @cad.ExplodeLayer::new(label="top print cartridge", patterns=[
        "wolfrom_ring_output", "wolfrom_planet", "_snap_male_",
      ]).with_predicate(fn(n) {
        n.name.contains("wolfrom_ring_output") ||
        n.name.contains("_output") ||
        n.name.contains("_snap_male_")
      }),
    )
  } else if herringbone_pip {
    // Planetary 1-piece print-in-place: ring + sun + planets stay anchored together;
    // planet bearings still explode above with dashed insertion lines.
    stack = stack.with_anchor("_ring")
    for n in nodes {
      let is_hb_gear = (n.name.contains("_sun") || n.name.contains("_planet")) &&
        !n.name.contains("bearing")
      if is_hb_gear {
        stack = stack.with_anchor_exact(n.name)
      }
    }
  } else {
    // Straight / Cycloidal / Harmonic / FlatHarmonic: fixed ring stays anchored,
    // internal gears explode above it (still below top_flange).
    for n in nodes {
      if n.name.contains("_ring") && !n.name.contains("wolfrom_ring_output") {
        stack = stack.with_anchor_exact(n.name)
      }
    }
    stack = stack.group(
      @cad.ExplodeLayer::new(label="gears", patterns=gear).with_predicate(fn(
        n,
      ) {
        !n.name.contains("bearing")
      }),
    )
  }

  if nodes.any(fn(n) {
      n.name.contains("_planet") && n.name.contains("bearing")
    }) {
    stack = stack.group(
      @cad.ExplodeLayer::new(label="planet bearings", patterns=["_planet"]).with_predicate(fn(
          n,
        ) {
          n.name.contains("bearing")
        },
      ),
    )
  }
  stack = stack.group(
    @cad.ExplodeLayer::new(label="carrier", patterns=carrier).with_predicate(fn(
      n,
    ) {
      !n.name.contains("output_hub")
    }),
  )
  // Top flange, casing sleeve, and top inserts sit ABOVE the gearbox mechanisms
  // and immediately below the output cap.
  if nodes.any(fn(n) {
      n.name.contains("_top_flange") ||
      n.name.contains("casing_sleeve") ||
      n.name.contains("_top_insert")
    }) {
    stack = stack.group(
      @cad.ExplodeLayer::new(label="top flange", patterns=[
        "_top_flange", "casing_sleeve", "_top_insert",
      ]),
    )
  }
  stack = stack
    .group(@cad.ExplodeLayer::new(label="output cap", patterns=["output_cap"]))
    .group(
      @cad.ExplodeLayer::new(label="output bearing", patterns=["output_bearing"]),
    )
  if nodes.any(fn(n) { n.name.contains("output_hub") }) {
    stack = stack.group(
      @cad.ExplodeLayer::new(label="output hub", patterns=["output_hub"]),
    )
  }
  stack = stack
    .group(
      @cad.ExplodeLayer::new(label="motor cap", patterns=["motor_cap"]).with_side(
        @cad.ExplodeSide::Below,
      ),
    )
    .group(
      @cad.ExplodeLayer::new(label="rotor", patterns=["motor_rotor"]).with_side(
        @cad.ExplodeSide::Below,
      ),
    )
    .group(
      @cad.ExplodeLayer::new(label="stator", patterns=["motor_stator"]).with_side(
        @cad.ExplodeSide::Below,
      ),
    )
  if nodes.any(fn(n) { n.name.contains("motor_housing") }) {
    stack = stack.group(
      @cad.ExplodeLayer::new(label="motor housing", patterns=["motor_housing"]).with_side(
        @cad.ExplodeSide::Below,
      ),
    )
  }
  let diagnostics = stack.diagnostics(design)
  if !diagnostics.is_ok() {
    let empty_names = diagnostics.empty_layers.map(fn(e) { e.1 }).join(", ")
    return Err(
      "parts not placed in the stack: " +
      diagnostics.unmatched.join(", ") +
      "; empty layers: " +
      empty_names,
    )
  }
  let offsets_list = stack.offsets(design) catch {
    _ => return Err("the stack could not be laid out")
  }
  let offset_map : Map[String, Double] = Map([])
  for entry in offsets_list {
    let (name, (_, _, dz)) = entry
    offset_map.set(name, dz)
  }
  let mut exploded = stack.apply(design) catch {
    _ => return Err("the stack could not be laid out")
  }
  // Compute one dashed CAD insertion line per external manufactured bearing,
  // running from the bearing's host seat (planet gear or output cap) to the
  // exploded bearing's bottom face.
  let mut output_cap_dz = 0.0
  for n in nodes {
    if n.name.contains("output_cap") {
      output_cap_dz = offset_map.get(n.name).unwrap_or(0.0)
      break
    }
  }
  let seen_bearings : Map[String, Bool] = Map([])
  for n in nodes {
    if !n.name.contains("_bearing") || n.name.contains("_flange") {
      continue
    }
    let key = bearing_group_key(n.name)
    if seen_bearings.get(key).unwrap_or(false) {
      continue
    }
    seen_bearings.set(key, true)
    let (x0, x1, y0, y1, z0, z1) = n.bounding_box()
    let cx = (x0 + x1) / 2.0
    let cy = (y0 + y1) / 2.0
    let bearing_dz = offset_map.get(n.name).unwrap_or(0.0)
    let host_dz = if n.name.contains("output_bearing") {
      output_cap_dz
    } else {
      // Planet bearing host is the matching planet gear body (prefix before "_bearing").
      let host_name = key.split("_bearing").collect()[0].to_owned()
      offset_map.get(host_name).unwrap_or(0.0)
    }
    let z_seat = z1 + host_dz
    let z_bearing_bottom = z0 + bearing_dz
    for dash in bearing_insertion_dashes(key, cx, cy, z_seat, z_bearing_bottom) {
      exploded = exploded.add(dash)
    }
  }
  // Add dashed snap-alignment CAD lines between every exploded male snap pin
  // on the top printed cartridge and its matching female socket on the bottom.
  for n in nodes {
    if !n.name.contains("_snap_male_") {
      continue
    }
    let pin_dz = offset_map.get(n.name).unwrap_or(0.0)
    if pin_dz <= 0.0 {
      continue
    }
    let (x0, x1, y0, y1, z0, z1) = n.bounding_box()
    let cx = (x0 + x1) / 2.0
    let cy = (y0 + y1) / 2.0
    for dash in bearing_insertion_dashes(n.name, cx, cy, z1, z0 + pin_dz) {
      exploded = exploded.add(dash)
    }
  }
  Ok(exploded)
}

///|
/// STEP text of the exploded actuator, with native CSG booleans preserved
/// (`CSG_SOLID` / `BOOLEAN_RESULT`) for SolidCraft and slicer export.
fn ActuatorState::exploded_step(self : ActuatorState) -> Result[String, String] {
  let herringbone_pip = self.supports_elbows() && self.num_elbows > 0
  explode_design(
    self.build_component().to_design(),
    kind=self.kind,
    herringbone_pip~,
  ).map(fn(exploded) { exploded.to_csg_step() })
}

///|
/// True for a part that belongs to a stage's gear train: sun, planets,
/// carrier, ring, and the cycloidal or harmonic parts that take their place.
/// The housing around a stage (casing, flanges, inserts, bearings and
/// fasteners) is left out.
fn is_gearbox_part(name : String) -> Bool {
  if !name.contains("stage") {
    return false
  }
  let housing = [
    "casing_shell", "casing_sleeve", "_flange", "insert_", "bearing-", "screw_",
    "HEATSET",
  ]
  for part in housing {
    if name.contains(part) {
      return false
    }
  }
  true
}

///|
/// The gear train of every stage on its own, without the casing, motor,
/// bearings and fasteners around it.
fn gearbox_of(design : @step_cad.Design) -> @step_cad.Design {
  let kept = design.nodes().filter(fn(n) { is_gearbox_part(n.name) })
  let mut out = @step_cad.Design::new(
    name=design.name + " gear train",
    description=design.description,
    documentation=design.documentation,
  )
  for node in kept {
    out = out.add(node)
  }
  out
}

///|
/// STEP text of the gear train on its own, with native CSG booleans preserved.
fn ActuatorState::gearbox_step(self : ActuatorState) -> String {
  gearbox_of(self.build_component().to_design()).to_csg_step()
}

///|
fn ActuatorState::stages(
  self : ActuatorState,
) -> Array[@components.MotorizedStageSpec] {
  let s1 = self.stage_spec()
  if self.num_stages >= 2 {
    [s1, self.stage_spec()]
  } else {
    [s1]
  }
}

///|
fn is_a12_motor_preset(name : String) -> Bool {
  name == "a12" || name == "a12_8318_100kv"
}

///|
/// `motorized_gearbox` uses `motor_source = "a12"` to select the measured A12
/// motor, housing, and rotor adapter instead of the compact BLDC preset path.
fn ActuatorState::motor_source(self : ActuatorState) -> String {
  if is_a12_motor_preset(self.motor_preset) {
    "a12"
  } else {
    "preset"
  }
}

///|
fn ActuatorState::build_component(self : ActuatorState) -> @cad.Component {
  @components.motorized_gearbox(
    name="actuator_studio",
    preset=self.motor_preset,
    motor_source=self.motor_source(),
    stages=self.stages(),
    output_hub=self.output_hub,
    output_hub_thickness_mm=10.0,
    output_free_length_mm=0.0,
    tire_mount_flush=true,
    heat_set_inserts=self.heat_set_inserts,
    moteus_shroud=self.moteus_shroud,
    motor_enclosure=true,
  )
}

///|
/// Builds the printable two-piece snap-together cartridge for the current
/// Stepped Planetary or Wolfrom settings, or reports that the topology has no
/// two-piece cartridge. Both halves use the official slotted snap pins and
/// cut sockets.
fn ActuatorState::cartridge_pair(
  self : ActuatorState,
) -> Result[@components.SnapCartridgePair, String] {
  match self.kind {
    @components.GearboxStageKind::SteppedPlanetary => {
      let params = match
        @stepped.SteppedPlanetaryParams::new(
          module_mm=self.step_module_mm,
          sun_teeth=self.step_sun_teeth,
          planet_sun_teeth=self.step_p1_teeth,
          planet_ring_teeth=self.step_p2_teeth,
          planet_count=self.step_planet_count,
          num_elbows=self.num_elbows,
        ) {
        Ok(p) => p
        Err(e) => return Err("stepped params: " + e.message())
      }
      match @components.stepped_snap_cartridge(params) {
        Ok(pair) => Ok(pair)
        Err(e) => Err("stepped cartridge: " + e.message())
      }
    }
    @components.GearboxStageKind::Wolfrom => {
      let params = match
        @wolfrom.WolfromParams::new(
          module_mm=self.wolf_module_mm,
          sun_teeth=self.wolf_sun_teeth,
          planet_teeth=self.wolf_planet_teeth,
          ring_tooth_diff=self.wolf_ring_diff,
          planet_count=self.wolf_planet_count,
          num_elbows=self.num_elbows,
        ) {
        Ok(p) => p
        Err(e) => return Err("wolfrom params: " + e.message())
      }
      match @components.wolfrom_snap_cartridge(params) {
        Ok(pair) => Ok(pair)
        Err(e) => Err("wolfrom cartridge: " + e.message())
      }
    }
    _ =>
      Err(
        "Printable cartridge halves are only available for Stepped Planetary and Wolfrom",
      )
  }
}

///|
#borrow(cmd)
extern "C" fn c_system(cmd : Bytes) -> Int32 = "system"

///|
fn shell_quote(s : String) -> String {
  let buf = StringBuilder()
  buf.write_char('\'')
  for ch in s {
    if ch == '\'' {
      buf.write_string("'\\''")
    } else {
      buf.write_char(ch)
    }
  }
  buf.write_char('\'')
  buf.to_string()
}

///|
fn run_shell_command(cmd : String) -> Int32 {
  let bytes = @utf8.encode(cmd + "\u0000")
  c_system(bytes)
}

///|
fn first_line_of(text : String) -> String {
  match text.split("\n").next() {
    Some(line) => line.trim().to_owned()
    None => ""
  }
}

///|
/// Evaluates a CSG STEP tree into a flat, trimmed B-Rep with
/// `scripts/csg_eval.py`. Returns the input unchanged when it has no
/// `BOOLEAN_RESULT` nodes, so boolean-free parts need no external kernel.
fn evaluate_step_text(
  step_text : String,
  repo_dir : String,
) -> Result[String, String] {
  if !step_text.contains("BOOLEAN_RESULT(") {
    return Ok(step_text)
  }
  let repo = if repo_dir != "" { repo_dir } else { "." }
  let script = repo + "/scripts/csg_eval.py"
  if !@fs.path_exists(script) {
    return Err(
      "CSG evaluator not found at \{script}; pass --repo-root with the repository root",
    )
  }
  let in_path = "/tmp/actuator-studio-csg-in.step"
  let out_path = "/tmp/actuator-studio-csg-eval.step"
  let log_path = "/tmp/actuator-studio-csg-eval.log"
  @fs.write_string_to_file(in_path, step_text) catch {
    _ => return Err("Write failed for " + in_path)
  }
  let cmd = "PATH=\"$HOME/.venvs/ocp/bin:/opt/homebrew/bin:/usr/local/bin:$PATH\" python3 " +
    shell_quote(script) +
    " " +
    shell_quote(in_path) +
    " -o " +
    shell_quote(out_path) +
    " >" +
    shell_quote(log_path) +
    " 2>&1"
  let code = run_shell_command(cmd)
  let _ = @fs.remove_file(in_path) catch { _ => () }
  if code != 0 || !@fs.path_exists(out_path) {
    let detail = @fs.read_file_to_string(log_path) catch { _ => "" }
    return Err("CSG evaluation failed (exit \{code}): \{first_line_of(detail)}")
  }
  let flat = @fs.read_file_to_string(out_path) catch {
    _ => return Err("Cannot read " + out_path)
  }
  let _ = @fs.remove_file(out_path) catch { _ => () }
  Ok(flat)
}

///|
/// Writes `out_path` as a flat, kernel-evaluated STEP that SolidCraft and
/// slicers load with every cut already applied. When the design has booleans,
/// the native CSG tree is kept beside it as `<stem>-csg.step`.
fn write_step_outputs(
  csg_text : String,
  out_path : String,
  repo_dir : String,
) -> Result[Unit, String] {
  let has_booleans = csg_text.contains("BOOLEAN_RESULT(")
  if has_booleans {
    // Write the native tree first so it survives an evaluation failure.
    let csg_path = step_base(out_path) + "-csg.step"
    @fs.write_string_to_file(csg_path, csg_text) catch {
      _ => return Err("Write failed for " + csg_path)
    }
  }
  let flat = match evaluate_step_text(csg_text, repo_dir) {
    Ok(text) => text
    Err(why) => return Err(why)
  }
  @fs.write_string_to_file(out_path, flat) catch {
    _ => return Err("Write failed for " + out_path)
  }
  Ok(())
}

///|
/// Strips a trailing `.step` / `.stp` extension from a chosen save path.
fn step_base(path : String) -> String {
  if path.has_suffix(".step") {
    String::unsafe_substring(path, start=0, end=path.length() - 5)
  } else if path.has_suffix(".stp") {
    String::unsafe_substring(path, start=0, end=path.length() - 4)
  } else {
    path
  }
}

///|
/// Writes the four printable cartridge STEP files (bottom print, top print,
/// assembled, exploded) to sibling paths derived from `base`, together with
/// each half's native CSG tree as `<stem>-csg.step`.
fn write_cartridge_steps(
  pair : @components.SnapCartridgePair,
  base : String,
  repo_dir : String,
) -> Result[Array[String], String] {
  let outputs : Array[(String, @step_cad.Design)] = [
    (base + "-bottom-print.step", pair.bottom_print),
    (base + "-top-print.step", pair.top_print),
    (base + "-assembled.step", pair.assembled),
    (base + "-exploded.step", pair.exploded),
  ]
  let written : Array[String] = []
  for entry in outputs {
    let (path, design) = entry
    match write_step_outputs(design.to_csg_step(), path, repo_dir) {
      Ok(_) => ()
      Err(why) => return Err(why)
    }
    written.push(path)
  }
  Ok(written)
}

///|
/// Builds the flat, kernel-evaluated STEP text for the assembled actuator.
fn ActuatorState::build_flat_step(
  self : ActuatorState,
) -> Result[String, String] {
  let csg = self.build_component().to_design().to_csg_step()
  evaluate_step_text(csg, self.repo_dir)
}

///|
/// Exports the current actuator as an OrcaSlicer-ready 3MF file by generating
/// its flat ISO 10303-21 STEP file and converting it via `scripts/step-to-3mf`
/// (OCCT tessellation + native MoonBit 3MF XML/ZIP packager).
fn ActuatorState::export_3mf(
  self : ActuatorState,
  out_path : String,
) -> Result[String, String] {
  let step_text = match self.build_flat_step() {
    Ok(text) => text
    Err(e) => return Err("Cannot build STEP: " + e)
  }
  let tmp_step = "/tmp/actuator-studio-\{self.motor_preset}-\{self.kind_slug()}-export.step"
  let log_path = "/tmp/actuator-studio-3mf.log"
  @fs.write_string_to_file(tmp_step, step_text) catch {
    _ => return Err("Failed to write temporary STEP file " + tmp_step)
  }
  let repo = if self.repo_dir != "" { self.repo_dir } else { "." }
  let prebuilt = repo +
    "/_build/native/release/build/scripts/step-to-3mf/step-to-3mf.exe"
  let provenance_cmd = "actuator-studio --motor \{self.motor_preset} --kind \{self.kind_slug()} --export-3mf \{out_path}"
  let path_env = "PATH=\"$HOME/.moon/bin:$HOME/.venvs/ocp/bin:/opt/homebrew/bin:/usr/local/bin:$PATH\""
  let cmd = if @fs.path_exists(prebuilt) {
    "\{path_env} \{shell_quote(prebuilt)} --repo-dir \{shell_quote(repo)} --command \{shell_quote(provenance_cmd)} \{shell_quote(tmp_step)} \{shell_quote(out_path)} >\{shell_quote(log_path)} 2>&1"
  } else {
    "cd \{shell_quote(repo)} && \{path_env} moon run --release scripts/step-to-3mf -- --repo-dir \{shell_quote(repo)} --command \{shell_quote(provenance_cmd)} \{shell_quote(tmp_step)} \{shell_quote(out_path)} >\{shell_quote(log_path)} 2>&1"
  }
  let code = run_shell_command(cmd)
  let _ = @fs.remove_file(tmp_step) catch { _ => () }
  if code != 0 || !@fs.path_exists(out_path) {
    let detail = @fs.read_file_to_string(log_path) catch { _ => "" }
    let first_line = first_line_of(detail)
    let msg = if first_line != "" {
      "3MF export failed: " + first_line
    } else {
      "3MF export failed (exit \{code}); check \{log_path}"
    }
    return Err(msg)
  }
  Ok("Exported 3MF -> " + out_path)
}

///|
fn ActuatorState::kind_slug(self : ActuatorState) -> String {
  match self.kind {
    @components.GearboxStageKind::Planetary => "planetary"
    @components.GearboxStageKind::SteppedPlanetary => "stepped"
    @components.GearboxStageKind::Wolfrom => "wolfrom"
    @components.GearboxStageKind::Cycloidal => "cycloidal"
    @components.GearboxStageKind::Harmonic => "harmonic"
    @components.GearboxStageKind::FlatHarmonic => "flat-harmonic"
  }
}

///|
/// Returns the parent directory of `path`, or `""` when it has no separator.
fn export_path_parent(path : String) -> String {
  let mut last_sep = -1
  let mut i = 0
  for ch in path {
    if ch == '/' || ch == '\\' {
      last_sep = i
    }
    i += 1
  }
  if last_sep < 0 {
    ""
  } else if last_sep == 0 {
    "/"
  } else {
    String::unsafe_substring(path, start=0, end=last_sep)
  }
}

///|
/// Directory the next save dialog should open in: the last directory chosen
/// by the user, falling back to the repository root before any export.
fn ActuatorState::export_directory(self : ActuatorState) -> String {
  if self.export_dir != "" {
    self.export_dir
  } else {
    self.repo_dir
  }
}

///|
/// Remembers the directory of a chosen export path for subsequent dialogs.
fn ActuatorState::remember_export_path(
  self : ActuatorState,
  path : String,
) -> Unit {
  let parent = export_path_parent(path)
  if parent != "" {
    self.export_dir = parent
  }
}

///|
/// Formats a Double so that it is always a valid MoonBit Double literal.
fn dbl_lit(v : Double) -> String {
  let s = v.to_string()
  if s.contains(".") || s.contains("e") || s.contains("E") {
    s
  } else {
    s + ".0"
  }
}

///|

///|
/// True for the involute spur stages that support herringbone teeth. The
/// cycloidal and harmonic stages use a different tooth form and stay straight.
fn ActuatorState::supports_elbows(self : ActuatorState) -> Bool {
  self.kind == @components.GearboxStageKind::Planetary ||
  self.kind == @components.GearboxStageKind::SteppedPlanetary ||
  self.kind == @components.GearboxStageKind::Wolfrom
}

///|
/// True for the topologies with a two-piece snap-together printable cartridge.
/// Plain Planetary prints in place as a single piece, and the cycloidal and
/// harmonic stages are axially assembled, so they have no printable halves.
fn ActuatorState::supports_cartridge_pair(self : ActuatorState) -> Bool {
  self.kind == @components.GearboxStageKind::SteppedPlanetary ||
  self.kind == @components.GearboxStageKind::Wolfrom
}

///|
/// "Number of elbows" stepper for the herringbone stages, hidden otherwise.
fn render_elbows_row(state : ActuatorState) -> @gpui.Node {
  if !state.supports_elbows() {
    return @gpui.div()
  }
  // Keep at least 2 mm of face per herringbone section.
  let max_elbows = (state.stage_spec().gear_length_mm / 2.0).to_int().max(1)
  stepper_row(
    "Number of elbows",
    state.num_elbows.to_string(),
    fn() { if state.num_elbows > 0 { state.num_elbows = state.num_elbows - 1 } },
    fn() {
      if state.num_elbows < max_elbows {
        state.num_elbows = state.num_elbows + 1
      }
    },
  )
}

///|
/// "Printable Halves…" export button, shown only for the two-piece cartridges.
fn render_printable_row(state : ActuatorState) -> @gpui.Node {
  if !state.supports_cartridge_pair() {
    return @gpui.div()
  }
  @gpui.div()
  .flex_row()
  .w_full()
  .child(
    @gpui.div()
    .flex_row()
    .grow(1.0)
    .py(8)
    .rounded(8)
    .bg("#1e293b")
    .hover_bg("#334155")
    .border(1, "#475569")
    .items_center()
    .justify_center()
    .cursor_pointer()
    .on_click(fn(_) {
      let suggested = "actuator-\{state.motor_preset}-\{state.kind_slug()}-cartridge.step"
      @gpui.new_path(
        request_id=SAVE_CARTRIDGE_ID,
        directory=state.export_directory(),
        suggested_name=suggested,
      )
    })
    .child(
      @gpui.text("Printable Halves…")
      .text_size(12)
      .text_color("#e2e8f0")
      .font_weight(600),
    ),
  )
}

///|
/// MoonBit source for the current stage spec constructor call.
fn ActuatorState::stage_spec_src(self : ActuatorState) -> String {
  match self.kind {
    @components.GearboxStageKind::Planetary =>
      "@components.MotorizedStageSpec::new(module_mm=\{dbl_lit(self.plan_module_mm)}, sun_teeth=\{self.plan_sun_teeth}, planet_teeth=\{self.plan_planet_teeth}, planet_count=\{self.plan_planet_count}, gear_length_mm=\{dbl_lit(self.plan_gear_len_mm)}, num_elbows=\{self.num_elbows})"
    @components.GearboxStageKind::SteppedPlanetary =>
      "@components.MotorizedStageSpec::stepped_planetary(module_mm=\{dbl_lit(self.step_module_mm)}, sun_teeth=\{self.step_sun_teeth}, planet_sun_teeth=\{self.step_p1_teeth}, planet_ring_teeth=\{self.step_p2_teeth}, planet_count=\{self.step_planet_count}, num_elbows=\{self.num_elbows})"
    @components.GearboxStageKind::Wolfrom =>
      "@components.MotorizedStageSpec::wolfrom(module_mm=\{dbl_lit(self.wolf_module_mm)}, sun_teeth=\{self.wolf_sun_teeth}, planet_teeth=\{self.wolf_planet_teeth}, ring_tooth_diff=\{self.wolf_ring_diff}, planet_count=\{self.wolf_planet_count}, num_elbows=\{self.num_elbows})"
    @components.GearboxStageKind::Cycloidal => {
      let opc = self.cyc_pin_circle_mm * 0.56
      let opr = (self.cyc_pin_circle_mm * 0.072).max(2.0)
      "@components.MotorizedStageSpec::cycloidal(num_lobes=\{self.cyc_lobes}, pin_circle_radius_mm=\{dbl_lit(self.cyc_pin_circle_mm)}, ring_pin_radius_mm=\{dbl_lit(self.cyc_ring_pin_mm)}, eccentricity_mm=\{dbl_lit(self.cyc_ecc_mm)}, num_disks=\{self.cyc_disks}, output_pin_circle_radius_mm=\{dbl_lit(opc)}, output_pin_radius_mm=\{dbl_lit(opr)})"
    }
    @components.GearboxStageKind::Harmonic =>
      "@components.MotorizedStageSpec::harmonic(module_mm=\{dbl_lit(self.harm_module_mm)}, flexspline_teeth=\{self.harm_flex_teeth}, tooth_diff=\{self.harm_tooth_diff}, gear_length_mm=\{dbl_lit(self.harm_gear_len_mm)}, flex_wall_mm=\{dbl_lit(self.harm_wall_mm)})"
    @components.GearboxStageKind::FlatHarmonic =>
      "@components.MotorizedStageSpec::flat_harmonic(module_mm=\{dbl_lit(self.fharm_module_mm)}, flexspline_teeth=\{self.fharm_flex_teeth}, tooth_diff=\{self.fharm_tooth_diff}, ring_length_mm=\{dbl_lit(self.fharm_ring_len_mm)}, flex_wall_mm=\{dbl_lit(self.fharm_wall_mm)})"
  }
}

///|
/// Generates a standalone MoonBit CLI program for the current settings. It
/// uses `gmlewis/cad/cli`, so it accepts the same common command-line flags as
/// the showcase examples: `-o/--out`, `--step`, `--stl`, `--3mf`, `--png`,
/// `--view`, `--headless`, `--bake`, `--gltf`, `--blend`, `--bpy`, `--urdf`,
/// `--bundle`, `--package`, `--inspect-json`, `--audit`, `--holes`, `--check`,
/// `--analyze`, `--collisions`, `--bom`, `--plan`, `--report`, `--control`,
/// `--pins`, `--print-parts`, `--posed-parts`, `--assembly`, and `--help`.
fn ActuatorState::to_mbt_program(self : ActuatorState) -> String {
  let default_name = "actuator-\{self.motor_preset}-\{self.kind_slug()}"
  let description = "Actuator Studio design: \{self.motor_preset} / \{self.kind_slug()}."
  let spec = self.stage_spec_src()
  let stages_src = if self.num_stages >= 2 {
    "[\{spec}, \{spec}]"
  } else {
    "[\{spec}]"
  }
  let lines : Array[String] = [
    "---",
    "import {",
    "  \"gmlewis/cad/cli\",",
    "  \"gmlewis/cad/components\",",
    "}",
    "---",
    "",
    "///|",
    "/// Generated by Actuator & Gearbox Studio (\"Export MBTX…\").",
    "///",
    "/// Run with `moon run <file>.mbtx -- [options]`. Common CLI options match",
    "/// the showcase examples: `-o/--out`, `--step`, `--stl`, `--3mf`, `--png`,",
    "/// `--view`, `--headless`, `--bake`, `--gltf`, `--blend`, `--bpy`, `--urdf`,",
    "/// `--bundle`, `--package`, `--inspect-json`, `--audit`, `--holes`,",
    "/// `--check`, `--analyze`, `--collisions`, `--bom`, `--plan`, `--report`,",
    "/// `--control`, `--pins`, `--print-parts`, `--posed-parts`, `--assembly`,",
    "/// and `--help`.",
    "",
    "///|",
    "async fn main {",
    "  @cli.run(",
    "    prog=\"\{default_name}\",",
    "    description=\"\{description}\",",
    "    default_name=\"\{default_name}\",",
    "    fn(_name) {",
    "      @components.motorized_gearbox(",
    "        name=\"actuator_studio\",",
    "        preset=\"\{self.motor_preset}\",",
    "        motor_source=\"\{self.motor_source()}\",",
    "        stages=\{stages_src},",
    "        output_hub=\{self.output_hub},",
    "        output_hub_thickness_mm=10.0,",
    "        output_free_length_mm=0.0,",
    "        tire_mount_flush=true,",
    "        heat_set_inserts=\{self.heat_set_inserts},",
    "        moteus_shroud=\{self.moteus_shroud},",
    "        motor_enclosure=true,",
    "      )",
    "    },",
    "  )",
    "}",
    "",
  ]
  lines.join("\n")
}

///|
/// Finds the nearest `(Zs, Zp)` that fits `target_n` planets (`2..=6`).
fn fit_planets(
  zs_cur : Int32,
  zp_cur : Int32,
  target_n : Int32,
) -> (Int32, Int32) {
  let r1 = zs_cur + 2 * zp_cur
  if @wolfrom.wolfrom_possible_planets(zs_cur, zp_cur, r1).contains(target_n) {
    return (zs_cur, zp_cur)
  }
  let mut best_zs = zs_cur
  let mut best_zp = zp_cur
  let mut best_dist : Int32 = 100000
  for zp in 8..<=zp_cur {
    for zs in 8..<=48 {
      let cand = @wolfrom.wolfrom_possible_planets(zs, zp, zs + 2 * zp)
      if cand.contains(target_n) {
        let d = (zs - zs_cur).abs() + 3 * (zp - zp_cur).abs()
        if d < best_dist {
          best_dist = d
          best_zs = zs
          best_zp = zp
        }
      }
    }
  }
  (best_zs, best_zp)
}

///|
fn section_header(title : String) -> @gpui.Node {
  @gpui.text_view(title).text_size(10).text_color("#64748b").font_weight(700)
}

///|
fn pill_button(
  label : String,
  active : Bool,
  on_click : () -> Unit,
  grow~ : Bool = false,
) -> @gpui.Node {
  let node = @gpui.div()
    .flex_row()
    .items_center()
    .justify_center()
    .px(9)
    .py(5)
    .rounded(7)
    .bg(if active { "#2563eb" } else { "#1e293b" })
    .hover_bg(if active { "#1d4ed8" } else { "#334155" })
    .border(1, if active { "#60a5fa" } else { "#334155" })
    .cursor_pointer()
    .on_click(fn(_) { on_click() })
    .child(
      @gpui.text(label)
      .text_size(11)
      .text_color(if active { "#ffffff" } else { "#cbd5e1" })
      .font_weight(600),
    )
  if grow {
    node.grow(1.0)
  } else {
    node
  }
}

///|
fn stepper_row(
  label : String,
  value_text : String,
  on_dec : () -> Unit,
  on_inc : () -> Unit,
) -> @gpui.Node {
  @gpui.div()
  .flex_row()
  .items_center()
  .justify_between()
  .w_full()
  .py(2)
  .child(@gpui.text_view(label).text_size(12).text_color("#cbd5e1"))
  .child(
    @gpui.div()
    .flex_row()
    .items_center()
    .gap(5)
    .child(
      @gpui.div()
      .flex_row()
      .w(26)
      .h(24)
      .rounded(6)
      .bg("#1e293b")
      .hover_bg("#334155")
      .border(1, "#334155")
      .items_center()
      .justify_center()
      .cursor_pointer()
      .on_click(fn(_) { on_dec() })
      .child(
        @gpui.text("−").text_size(13).text_color("#e2e8f0").font_weight(700),
      ),
    )
    .child(
      @gpui.div()
      .flex_row()
      .w(54)
      .items_center()
      .justify_center()
      .child(
        @gpui.text_view(value_text)
        .text_size(12)
        .text_color("#f8fafc")
        .font_weight(600),
      ),
    )
    .child(
      @gpui.div()
      .flex_row()
      .w(26)
      .h(24)
      .rounded(6)
      .bg("#1e293b")
      .hover_bg("#334155")
      .border(1, "#334155")
      .items_center()
      .justify_center()
      .cursor_pointer()
      .on_click(fn(_) { on_inc() })
      .child(
        @gpui.text("+").text_size(13).text_color("#e2e8f0").font_weight(700),
      ),
    ),
  )
}

///|
fn metric_row(
  label : String,
  val : String,
  color~ : String = "#f8fafc",
) -> @gpui.Node {
  @gpui.div()
  .flex_row()
  .justify_between()
  .w_full()
  .py(2)
  .child(@gpui.text_view(label).text_size(12).text_color("#94a3b8"))
  .child(@gpui.text_view(val).text_size(12).text_color(color).font_weight(600))
}

///|
fn planet_count_bar(
  current : Int32,
  valid : Array[Int32],
  on_pick : (Int32) -> Unit,
) -> @gpui.Node {
  let row = @gpui.div().flex_row().gap(5).w_full()
  for n in 2..<=6 {
    let active = n == current
    let ok = valid.contains(n)
    row.child(
      @gpui.div()
      .flex_row()
      .grow(1.0)
      .py(4)
      .rounded(6)
      .bg(if active { "#2563eb" } else if ok { "#1e293b" } else { "#0b1220" })
      .hover_bg(if active { "#1d4ed8" } else { "#334155" })
      .border(
        1,
        if active {
          "#60a5fa"
        } else if ok {
          "#334155"
        } else {
          "#1e293b"
        },
      )
      .items_center()
      .justify_center()
      .cursor_pointer()
      .on_click(fn(_) { on_pick(n) })
      .child(
        @gpui.text(n.to_string())
        .text_size(11)
        .text_color(
          if active {
            "#ffffff"
          } else if ok {
            "#e2e8f0"
          } else {
            "#475569"
          },
        )
        .font_weight(700),
      ),
    )
    |> ignore
  }
  row
}

///|
fn render_params_section(state : ActuatorState) -> @gpui.Node {
  let box = @gpui.div().flex_col().gap(3).w_full()
  match state.kind {
    @components.GearboxStageKind::Planetary => {
      let valid = @wolfrom.wolfrom_possible_planets(
        state.plan_sun_teeth,
        state.plan_planet_teeth,
        state.plan_sun_teeth + 2 * state.plan_planet_teeth,
      )
      box
      .child(
        stepper_row(
          "Module (mm)",
          fmt2(state.plan_module_mm),
          fn() {
            if state.plan_module_mm > 0.65 {
              state.plan_module_mm = (state.plan_module_mm - 0.1).max(0.6)
            }
          },
          fn() { state.plan_module_mm = (state.plan_module_mm + 0.1).min(3.5) },
        ),
      )
      .child(
        stepper_row(
          "Sun Teeth (Zs)",
          state.plan_sun_teeth.to_string(),
          fn() {
            if state.plan_sun_teeth > 8 {
              state.plan_sun_teeth = state.plan_sun_teeth - 1
            }
          },
          fn() {
            if state.plan_sun_teeth < 48 {
              state.plan_sun_teeth = state.plan_sun_teeth + 1
            }
          },
        ),
      )
      .child(
        stepper_row(
          "Planet Teeth (Zp)",
          state.plan_planet_teeth.to_string(),
          fn() {
            if state.plan_planet_teeth > 8 {
              state.plan_planet_teeth = state.plan_planet_teeth - 1
            }
          },
          fn() {
            if state.plan_planet_teeth < 40 {
              state.plan_planet_teeth = state.plan_planet_teeth + 1
            }
          },
        ),
      )
      .child(
        stepper_row(
          "Face Width (mm)",
          fmt1(state.plan_gear_len_mm),
          fn() {
            if state.plan_gear_len_mm > 6.0 {
              state.plan_gear_len_mm = state.plan_gear_len_mm - 1.0
            }
          },
          fn() {
            if state.plan_gear_len_mm < 24.0 {
              state.plan_gear_len_mm = state.plan_gear_len_mm + 1.0
            }
          },
        ),
      )
      .child(
        @gpui.div()
        .flex_col()
        .gap(3)
        .pt(2)
        .child(section_header("PLANET COUNT (2–6)"))
        .child(
          planet_count_bar(state.plan_planet_count, valid, fn(n) {
            let (zs, zp) = fit_planets(
              state.plan_sun_teeth,
              state.plan_planet_teeth,
              n,
            )
            state.plan_sun_teeth = zs
            state.plan_planet_teeth = zp
            state.plan_planet_count = n
          }),
        ),
      )
      |> ignore
    }
    @components.GearboxStageKind::SteppedPlanetary => {
      let valid = @wolfrom.wolfrom_possible_planets(
        state.step_sun_teeth,
        state.step_p1_teeth,
        state.step_sun_teeth + state.step_p1_teeth + state.step_p2_teeth,
      )
      box
      .child(
        stepper_row(
          "Module (mm)",
          fmt2(state.step_module_mm),
          fn() {
            if state.step_module_mm > 0.65 {
              state.step_module_mm = (state.step_module_mm - 0.1).max(0.6)
            }
          },
          fn() { state.step_module_mm = (state.step_module_mm + 0.1).min(3.0) },
        ),
      )
      .child(
        stepper_row(
          "Sun Teeth (Zs)",
          state.step_sun_teeth.to_string(),
          fn() {
            if state.step_sun_teeth > 8 {
              state.step_sun_teeth = state.step_sun_teeth - 1
            }
          },
          fn() {
            if state.step_sun_teeth < 36 {
              state.step_sun_teeth = state.step_sun_teeth + 1
            }
          },
        ),
      )
      .child(
        stepper_row(
          "Planet Tier-1 (Zp1)",
          state.step_p1_teeth.to_string(),
          fn() {
            if state.step_p1_teeth > 10 {
              state.step_p1_teeth = state.step_p1_teeth - 1
            }
          },
          fn() {
            if state.step_p1_teeth < 36 {
              state.step_p1_teeth = state.step_p1_teeth + 1
            }
          },
        ),
      )
      .child(
        stepper_row(
          "Planet Tier-2 (Zp2)",
          state.step_p2_teeth.to_string(),
          fn() {
            if state.step_p2_teeth > 8 {
              state.step_p2_teeth = state.step_p2_teeth - 1
            }
          },
          fn() {
            if state.step_p2_teeth < 30 {
              state.step_p2_teeth = state.step_p2_teeth + 1
            }
          },
        ),
      )
      .child(
        @gpui.div()
        .flex_col()
        .gap(3)
        .pt(2)
        .child(section_header("PLANET COUNT (2–6)"))
        .child(
          planet_count_bar(state.step_planet_count, valid, fn(n) {
            state.step_planet_count = n
          }),
        ),
      )
      |> ignore
    }
    @components.GearboxStageKind::Wolfrom => {
      let valid = @wolfrom.wolfrom_possible_planets(
        state.wolf_sun_teeth,
        state.wolf_planet_teeth,
        state.wolf_sun_teeth + 2 * state.wolf_planet_teeth,
      )
      box
      .child(
        stepper_row(
          "Module (mm)",
          fmt2(state.wolf_module_mm),
          fn() {
            if state.wolf_module_mm > 0.65 {
              state.wolf_module_mm = (state.wolf_module_mm - 0.1).max(0.6)
            }
          },
          fn() { state.wolf_module_mm = (state.wolf_module_mm + 0.1).min(3.0) },
        ),
      )
      .child(
        stepper_row(
          "Sun Teeth (Zs)",
          state.wolf_sun_teeth.to_string(),
          fn() {
            if state.wolf_sun_teeth > 8 {
              state.wolf_sun_teeth = state.wolf_sun_teeth - 1
            }
          },
          fn() {
            if state.wolf_sun_teeth < 48 {
              state.wolf_sun_teeth = state.wolf_sun_teeth + 1
            }
          },
        ),
      )
      .child(
        stepper_row(
          "Planet Teeth (Zp)",
          state.wolf_planet_teeth.to_string(),
          fn() {
            if state.wolf_planet_teeth > 8 {
              state.wolf_planet_teeth = state.wolf_planet_teeth - 1
            }
          },
          fn() {
            if state.wolf_planet_teeth < 36 {
              state.wolf_planet_teeth = state.wolf_planet_teeth + 1
            }
          },
        ),
      )
      .child(
        stepper_row(
          "Ring Diff (dZr)",
          state.wolf_ring_diff.to_string(),
          fn() {
            let s = state.wolf_planet_count
            let next = state.wolf_ring_diff - s
            let next = if next == 0 { -s } else { next }
            if next >= -3 * s {
              state.wolf_ring_diff = next
            }
          },
          fn() {
            let s = state.wolf_planet_count
            let next = state.wolf_ring_diff + s
            let next = if next == 0 { s } else { next }
            if next <= 3 * s {
              state.wolf_ring_diff = next
            }
          },
        ),
      )
      .child(
        @gpui.div()
        .flex_col()
        .gap(3)
        .pt(2)
        .child(section_header("PLANET COUNT (2–6)"))
        .child(
          planet_count_bar(state.wolf_planet_count, valid, fn(n) {
            let (zs, zp) = fit_planets(
              state.wolf_sun_teeth,
              state.wolf_planet_teeth,
              n,
            )
            state.wolf_sun_teeth = zs
            state.wolf_planet_teeth = zp
            state.wolf_planet_count = n
            if state.wolf_ring_diff % n != 0 {
              state.wolf_ring_diff = if state.wolf_ring_diff < 0 {
                -n
              } else {
                n
              }
            }
          }),
        ),
      )
      |> ignore
    }
    @components.GearboxStageKind::Cycloidal =>
      box
      .child(
        stepper_row(
          "Lobes (N)",
          state.cyc_lobes.to_string(),
          fn() {
            if state.cyc_lobes > 5 {
              state.cyc_lobes = state.cyc_lobes - 1
            }
          },
          fn() {
            if state.cyc_lobes < 29 {
              state.cyc_lobes = state.cyc_lobes + 1
            }
          },
        ),
      )
      .child(
        stepper_row(
          "Pin Circle R (mm)",
          fmt1(state.cyc_pin_circle_mm),
          fn() {
            if state.cyc_pin_circle_mm > 22.0 {
              state.cyc_pin_circle_mm = state.cyc_pin_circle_mm - 2.0
            }
          },
          fn() {
            if state.cyc_pin_circle_mm < 64.0 {
              state.cyc_pin_circle_mm = state.cyc_pin_circle_mm + 2.0
            }
          },
        ),
      )
      .child(
        stepper_row(
          "Eccentricity (mm)",
          fmt2(state.cyc_ecc_mm),
          fn() {
            if state.cyc_ecc_mm > 0.6 {
              state.cyc_ecc_mm = (state.cyc_ecc_mm - 0.25).max(0.5)
            }
          },
          fn() {
            if state.cyc_ecc_mm < 3.5 {
              state.cyc_ecc_mm = state.cyc_ecc_mm + 0.25
            }
          },
        ),
      )
      .child(
        stepper_row(
          "Ring Pin R (mm)",
          fmt1(state.cyc_ring_pin_mm),
          fn() {
            if state.cyc_ring_pin_mm > 1.5 {
              state.cyc_ring_pin_mm = state.cyc_ring_pin_mm - 0.5
            }
          },
          fn() {
            if state.cyc_ring_pin_mm < 6.0 {
              state.cyc_ring_pin_mm = state.cyc_ring_pin_mm + 0.5
            }
          },
        ),
      )
      .child(
        stepper_row(
          "Balanced Disks",
          state.cyc_disks.to_string(),
          fn() { state.cyc_disks = 1 },
          fn() { state.cyc_disks = 2 },
        ),
      )
      |> ignore
    @components.GearboxStageKind::Harmonic =>
      box
      .child(
        stepper_row(
          "Module (mm)",
          fmt2(state.harm_module_mm),
          fn() {
            if state.harm_module_mm > 0.45 {
              state.harm_module_mm = (state.harm_module_mm - 0.1).max(0.4)
            }
          },
          fn() {
            if state.harm_module_mm < 2.0 {
              state.harm_module_mm = state.harm_module_mm + 0.1
            }
          },
        ),
      )
      .child(
        stepper_row(
          "Flexspline Teeth",
          state.harm_flex_teeth.to_string(),
          fn() {
            if state.harm_flex_teeth > 36 {
              state.harm_flex_teeth = state.harm_flex_teeth - 2
            }
          },
          fn() {
            if state.harm_flex_teeth < 120 {
              state.harm_flex_teeth = state.harm_flex_teeth + 2
            }
          },
        ),
      )
      .child(
        stepper_row(
          "Tooth Diff (dZ)",
          state.harm_tooth_diff.to_string(),
          fn() { state.harm_tooth_diff = 2 },
          fn() { state.harm_tooth_diff = 4 },
        ),
      )
      .child(
        stepper_row(
          "Gear Width (mm)",
          fmt1(state.harm_gear_len_mm),
          fn() {
            if state.harm_gear_len_mm > 6.0 {
              state.harm_gear_len_mm = state.harm_gear_len_mm - 1.0
            }
          },
          fn() {
            if state.harm_gear_len_mm < 24.0 {
              state.harm_gear_len_mm = state.harm_gear_len_mm + 1.0
            }
          },
        ),
      )
      .child(
        stepper_row(
          "Flex Wall (mm)",
          fmt1(state.harm_wall_mm),
          fn() {
            if state.harm_wall_mm > 0.7 {
              state.harm_wall_mm = state.harm_wall_mm - 0.2
            }
          },
          fn() {
            if state.harm_wall_mm < 3.0 {
              state.harm_wall_mm = state.harm_wall_mm + 0.2
            }
          },
        ),
      )
      |> ignore
    @components.GearboxStageKind::FlatHarmonic =>
      box
      .child(
        stepper_row(
          "Module (mm)",
          fmt2(state.fharm_module_mm),
          fn() {
            if state.fharm_module_mm > 0.45 {
              state.fharm_module_mm = (state.fharm_module_mm - 0.1).max(0.4)
            }
          },
          fn() {
            if state.fharm_module_mm < 2.0 {
              state.fharm_module_mm = state.fharm_module_mm + 0.1
            }
          },
        ),
      )
      .child(
        stepper_row(
          "Flexspline Teeth",
          state.fharm_flex_teeth.to_string(),
          fn() {
            if state.fharm_flex_teeth > 36 {
              state.fharm_flex_teeth = state.fharm_flex_teeth - 2
            }
          },
          fn() {
            if state.fharm_flex_teeth < 120 {
              state.fharm_flex_teeth = state.fharm_flex_teeth + 2
            }
          },
        ),
      )
      .child(
        stepper_row(
          "Tooth Diff (dZ)",
          state.fharm_tooth_diff.to_string(),
          fn() { state.fharm_tooth_diff = 2 },
          fn() { state.fharm_tooth_diff = 4 },
        ),
      )
      .child(
        stepper_row(
          "Ring Length (mm)",
          fmt1(state.fharm_ring_len_mm),
          fn() {
            if state.fharm_ring_len_mm > 6.0 {
              state.fharm_ring_len_mm = state.fharm_ring_len_mm - 1.0
            }
          },
          fn() {
            if state.fharm_ring_len_mm < 22.0 {
              state.fharm_ring_len_mm = state.fharm_ring_len_mm + 1.0
            }
          },
        ),
      )
      .child(
        stepper_row(
          "Flex Wall (mm)",
          fmt1(state.fharm_wall_mm),
          fn() {
            if state.fharm_wall_mm > 0.7 {
              state.fharm_wall_mm = state.fharm_wall_mm - 0.2
            }
          },
          fn() {
            if state.fharm_wall_mm < 3.0 {
              state.fharm_wall_mm = state.fharm_wall_mm + 0.2
            }
          },
        ),
      )
      |> ignore
  }
  box
}

///|
fn render_legend(kind : @components.GearboxStageKind) -> @gpui.Node {
  let row = @gpui.div()
    .named(LEGEND_ROW_ID)
    .capture_bounds()
    .flex_row()
    .gap(14)
    .items_center()
    .justify_center()
  match kind {
    @components.GearboxStageKind::Planetary =>
      row
      .child(
        @gpui.text_view("● Sun")
        .text_size(12)
        .text_color("#fb923c")
        .font_weight(600),
      )
      .child(
        @gpui.text_view("● Planets")
        .text_size(12)
        .text_color("#4ade80")
        .font_weight(600),
      )
      .child(
        @gpui.text_view("● Fixed Ring")
        .text_size(12)
        .text_color("#38bdf8")
        .font_weight(600),
      )
      .child(
        @gpui.text_view("● Carrier Out")
        .text_size(12)
        .text_color("#fbbf24")
        .font_weight(600),
      )
      |> ignore
    @components.GearboxStageKind::SteppedPlanetary =>
      row
      .child(
        @gpui.text_view("● Sun")
        .text_size(12)
        .text_color("#fb923c")
        .font_weight(600),
      )
      .child(
        @gpui.text_view("● Tier-1")
        .text_size(12)
        .text_color("#4ade80")
        .font_weight(600),
      )
      .child(
        @gpui.text_view("● Tier-2")
        .text_size(12)
        .text_color("#2dd4bf")
        .font_weight(600),
      )
      .child(
        @gpui.text_view("● Fixed Ring")
        .text_size(12)
        .text_color("#38bdf8")
        .font_weight(600),
      )
      .child(
        @gpui.text_view("● Out")
        .text_size(12)
        .text_color("#fbbf24")
        .font_weight(600),
      )
      |> ignore
    @components.GearboxStageKind::Wolfrom =>
      row
      .child(
        @gpui.text_view("● Sun")
        .text_size(12)
        .text_color("#fb923c")
        .font_weight(600),
      )
      .child(
        @gpui.text_view("● Planets")
        .text_size(12)
        .text_color("#4ade80")
        .font_weight(600),
      )
      .child(
        @gpui.text_view("● Fixed Ring")
        .text_size(12)
        .text_color("#38bdf8")
        .font_weight(600),
      )
      .child(
        @gpui.text_view("● Output Ring")
        .text_size(12)
        .text_color("#fbbf24")
        .font_weight(600),
      )
      |> ignore
    @components.GearboxStageKind::Cycloidal =>
      row
      .child(
        @gpui.text_view("● Ecc. Cam")
        .text_size(12)
        .text_color("#fb923c")
        .font_weight(600),
      )
      .child(
        @gpui.text_view("● Cycloid Disk")
        .text_size(12)
        .text_color("#4ade80")
        .font_weight(600),
      )
      .child(
        @gpui.text_view("● Ring Pins")
        .text_size(12)
        .text_color("#38bdf8")
        .font_weight(600),
      )
      .child(
        @gpui.text_view("● Output Pins")
        .text_size(12)
        .text_color("#fbbf24")
        .font_weight(600),
      )
      |> ignore
    @components.GearboxStageKind::Harmonic =>
      row
      .child(
        @gpui.text_view("● Wave Gen")
        .text_size(12)
        .text_color("#fb923c")
        .font_weight(600),
      )
      .child(
        @gpui.text_view("● Flexspline")
        .text_size(12)
        .text_color("#4ade80")
        .font_weight(600),
      )
      .child(
        @gpui.text_view("● Circular Spline")
        .text_size(12)
        .text_color("#38bdf8")
        .font_weight(600),
      )
      .child(
        @gpui.text_view("● Out")
        .text_size(12)
        .text_color("#fbbf24")
        .font_weight(600),
      )
      |> ignore
    @components.GearboxStageKind::FlatHarmonic =>
      row
      .child(
        @gpui.text_view("● Wave Gen")
        .text_size(12)
        .text_color("#fb923c")
        .font_weight(600),
      )
      .child(
        @gpui.text_view("● Flexspline")
        .text_size(12)
        .text_color("#4ade80")
        .font_weight(600),
      )
      .child(
        @gpui.text_view("● Fixed Spline")
        .text_size(12)
        .text_color("#38bdf8")
        .font_weight(600),
      )
      .child(
        @gpui.text_view("● Output Spline")
        .text_size(12)
        .text_color("#fbbf24")
        .font_weight(600),
      )
      |> ignore
  }
  row
}

///|
fn render_view(state : ActuatorState) -> @gpui.Node {
  let stages = state.stages()
  let mut total_signed_red = 1.0
  let mut total_eff = 1.0
  for s in stages {
    total_signed_red = total_signed_red * s.signed_reduction()
    total_eff = total_eff * s.efficiency()
  }
  let ratio_mag = total_signed_red.abs()
  let nema_motor = @components.nema_preset(state.motor_preset)
  let bldc_motor = match @components.bldc_preset(state.motor_preset) {
    Some(m) => Some(m)
    None =>
      match nema_motor {
        Some(_) => None
        None => @components.bldc_preset("5010_360kv")
      }
  }
  let (no_load_motor_rpm, rated_nm, peak_nm, motor_info) = match
    (bldc_motor, nema_motor) {
    (Some(m), _) => {
      let kt = @components.bldc_torque_constant(m)
      (
        m.kv * m.voltage_v,
        kt * m.current_rated_a * ratio_mag * total_eff,
        kt * m.current_peak_a * ratio_mag * total_eff,
        "Ø\{fmt1(m.diameter_mm)}×\{fmt1(m.body_length_mm)} mm · \{fmt1(m.kv)} KV · \{fmt1(m.voltage_v)}V · \{fmt1(m.mass_g)}g · $\{fmt1(m.cost_usd)}",
      )
    }
    (None, Some(n)) => {
      let rated_nm = n.torque_rated_nm * ratio_mag * total_eff
      let peak_nm = rated_nm * (n.current_stall_a / n.current_rated_a)
      (
        n.max_vel_rad_s * 60.0 / (2.0 * @math.PI),
        rated_nm,
        peak_nm,
        "\{n.designation} \{fmt1(n.frame_mm)}×\{fmt1(n.frame_mm)}×\{fmt1(n.body_length_mm)} mm · Ø\{fmt1(n.shaft_diameter_mm)} shaft · \{fmt1(n.voltage_v)}V \{fmt1(n.current_rated_a)}A · \{n.driver} · $\{fmt1(n.cost_usd)}",
      )
    }
    (None, None) => (0.0, 0.0, 0.0, "")
  }
  let out_rpm = if ratio_mag > 1.0e-6 {
    no_load_motor_rpm / ratio_mag
  } else {
    0.0
  }
  let is_pip = state.supports_elbows() && state.num_elbows > 0

  // Motor preset buttons: BLDC row plus two NEMA rows.
  let motor_row = @gpui.div().flex_row().flex_wrap().gap(4).w_full()
  let motor_items : Array[(String, String)] = [
    ("5010_360kv", "5010"),
    ("5008_335kv", "5008"),
    ("5208_180kv", "5208"),
    ("5065_270kv", "5065"),
    ("6354_190kv", "6354"),
    ("a12", "A12"),
  ]
  for item in motor_items {
    let (id, short_label) = item
    motor_row.child(
      pill_button(
        short_label,
        state.motor_preset == id,
        fn() {
          state.motor_preset = id
          state.status = "Selected BLDC motor: " + id
        },
        grow=true,
      ),
    )
    |> ignore
  }
  let nema_row1 = @gpui.div().flex_row().flex_wrap().gap(4).w_full()
  let nema_row2 = @gpui.div().flex_row().flex_wrap().gap(4).w_full()
  let nema_items : Array[(String, String)] = [
    ("nema8", "NEMA8"),
    ("nema11", "NEMA11"),
    ("nema14", "NEMA14"),
    ("nema17", "NEMA17"),
    ("nema23", "NEMA23"),
    ("nema24", "NEMA24"),
    ("nema34", "NEMA34"),
    ("nema42", "NEMA42"),
  ]
  for i in 0..<nema_items.length() {
    let (id, label) = nema_items[i]
    let button = pill_button(
      label,
      state.motor_preset == id,
      fn() {
        state.motor_preset = id
        state.status = "Selected NEMA stepper: " + id
      },
      grow=true,
    )
    if i < 4 {
      nema_row1.child(button) |> ignore
    } else {
      nema_row2.child(button) |> ignore
    }
  }

  // Topology buttons (2 rows of 3)
  let topo_row1 = @gpui.div()
    .flex_row()
    .flex_wrap()
    .gap(5)
    .w_full()
    .child(
      pill_button(
        "Planetary",
        state.kind == @components.GearboxStageKind::Planetary,
        fn() {
          state.kind = @components.GearboxStageKind::Planetary
          state.status = "Topology: Standard Planetary"
        },
        grow=true,
      ),
    )
    .child(
      pill_button(
        "Stepped",
        state.kind == @components.GearboxStageKind::SteppedPlanetary,
        fn() {
          state.kind = @components.GearboxStageKind::SteppedPlanetary
          state.status = "Topology: Stepped Compound Planetary"
        },
        grow=true,
      ),
    )
    .child(
      pill_button(
        "Wolfrom",
        state.kind == @components.GearboxStageKind::Wolfrom,
        fn() {
          state.kind = @components.GearboxStageKind::Wolfrom
          state.status = "Topology: Wolfrom (3K) Differential"
        },
        grow=true,
      ),
    )

  let topo_row2 = @gpui.div()
    .flex_row()
    .flex_wrap()
    .gap(5)
    .w_full()
    .child(
      pill_button(
        "Cycloidal",
        state.kind == @components.GearboxStageKind::Cycloidal,
        fn() {
          state.kind = @components.GearboxStageKind::Cycloidal
          state.status = "Topology: Cycloidal Drive"
        },
        grow=true,
      ),
    )
    .child(
      pill_button(
        "Harmonic",
        state.kind == @components.GearboxStageKind::Harmonic,
        fn() {
          state.kind = @components.GearboxStageKind::Harmonic
          state.status = "Topology: Cup Harmonic Strain-Wave"
        },
        grow=true,
      ),
    )
    .child(
      pill_button(
        "Flat Harm.",
        state.kind == @components.GearboxStageKind::FlatHarmonic,
        fn() {
          state.kind = @components.GearboxStageKind::FlatHarmonic
          state.status = "Topology: Flat / Pancake Harmonic"
        },
        grow=true,
      ),
    )

  // Actuator hardware options
  let opts_row = @gpui.div()
    .flex_row()
    .flex_wrap()
    .gap(5)
    .w_full()
    .child(
      pill_button(
        if state.num_stages == 1 {
          "1 Stage"
        } else {
          "2 Stages"
        },
        state.num_stages == 2,
        fn() {
          state.num_stages = if state.num_stages == 1 { 2 } else { 1 }
          state.status = "Stacked stages: \{state.num_stages}"
        },
        grow=true,
      ),
    )
    .child(
      pill_button(
        "Hub",
        state.output_hub,
        fn() { state.output_hub = !state.output_hub },
        grow=true,
      ),
    )
    .child(
      pill_button(
        "Inserts",
        state.heat_set_inserts,
        fn() { state.heat_set_inserts = !state.heat_set_inserts },
        grow=true,
      ),
    )
    .child(
      pill_button(
        "Moteus",
        state.moteus_shroud,
        fn() { state.moteus_shroud = !state.moteus_shroud },
        grow=true,
      ),
    )

  let telemetry = @gpui.div()
    .flex_col()
    .w_full()
    .p(10)
    .rounded(10)
    .bg("#0b1220")
    .border(1, "#1e293b")
    .gap(1)
    .child(
      metric_row(
        "Total Reduction",
        "\{fmt2(total_signed_red)} : 1",
        color="#38bdf8",
      ),
    )
    .child(
      metric_row(
        "Efficiency",
        "\{fmt1(total_eff * 100.0)}%",
        color=if total_eff >= 0.8 { "#4ade80" } else { "#fbbf24" },
      ),
    )
    .child(metric_row("No-Load Speed", "\{fmt1(out_rpm)} RPM"))
    .child(
      metric_row(
        "Rated / Peak Torque",
        "\{fmt1(rated_nm)} / \{fmt1(peak_nm)} N·m",
        color="#fbbf24",
      ),
    )
    .child(
      metric_row(
        "Build Style",
        if is_pip {
          "Print-in-Place"
        } else {
          "Axially Assembled"
        },
        color=if is_pip { "#fbbf24" } else { "#4ade80" },
      ),
    )

  let sidebar = @gpui.div()
    .flex_col()
    .w(SIDEBAR_WIDTH)
    .h_full()
    .p(SIDEBAR_PADDING)
    .bg("#0f172a")
    .border_right(1)
    .border_color("#1e293b")
    .child(
      @gpui.div()
      .named(SIDEBAR_CONTENT_ID)
      .capture_bounds()
      .flex_col()
      .w_full()
      .gap(8)
      .child(
        @gpui.div()
        .flex_col()
        .gap(1)
        .child(
          @gpui.text_view("Actuator & Gearbox Studio")
          .text_size(18)
          .text_color("#f8fafc")
          .font_weight(700),
        )
        .child(
          @gpui.text_view("Native MoonBit GPUI · gmlewis/cad")
          .text_size(11)
          .text_color("#64748b"),
        ),
      )
      .child(
        @gpui.div()
        .flex_col()
        .gap(4)
        .w_full()
        .child(section_header("BLDC MOTOR PRESET"))
        .child(motor_row)
        .child(section_header("NEMA STEPPER PRESET"))
        .child(nema_row1)
        .child(nema_row2)
        .child(@gpui.text_view(motor_info).text_size(10).text_color("#94a3b8")),
      )
      .child(
        @gpui.div()
        .flex_col()
        .gap(4)
        .w_full()
        .child(section_header("GEARBOX TOPOLOGY"))
        .child(topo_row1)
        .child(topo_row2)
        .child(goal_button(state)),
      )
      .child(
        @gpui.div()
        .flex_col()
        .gap(2)
        .w_full()
        .child(section_header("STAGE PARAMETERS"))
        .child(render_params_section(state))
        .child(render_elbows_row(state)),
      )
      .child(
        @gpui.div()
        .flex_col()
        .gap(4)
        .w_full()
        .child(section_header("ACTUATOR OPTIONS"))
        .child(opts_row),
      )
      .child(telemetry)
      .child(
        @gpui.div()
        .flex_col()
        .gap(6)
        .w_full()
        .pt(2)
        .child(
          @gpui.div()
          .flex_row()
          .gap(6)
          .w_full()
          .child(
            @gpui.div()
            .flex_row()
            .grow(1.0)
            .py(8)
            .rounded(8)
            .bg("#10b981")
            .hover_bg("#059669")
            .border(1, "#34d399")
            .items_center()
            .justify_center()
            .cursor_pointer()
            .on_click(fn(_) {
              let suggested = "actuator-\{state.motor_preset}-\{state.kind_slug()}.step"
              @gpui.new_path(
                request_id=SAVE_STEP_ID,
                directory=state.export_directory(),
                suggested_name=suggested,
              )
            })
            .child(
              @gpui.text("Export STEP…")
              .text_size(12)
              .text_color("#022c22")
              .font_weight(700),
            ),
          )
          .child(
            @gpui.div()
            .flex_row()
            .grow(1.0)
            .py(8)
            .rounded(8)
            .bg("#0284c7")
            .hover_bg("#0369a1")
            .border(1, "#38bdf8")
            .items_center()
            .justify_center()
            .cursor_pointer()
            .on_click(fn(_) {
              let suggested = "actuator-\{state.motor_preset}-\{state.kind_slug()}.3mf"
              @gpui.new_path(
                request_id=SAVE_3MF_ID,
                directory=state.export_directory(),
                suggested_name=suggested,
              )
            })
            .child(
              @gpui.text("Export 3MF…")
              .text_size(12)
              .text_color("#f0f9ff")
              .font_weight(700),
            ),
          ),
        )
        .child(
          @gpui.div()
          .flex_row()
          .w_full()
          .py(7)
          .rounded(8)
          .bg("#1e293b")
          .hover_bg("#334155")
          .border(1, "#475569")
          .items_center()
          .justify_center()
          .cursor_pointer()
          .on_click(fn(_) {
            let suggested = "actuator-\{state.motor_preset}-\{state.kind_slug()}.mbtx"
            @gpui.new_path(
              request_id=SAVE_MBT_ID,
              directory=state.export_directory(),
              suggested_name=suggested,
            )
          })
          .child(
            @gpui.text("Export MBTX…")
            .text_size(12)
            .text_color("#e2e8f0")
            .font_weight(600),
          ),
        )
        .child(
          @gpui.div()
          .flex_row()
          .gap(6)
          .w_full()
          .child(
            @gpui.div()
            .flex_row()
            .grow(1.0)
            .py(8)
            .rounded(8)
            .bg("#1e293b")
            .hover_bg("#334155")
            .border(1, "#475569")
            .items_center()
            .justify_center()
            .cursor_pointer()
            .on_click(fn(_) {
              let suggested = "actuator-\{state.motor_preset}-\{state.kind_slug()}-exploded.step"
              @gpui.new_path(
                request_id=SAVE_EXPLODED_ID,
                directory=state.export_directory(),
                suggested_name=suggested,
              )
            })
            .child(
              @gpui.text("Exploded STEP…")
              .text_size(12)
              .text_color("#e2e8f0")
              .font_weight(600),
            ),
          )
          .child(
            @gpui.div()
            .flex_row()
            .grow(1.0)
            .py(8)
            .rounded(8)
            .bg("#1e293b")
            .hover_bg("#334155")
            .border(1, "#475569")
            .items_center()
            .justify_center()
            .cursor_pointer()
            .on_click(fn(_) {
              let suggested = "actuator-\{state.motor_preset}-\{state.kind_slug()}-gearbox-only.step"
              @gpui.new_path(
                request_id=SAVE_GEARBOX_ID,
                directory=state.export_directory(),
                suggested_name=suggested,
              )
            })
            .child(
              @gpui.text("Gearbox Only STEP…")
              .text_size(12)
              .text_color("#e2e8f0")
              .font_weight(600),
            ),
          ),
        )
        .child(render_printable_row(state)),
      ),
    )

  let transport_bar = @gpui.div()
    .named(TRANSPORT_ROW_ID)
    .capture_bounds()
    .flex_row()
    .gap(6)
    .items_center()
    .justify_center()
    .child(
      pill_button(
        if state.playing {
          "⏸ Pause"
        } else {
          "▶ Spin"
        },
        !state.playing,
        fn() {
          state.playing = !state.playing
          if state.playing {
            @gpui.after(16UL, ANIM_TIMER_ID)
          }
        },
      ),
    )
    .child(
      pill_button("0.5×", state.speed_mult == 0.5, fn() {
        state.speed_mult = 0.5
      }),
    )
    .child(
      pill_button("1×", state.speed_mult == 1.0, fn() {
        state.speed_mult = 1.0
      }),
    )
    .child(
      pill_button("2×", state.speed_mult == 2.0, fn() {
        state.speed_mult = 2.0
      }),
    )
    .child(
      pill_button("↺ Reset", false, fn() { state.input_angle_rad = 0.0 }),
    )

  let main_bounds = @gpui.node_bounds(MAIN_PANE_ID)
  let legend_bounds = @gpui.node_bounds(LEGEND_ROW_ID)
  let transport_bounds = @gpui.node_bounds(TRANSPORT_ROW_ID)
  let status_bounds = @gpui.node_bounds(STATUS_ROW_ID)
  let chrome_h = 2.0 * MAIN_PANE_PADDING.to_double() +
    3.0 * MAIN_PANE_GAP.to_double() +
    legend_bounds.height +
    transport_bounds.height +
    status_bounds.height
  let have_layout = main_bounds.width > 0.0 &&
    main_bounds.height > 0.0 &&
    legend_bounds.height > 0.0 &&
    transport_bounds.height > 0.0 &&
    status_bounds.height > 0.0
  let canvas_size = if have_layout {
    let avail_w = main_bounds.width - 2.0 * MAIN_PANE_PADDING.to_double() - 8.0
    let avail_h = main_bounds.height - chrome_h - 8.0
    let side = if avail_w < avail_h { avail_w } else { avail_h }
    if side >= 8.0 {
      side.to_int()
    } else {
      8
    }
  } else {
    CANVAS_SIZE
  }

  let main_pane = @gpui.div()
    .named(MAIN_PANE_ID)
    .capture_bounds()
    .flex_col()
    .grow(1.0)
    .h_full()
    .p(MAIN_PANE_PADDING)
    .gap(MAIN_PANE_GAP)
    .items_center()
    .justify_center()
    .bg("#020617")
    .child(render_legend(state.kind))
    .child(
      @gpui.div()
      .named(CANVAS_BOX_ID)
      .capture_bounds()
      .flex_row()
      .items_center()
      .justify_center()
      .child(render_stage_canvas(state, canvas_size)),
    )
    .child(transport_bar)
    .child(
      @gpui.div()
      .named(STATUS_ROW_ID)
      .capture_bounds()
      .flex_row()
      .gap(8)
      .items_center()
      .justify_center()
      .child(@gpui.text_view(state.status).text_size(11).text_color("#94a3b8"))
      .child(
        @gpui.div()
        .flex_row()
        .items_center()
        .justify_center()
        .px(8)
        .py(3)
        .rounded(6)
        .bg("#1e293b")
        .hover_bg("#334155")
        .border(1, "#334155")
        .cursor_pointer()
        .on_click(fn(_) { @gpui.write_clipboard(state.status) })
        .child(
          @gpui.text("Copy")
          .text_size(11)
          .text_color("#cbd5e1")
          .font_weight(600),
        ),
      ),
    )

  @gpui.div()
  .flex_row()
  .w_full()
  .h_full()
  .bg("#020617")
  .child(sidebar)
  .child(main_pane)
}

///|
fn actuator_studio_help() -> String {
  let lines : Array[String] = [
    "Actuator & Gearbox Studio — interactive designer for motorized gearboxes.",
    "", "Usage:", "  tools/actuator-studio/run.sh [options]", "", "Options:", "  -h, --help                 Show this help and exit",
    "  --kind <topology>          planetary, stepped, wolfrom, cycloidal, harmonic, or flat-harmonic",
    "  --motor <preset>           BLDC preset (5010_360kv, ..., a12) or NEMA preset (nema8..nema42)",
    "  --angle <radians>          Initial input angle in radians", "  --export-step <file>       Write assembled ISO 10303-21 STEP",
    "  --export-3mf <file>        Write OrcaSlicer-ready 3MF", "  --export-mbtx <file>       Write standalone MoonBit .mbtx script",
    "  --export-exploded <file>   Write exploded STEP", "  --export-gearbox <file>    Write gear-train-only STEP",
    "  --export-cartridge <dir>   Write printable snap-cartridge halves", "  --export-svg <file>        Write canvas SVG",
    "  --export-gifs              Capture and export topology GIFs (requires a GUI session)",
    "  --out-dir <dir>            Output directory for --export-gifs", "  --target-mb <mb>           GIF size budget in MiB for --export-gifs",
    "  --repo-root <dir>          Repository root (set automatically by run.sh)",
    "  --export-dir <dir>         Initial save-dialog directory (set by run.sh to the caller's pwd)",
  ]
  lines.join("\n")
}

///|
fn main {
  let state = ActuatorState::new()
  let args = @env.args()
  let mut show_help = false
  for i in 1..<args.length() {
    if args[i] == "-h" || args[i] == "--help" {
      show_help = true
    }
  }
  if show_help {
    println(actuator_studio_help())
    return
  }
  let exe_path = if args.length() > 0 { args[0] } else { "" }
  let mut run_job_path = ""
  let mut job_result_path = ""
  let mut export_path = ""
  let mut export_3mf = ""
  let mut export_mbtx = ""
  let mut export_exploded = false
  let mut export_gearbox = false
  let mut export_cartridge = ""
  let mut export_svg = ""
  let mut export_gifs = false
  let mut out_dir = ""
  let mut target_mb = 3.0
  let mut kind_given = false
  for i in 1..<args.length() {
    if args[i] == "--kind" && i + 1 < args.length() {
      kind_given = true
      match args[i + 1] {
        "planetary" => state.kind = @components.GearboxStageKind::Planetary
        "stepped" => state.kind = @components.GearboxStageKind::SteppedPlanetary
        "wolfrom" => state.kind = @components.GearboxStageKind::Wolfrom
        "cycloidal" => state.kind = @components.GearboxStageKind::Cycloidal
        "harmonic" => state.kind = @components.GearboxStageKind::Harmonic
        "flat-harmonic" =>
          state.kind = @components.GearboxStageKind::FlatHarmonic
        _ => ()
      }
    } else if args[i] == "--motor" && i + 1 < args.length() {
      let name = args[i + 1]
      if @components.bldc_preset(name) is None &&
        @components.nema_preset(name) is None {
        abort(
          "unknown motor preset '" +
          name +
          "'; choose a BLDC preset (" +
          @components.bldc_preset_names().join(", ") +
          ", a12) or a NEMA preset (" +
          @components.nema_preset_names().join(", ") +
          ")",
        )
      }
      state.motor_preset = name
    } else if args[i] == "--angle" && i + 1 < args.length() {
      let parsed = @json.parse(args[i + 1]) catch { _ => @json.Json::null() }
      match parsed {
        @json.Json::Number(v, ..) => state.input_angle_rad = v
        _ => ()
      }
    } else if args[i] == "--repo-root" && i + 1 < args.length() {
      state.repo_dir = args[i + 1]
    } else if args[i] == "--export-dir" && i + 1 < args.length() {
      state.export_dir = args[i + 1]
    } else if args[i] == "--export-gifs" {
      export_gifs = true
    } else if args[i] == "--out-dir" && i + 1 < args.length() {
      out_dir = args[i + 1]
    } else if args[i] == "--target-mb" && i + 1 < args.length() {
      let parsed = @json.parse(args[i + 1]) catch { _ => @json.Json::null() }
      match parsed {
        @json.Json::Number(v, ..) => target_mb = v
        _ => ()
      }
    } else if args[i] == "--export-svg" && i + 1 < args.length() {
      export_svg = args[i + 1]
    } else if args[i] == "--export-step" && i + 1 < args.length() {
      export_path = args[i + 1]
    } else if args[i] == "--export-3mf" && i + 1 < args.length() {
      export_3mf = args[i + 1]
    } else if (args[i] == "--export-mbtx" || args[i] == "--export-mbt") &&
      i + 1 < args.length() {
      export_mbtx = args[i + 1]
    } else if args[i] == "--export-exploded" && i + 1 < args.length() {
      export_path = args[i + 1]
      export_exploded = true
    } else if args[i] == "--export-gearbox" && i + 1 < args.length() {
      export_path = args[i + 1]
      export_gearbox = true
    } else if args[i] == "--export-cartridge" && i + 1 < args.length() {
      export_cartridge = args[i + 1]
    } else if args[i] == "--run-export-job" && i + 1 < args.length() {
      run_job_path = args[i + 1]
    } else if args[i] == "--result" && i + 1 < args.length() {
      job_result_path = args[i + 1]
    }
  }
  if run_job_path != "" {
    let result_path = if job_result_path != "" {
      job_result_path
    } else {
      EXPORT_RESULT_PATH
    }
    run_export_job(run_job_path, result_path)
    return
  }
  if export_svg != "" {
    @fs.write_string_to_file(export_svg, canvas_to_svg(state)) catch {
      _ => abort("Write failed for " + export_svg)
    }
    println("Wrote " + export_svg)
    return
  }
  if export_cartridge != "" {
    match state.cartridge_pair() {
      Ok(pair) => {
        if !@fs.path_exists(export_cartridge) {
          @fs.create_dir(export_cartridge) catch {
            _ => abort("Cannot create directory " + export_cartridge)
          }
        }
        match
          write_cartridge_steps(
            pair,
            export_cartridge + "/" + pair.name,
            state.repo_dir,
          ) {
          Ok(paths) =>
            for path in paths {
              println("Wrote " + path)
            }
          Err(why) => abort(why)
        }
      }
      Err(why) => abort(why)
    }
    return
  }
  if export_path != "" {
    let comp = state.build_component()
    let step_text = if export_gearbox {
      state.gearbox_step()
    } else if export_exploded {
      match state.exploded_step() {
        Ok(text) => text
        Err(why) => abort("Could not lay out the exploded view: " + why)
      }
    } else {
      comp.to_design().to_csg_step()
    }
    match write_step_outputs(step_text, export_path, state.repo_dir) {
      Ok(_) => println("Wrote " + export_path)
      Err(why) => abort(why)
    }
    return
  }
  if export_mbtx != "" {
    @fs.write_string_to_file(export_mbtx, state.to_mbt_program()) catch {
      _ => abort("Write failed for " + export_mbtx)
    }
    println("Wrote " + export_mbtx)
    return
  }
  if export_3mf != "" {
    match state.export_3mf(export_3mf) {
      Ok(msg) => println(msg)
      Err(e) => abort(e)
    }
    return
  }
  if export_gifs {
    let queue = if kind_given { [state.kind] } else { gif_all_kinds() }
    let resolved_out = if out_dir != "" {
      out_dir
    } else if state.repo_dir != "" {
      state.repo_dir + "/assets"
    } else {
      "assets"
    }
    let session = GifCaptureSession::new(queue, resolved_out, target_mb)
    gif_capture_begin(state, session)
    @gpui.run(
      fn() {
        if !session.armed {
          session.armed = true
          session.wait_ticks = 1
          @gpui.activate_window()
          @gpui.tick(LAYOUT_TIMER_ID, 200)
        }
        render_view(state)
      },
      fn(event) {
        if event.type_ == "timer" && event.timer_id == LAYOUT_TIMER_ID {
          gif_advance_capture(state, session)
        }
      },
      title="Actuator & Gearbox Studio",
      width=DEFAULT_WINDOW_WIDTH,
      height=DEFAULT_WINDOW_HEIGHT,
    )
    gif_finish_export(state, session)
    return
  }
  @gpui.after(16UL, ANIM_TIMER_ID)
  @gpui.tick(LAYOUT_TIMER_ID, 200)
  @gpui.run(
    fn() {
      // The same state drives both windows: the main window for setting
      // everything by hand, the goal window for choosing by reduction.
      if @gpui.window_tag() == "goal" {
        render_goal_window(state)
      } else {
        render_view(state)
      }
    },
    fn(event) {
      if event.type_ == "timer" && event.timer_id == EXPORT_POLL_TIMER_ID {
        poll_export_job(state)
      } else if event.type_ == "timer" && event.timer_id == ANIM_TIMER_ID {
        if state.playing {
          state.input_angle_rad = state.input_angle_rad +
            0.035 * state.speed_mult
          if state.input_angle_rad > 200.0 * @math.PI {
            state.input_angle_rad = 0.0
          }
          @gpui.after(16UL, ANIM_TIMER_ID)
        }
      } else if event.type_ == "newPath" && event.request_id == SAVE_MBT_ID {
        if event.path == "" {
          state.status = "Export canceled"
        } else {
          start_export_job(state, exe_path, "MBTX", "mbtx", event.path)
        }
      } else if event.type_ == "newPath" && event.request_id == SAVE_3MF_ID {
        if event.path == "" {
          state.status = "Export canceled"
        } else {
          start_export_job(state, exe_path, "3MF", "3mf", event.path)
        }
      } else if event.type_ == "newPath" &&
        event.request_id == SAVE_CARTRIDGE_ID {
        if event.path == "" {
          state.status = "Export canceled"
        } else {
          start_export_job(
            state,
            exe_path,
            "printable cartridge",
            "cartridge",
            event.path,
          )
        }
      } else if event.type_ == "newPath" &&
        (
          event.request_id == SAVE_STEP_ID ||
          event.request_id == SAVE_EXPLODED_ID ||
          event.request_id == SAVE_GEARBOX_ID
        ) {
        if event.path == "" {
          state.status = "Export canceled"
        } else {
          let export_kind = if event.request_id == SAVE_GEARBOX_ID {
            "gearbox"
          } else if event.request_id == SAVE_EXPLODED_ID {
            "exploded"
          } else {
            "step"
          }
          let label = if event.request_id == SAVE_GEARBOX_ID {
            "gear train STEP"
          } else if event.request_id == SAVE_EXPLODED_ID {
            "exploded STEP"
          } else {
            "STEP"
          }
          start_export_job(state, exe_path, label, export_kind, event.path)
        }
      }
    },
    title="Actuator & Gearbox Studio",
    width=DEFAULT_WINDOW_WIDTH,
    height=DEFAULT_WINDOW_HEIGHT,
  )
}
