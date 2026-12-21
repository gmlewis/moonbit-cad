///|
/// NemaPreset is a typical catalog envelope for one common NEMA stepper
/// frame, combining the `gmlewis/step` NEMA mounting interface with common
/// body, shaft, torque, current, and cost defaults.
pub(all) struct NemaPreset {
  /// Canonical lowercase preset identifier, e.g. "nema17".
  name : String
  /// NEMA frame designation, e.g. "NEMA17".
  designation : String
  /// Square body width across flats, in millimeters.
  frame_mm : Double
  /// Spacing between adjacent mounting-hole centers on the square pattern, in millimeters.
  bolt_spacing_mm : Double
  /// Diameter of each mounting hole, in millimeters.
  mounting_hole_diameter_mm : Double
  /// Front pilot boss diameter, in millimeters.
  pilot_diameter_mm : Double
  /// Front pilot boss axial length, in millimeters.
  pilot_length_mm : Double
  /// Output shaft diameter, in millimeters.
  shaft_diameter_mm : Double
  /// Typical motor body length, in millimeters.
  body_length_mm : Double
  /// Typical output shaft length, in millimeters.
  shaft_length_mm : Double
  /// Rated holding torque, in newton-meters.
  torque_rated_nm : Double
  /// Maximum usable shaft speed, in radians per second.
  max_vel_rad_s : Double
  /// Rated operating voltage, in volts.
  voltage_v : Double
  /// Rated phase current, in amperes.
  current_rated_a : Double
  /// Stall/peak phase current, in amperes.
  current_stall_a : Double
  /// Typical stepper driver for this frame.
  driver : String
  /// Approximate unit cost, in US dollars.
  cost_usd : Double
}

///|
/// nema_preset_names returns the canonical preset IDs, small to large.
pub fn nema_preset_names() -> Array[String] {
  [
    "nema8", "nema11", "nema14", "nema17", "nema23", "nema24", "nema34", "nema42",
  ]
}

///|
/// nema_preset resolves a NEMA frame designation or alias (for example
/// "nema17", "NEMA17", or "17") into a typical stepper preset.
pub fn nema_preset(name : String) -> NemaPreset? {
  let frame = match @step_motors.nema_frame(name) {
    Ok(f) => f
    Err(_) => return None
  }
  let (
    preset_name,
    body_length_mm,
    shaft_length_mm,
    torque_rated_nm,
    max_vel_rad_s,
    voltage_v,
    current_rated_a,
    current_stall_a,
    driver,
    cost_usd,
  ) = match frame.designation {
    "NEMA8" => ("nema8", 28.0, 20.0, 0.03, 40.0, 24.0, 0.6, 0.8, "A4988", 12.0)
    "NEMA11" =>
      ("nema11", 32.0, 20.0, 0.09, 35.0, 24.0, 1.0, 1.2, "A4988", 14.0)
    "NEMA14" =>
      ("nema14", 34.0, 20.0, 0.18, 30.0, 24.0, 1.2, 1.6, "A4988", 16.0)
    "NEMA17" =>
      ("nema17", 40.0, 24.0, 0.45, 30.0, 24.0, 1.5, 1.9, "A4988", 12.0)
    "NEMA23" =>
      ("nema23", 56.0, 21.0, 1.2, 25.0, 24.0, 2.8, 3.5, "TMC2209", 25.0)
    "NEMA24" =>
      ("nema24", 60.0, 24.0, 2.0, 20.0, 24.0, 3.5, 4.5, "TMC2209", 35.0)
    "NEMA34" => ("nema34", 86.0, 32.0, 6.0, 15.0, 48.0, 4.2, 5.5, "DM542", 55.0)
    "NEMA42" =>
      ("nema42", 120.0, 38.1, 12.0, 10.0, 48.0, 5.0, 6.5, "DM542", 110.0)
    _ => return None
  }

  //
  Some({
    name: preset_name,
    designation: frame.designation,
    frame_mm: frame.frame_mm,
    bolt_spacing_mm: frame.bolt_spacing_mm,
    mounting_hole_diameter_mm: frame.mounting_hole_diameter_mm,
    pilot_diameter_mm: frame.pilot_diameter_mm,
    pilot_length_mm: frame.pilot_length_mm,
    shaft_diameter_mm: frame.shaft_diameter_mm,
    body_length_mm,
    shaft_length_mm,
    torque_rated_nm,
    max_vel_rad_s,
    voltage_v,
    current_rated_a,
    current_stall_a,
    driver,
    cost_usd,
  })
}

