///|
/// A compact, multi-stage, motorized planetary gearbox.
///
/// The gearbox is built around a **casing-integrated planetary ring**: each
/// stage's internal ring gear is part of that stage's printed casing module,
/// not a separate ring pressed into an outer housing. Stage modules stack
/// axially and bolt flange-to-flange, so the outer casing of the whole
/// gearbox is the sum of those modules plus the motor and output end caps.
///
/// Layout along `+Z`:
///
/// - the motor mounts on the outboard face of the bottom cap and its shaft
///   enters the stage-1 sun directly (no coupling hub);
/// - each later stage's sun sits on the previous stage's carrier output shaft
///   and is locked by a radial set screw;
/// - each planet gear is cut with a counterbore on its lower face sized to the
///   planet bearing's flange, so the flange seats flush with the gear face and
///   the bearing cannot slide through the gear;
/// - the final carrier carries the output shaft and an output flange hub with
///   a standard 40 mm bolt circle for wheels, knees, hips, and other driven
///   links.
///
/// Every stage parameter is independent; the showcase CLI accepts
/// comma-separated lists and assigns the first value to stage 1, the second to
/// stage 2, and so on. A shorter list repeats its last value.
///
/// Straight (`num_elbows = 0`) planet gears are the default because the
/// casing-integrated ring must be assembled axially. A herringbone stage
/// (`num_elbows > 0`) is modeled when requested, but its ring, sun, and
/// planets must then be printed in place rather than dropped into the casing.

///|
/// Radial clearance around the flange of a flanged planet bearing inside its
/// counterbore, in millimeters. Small enough to locate the gear, large enough
/// to print.
const PLANET_POCKET_CLEARANCE_MM : Double = 0.1

///|
/// Radial clearance between a stage-1 input clamp hub and the surrounding
/// motor-cap counterbore / motor-cap recess.
const INPUT_HUB_RECESS_CLEARANCE_MM : Double = 2.0

///|
/// Clearance under the rotating gears at the bottom of a flush stage.
const STAGE_BOTTOM_CLEARANCE_MM : Double = 0.5

///|
/// Minimum printed web left in a motor cap below a recess or pilot bore.
const MOTOR_CAP_MIN_WEB_MM : Double = 2.0

///|
/// Minimum motor-cap plate thickness so hub recesses and pilot counterbores
/// leave a printable web.
const MOTOR_CAP_MIN_THICKNESS_MM : Double = 10.0

///|
/// Length of the integral clamp hub under a stage-1 input member.
const INPUT_HUB_LENGTH_MM : Double = 5.5

///|
/// Diametral clearance of the motor-cap shaft through-bore.
const MOTOR_CAP_SHAFT_CLEARANCE_MM : Double = 0.4

///|
/// Length of the M3 heat-set inserts in the motor cap that receive the
/// top-down casing screws.
const MOTOR_CAP_INSERT_LEN_MM : Double = 6.0

///|
/// How far a radial set-screw tip projects into a clamped shaft, representing
/// the seated screw bearing on the shaft.
const SET_SCREW_SHAFT_BITE_MM : Double = 0.35

///|
/// One stage of a `motorized_gearbox` (planetary, cycloidal, or harmonic).
pub(all) struct MotorizedStageSpec {
  /// Stage mechanical topology (`Planetary`, `Cycloidal`, or `Harmonic`).
  kind : GearboxStageKind
  /// Gear module in millimeters.
  module_mm : Double
  /// Sun tooth count (planetary stages).
  sun_teeth : Int32
  /// Planet tooth count (planetary stages).
  planet_teeth : Int32
  /// Number of orbiting planets (planetary stages).
  planet_count : Int32
  /// Gear face width in millimeters.
  gear_length_mm : Double
  /// Herringbone sweep elbows. `0` uses straight, axially assembleable gears.
  num_elbows : Int32
  /// Planet bearing: `"FR8-2RS"` or an ISO bearing designation.
  planet_bearing : String
  /// Cycloidal stage parameters when `kind == Cycloidal`.
  cycloidal : CycloidalStageSpec?
  /// Harmonic stage parameters when `kind == Harmonic`.
  harmonic : HarmonicStageSpec?
  /// Stepped planetary stage parameters when `kind == SteppedPlanetary`.
  stepped : SteppedStageSpec?
  /// Wolfrom (3K) stage parameters when `kind == Wolfrom`.
  wolfrom : WolfromStageSpec?
  /// Flat / pancake harmonic stage parameters when `kind == FlatHarmonic`.
  flat_harmonic : FlatHarmonicStageSpec?
}

///|
/// Builds a planetary stage specification.
pub fn MotorizedStageSpec::new(
  module_mm~ : Double,
  sun_teeth~ : Int32,
  planet_teeth~ : Int32,
  planet_count~ : Int32,
  gear_length_mm~ : Double,
  num_elbows~ : Int32 = 0,
  planet_bearing~ : String = "FR8-2RS",
) -> MotorizedStageSpec {
  {
    kind: GearboxStageKind::Planetary,
    module_mm,
    sun_teeth,
    planet_teeth,
    planet_count,
    gear_length_mm,
    num_elbows,
    planet_bearing,
    cycloidal: None,
    harmonic: None,
    stepped: None,
    wolfrom: None,
    flat_harmonic: None,
  }
}

///|
/// The default stage: module 2.0, 12/20 teeth, four planets, and straight
/// teeth. Its 52-tooth ring gives a 5.33:1 reduction, and the 127 mm casing
/// barrel fits inside a 7-inch wheel envelope.
pub fn MotorizedStageSpec::default() -> MotorizedStageSpec {
  {
    kind: GearboxStageKind::Planetary,
    module_mm: 2.0,
    sun_teeth: 12,
    planet_teeth: 20,
    planet_count: 4,
    gear_length_mm: 10.0,
    num_elbows: 0,
    planet_bearing: "FR8-2RS",
    cycloidal: None,
    harmonic: None,
    stepped: None,
    wolfrom: None,
    flat_harmonic: None,
  }
}

///|
/// Boundary dimensions of a flanged radial bearing.
pub(all) struct FlangedBearingSpec {
  /// Manufacturer part/ISO designation (e.g. `"FR8-2RS"`).
  designation : String
  /// Bore (shaft) diameter, in millimeters.
  bore_mm : Double
  /// Outer ring outside diameter, in millimeters.
  outer_mm : Double
  /// Bearing width (axial height), in millimeters.
  width_mm : Double
  /// Flange outside diameter. Equal to `outer_mm` for a plain bearing.
  flange_outer_mm : Double
  /// Flange thickness. Zero for a plain bearing.
  flange_thickness_mm : Double
}

///|
/// The default planet and output bearing: a 1/2" x 1 1/8" x 5/16" flanged,
/// sealed ball bearing.
pub fn flanged_bearing_fr8_2rs() -> FlangedBearingSpec {
  {
    designation: "FR8-2RS",
    bore_mm: 12.7,
    outer_mm: 28.575,
    width_mm: 7.9375,
    flange_outer_mm: 31.75,
    flange_thickness_mm: 1.5,
  }
}

///|
/// Resolves a bearing designation to boundary dimensions.
///
/// `FR8-2RS` is the flanged imperial default. An ISO designation resolves
/// through the Tier-1 catalog and is modeled as a plain (non-flanged)
/// bearing, so it does not have the flange that stops it sliding through a
/// planet.
pub fn resolve_flanged_bearing(designation : String) -> FlangedBearingSpec {
  let key = designation.trim().to_owned()
  if key == "FR8-2RS" || key == "fr8-2rs" || key == "FR8" || key == "fr8" {
    return flanged_bearing_fr8_2rs()
  }

  //
  match @step_motion.bearing_size(key) {
    Ok(size) =>
      {
        designation: size.designation,
        bore_mm: size.bore_mm,
        outer_mm: size.outer_mm,
        width_mm: size.width_mm,
        flange_outer_mm: size.outer_mm,
        flange_thickness_mm: 0.0,
      }
    Err(_) =>
      abort(
        "unknown planet bearing '\{designation}'; use FR8-2RS or an ISO bearing designation",
      )
  }
}

///|
/// Formats a millimeter dimension with one decimal place for part numbers.
fn fmt_mm(value : Double) -> String {
  @step_cad.fmt_double(value, Some(0.1))
}

///|
/// Rounds a millimeter dimension to the nearest stocked length in `options`.
fn nearest_standard(value : Double, options : Array[Double]) -> Double {
  let mut best = options[0]
  let mut best_distance = (value - best).abs()
  for option in options {
    let distance = (value - option).abs()
    if distance < best_distance {
      best = option
      best_distance = distance
    }
  }

  //
  best
}

///|
/// Rounds a set-screw length to a standard stocked length.
fn standard_set_screw_len(value : Double) -> Double {
  nearest_standard(value, [3.0, 4.0, 5.0, 6.0, 8.0, 10.0, 12.0, 16.0, 20.0])
}

///|
/// Rounds a socket-head cap-screw length to a standard stocked length.
fn standard_shcs_len(value : Double) -> Double {
  nearest_standard(value, [
    6.0, 8.0, 10.0, 12.0, 16.0, 20.0, 25.0, 30.0, 35.0, 40.0, 45.0, 50.0, 60.0,
  ])
}

///|
/// Prefixes all body and node names in `comp` so every fastener, insert, and
/// bearing retains its owning role name in flattened designs and exploded views.
fn mg_tag_bodies(prefix : String, comp : @cad.Component) -> @cad.Component {
  let bodies = comp.bodies.map(fn(body) {
    let tagged = "\{prefix}_\{body.name}"
    { ..body, name: tagged, node: body.node.with_name(tagged), }
  })

  //
  { ..comp, bodies, }
}