///|
/// resolve_nema_preset looks up a NEMA preset or aborts with the valid names.
fn resolve_nema_preset(name : String) -> NemaPreset {
  match nema_preset(name) {
    Some(p) => p
    None =>
      abort(
        "unknown NEMA preset '\{name}'; choose one of " +
        nema_preset_names().join(", "),
      )
  }
}

///|
/// nema_preset_for_selection resolves a NEMA choice from either the `preset`
/// argument or the `motor_source` argument.
fn nema_preset_for_selection(
  preset : String,
  motor_source : String,
) -> NemaPreset? {
  match nema_preset(preset) {
    Some(p) => Some(p)
    None => nema_preset(motor_source)
  }
}

///|
/// nema_preset_as_bldc adapts a NEMA preset to the shared BLDC preset shape
/// used for casing, shaft, and actuator sizing. `diameter_mm` is the square
/// body diagonal so motor enclosures clear the corners.
fn nema_preset_as_bldc(np : NemaPreset) -> BldcPreset {
  let diagonal = np.frame_mm * 1.4142135623730951

  //
  {
    name: np.designation,
    diameter_mm: diagonal,
    body_length_mm: np.body_length_mm,
    kv: 0.0,
    pole_pairs: 0,
    voltage_v: np.voltage_v,
    current_rated_a: np.current_rated_a,
    current_peak_a: np.current_stall_a,
    shaft_diameter_mm: np.shaft_diameter_mm,
    shaft_length_mm: np.shaft_length_mm,
    mass_g: 0.0,
    cost_usd: np.cost_usd,
    bolt_circle_mm: np.bolt_spacing_mm * 1.4142135623730951,
    mount_hole_mm: np.mounting_hole_diameter_mm,
    bearing_designation: "",
  }
}

///|
/// mount_screw_size_for_hole maps a NEMA mounting-hole clearance diameter to
/// the matching metric socket-head cap screw.
fn mount_screw_size_for_hole(hole_d_mm : Double) -> @step_standards.MetricSize {
  if hole_d_mm <= 2.95 {
    @step_standards.M2_5
  } else if hole_d_mm <= 3.6 {
    @step_standards.M3
  } else if hole_d_mm <= 4.7 {
    @step_standards.M4
  } else if hole_d_mm <= 5.7 {
    @step_standards.M5
  } else if hole_d_mm <= 6.7 {
    @step_standards.M6
  } else if hole_d_mm <= 8.7 {
    @step_standards.M8
  } else {
    @step_standards.M10
  }
}

///|
/// mount_screw_length_for_size returns a common SHCS length for a motor mount screw.
fn mount_screw_length_for_size(size : @step_standards.MetricSize) -> Double {
  match size {
    @step_standards.M2_5 => 8.0
    @step_standards.M3 => 10.0
    @step_standards.M4 => 12.0
    @step_standards.M5 => 16.0
    @step_standards.M6 => 16.0
    @step_standards.M8 => 25.0
    @step_standards.M10 => 30.0
    _ => 12.0
  }
}

///|
/// mount_screw_torque_nm returns a nominal tightening torque for a motor mount screw.
fn mount_screw_torque_nm(size : @step_standards.MetricSize) -> Double {
  match size {
    @step_standards.M2_5 => 0.4
    @step_standards.M3 => 0.8
    @step_standards.M4 => 2.0
    @step_standards.M5 => 4.0
    @step_standards.M6 => 7.0
    @step_standards.M8 => 15.0
    @step_standards.M10 => 25.0
    _ => 0.8
  }
}

///|
/// mount_screw_cost_usd returns an approximate unit cost for a motor mount screw.
fn mount_screw_cost_usd(size : @step_standards.MetricSize) -> Double {
  match size {
    @step_standards.M2_5 => 0.25
    @step_standards.M3 => 0.35
    @step_standards.M4 => 0.50
    @step_standards.M5 => 0.70
    @step_standards.M6 => 1.00
    @step_standards.M8 => 1.50
    @step_standards.M10 => 2.00
    _ => 0.35
  }
}

///|
/// nema_min_planetary_module returns the smallest gear module that leaves at
/// least `wall_mm` around a sun bore for `sun_teeth` external teeth.
fn nema_min_planetary_module(
  bore_radius_mm : Double,
  sun_teeth : Int32,
  wall_mm : Double,
) -> Double {
  let teeth_factor = sun_teeth.to_double() / 2.0 - 1.25
  if teeth_factor <= 0.0 {
    return 0.0
  }

  //
  (bore_radius_mm + wall_mm) / teeth_factor
}