///|
/// Builds the multi-stage motorized gearbox.
///
/// `stages` is ordered from the motor (stage 1) to the output (last stage).
/// All stage parameters are independent. A NEMA preset name (`nema8` through
/// `nema42`) in `preset` or `motor_source` mounts that stepper on the motor
/// cap; the first stage scales only when its input bore cannot clear the NEMA
/// shaft.
pub fn motorized_gearbox(
  name~ : String = "motorized_gearbox",
  preset~ : String = "5010_360kv",
  stages~ : Array[MotorizedStageSpec],
  casing_wall_mm~ : Double = 6.0,
  flange_thickness_mm~ : Double = 6.0,
  flange_extra_mm~ : Double = 8.0,
  carrier_thickness_mm~ : Double = 8.0,
  carrier_margin_mm~ : Double = 2.0,
  casing_radial_clearance_mm~ : Double = 1.0,
  min_smooth_wall_mm~ : Double = 6.0,
  top_gap_mm~ : Double = 1.0,
  coupling_shaft_mm~ : Double = 8.0,
  tolerance_mm~ : Double = @step_common.DEFAULT_GEAR_TOLERANCE_MM,
  output_bearing~ : String = "FR8-2RS",
  output_free_length_mm~ : Double = 15.0,
  output_collar_width_mm~ : Double = 11.1,
  output_collar_outer_diam_mm~ : Double = 25.4,
  output_hub~ : Bool = true,
  /// Use the proper bolted output flange (66 mm OD, 6x M4 load holes on a
  /// 52 mm BCD, 4x M4 drive bolts on a 28 mm BCD, on a shaft-clamp adapter)
  /// instead of the generic 40 mm bolt-circle output hub.
  bolted_output_flange~ : Bool = false,
  output_hub_diam_mm~ : Double = 60.0,
  output_hub_thickness_mm~ : Double = 8.0,
  output_bolt_circle_mm~ : Double = 40.0,
  /// Three-hole tire-mount interface on the output hub face. Zero disables it.
  tire_mount_bolt_circle_mm~ : Double = 0.0,
  tire_mount_bolt_count~ : Int32 = 3,
  tire_mount_bolt_phase_deg~ : Double = 30.0,
  /// Printed hole diameter for the tire-mount heat-set inserts.
  tire_mount_bolt_hole_mm~ : Double = 6.0,
  frame_bolt_circle_mm~ : Double = 0.0,
  heat_set_inserts~ : Bool = true,
  dual_output_bearing~ : Bool = false,
  tire_mount_flush~ : Bool = false,
  moteus_shroud~ : Bool = false,
  motor_enclosure~ : Bool = false,
  detail~ : @step_common.DetailLevel = @step_common.DetailLevel::Simplified,
  motor_source~ : String = "preset",
  joint_name~ : String = "",
  add_binding~ : Bool = true,
) -> @cad.Component {
  if stages.length() < 1 {
    abort("motorized_gearbox needs at least one stage")
  }
  let nema_opt = nema_preset_for_selection(preset, motor_source)
  let is_nema = nema_opt is Some(_)
  let nema = match nema_opt {
    Some(np) => np
    None => resolve_nema_preset("nema17")
  }
  let is_a12 = !is_nema && motor_source == "a12"
  let p = if is_nema {
    nema_preset_as_bldc(nema)
  } else if is_a12 {
    resolve_bldc_preset("a12_8318_100kv")
  } else {
    resolve_bldc_preset(preset)
  }
  let effective_stages : Array[MotorizedStageSpec] = []
  for k in 0..<stages.length() {
    let spec = stages[k]
    if is_nema && k == 0 {
      effective_stages.push(
        nema_fit_stage_spec(spec, p.shaft_diameter_mm / 2.0 + 0.1, tolerance_mm),
      )
    } else {
      effective_stages.push(spec)
    }
  }
  let mut eff_frame_bolt_circle = if frame_bolt_circle_mm > 0.0 {
    frame_bolt_circle_mm
  } else if is_a12 {
    114.0
  } else if is_nema {
    let nema_corner = nema.bolt_spacing_mm * 0.7071067811865476 +
      nema.mounting_hole_diameter_mm / 2.0
    ((nema_corner + 8.0) * 2.0).max(90.0)
  } else {
    90.0
  }
  let mut stage_flush = is_a12
  for spec in effective_stages {
    if spec.num_elbows > 0 {
      stage_flush = true
    }
  }
  let stage_count = effective_stages.length()
  let clearance = pgb_carrier_clearance_mm
  let rotor_joint = if joint_name == "" {
    name + "_motor_rotor_joint"
  } else {
    joint_name
  }
  let out_bearing = resolve_flanged_bearing(output_bearing)
  let output_shaft_diam = out_bearing.bore_mm
  let mut motor = if is_nema {
    nema_stepper_by_preset(
      name=name + "_motor",
      preset=nema.name,
      detail~,
      joint_name=rotor_joint,
      include_mount_screws=false,
    )
  } else if is_a12 {
    step_a12_motor(name=name + "_motor", joint_name=rotor_joint)
  } else if motor_source == "brushless" {
    step_brushless_motor(
      name=name + "_motor",
      preset~,
      detail~,
      joint_name=rotor_joint,
    )
  } else {
    low_kv_bldc_motor(
      name=name + "_motor",
      preset~,
      detail~,
      joint_name=rotor_joint,
    )
  }
  // Parent casing carries the gearbox-rated ActuatorSpec; strip the inner motor
  // duplicate so PowerBudget does not double-count bus current.
  motor = { ..motor, actuator: None, }
  // ---------------------------------------------------------------------
  // Pass 1: derive each stage's gear dimensions and axial station.
  // ---------------------------------------------------------------------
  let infos : Array[MotorizedStage] = []
  let mut z = 0.0
  for k in 0..<stage_count {
    let spec = effective_stages[k]
    let bearing = resolve_flanged_bearing(spec.planet_bearing)
    let smooth = spec.num_elbows == 0
    let input_shaft_diam = if k == 0 {
      if is_a12 {
        4.3
      } else {
        p.shaft_diameter_mm
      }
    } else {
      coupling_shaft_mm
    }
    let sun_bore_radius = input_shaft_diam / 2.0 + 0.1
    let planet_bore_radius = bearing.outer_mm / 2.0 - 0.03
    let pin_diam = bearing.bore_mm
    let trial_outer = 1.0
    let default_params : PlanetaryGearboxParams = {
      gear_module: spec.module_mm,
      gear_length_mm: spec.gear_length_mm,
      helix_angle_deg: 30.0,
      sun_teeth: spec.sun_teeth,
      planet_teeth: spec.planet_teeth,
      num_planets: spec.planet_count,
      pressure_angle_deg: 20.0,
      num_elbows: spec.num_elbows,
      resolution: 5,
      bore_radius_mm: sun_bore_radius,
      planet_bore_radius_mm: planet_bore_radius,
      carrier_pin_diam_mm: pin_diam,
      carrier_bearing_designation: "",
      output_shaft_diam_mm: coupling_shaft_mm,
      carrier_thickness_mm,
      output_shaft_length_mm: 12.0,
      tolerance_mm,
      outer_thickness_mm: trial_outer,
      include_carrier: true,
    }
    let (
      params,
      layout,
      cycloidal_params,
      cycloidal_layout,
      harmonic_params,
      harmonic_layout,
      stepped_params,
      stepped_layout,
      wolfrom_params,
      wolfrom_layout,
      flat_harmonic_params,
      flat_harmonic_layout,
      stage_gear_length,
      ring_axial_length,
      base_outer,
      ring_free_bore,
      carrier_plate_radius,
      casing_desc,
    ) = match spec.kind {
      Planetary => {
        let planet_root = spec.module_mm *
          (spec.planet_teeth.to_double() / 2.0 - 1.25)
        if planet_bore_radius > planet_root - 1.5 {
          abort(
            "stage \{k + 1}: bearing \{spec.planet_bearing} (outer \{bearing.outer_mm} mm) does not fit planet \{spec.planet_teeth} at module \{spec.module_mm}; increase the module, increase the planet tooth count, or use a smaller bearing",
          )
        }
        let step_params = pgb_step_params(default_params, smooth, detail)
        let pl = @step_planetary.herringbone_planetary_layout(step_params)
        let bo = pl.ring_outer_radius_mm - trial_outer
        let cpr = pl.center_distance_mm +
          pl.planet.outer_radius_mm +
          carrier_margin_mm
        (
          default_params,
          pl,
          None,
          None,
          None,
          None,
          None,
          None,
          None,
          None,
          None,
          None,
          spec.gear_length_mm,
          spec.gear_length_mm,
          bo,
          pl.ring.outer_radius_mm,
          cpr,
          "Printed stage \{k + 1} casing module with integrated internal ring gear, carrier bore, and joint flanges",
        )
      }
      Cycloidal => {
        let cs = match spec.cycloidal {
          Some(c) => c
          None => abort("stage \{k + 1}: missing cycloidal stage spec")
        }
        let cp = match
          @step_cycloidal.CycloidalParams::new(
            num_lobes=cs.num_lobes,
            pin_circle_radius_mm=cs.pin_circle_radius_mm,
            ring_pin_radius_mm=cs.ring_pin_radius_mm,
            eccentricity_mm=cs.eccentricity_mm,
            num_disks=cs.num_disks,
            disk_thickness_mm=cs.disk_thickness_mm,
            disk_gap_mm=cs.disk_gap_mm,
            output_pin_count=cs.output_pin_count,
            output_pin_circle_radius_mm=cs.output_pin_circle_radius_mm,
            output_pin_radius_mm=cs.output_pin_radius_mm,
            input_bore_radius_mm=sun_bore_radius,
            eccentric_bearing_outer_radius_mm=cs.eccentric_bearing_outer_radius_mm,
            outer_wall_mm=trial_outer,
            tolerance_mm~,
          ) {
          Ok(v) => v
          Err(e) => abort("stage \{k + 1} cycloidal params: \{e.message()}")
        }
        let cl = @step_cycloidal.cycloidal_layout(cp)
        let bo = cl.ring_outer_radius_mm - trial_outer
        let cpr = cs.output_pin_circle_radius_mm +
          cs.output_pin_radius_mm +
          carrier_margin_mm
        let dummy_layout = @step_planetary.herringbone_planetary_layout(
          pgb_step_params(default_params, true, detail),
        )
        (
          default_params,
          dummy_layout,
          Some(cp),
          Some(cl),
          None,
          None,
          None,
          None,
          None,
          None,
          None,
          None,
          cl.stack_length_mm,
          cl.stack_length_mm,
          bo,
          cl.ring_inner_radius_mm,
          cpr,
          "Printed stage \{k + 1} cycloidal casing module with integrated outer pin ring (\{cl.ring_pin_count} pins) and joint flanges",
        )
      }
      Harmonic => {
        let hs = match spec.harmonic {
          Some(h) => h
          None => abort("stage \{k + 1}: missing harmonic stage spec")
        }
        let hp = match
          @step_harmonic.HarmonicParams::new(
            module_mm=hs.module_mm,
            flexspline_teeth=hs.flexspline_teeth,
            tooth_diff=hs.tooth_diff,
            gear_length_mm=hs.gear_length_mm,
            cup_length_mm=hs.cup_length_mm,
            flex_wall_mm=hs.flex_wall_mm,
            outer_wall_mm=trial_outer,
            input_bore_radius_mm=sun_bore_radius,
            tolerance_mm~,
            deformed=hs.deformed,
          ) {
          Ok(v) => v
          Err(e) => abort("stage \{k + 1} harmonic params: \{e.message()}")
        }
        let hl = @step_harmonic.harmonic_layout(hp)
        let bo = hl.circ_outer_radius_mm - trial_outer
        let cpr = hl.flex_root_radius_mm + carrier_margin_mm
        let dummy_layout = @step_planetary.herringbone_planetary_layout(
          pgb_step_params(default_params, true, detail),
        )
        (
          default_params,
          dummy_layout,
          None,
          None,
          Some(hp),
          Some(hl),
          None,
          None,
          None,
          None,
          None,
          None,
          hl.total_length_mm,
          hs.gear_length_mm,
          bo,
          hl.circ_root_radius_mm,
          cpr,
          "Printed stage \{k + 1} harmonic casing module with integrated circular spline (\{hl.circular_spline_teeth} teeth) and joint flanges",
        )
      }
      SteppedPlanetary => {
        let ss = match spec.stepped {
          Some(s) => s
          None => abort("stage \{k + 1}: missing stepped planetary stage spec")
        }
        let sp = match
          @step_stepped.SteppedPlanetaryParams::new(
            module_mm=ss.module_mm,
            sun_teeth=ss.sun_teeth,
            planet_sun_teeth=ss.planet_sun_teeth,
            planet_ring_teeth=ss.planet_ring_teeth,
            planet_count=ss.planet_count,
            tier1_length_mm=ss.tier1_length_mm,
            tier2_length_mm=ss.tier2_length_mm,
            tier_gap_mm=ss.tier_gap_mm,
            num_elbows=spec.num_elbows,
            sun_bore_radius_mm=sun_bore_radius,
            outer_wall_mm=trial_outer,
            tolerance_mm~,
          ) {
          Ok(v) => v
          Err(e) =>
            abort("stage \{k + 1} stepped planetary params: \{e.message()}")
        }
        let sl = @step_stepped.stepped_planetary_layout(sp)
        let bo = sl.ring_outer_radius_mm - trial_outer
        let cpr = sl.center_distance_mm +
          sl.planet_sun_outer_radius_mm +
          carrier_margin_mm
        let dummy_layout = @step_planetary.herringbone_planetary_layout(
          pgb_step_params(default_params, true, detail),
        )
        (
          default_params,
          dummy_layout,
          None,
          None,
          None,
          None,
          Some(sp),
          Some(sl),
          None,
          None,
          None,
          None,
          sl.total_length_mm,
          sl.total_length_mm,
          bo,
          sl.casing_inner_envelope_mm,
          cpr,
          "Printed stage \{k + 1} stepped planetary casing module with integrated tier-2 ring (\{sl.ring_teeth} teeth) and joint flanges",
        )
      }
      Wolfrom => {
        let ws = match spec.wolfrom {
          Some(w) => w
          None => abort("stage \{k + 1}: missing wolfrom stage spec")
        }
        let wp = match
          @step_wolfrom.WolfromParams::new(
            module_mm=ws.module_mm,
            sun_teeth=ws.sun_teeth,
            planet_teeth=ws.planet_teeth,
            ring_tooth_diff=ws.ring_tooth_diff,
            planet_count=ws.planet_count,
            fixed_ring_length_mm=ws.fixed_ring_length_mm,
            output_ring_length_mm=ws.output_ring_length_mm,
            ring_gap_mm=ws.ring_gap_mm,
            num_elbows=spec.num_elbows,
            sun_bore_radius_mm=sun_bore_radius,
            outer_wall_mm=trial_outer,
            tolerance_mm~,
          ) {
          Ok(v) => v
          Err(e) => abort("stage \{k + 1} wolfrom params: \{e.message()}")
        }
        let wl = @step_wolfrom.wolfrom_layout(wp)
        let bo = wl.ring_outer_radius_mm - trial_outer
        let cpr = wl.output_ring_outer_radius_mm + carrier_margin_mm
        let dummy_layout = @step_planetary.herringbone_planetary_layout(
          pgb_step_params(default_params, true, detail),
        )
        (
          default_params,
          dummy_layout,
          None,
          None,
          None,
          None,
          None,
          None,
          Some(wp),
          Some(wl),
          None,
          None,
          wl.total_length_mm,
          ws.fixed_ring_length_mm,
          bo,
          wl.fixed_ring_root_radius_mm,
          cpr,
          "Printed stage \{k + 1} Wolfrom 3K casing module with integrated fixed ring (\{wl.fixed_ring_teeth} teeth) and joint flanges",
        )
      }
      FlatHarmonic => {
        let fs = match spec.flat_harmonic {
          Some(f) => f
          None => abort("stage \{k + 1}: missing flat harmonic stage spec")
        }
        let fp = match
          @step_harmonic.FlatHarmonicParams::new(
            module_mm=fs.module_mm,
            flexspline_teeth=fs.flexspline_teeth,
            tooth_diff=fs.tooth_diff,
            ring_length_mm=fs.ring_length_mm,
            ring_gap_mm=fs.ring_gap_mm,
            flex_wall_mm=fs.flex_wall_mm,
            outer_wall_mm=trial_outer,
            input_bore_radius_mm=sun_bore_radius,
            tolerance_mm~,
            deformed=fs.deformed,
          ) {
          Ok(v) => v
          Err(e) => abort("stage \{k + 1} flat harmonic params: \{e.message()}")
        }
        let fl = @step_harmonic.flat_harmonic_layout(fp)
        let bo = fl.base.circ_outer_radius_mm - trial_outer
        let cpr = fl.output_ring_outer_radius_mm + carrier_margin_mm
        let dummy_layout = @step_planetary.herringbone_planetary_layout(
          pgb_step_params(default_params, true, detail),
        )
        (
          default_params,
          dummy_layout,
          None,
          None,
          None,
          None,
          None,
          None,
          None,
          None,
          Some(fp),
          Some(fl),
          fl.total_length_mm,
          fs.ring_length_mm,
          bo,
          fl.base.circ_root_radius_mm,
          cpr,
          "Printed stage \{k + 1} pancake harmonic casing module with integrated fixed circular spline (\{fl.base.circular_spline_teeth} teeth) and joint flanges",
        )
      }
    }
    let smooth_inner = carrier_plate_radius + casing_radial_clearance_mm
    let height = stage_gear_length +
      clearance +
      carrier_thickness_mm +
      top_gap_mm
    infos.push({
      spec,
      bearing,
      params,
      layout,
      cycloidal_params,
      cycloidal_layout,
      harmonic_params,
      harmonic_layout,
      stepped_params,
      stepped_layout,
      wolfrom_params,
      wolfrom_layout,
      flat_harmonic_params,
      flat_harmonic_layout,
      smooth,
      z0: z,
      gear_length: stage_gear_length,
      ring_axial_length,
      height,
      base_outer,
      ring_free_bore,
      carrier_plate_radius,
      smooth_inner,
      carrier_shaft_diam: if k + 1 == stage_count {
        output_shaft_diam
      } else {
        coupling_shaft_mm
      },
      carrier_shaft_length: 0.0,
      input_shaft_diam,
      sun_joint: "\{name}_stage\{k + 1}_sun_joint",
      carrier_joint: "\{name}_stage\{k + 1}_carrier_joint",
      sun_mount: "\{name}_stage\{k + 1}_sun_mount",
      carrier_mount: "\{name}_stage\{k + 1}_carrier_mount",
      casing_part: fabricated_part(
        "MG-CASING-\{k + 1}",
        casing_desc,
        "carbon fiber nylon",
        "3D print",
        16.0,
      ),
    })
    z = z +
      height +
      (if stage_flush {
        flange_thickness_mm
      } else {
        2.0 * flange_thickness_mm
      })
  }
  // ---------------------------------------------------------------------
  // Pass 2: pick one casing outside diameter and finalize each ring.
  // ---------------------------------------------------------------------
  let mut casing_outer = 0.0
  for info in infos {
    let gear_outer = info.base_outer + casing_wall_mm
    let sleeve_outer = info.smooth_inner + min_smooth_wall_mm
    let candidate = if gear_outer > sleeve_outer {
      gear_outer
    } else {
      sleeve_outer
    }
    if candidate > casing_outer {
      casing_outer = candidate
    }
  }
  let flange_outer_radius = casing_outer + flange_extra_mm
  let casing_bolt_radius = casing_outer + flange_extra_mm / 2.0
  if frame_bolt_circle_mm <= 0.0 {
    let max_frame_bc = 2.0 * (flange_outer_radius - 4.5)
    if eff_frame_bolt_circle > max_frame_bc && max_frame_bc > 20.0 {
      eff_frame_bolt_circle = max_frame_bc
    }
  }
  let ring_inset = if stage_flush { 1.5 } else { 0.0 }
  let finalized : Array[MotorizedStage] = []
  for info in infos {
    let outer_thickness = casing_outer - ring_inset - info.base_outer
    match info.spec.kind {
      Planetary => {
        let params = { ..info.params, outer_thickness_mm: outer_thickness, }
        let step_params = pgb_step_params(params, info.smooth, detail)
        let layout = @step_planetary.herringbone_planetary_layout(step_params)
        finalized.push({ ..info, params, layout, })
      }
      Cycloidal => {
        let cp0 = info.cycloidal_params.unwrap()
        let cp = { ..cp0, outer_wall_mm: outer_thickness, }
        let cl = @step_cycloidal.cycloidal_layout(cp)
        finalized.push({
          ..info,
          cycloidal_params: Some(cp),
          cycloidal_layout: Some(cl),
        })
      }
      Harmonic => {
        let hp0 = info.harmonic_params.unwrap()
        let hp = { ..hp0, outer_wall_mm: outer_thickness, }
        let hl = @step_harmonic.harmonic_layout(hp)
        finalized.push({
          ..info,
          harmonic_params: Some(hp),
          harmonic_layout: Some(hl),
        })
      }
      SteppedPlanetary => {
        let sp0 = info.stepped_params.unwrap()
        let sp = { ..sp0, outer_wall_mm: outer_thickness, }
        let sl = @step_stepped.stepped_planetary_layout(sp)
        finalized.push({
          ..info,
          stepped_params: Some(sp),
          stepped_layout: Some(sl),
        })
      }
      Wolfrom => {
        let wp0 = info.wolfrom_params.unwrap()
        let wp = { ..wp0, outer_wall_mm: outer_thickness, }
        let wl = @step_wolfrom.wolfrom_layout(wp)
        finalized.push({
          ..info,
          wolfrom_params: Some(wp),
          wolfrom_layout: Some(wl),
        })
      }
      FlatHarmonic => {
        let fp0 = info.flat_harmonic_params.unwrap()
        let fp = { ..fp0, outer_wall_mm: outer_thickness, }
        let fl = @step_harmonic.flat_harmonic_layout(fp)
        finalized.push({
          ..info,
          flat_harmonic_params: Some(fp),
          flat_harmonic_layout: Some(fl),
        })
      }
    }
  }
  // ---------------------------------------------------------------------
  // Pass 3: output stack and carrier shaft lengths.
  // ---------------------------------------------------------------------
  let last = finalized[stage_count - 1]
  let bolted_flange = bolted_output_flange &&
    !tire_mount_flush &&
    tire_mount_bolt_circle_mm <= 0.0
  let output_cap_thickness = if out_bearing.width_mm + 2.0 > 10.0 {
    out_bearing.width_mm + 2.0
  } else {
    10.0
  }
  // The compact bolted-flange stack puts the outer bearing directly on top of
  // the cap base instead of on a 4 mm taller turret.
  let output_turret_extra = if dual_output_bearing {
    if bolted_flange {
      out_bearing.width_mm
    } else {
      out_bearing.width_mm + 4.0
    }
  } else {
    0.0
  }
  let output_cap_top = last.z0 +
    last.height +
    flange_thickness_mm +
    output_cap_thickness
  let output_bearing_top = output_cap_top + output_turret_extra
  let output_hub_seat_global = output_bearing_top +
    out_bearing.flange_thickness_mm +
    0.3
  let eff_collar_between = if tire_mount_flush {
    0.0
  } else {
    output_collar_width_mm
  }
  let proper_adapter_thickness = if bolted_flange {
    9.0
  } else {
    eff_collar_between
  }
  let proper_flange_thickness = if bolted_flange {
    8.0
  } else {
    output_hub_thickness_mm
  }
  let output_protrusion = output_turret_extra +
    out_bearing.flange_thickness_mm +
    0.3 +
    (if output_hub {
      if bolted_flange {
        // Leave the shaft 0.5 mm recessed below the flange load face.
        proper_adapter_thickness + proper_flange_thickness - 0.5
      } else if tire_mount_flush {
        // Leave shaft 0.5 mm recessed inside MG-OUTPUT-HUB so it never butts
        // against the tire mount's solid front plate when output_free = 0.
        output_hub_thickness_mm - 0.5
      } else {
        output_hub_thickness_mm + eff_collar_between
      }
    } else {
      0.0
    }) +
    output_free_length_mm
  let output_tip = output_cap_top + output_protrusion
  for k in 0..<stage_count {
    let info = finalized[k]
    let carrier_z = info.z0 + info.gear_length + clearance
    let reach = if k + 1 == stage_count {
      output_tip - carrier_z
    } else {
      let end_inset = if stage_flush { 0.5 } else { 0.0 }
      finalized[k + 1].z0 + finalized[k + 1].gear_length - end_inset - carrier_z
    }
    let shaft_length = reach - carrier_thickness_mm
    if shaft_length < 2.0 {
      abort(
        "stage \{k + 1}: carrier output shaft is too short to reach the next stage",
      )
    }
    finalized[k] = { ..info, carrier_shaft_length: shaft_length, }
  }
  // Motor stack: A12 uses its own ventilated stator housing + bolted rotor
  // adapter; compact presets use the flat motor cap and direct shaft engagement.
  let stage1 = finalized[0]
  let cap_min_thickness = MOTOR_CAP_MIN_THICKNESS_MM
  let motor_cap_thickness = if is_a12 {
    0.0
  } else {
    let cap_offset = if stage_flush { 0.0 } else { flange_thickness_mm }
    // NEMA steppers expose their shaft from the front of the pilot boss, so
    // the pilot length adds to the shaft's reach past the mounting face. The
    // BLDC shaft starts at the mounting face itself.
    let shaft_front_extension = p.shaft_length_mm +
      (if is_nema { nema.pilot_length_mm } else { 0.0 })
    let ideal_cap = shaft_front_extension -
      stage1.ring_axial_length -
      cap_offset
    let thickness = if ideal_cap > cap_min_thickness {
      ideal_cap
    } else {
      cap_min_thickness
    }
    let shaft_end_z = -cap_offset - thickness + shaft_front_extension
    if stage1.spec.kind == GearboxStageKind::Planetary &&
      shaft_end_z < 0.6 * stage1.gear_length {
      abort(
        "motor shaft is too short for stage 1 at gear length \{stage1.gear_length} mm; reduce the stage-1 gear length or choose a longer-shaft preset",
      )
    }
    thickness
  }
  let motor_cap_bottom = (if stage_flush { 0.0 } else { -flange_thickness_mm }) -
    motor_cap_thickness
  // ---------------------------------------------------------------------
  // Casing root: all casing modules, caps, and fixed hardware live here.
  // ---------------------------------------------------------------------
  let mut casing = @cad.Component::new(
      name + "_casing",
      description="Motorized multi-stage planetary gearbox casing",
    )
    .with_param("preset", p.name)
    .with_param("stages", stage_count.to_string())
    .with_param("tolerance_mm", tolerance_mm.to_string())
    .with_param("casing_outer_diam_mm", (casing_outer * 2.0).to_string())
    .with_param("flange_outer_diam_mm", (flange_outer_radius * 2.0).to_string())
    .with_param("casing_bolt_circle_mm", (casing_bolt_radius * 2.0).to_string())
    .with_param("output_shaft_diam_mm", output_shaft_diam.to_string())
    .with_param("output_joint", last.carrier_joint)
    .with_param("command_joint", rotor_joint)
  // Stage-1 input hub geometry (used to size the motor-cap / A12-housing
  // clearance recess under the rotating input member).
  let mut stage1_hub_diam = 0.0
  let mut stage1_hub_length = 0.0
  // ---------------------------------------------------------------------
  // Per-stage casing modules, gears/disks/flexsplines, carriers, and bearings.
  // ---------------------------------------------------------------------
  for k in 0..<stage_count {
    let info = finalized[k]
    let idx = k + 1
    let part = info.casing_part
    let color = @step_cad.Rgb::black()
    let ring_name = "\{name}_stage\{idx}_ring"
    let (stage_step, ring_body, extra_ring_bodies) : (
      @step_common.Component,
      @cad.BodyPart,
      Array[@cad.BodyPart],
    ) = match info.spec.kind {
      Planetary => {
        let ss = expect_step(
          "planetary gearbox stage \{idx}",
          @step_planetary.herringbone_planetary_gearbox(
            pgb_step_params(info.params, info.smooth, detail),
          ),
        )
        let ring_comp = pgb_gear_part(
          ring_name,
          ss,
          "ring",
          "Integrated planetary ring gear",
          "MG-CASING-\{idx}",
          0.0,
          info.gear_length,
          info.smooth,
        )
        if ring_comp.bodies.length() != 1 {
          abort("stage \{idx}: expected one integrated ring body")
        }
        let raw_ring = ring_comp.bodies[0]
        let rb = {
          ..raw_ring,
          name: ring_name,
          node: raw_ring.node.with_name(ring_name).with_color(color),
          part: Some(part),
        }
        (ss, rb, [])
      }
      Cycloidal => {
        let cp = info.cycloidal_params.unwrap()
        let cl = info.cycloidal_layout.unwrap()
        let ss = expect_step(
          "cycloidal gearbox stage \{idx}",
          @step_cycloidal.cycloidal_gearbox(cp),
        )
        let rb = stage_step_layer_body(ring_name, ss, "ring", part, color)
        let pin_part = fabricated_part(
          "MG-CYC-PIN-\{idx}",
          "Steel cycloidal outer ring pin",
          "steel",
          "purchased",
          0.5,
        )
        let pins : Array[@cad.BodyPart] = []
        for i in 0..<cl.ring_pin_count {
          pins.push(
            stage_step_layer_body(
              "\{name}_stage\{idx}_ring_pin_\{i + 1}",
              ss,
              "ring-pin-\{i + 1}",
              pin_part,
              @step_cad.Rgb::new(0.75, 0.78, 0.82),
            ),
          )
        }
        (ss, rb, pins)
      }
      Harmonic => {
        let hp = info.harmonic_params.unwrap()
        let ss = expect_step(
          "harmonic gearbox stage \{idx}",
          @step_harmonic.harmonic_gearbox(hp),
        )
        let rb = stage_step_layer_body(ring_name, ss, "ring", part, color)
        (ss, rb, [])
      }
      SteppedPlanetary => {
        let sp = info.stepped_params.unwrap()
        let ss = expect_step(
          "stepped planetary stage \{idx}",
          @step_stepped.stepped_planetary_gearbox(sp),
        )
        let rb = stage_step_layer_body(ring_name, ss, "ring", part, color)
        let sleeve = stage_step_layer_body(
          ring_name + "_sleeve",
          ss,
          "ring-sleeve",
          part,
          color,
        )
        let extras : Array[@cad.BodyPart] = [sleeve]
        (ss, rb, extras)
      }
      Wolfrom => {
        let wp = info.wolfrom_params.unwrap()
        let ss = expect_step(
          "wolfrom 3K stage \{idx}",
          @step_wolfrom.wolfrom_gearbox(wp),
        )
        let rb = stage_step_layer_body(ring_name, ss, "ring-fixed", part, color)
        let extras : Array[@cad.BodyPart] = []
        (ss, rb, extras)
      }
      FlatHarmonic => {
        let fp = info.flat_harmonic_params.unwrap()
        let ss = expect_step(
          "flat harmonic stage \{idx}",
          @step_harmonic.flat_harmonic_gearbox(fp),
        )
        let rb = stage_step_layer_body(ring_name, ss, "ring-fixed", part, color)
        (ss, rb, [])
      }
    }
    let bottom_phase_deg = if stage_flush {
      if k % 2 == 0 {
        0.0
      } else {
        30.0
      }
    } else {
      0.0
    }
    let top_phase_deg = if stage_flush {
      if k % 2 == 0 {
        30.0
      } else {
        0.0
      }
    } else {
      0.0
    }
    let mut module_comp = build_stage_casing_comp(
      name,
      idx,
      part,
      ring_body,
      info.ring_axial_length,
      info.height,
      info.ring_free_bore,
      info.smooth_inner,
      casing_outer,
      flange_outer_radius,
      flange_thickness_mm,
      casing_bolt_radius,
      stage_flush,
      bottom_phase_deg,
      top_phase_deg,
      detail,
      color,
    )
    for pin_body in extra_ring_bodies {
      module_comp = module_comp.add_body(pin_body)
    }
    let top_z = info.z0 + info.height + flange_thickness_mm
    casing = casing.attach(
      "\{name}_stage\{idx}_casing_module_merge",
      parent_mate="origin",
      module_comp,
      child_mate="origin",
      spec=@cad.JointSpec::merge_rigid(offset_mm=info.z0),
    )
    casing = casing
      .add_mate_mm_deg(info.sun_mount, z=info.z0)
      .add_mate_mm_deg(
        info.carrier_mount,
        z=info.z0 + info.gear_length + clearance,
      )
    for i in 0..<6 {
      let t_theta = (top_phase_deg + 60.0 * i.to_double()) * @math.PI / 180.0
      let b_theta = (bottom_phase_deg + 60.0 * i.to_double()) * @math.PI / 180.0
      casing = casing
        .add_mate_mm_deg(
          "\{name}_stage\{idx}_top_bolt_\{i}",
          x=casing_bolt_radius * @math.cos(t_theta),
          y=casing_bolt_radius * @math.sin(t_theta),
          z=top_z,
          rx_deg=180.0,
        )
        .add_mate_mm_deg(
          "\{name}_stage\{idx}_bottom_bolt_\{i}",
          x=casing_bolt_radius * @math.cos(b_theta),
          y=casing_bolt_radius * @math.sin(b_theta),
          z=if stage_flush {
            info.z0 + flange_thickness_mm
          } else {
            info.z0 - flange_thickness_mm
          },
        )
    }
    // Rotating input member (planetary sun / cycloidal eccentric hub / harmonic wave generator).
    let mut sun = match info.spec.kind {
      Planetary => {
        let sun_bore = info.input_shaft_diam + 0.2
        let sun_root = info.spec.module_mm *
          (info.spec.sun_teeth.to_double() / 2.0 - 1.25)
        let hub_diam = if sun_root * 2.0 - 2.0 > 24.0 {
          24.0
        } else {
          sun_root * 2.0 - 2.0
        }
        let hub_diam = if hub_diam < sun_bore + 6.0 {
          sun_bore + 6.0
        } else {
          hub_diam
        }
        let hub_length = if k == 0 {
          if is_a12 {
            0.0
          } else {
            INPUT_HUB_LENGTH_MM
          }
        } else if stage_flush {
          0.0
        } else {
          let available = 2.0 * flange_thickness_mm + top_gap_mm - 1.0
          let desired = 8.0
          if available < desired {
            if available > 0.0 {
              available
            } else {
              0.0
            }
          } else {
            desired
          }
        }
        if k == 0 && !is_a12 {
          stage1_hub_diam = hub_diam
          stage1_hub_length = hub_length
        }
        let sun_comp = pgb_gear_part(
          "\{name}_stage\{idx}_sun",
          stage_step,
          "sun",
          "Planetary sun gear",
          "MG-SUN-\{idx}",
          0.0,
          info.gear_length,
          info.smooth,
        )
        let cut_drive = stage_flush && (is_a12 || k > 0)
        let sun_raw_body = if cut_drive {
          cut_sun_drive_features(
            sun_comp.bodies[0],
            "\{name}_stage\{idx}_sun",
            if k == 0 {
              5.0
            } else {
              6.2
            },
            3.2,
            if k == 0 {
              4.5
            } else {
              info.gear_length + 1.0
            },
            if k == 0 && is_a12 {
              8.4
            } else {
              0.0
            },
            5.5,
            info.gear_length,
            @step_cad.Rgb::orange(),
          )
        } else {
          sun_comp.bodies[0]
        }
        motorized_sun(
          "\{name}_stage\{idx}_sun",
          "MG-SUN-\{idx}",
          sun_raw_body,
          sun_bore,
          hub_diam,
          hub_length,
          info.gear_length,
          "M3",
        )
      }
      Cycloidal =>
        build_cycloidal_input_hub(
          "\{name}_stage\{idx}_eccentric",
          "MG-ECCENTRIC-\{idx}",
          stage_step,
          info.cycloidal_layout.unwrap(),
        )
      Harmonic =>
        build_harmonic_wave_generator(
          "\{name}_stage\{idx}_wave_gen",
          "MG-WAVEGEN-\{idx}",
          stage_step,
          info.harmonic_layout.unwrap(),
        )
      SteppedPlanetary =>
        build_stepped_input_sun(
          "\{name}_stage\{idx}_stepped_sun",
          "MG-STEPPED-SUN-\{idx}",
          stage_step,
          info.stepped_layout.unwrap(),
        )
      Wolfrom =>
        build_wolfrom_input_sun(
          "\{name}_stage\{idx}_wolfrom_sun",
          "MG-WOLFROM-SUN-\{idx}",
          stage_step,
          info.wolfrom_layout.unwrap(),
        )
      FlatHarmonic =>
        build_flat_harmonic_wave_generator(
          "\{name}_stage\{idx}_wave_gen",
          "MG-FLAT-WAVEGEN-\{idx}",
          stage_step,
          info.flat_harmonic_layout.unwrap(),
        )
    }
    // Stage-1 input coupling: clamp hub below non-A12 inputs, or A12 pin/bolt
    // seats cut into every input topology.
    if k == 0 && !is_a12 && info.spec.kind != GearboxStageKind::Planetary {
      let hub_diam = input_clamp_hub_diam(info.input_shaft_diam)
      let hub_len = INPUT_HUB_LENGTH_MM
      sun = attach_input_clamp_hub(
        sun,
        "\{name}_stage\{idx}_input",
        info.input_shaft_diam + 0.2,
        hub_diam,
        hub_len,
      )
      stage1_hub_diam = hub_diam
      stage1_hub_length = hub_len
    }
    if k == 0 && is_a12 && info.spec.kind != GearboxStageKind::Planetary {
      match info.spec.kind {
        Cycloidal => {
          let bodies = sun.bodies.map(fn(body) {
            if body.name.has_suffix("_cam_1") {
              let cutters : Array[@step_cad.SceneNode] = [
                @step_cad.Cylinder::new(3.2, 5.0)
                .with_name(body.name + "_pin_cut_pos")
                .translate(y=5.0, z=-0.5),
                @step_cad.Cylinder::new(3.2, 5.0)
                .with_name(body.name + "_pin_cut_neg")
                .translate(y=-5.0, z=-0.5),
              ]
              {
                ..body,
                node: @step_cad.difference(body.node, cutters, name=body.name).with_color(
                  @step_cad.Rgb::orange(),
                ),
              }
            } else if body.name.has_suffix("_cam_2") {
              cut_input_bolt_counterbore(
                body,
                body.name,
                8.4,
                12.0,
                17.0,
                @step_cad.Rgb::orange(),
              )
            } else {
              body
            }
          })
          sun = { ..sun, bodies, }
        }
        _ => {
          let cut = cut_sun_drive_features(
            sun.bodies[0],
            sun.name + "_drive",
            5.0,
            3.2,
            4.5,
            8.4,
            5.5,
            info.gear_length,
            @step_cad.Rgb::orange(),
          )
          let bodies = sun.bodies.copy()
          bodies[0] = cut
          sun = { ..sun, bodies, }
        }
      }
    }
    let driver_joint = if k == 0 && is_a12 {
      // Physically attach Stage 1 input to A12's bolted rotor adapter and clamp
      // it with an axial M4 SHCS from the open top face before installing
      // Stage 1 output carrier.
      let (clamp_z, bolt_length) = if info.spec.kind ==
        GearboxStageKind::Cycloidal {
        (12.0, 20.0)
      } else {
        (5.5, 12.0)
      }
      sun = sun
        .add_mate_mm_deg("clamp_seat", z=clamp_z)
        .attach(
          name + "_stage1_sun_bolt_merge",
          parent_mate="clamp_seat",
          mg_tag_bodies(
            name + "_stage1_sun_bolt",
            iso_shcs_screw(
              name=name + "_stage1_sun_bolt",
              size=@step_standards.M4,
              length_mm=bolt_length,
              detail~,
            ),
          ),
          child_mate="head_seat",
          spec=@cad.JointSpec::merge_rigid(),
        )
      motor = motor.attach_to(
        name + "_motor_rotor",
        name + "_rotor_magnet_merge",
        parent_mate="shaft_rear",
        encoder_magnet(
          name=name + "_rotor_magnet",
          diameter_mm=8.0,
          thickness_mm=2.0,
        ),
        child_mate="top",
        spec=@cad.JointSpec::merge_rigid(),
      )
      motor = motor.attach_to(
        name + "_motor_rotor",
        name + "_rotor_adapter_merge",
        parent_mate="output_face",
        build_a12_rotor_adapter(name, heat_set_inserts, detail),
        child_mate="rotor_seat",
        spec=@cad.JointSpec::merge_rigid(),
      )
      motor = motor.attach_to(
        name + "_rotor_adapter",
        info.sun_joint,
        parent_mate="sun_seat",
        sun,
        child_mate="bottom",
        spec=@cad.JointSpec::fixed(),
      )
      rotor_joint
    } else {
      casing = casing.attach(
        info.sun_joint,
        parent_mate=info.sun_mount,
        sun,
        child_mate="bottom",
        spec=@cad.JointSpec::continuous(
          limit=Some(@urdf.JointLimit::new(effort=15.0, velocity=30.0)),
          dynamics=Some(@urdf.JointDynamics::new(damping=0.02, friction=0.01)),
        ),
      )
      info.sun_joint
    }
    if k > 0 && stage_flush {
      // Add the clamped inter-stage coupler above the previous stage carrier.
      let prev_carrier = "\{name}_stage\{k}_carrier"
      let coupler_height = flange_thickness_mm
      let coupler = build_stage_sun_coupler(
        "\{name}_stage\{idx}_coupler",
        coupling_shaft_mm,
        coupler_height,
      )
      casing = casing.attach_to(
        prev_carrier,
        "\{name}_stage\{idx}_coupler_merge",
        parent_mate="output_flange",
        coupler,
        child_mate="bottom",
        spec=@cad.JointSpec::merge_rigid(offset_mm=top_gap_mm),
      )
    }
    // Output carrier & stage-specific moving elements.
    let carrier_z = info.z0 + info.gear_length + clearance
    let hub_seat = if k + 1 == stage_count && output_hub {
      Some(output_hub_seat_global - carrier_z)
    } else {
      None
    }
    let carrier_multiplier = 1.0 / info.spec.signed_reduction()
    let carrier = match info.spec.kind {
      Planetary => {
        let mut c = motorized_carrier(
          "\{name}_stage\{idx}_carrier",
          "MG-CARRIER-\{idx}",
          info.layout,
          info.params,
          info.carrier_plate_radius,
          clearance,
          carrier_thickness_mm,
          info.carrier_shaft_diam,
          info.carrier_shaft_length,
          hub_seat,
          detail,
        )
        let z_sun = info.spec.sun_teeth.to_double()
        let z_planet = info.spec.planet_teeth.to_double()
        let z_ring = info.layout.ring_teeth.to_double()
        let planet_multiplier = -(z_sun * z_ring) /
          (z_planet * (z_sun + z_ring))
        for i in 0..<info.layout.planets.length() {
          let planet_layer = "planet-\{i + 1}"
          let planet_comp = pgb_gear_part(
            "\{name}_stage\{idx}_planet_\{i}",
            stage_step,
            planet_layer,
            "Planetary planet gear",
            "MG-PLANET-\{idx}",
            0.0,
            info.gear_length,
            info.smooth,
          )
          if planet_comp.bodies.length() != 1 {
            abort("stage \{idx}: expected one body for \{planet_layer}")
          }
          let raw_planet = planet_comp.bodies[0]
          let planet_part = fabricated_part(
            "MG-PLANET-\{idx}",
            "Printed planetary planet gear; press the flanged bearing into the counterbore from the top face until it seats flush",
            "carbon fiber nylon",
            "3D print",
            3.0,
          )
          let planet_body0 = {
            ..raw_planet,
            name: "\{name}_stage\{idx}_planet_\{i}",
            node: raw_planet.node
            .with_name("\{name}_stage\{idx}_planet_\{i}")
            .with_color(@step_cad.Rgb::blue()),
            part: Some(planet_part),
          }
          let planet_body = if info.bearing.flange_thickness_mm > 0.0 {
            let pocket_radius = info.bearing.flange_outer_mm / 2.0 +
              PLANET_POCKET_CLEARANCE_MM
            let pocket_cutter = @step_cad.Cylinder::new(
                pocket_radius * 2.0,
                info.bearing.flange_thickness_mm + 0.5,
              )
              .with_name("\{name}_stage\{idx}_planet_\{i}_pocket_cutter")
              .translate(z=info.gear_length - info.bearing.flange_thickness_mm)
            {
              ..planet_body0,
              node: @step_cad.difference(
                planet_body0.node,
                [pocket_cutter],
                name="\{name}_stage\{idx}_planet_\{i}",
              ).with_color(@step_cad.Rgb::blue()),
            }
          } else {
            planet_body0
          }
          let mut planet = @cad.Component::new(
              "\{name}_stage\{idx}_planet_\{i}",
              description="Printed planetary planet gear with flanged bearing",
            )
            .with_param("bearing", info.bearing.designation)
            .with_param("bearing_press_mm", "0.06")
            .add_body(planet_body)
            .add_mate_mm_deg("bottom")
            .add_mate_mm_deg("top", z=info.gear_length)
            .add_mate_mm_deg("origin")
            .with_part(planet_part)
          let bearing = flanged_bearing_component(
            "\{name}_stage\{idx}_planet_\{i}_bearing",
            info.bearing,
            detail,
          )
          planet = planet.attach(
            "\{name}_stage\{idx}_planet_\{i}_bearing_merge",
            parent_mate="top",
            bearing,
            child_mate="flange_top_reversed",
            spec=@cad.JointSpec::merge_rigid(
              offset_mm=-info.bearing.flange_thickness_mm,
            ),
          )
          c = c.attach(
            "\{name}_stage\{idx}_planet_\{i}_joint",
            parent_mate="pin_\{i}",
            planet,
            child_mate="origin",
            spec=@cad.JointSpec::continuous(
              limit=Some(@urdf.JointLimit::new(effort=10.0, velocity=30.0)),
              dynamics=Some(
                @urdf.JointDynamics::new(damping=0.02, friction=0.01),
              ),
              mimic=Some(
                @urdf.JointMimic::new(
                  driver_joint,
                  multiplier=planet_multiplier,
                ),
              ),
            ),
          )
        }
        c
      }
      Cycloidal =>
        build_cycloidal_output_carrier(
          "\{name}_stage\{idx}_carrier",
          "MG-CYC-CARRIER-\{idx}",
          stage_step,
          info.cycloidal_layout.unwrap(),
          info.carrier_plate_radius,
          clearance,
          carrier_thickness_mm,
          info.carrier_shaft_diam,
          info.carrier_shaft_length,
          hub_seat,
        )
      Harmonic =>
        build_harmonic_output_carrier(
          "\{name}_stage\{idx}_carrier",
          "MG-HARM-CARRIER-\{idx}",
          stage_step,
          info.harmonic_layout.unwrap(),
          info.carrier_plate_radius,
          clearance,
          carrier_thickness_mm,
          info.carrier_shaft_diam,
          info.carrier_shaft_length,
          hub_seat,
        )
      SteppedPlanetary =>
        build_stepped_output_carrier(
          "\{name}_stage\{idx}_carrier",
          "MG-STEPPED-CARRIER-\{idx}",
          stage_step,
          info.stepped_layout.unwrap(),
          info.carrier_plate_radius,
          clearance,
          carrier_thickness_mm,
          info.carrier_shaft_diam,
          info.carrier_shaft_length,
          hub_seat,
        )
      Wolfrom =>
        build_wolfrom_output_carrier(
          "\{name}_stage\{idx}_carrier",
          "MG-WOLFROM-CARRIER-\{idx}",
          stage_step,
          info.wolfrom_layout.unwrap(),
          info.carrier_plate_radius,
          clearance,
          carrier_thickness_mm,
          info.carrier_shaft_diam,
          info.carrier_shaft_length,
          hub_seat,
        )
      FlatHarmonic =>
        build_flat_harmonic_output_carrier(
          "\{name}_stage\{idx}_carrier",
          "MG-FLAT-HARM-CARRIER-\{idx}",
          stage_step,
          info.flat_harmonic_layout.unwrap(),
          info.carrier_plate_radius,
          clearance,
          carrier_thickness_mm,
          info.carrier_shaft_diam,
          info.carrier_shaft_length,
          hub_seat,
        )
    }
    casing = casing.attach(
      info.carrier_joint,
      parent_mate=info.carrier_mount,
      carrier,
      child_mate="bottom",
      spec=@cad.JointSpec::continuous(
        limit=Some(@urdf.JointLimit::new(effort=10.0, velocity=30.0)),
        dynamics=Some(@urdf.JointDynamics::new(damping=0.02, friction=0.01)),
        mimic=Some(
          @urdf.JointMimic::new(driver_joint, multiplier=carrier_multiplier),
        ),
      ),
    )
    // Input coupling for non-A12 Stage 1 or subsequent continuous stages.
    if !(k == 0 && is_a12) {
      let sun_source = if k == 0 {
        rotor_joint
      } else {
        finalized[k - 1].carrier_joint
      }
      set_joint_mimic(
        casing,
        info.sun_joint,
        @urdf.JointMimic::new(sun_source, multiplier=1.0),
      )
    }
  }
  // ---------------------------------------------------------------------
  // Motor cap or ventilated A12 housing: fixed stator mount on casing.
  // ---------------------------------------------------------------------
  if is_a12 {
    let housing_part = fabricated_part(
      "MG-MOTOR-HOUSING", "Printed ventilated A12 stator housing (126.8 mm barrel, 6 cooling windows, 15 mm sensor bore, strong M4 CSK stator mount, and centered M3 moteus C1 standoffs)",
      "carbon fiber nylon", "3D print", 28.0,
    )
    let housing_comp = a12_motor_mount(
      name~,
      casing_outer~,
      flange_outer_radius~,
      casing_bolt_radius~,
      frame_bolt_circle_mm=eff_frame_bolt_circle,
      housing_part~,
      heat_set_inserts~,
      moteus_shroud~,
      top_recess_radius_mm=casing_outer - 1.5,
      detail~,
    )
    casing = casing
      .attach(
        name + "_motor_housing_merge",
        parent_mate="origin",
        housing_comp,
        child_mate="top",
        spec=@cad.JointSpec::merge_rigid(),
      )
      .attach_to(
        name + "_motor_housing",
        name + "_motor_mount_joint",
        parent_mate="motor_mount",
        motor,
        child_mate="mount",
        spec=@cad.JointSpec::fixed(),
      )
  } else {
    let motor_cap_part = fabricated_part(
      "MG-MOTOR-CAP", "Printed motor end cap with motor bolt pattern, shaft clearance bore, casing screws, and frame mounting holes",
      "carbon fiber nylon", "3D print", 12.0,
    )
    let enc_inner_r = p.diameter_mm / 2.0 + (if is_nema { 1.5 } else { 6.0 })
    let enc_outer_r = casing_outer.max(enc_inner_r + 3.5)
    if motor_enclosure {
      let min_frame_r = enc_outer_r + 7.0
      if eff_frame_bolt_circle / 2.0 < min_frame_r {
        eff_frame_bolt_circle = 2.0 * min_frame_r
      }
    }
    let nema_corner_radius = nema.bolt_spacing_mm * 0.7071067811865476
    let motor_cap_outer_radius = if is_nema {
      (nema_corner_radius + nema.mounting_hole_diameter_mm / 2.0 + 4.0)
      .max(eff_frame_bolt_circle / 2.0 + 4.0)
      .max(flange_outer_radius)
    } else {
      flange_outer_radius
    }
    let motor_cap_outer_radius = motor_cap_outer_radius
      .max(eff_frame_bolt_circle / 2.0 + 4.0)
      .max(enc_outer_r + 1.0)
    let motor_cap_shaft_bore = p.shaft_diameter_mm +
      MOTOR_CAP_SHAFT_CLEARANCE_MM
    let motor_cap_holes : Array[(Double, Double, Double)] = [
      (0.0, 0.0, motor_cap_shaft_bore),
    ]
    if is_nema {
      let half = nema.bolt_spacing_mm / 2.0
      let hole_d = nema.mounting_hole_diameter_mm
      motor_cap_holes.push((half, half, hole_d))
      motor_cap_holes.push((-half, half, hole_d))
      motor_cap_holes.push((-half, -half, hole_d))
      motor_cap_holes.push((half, -half, hole_d))
    } else {
      let motor_bolt_radius = p.bolt_circle_mm / 2.0
      for i in 0..<4 {
        let theta = 2.0 * @math.PI * i.to_double() / 4.0
        motor_cap_holes.push(
          (
            motor_bolt_radius * @math.cos(theta),
            motor_bolt_radius * @math.sin(theta),
            p.mount_hole_mm,
          ),
        )
      }
    }
    for i in 0..<6 {
      let theta = 2.0 * @math.PI * i.to_double() / 6.0
      motor_cap_holes.push(
        (
          casing_bolt_radius * @math.cos(theta),
          casing_bolt_radius * @math.sin(theta),
          3.4,
        ),
      )
    }
    for i in 0..<4 {
      let theta = 2.0 * @math.PI * (i.to_double() + 0.5) / 4.0
      motor_cap_holes.push(
        (
          eff_frame_bolt_circle / 2.0 * @math.cos(theta),
          eff_frame_bolt_circle / 2.0 * @math.sin(theta),
          5.5,
        ),
      )
    }
    if !is_nema {
      // Place phase-wire passthrough at 25 deg so it clears motor bolts (0/90 deg),
      // frame mount bolts (45/135 deg), and casing flange bolts (0/60 deg).
      let phase_radius = p.diameter_mm * 0.5 + 3.0
      let phase_angle = 25.0 * @math.PI / 180.0
      motor_cap_holes.push(
        (
          phase_radius * @math.cos(phase_angle),
          phase_radius * @math.sin(phase_angle),
          5.0,
        ),
      )
    }
    let cap_cutters : Array[@step_cad.SceneNode] = []
    if is_nema {
      let pilot_depth = (nema.pilot_length_mm + 0.3).min(
        motor_cap_thickness - MOTOR_CAP_MIN_WEB_MM,
      )
      cap_cutters.push(
        @step_cad.Cylinder::new(nema.pilot_diameter_mm + 0.2, pilot_depth)
        .with_name(name + "_pilot_counterbore")
        .translate(z=0.0),
      )
    }
    if stage_flush {
      let clear_radius = casing_outer - 1.5
      cap_cutters.push(
        @step_cad.Cylinder::new(
          2.0 * clear_radius,
          STAGE_BOTTOM_CLEARANCE_MM + 0.5,
        )
        .with_name(name + "_stage_clearance_recess")
        .translate(z=motor_cap_thickness - STAGE_BOTTOM_CLEARANCE_MM),
      )
      if stage1_hub_length > 0.0 {
        let deep_depth = stage1_hub_length + STAGE_BOTTOM_CLEARANCE_MM
        let deep_radius = stage1_hub_diam / 2.0 + INPUT_HUB_RECESS_CLEARANCE_MM
        cap_cutters.push(
          @step_cad.Cylinder::new(2.0 * deep_radius, deep_depth + 0.5)
          .with_name(name + "_input_hub_recess")
          .translate(z=motor_cap_thickness - deep_depth),
        )
      }
    }
    if heat_set_inserts {
      for i in 0..<6 {
        let theta = 2.0 * @math.PI * i.to_double() / 6.0
        cap_cutters.push(
          @step_cad.Cylinder::new(4.3, MOTOR_CAP_INSERT_LEN_MM + 0.2)
          .with_name(name + "_cap_insert_cut_\{i}")
          .translate(
            x=casing_bolt_radius * @math.cos(theta),
            y=casing_bolt_radius * @math.sin(theta),
            z=motor_cap_thickness - MOTOR_CAP_INSERT_LEN_MM,
          ),
        )
      }
    }
    let cap_plate = actuator_plate_body(
      name + "_motor_cap",
      motor_cap_outer_radius * 2.0,
      motor_cap_thickness,
      0.0,
      motor_cap_holes,
      @urdf.Density::carbon_fiber(),
      @step_cad.Rgb::black(),
      detail,
    ).with_part(motor_cap_part)
    let motor_cap_body = if cap_cutters.length() > 0 {
      {
        ..cap_plate,
        node: @step_cad.difference(
          cap_plate.node,
          cap_cutters,
          name=cap_plate.name,
        ).with_color(@step_cad.Rgb::black()),
      }
    } else {
      cap_plate
    }
    let mut motor_cap_comp = @cad.Component::new(
        name + "_motor_cap_component",
        description="Printed motor end cap",
      )
      .with_part(motor_cap_part)
      .add_body(motor_cap_body)
    if heat_set_inserts {
      for i in 0..<6 {
        let theta = 2.0 * @math.PI * i.to_double() / 6.0
        motor_cap_comp = motor_cap_comp
          .add_mate_mm_deg(
            "motor_cap_insert_\{i}",
            x=casing_bolt_radius * @math.cos(theta),
            y=casing_bolt_radius * @math.sin(theta),
            z=motor_cap_thickness,
            rx_deg=180.0,
          )
          .attach(
            name + "_motor_cap_insert_merge_\{i}",
            parent_mate="motor_cap_insert_\{i}",
            mg_tag_bodies(
              name + "_motor_cap_insert_\{i}",
              heat_set_insert(
                name=name + "_motor_cap_insert_\{i}",
                outer_diam_mm=4.5,
                inner_diam_mm=3.0,
                length_mm=MOTOR_CAP_INSERT_LEN_MM,
              ),
            ),
            child_mate="seat",
            spec=@cad.JointSpec::merge_rigid(),
          )
      }
    }
    casing = casing
      .attach(
        name + "_motor_cap_merge",
        parent_mate="origin",
        motor_cap_comp,
        child_mate="origin",
        spec=@cad.JointSpec::merge_rigid(offset_mm=motor_cap_bottom),
      )
      .add_mate_mm_deg("motor_mount", z=motor_cap_bottom, axis=(0.0, 0.0, -1.0))
      .add_mate_mm_deg("frame_mount", z=motor_cap_bottom, axis=(0.0, 0.0, -1.0))
    if is_nema {
      let half = nema.bolt_spacing_mm / 2.0
      casing = casing
        .add_mate_mm_deg(
          "nema_mount",
          z=motor_cap_bottom,
          axis=(0.0, 0.0, -1.0),
        )
        .add_mate_mm_deg(
          "nema_mount_hole_0",
          x=half,
          y=half,
          z=motor_cap_bottom,
          axis=(0.0, 0.0, -1.0),
        )
        .add_mate_mm_deg(
          "nema_mount_hole_1",
          x=-half,
          y=half,
          z=motor_cap_bottom,
          axis=(0.0, 0.0, -1.0),
        )
        .add_mate_mm_deg(
          "nema_mount_hole_2",
          x=-half,
          y=-half,
          z=motor_cap_bottom,
          axis=(0.0, 0.0, -1.0),
        )
        .add_mate_mm_deg(
          "nema_mount_hole_3",
          x=half,
          y=-half,
          z=motor_cap_bottom,
          axis=(0.0, 0.0, -1.0),
        )
    }
    for i in 0..<4 {
      let theta = 2.0 * @math.PI * (i.to_double() + 0.5) / 4.0
      casing = casing.add_mate_mm_deg(
        "frame_mount_\{i}",
        x=eff_frame_bolt_circle / 2.0 * @math.cos(theta),
        y=eff_frame_bolt_circle / 2.0 * @math.sin(theta),
        z=motor_cap_bottom,
        axis=(0.0, 0.0, -1.0),
      )
    }
    // Motor stator fixed to the casing; its rotor joint is the command input.
    casing = casing.attach(
      name + "_motor_mount_joint",
      parent_mate="motor_mount",
      motor,
      child_mate="mount",
      spec=@cad.JointSpec::fixed(),
    )
    if motor_enclosure {
      let enc_part = fabricated_part(
        "MG-MOTOR-HOUSING", "Printed cylindrical motor enclosure barrel and ventilated rear cap surrounding the BLDC motor",
        "carbon fiber nylon", "3D print", 14.0,
      )
      let enc_barrel_len = p.body_length_mm + 4.0
      let enc_end_thick = 4.0
      let enc_holes : Array[(Double, Double, Double)] = [
        (0.0, 0.0, (p.diameter_mm * 0.32).max(14.0)),
      ]
      let vent_r = (enc_inner_r * 0.65).max(12.0)
      for i in 0..<6 {
        let theta = 2.0 * @math.PI * i.to_double() / 6.0
        enc_holes.push(
          (vent_r * @math.cos(theta), vent_r * @math.sin(theta), 6.0),
        )
      }
      let enc_comp = @cad.Component::new(
          name + "_motor_housing",
          description="Printed cylindrical motor enclosure barrel and rear cap",
        )
        .with_part(enc_part)
        .add_body(
          @cad.BodyPart::tube_mm(
            name + "_motor_housing_barrel",
            enc_outer_r * 2.0,
            enc_inner_r * 2.0,
            enc_barrel_len,
            z_mm=-enc_barrel_len / 2.0,
            density=@urdf.Density::carbon_fiber(),
            color=@step_cad.Rgb::black(),
          ).with_part(enc_part),
        )
        .add_body(
          actuator_plate_body(
            name + "_motor_housing_cap",
            enc_outer_r * 2.0,
            enc_end_thick,
            -(enc_barrel_len + enc_end_thick),
            enc_holes,
            @urdf.Density::carbon_fiber(),
            @step_cad.Rgb::black(),
            detail,
          ).with_part(enc_part),
        )
      casing = casing.attach(
        name + "_motor_housing_merge",
        parent_mate="origin",
        enc_comp,
        child_mate="origin",
        spec=@cad.JointSpec::merge_rigid(offset_mm=motor_cap_bottom),
      )
    }
    // The motor is a purchased solid, so its mounting screws are a schedule.
    let motor_screw_size = if is_nema {
      mount_screw_size_for_hole(nema.mounting_hole_diameter_mm)
    } else if p.mount_hole_mm > 3.5 {
      @step_standards.M4
    } else {
      @step_standards.M3
    }
    let motor_screw_thread = motor_screw_size.designation()
    let motor_m4 = motor_screw_thread == "M4"
    let motor_screw_engagement = motor_screw_size.nominal_diameter_mm() * 1.5
    let motor_screw_length = standard_shcs_len(
      motor_cap_thickness + motor_screw_engagement,
    )
    let motor_screw_cost = if is_nema {
      mount_screw_cost_usd(motor_screw_size)
    } else if motor_m4 {
      0.50
    } else {
      0.35
    }
    let motor_screw_part = purchased_part(
      "ISO4762-\{motor_screw_thread}x\{fmt_mm(motor_screw_length)}",
      "ISO 4762 socket head cap screw \{motor_screw_thread} x \{fmt_mm(motor_screw_length)} mm",
      "steel",
      motor_screw_cost,
    )
    let motor_screw_torque = if is_nema {
      mount_screw_torque_nm(motor_screw_size)
    } else if motor_m4 {
      2.0
    } else {
      0.8
    }
    casing = casing.add_fastener(
      @cad.Fastener::new(
        "motor_mount_screws",
        @cad.FastenerKind::Screw,
        thread=motor_screw_thread,
        length_mm=motor_screw_length,
        engagement_mm=motor_screw_length - motor_cap_thickness,
        quantity=4,
        torque_nm=motor_screw_torque,
        references=[name + "_motor_cap"],
        part=Some(motor_screw_part),
      ),
    )
  }
  // ---------------------------------------------------------------------
  // Output cap with the output bearing and static mounting interface.
  // ---------------------------------------------------------------------
  let last_top_phase_deg = if stage_flush {
    if (stage_count - 1) % 2 == 0 {
      30.0
    } else {
      0.0
    }
  } else {
    0.0
  }
  let output_cap_part = fabricated_part(
    "MG-OUTPUT-CAP", "Printed output end cap with the output bearing seat, casing screws, and frame mounting holes",
    "carbon fiber nylon", "3D print", 12.0,
  )
  let output_cap_holes : Array[(Double, Double, Double)] = [
    (0.0, 0.0, out_bearing.outer_mm - 0.1),
  ]
  for i in 0..<6 {
    let theta = (last_top_phase_deg + 60.0 * i.to_double()) * @math.PI / 180.0
    output_cap_holes.push(
      (
        casing_bolt_radius * @math.cos(theta),
        casing_bolt_radius * @math.sin(theta),
        3.4,
      ),
    )
  }
  let out_frame_bolt_circle = if frame_bolt_circle_mm <= 0.0 &&
    stage_flush &&
    eff_frame_bolt_circle / 2.0 < casing_outer + 2.5 {
    casing_bolt_radius * 2.0
  } else {
    eff_frame_bolt_circle
  }
  for i in 0..<4 {
    let theta = 2.0 * @math.PI * (i.to_double() + 0.5) / 4.0
    output_cap_holes.push(
      (
        out_frame_bolt_circle / 2.0 * @math.cos(theta),
        out_frame_bolt_circle / 2.0 * @math.sin(theta),
        5.5,
      ),
    )
  }
  let output_cap_outer_radius = flange_outer_radius.max(
    out_frame_bolt_circle / 2.0 + 4.5,
  )
  let output_cap_bottom = output_cap_top - output_cap_thickness
  let output_cap_body = if dual_output_bearing {
    let bore_r = (out_bearing.outer_mm - 0.1) / 2.0
    let turret_r = if out_bearing.flange_outer_mm / 2.0 + 1.5 > 17.2 {
      out_bearing.flange_outer_mm / 2.0 + 1.5
    } else {
      17.2
    }
    let total_span = output_cap_thickness + output_turret_extra
    let blank = @step_cad.RevolvedProfile::polyline(
        [
          (bore_r, 0.0),
          (output_cap_outer_radius, 0.0),
          (output_cap_outer_radius, output_cap_thickness),
          (turret_r, output_cap_thickness),
          (turret_r, total_span),
          (bore_r, total_span),
        ],
        closed=true,
      )
      .as_shape()
      .with_name(name + "_output_cap_blank")
    let cap_cutters : Array[@step_cad.SceneNode] = []
    for i in 1..<output_cap_holes.length() {
      let (hx, hy, hd) = output_cap_holes[i]
      cap_cutters.push(
        @step_cad.Cylinder::new(hd, output_cap_thickness + 2.0)
        .with_name(name + "_output_cap_hole_\{i}")
        .translate(x=hx, y=hy, z=-1.0),
      )
    }
    @step_cad.difference(blank, cap_cutters, name=name + "_output_cap").with_color(
      @step_cad.Rgb::black(),
    )
  } else {
    actuator_plate_body(
      name + "_output_cap",
      output_cap_outer_radius * 2.0,
      output_cap_thickness,
      0.0,
      output_cap_holes,
      @urdf.Density::carbon_fiber(),
      @step_cad.Rgb::black(),
      detail,
    ).node
  }
  let output_cap_comp = @cad.Component::new(
      name + "_output_cap_component",
      description="Printed output end cap",
    )
    .with_part(output_cap_part)
    .add_body(
      @cad.BodyPart::from_scene_node(
        output_cap_body,
        density=@urdf.Density::carbon_fiber(),
        part=Some(output_cap_part),
      ),
    )
  casing = casing
    .attach(
      name + "_output_cap_merge",
      parent_mate="origin",
      output_cap_comp,
      child_mate="origin",
      spec=@cad.JointSpec::merge_rigid(offset_mm=output_cap_bottom),
    )
    .add_mate_mm_deg("output_mount", z=output_cap_top)
    .add_mate_mm_deg("frame_mount_out", z=output_cap_top, axis=(0.0, 0.0, 1.0))
    .add_mate_mm_deg("output_bearing", z=output_bearing_top)
  for i in 0..<4 {
    let theta = 2.0 * @math.PI * (i.to_double() + 0.5) / 4.0
    casing = casing.add_mate_mm_deg(
      "frame_mount_out_\{i}",
      x=out_frame_bolt_circle / 2.0 * @math.cos(theta),
      y=out_frame_bolt_circle / 2.0 * @math.sin(theta),
      z=output_cap_top,
    )
  }
  let output_bearing_comp = flanged_bearing_component(
    name + "_output_bearing",
    out_bearing,
    detail,
  )
  casing = casing.attach(
    name + "_output_bearing_merge",
    parent_mate="output_bearing",
    output_bearing_comp,
    child_mate="flange_top_reversed",
    spec=@cad.JointSpec::merge_rigid(),
  )
  if dual_output_bearing {
    let inner_bearing_comp = flanged_bearing_component(
      name + "_output_bearing_inner",
      out_bearing,
      detail,
    )
    casing = casing
      .add_mate_mm_deg(
        "output_bearing_inner",
        z=output_cap_bottom,
        axis=(0.0, 0.0, -1.0),
      )
      .attach(
        name + "_output_bearing_inner_merge",
        parent_mate="output_bearing_inner",
        inner_bearing_comp,
        child_mate="flange_top",
        spec=@cad.JointSpec::merge_rigid(),
      )
  }
  // ---------------------------------------------------------------------
  // Casing joint and cap screws, and their heat-set inserts.
  // ---------------------------------------------------------------------
  let insert_len = if stage_flush { 4.0 } else { 6.0 }
  if heat_set_inserts {
    for k in 0..<stage_count {
      let idx = k + 1
      for i in 0..<6 {
        casing = casing.attach(
          "\{name}_stage\{idx}_top_insert_merge_\{i}",
          parent_mate="\{name}_stage\{idx}_top_bolt_\{i}",
          mg_tag_bodies(
            "\{name}_stage\{idx}_top_insert_\{i}",
            heat_set_insert(
              name="\{name}_stage\{idx}_top_insert_\{i}",
              outer_diam_mm=4.5,
              inner_diam_mm=3.0,
              length_mm=insert_len,
            ),
          ),
          child_mate="seat",
          spec=@cad.JointSpec::merge_rigid(),
        )
      }
    }
  }
  // Stage 1 to motor housing/cap screws.
  for i in 0..<6 {
    let theta = 2.0 * @math.PI * i.to_double() / 6.0
    let bx = casing_bolt_radius * @math.cos(theta)
    let by = casing_bolt_radius * @math.sin(theta)
    if is_a12 {
      // Bolt downward from Stage 1 bottom flange into MG-MOTOR-HOUSING inserts.
      casing = casing
        .add_mate_mm_deg(
          name + "_motor_cap_bolt_\{i}",
          x=bx,
          y=by,
          z=flange_thickness_mm,
        )
        .attach(
          name + "_motor_cap_screw_merge_\{i}",
          parent_mate=name + "_motor_cap_bolt_\{i}",
          mg_tag_bodies(
            "\{name}_motor_cap_screw_\{i}",
            iso_shcs_screw(
              name="\{name}_motor_cap_screw_\{i}",
              size=@step_standards.M3,
              length_mm=standard_shcs_len(flange_thickness_mm + 4.0),
              detail~,
            ),
          ),
          child_mate="head_seat",
          spec=@cad.JointSpec::merge_rigid(),
        )
    } else {
      // Bolt downward from the exposed top face of the Stage 1 bottom flange
      // into heat-set inserts in the motor cap. This keeps the heads clear of
      // the motor body for every frame size.
      let flange_top_z = if stage_flush { flange_thickness_mm } else { 0.0 }
      casing = casing
        .add_mate_mm_deg(
          name + "_motor_cap_bolt_\{i}",
          x=bx,
          y=by,
          z=flange_top_z,
        )
        .attach(
          name + "_motor_cap_screw_merge_\{i}",
          parent_mate=name + "_motor_cap_bolt_\{i}",
          mg_tag_bodies(
            "\{name}_motor_cap_screw_\{i}",
            iso_shcs_screw(
              name="\{name}_motor_cap_screw_\{i}",
              size=@step_standards.M3,
              length_mm=standard_shcs_len(
                flange_thickness_mm + MOTOR_CAP_INSERT_LEN_MM,
              ),
              detail~,
            ),
          ),
          child_mate="head_seat",
          spec=@cad.JointSpec::merge_rigid(),
        )
    }
  }
  // Stage-to-stage screws: heads on the upper bottom flange, shanks down into
  // the lower top-flange inserts.
  let stage_screw_len = standard_shcs_len(
    flange_thickness_mm + (if stage_flush { 4.0 } else { 6.0 }),
  )
  for k in 1..<stage_count {
    let idx = k + 1
    let info = finalized[k]
    let b_phase_deg = if stage_flush {
      if k % 2 == 0 {
        0.0
      } else {
        30.0
      }
    } else {
      0.0
    }
    for i in 0..<6 {
      let theta = (b_phase_deg + 60.0 * i.to_double()) * @math.PI / 180.0
      let bx = casing_bolt_radius * @math.cos(theta)
      let by = casing_bolt_radius * @math.sin(theta)
      casing = casing
        .add_mate_mm_deg(
          "\{name}_stage\{idx}_joint_bolt_\{i}",
          x=bx,
          y=by,
          z=if stage_flush { info.z0 + flange_thickness_mm } else { info.z0 },
        )
        .attach(
          "\{name}_stage\{idx}_joint_screw_merge_\{i}",
          parent_mate="\{name}_stage\{idx}_joint_bolt_\{i}",
          mg_tag_bodies(
            "\{name}_stage\{idx}_joint_screw_\{i}",
            iso_shcs_screw(
              name="\{name}_stage\{idx}_joint_screw_\{i}",
              size=@step_standards.M3,
              length_mm=stage_screw_len,
              detail~,
            ),
          ),
          child_mate="head_seat",
          spec=@cad.JointSpec::merge_rigid(),
        )
    }
  }
  // Output cap screws: heads on the cap top, shanks down into the final top
  // flange inserts.
  for i in 0..<6 {
    let theta = (last_top_phase_deg + 60.0 * i.to_double()) * @math.PI / 180.0
    let bx = casing_bolt_radius * @math.cos(theta)
    let by = casing_bolt_radius * @math.sin(theta)
    casing = casing
      .add_mate_mm_deg(
        name + "_output_cap_bolt_\{i}",
        x=bx,
        y=by,
        z=output_cap_top,
      )
      .attach(
        name + "_output_cap_screw_merge_\{i}",
        parent_mate=name + "_output_cap_bolt_\{i}",
        mg_tag_bodies(
          "\{name}_output_cap_screw_\{i}",
          iso_shcs_screw(
            name="\{name}_output_cap_screw_\{i}",
            size=@step_standards.M3,
            length_mm=standard_shcs_len(output_cap_thickness + 6.0),
            detail~,
          ),
        ),
        child_mate="head_seat",
        spec=@cad.JointSpec::merge_rigid(),
      )
  }
  // ---------------------------------------------------------------------
  // Rotating output interface: flange hub plus a clamp collar.
  // ---------------------------------------------------------------------
  if output_hub {
    let hub_comp = if bolted_flange {
      proper_output_flange(
        name~,
        output_shaft_diam_mm=output_shaft_diam,
        adapter_thickness_mm=proper_adapter_thickness,
        flange_thickness_mm=proper_flange_thickness,
        drive_bolt_length_mm=10.0,
        detail~,
      )
    } else {
      output_flange_hub(
        name~,
        output_shaft_diam_mm=output_shaft_diam,
        hub_diam_mm=output_hub_diam_mm,
        hub_thickness_mm=output_hub_thickness_mm,
        bolt_circle_mm=output_bolt_circle_mm,
        collar_width_mm=output_collar_width_mm,
        collar_outer_diam_mm=output_collar_outer_diam_mm,
        collar_between_mm=eff_collar_between,
        tire_mount_bolt_circle_mm~,
        tire_mount_bolt_count~,
        tire_mount_bolt_phase_deg~,
        tire_mount_bolt_hole_mm~,
        tire_mount_flush~,
        dual_output_bearing~,
        detail~,
      )
    }
    casing = casing.attach_to(
      motorized_last_carrier_name(name, stage_count),
      name + "_output_hub_joint",
      parent_mate="output_hub_seat",
      hub_comp,
      child_mate="back",
      spec=@cad.JointSpec::merge_rigid(),
    )
  }
  // ---------------------------------------------------------------------
  // Stage reduction records, actuator specification, and control binding.
  // ---------------------------------------------------------------------
  let mut signed_reduction = 1.0
  let mut efficiency = 1.0
  let stage_type_names : Array[String] = []
  for info in finalized {
    signed_reduction = signed_reduction * info.spec.signed_reduction()
    efficiency = efficiency * info.spec.efficiency()
    stage_type_names.push(
      match info.spec.kind {
        Planetary => "planetary"
        Cycloidal => "cycloidal"
        Harmonic => "harmonic"
        SteppedPlanetary => "stepped-planetary"
        Wolfrom => "wolfrom"
        FlatHarmonic => "flat-harmonic"
      },
    )
  }
  let total_reduction = signed_reduction.abs()
  let input_torque = if is_nema {
    nema.torque_rated_nm
  } else {
    bldc_rated_torque(p)
  }
  let output_torque = input_torque * total_reduction * efficiency
  let geared_spec = @cad.ActuatorSpec::new(
    if is_nema {
      @cad.ActuatorKind::Stepper
    } else {
      @cad.ActuatorKind::Bldc
    },
    model="Motorized gearbox (" + stage_type_names.join("+") + ") " + p.name,
    voltage_v=p.voltage_v,
    current_rated_a=p.current_rated_a,
    current_stall_a=p.current_peak_a,
    torque_rated_nm=output_torque,
    driver=if is_nema {
      nema.driver
    } else if is_a12 {
      "moteus C1 / FOC"
    } else {
      "VESC / SimpleFOC"
    },
    interface=if is_nema { "STEP/DIR" } else { "CAN" },
    encoder=if is_nema {
      "none (stepper open-loop; optional external encoder)"
    } else {
      "rotor magnet read by a rear-mounted moteus C1 (AS5047P); 1:1 with stage-1 input"
    },
  )
  let mut out = casing
    .with_actuator(geared_spec)
    .with_param("stage_types", stage_type_names.join(","))
    .with_param("reduction", total_reduction.to_string())
    .with_param("signed_reduction", signed_reduction.to_string())
    .with_param("output_torque_nm", output_torque.to_string())
    .with_param("output_shaft_protrusion_mm", output_protrusion.to_string())
    .with_param("motor_cap_thickness_mm", motor_cap_thickness.to_string())
    .with_param("output_cap_thickness_mm", output_cap_thickness.to_string())
    .add_fit(
      @cad.Fit::new(
        "planet_bearing_seat",
        @cad.FitClass::Interference,
        nominal_mm=finalized[0].bearing.outer_mm,
        min_mm=finalized[0].bearing.outer_mm - 0.12,
        max_mm=finalized[0].bearing.outer_mm,
      ),
    )
    .add_fit(
      @cad.Fit::new(
        "output_bearing_seat",
        @cad.FitClass::Transition,
        nominal_mm=out_bearing.outer_mm,
        min_mm=out_bearing.outer_mm - 0.1,
        max_mm=out_bearing.outer_mm,
      ),
    )
    .add_fit(
      @cad.Fit::new(
        "output_hub_bore",
        @cad.FitClass::Interference,
        nominal_mm=output_shaft_diam,
        min_mm=output_shaft_diam - 0.06,
        max_mm=output_shaft_diam,
      ),
    )
  if add_binding {
    out = out.add_control_binding(
      @cad.ControlBinding::new(
        rotor_joint,
        actuator=name + "_motor_stator",
        channel=if is_nema { "step0" } else { "can0:1" },
        gear_ratio=total_reduction,
        soft_lower=Some(-1000.0),
        soft_upper=Some(1000.0),
      ),
    )
  }

  //
  out.with_motions(motorized_gearbox_motions(effective_stages, name~))
}