///|
/// nema_min_harmonic_module returns the smallest gear module whose wave
/// generator hub leaves room for `bore_radius_mm`.
fn nema_min_harmonic_module(
  bore_radius_mm : Double,
  flexspline_teeth : Int32,
  tooth_diff : Int32,
  flex_wall_mm : Double,
  tolerance_mm : Double,
) -> Double {
  let teeth_factor = flexspline_teeth.to_double() / 2.0 -
    1.0 -
    tooth_diff.to_double() / 2.0
  if teeth_factor <= 0.0 {
    return 0.0
  }

  //
  (bore_radius_mm + 2.2 + flex_wall_mm + tolerance_mm) / teeth_factor
}

///|
/// nema_fit_stage_spec scales the first stage of a motorized gearbox when a
/// larger NEMA shaft needs more material around the stage input bore. Tooth
/// counts and ratios are unchanged.
fn nema_fit_stage_spec(
  spec : MotorizedStageSpec,
  bore_radius_mm : Double,
  tolerance_mm : Double,
) -> MotorizedStageSpec {
  match spec.kind {
    Planetary | SteppedPlanetary | Wolfrom =>
      match spec.stepped {
        Some(ss) => {
          let needed = nema_min_planetary_module(
            bore_radius_mm,
            ss.sun_teeth,
            1.5,
          )
          if needed <= ss.module_mm {
            return spec
          }
          return {
            ..spec,
            module_mm: needed,
            stepped: Some({ ..ss, module_mm: needed, }),
          }
        }
        None =>
          match spec.wolfrom {
            Some(ws) => {
              let needed = nema_min_planetary_module(
                bore_radius_mm,
                ws.sun_teeth,
                1.5,
              )
              if needed <= ws.module_mm {
                return spec
              }
              return {
                ..spec,
                module_mm: needed,
                wolfrom: Some({ ..ws, module_mm: needed, }),
              }
            }
            None => {
              let needed = nema_min_planetary_module(
                bore_radius_mm,
                spec.sun_teeth,
                1.5,
              )
              if needed <= spec.module_mm {
                return spec
              }
              return { ..spec, module_mm: needed, }
            }
          }
      }
    Harmonic =>
      match spec.harmonic {
        Some(hs) => {
          let needed = nema_min_harmonic_module(
            bore_radius_mm,
            hs.flexspline_teeth,
            hs.tooth_diff,
            hs.flex_wall_mm,
            tolerance_mm,
          )
          if needed <= hs.module_mm {
            return spec
          }
          return {
            ..spec,
            module_mm: needed,
            harmonic: Some({ ..hs, module_mm: needed, }),
          }
        }
        None => spec
      }
    FlatHarmonic =>
      match spec.flat_harmonic {
        Some(fs) => {
          let needed = nema_min_harmonic_module(
            bore_radius_mm,
            fs.flexspline_teeth,
            fs.tooth_diff,
            fs.flex_wall_mm,
            tolerance_mm,
          )
          if needed <= fs.module_mm {
            return spec
          }
          return {
            ..spec,
            module_mm: needed,
            flat_harmonic: Some({ ..fs, module_mm: needed, }),
          }
        }
        None => spec
      }
    Cycloidal =>
      match spec.cycloidal {
        Some(cs) => {
          let envelope = cs.eccentric_bearing_outer_radius_mm
          if bore_radius_mm + cs.eccentricity_mm + 1.5 <= envelope {
            return spec
          }
          let available = envelope - cs.eccentricity_mm
          if available <= 0.0 {
            return spec
          }
          let k = (bore_radius_mm + 1.5) / available
          return {
            ..spec,
            cycloidal: Some({
              ..cs,
              pin_circle_radius_mm: cs.pin_circle_radius_mm * k,
              ring_pin_radius_mm: cs.ring_pin_radius_mm * k,
              eccentricity_mm: cs.eccentricity_mm * k,
              output_pin_circle_radius_mm: cs.output_pin_circle_radius_mm * k,
              output_pin_radius_mm: cs.output_pin_radius_mm * k,
              eccentric_bearing_outer_radius_mm: envelope * k,
            }),
          }
        }
        None => spec
      }
  }
}
