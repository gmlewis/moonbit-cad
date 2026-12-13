///|
/// One recommended way to reach a requested reduction: a stage, how many of
/// that stage in a row, and the reduction the whole set gives.
pub(all) struct StageRecommendation {
  /// The stage.
  spec : MotorizedStageSpec
  /// How many of `spec` in a row: `1`, or `2` when two identical stages are
  /// the closer match.
  stages : Int32
  /// Reduction of the whole set of stages, as a positive number.
  ratio : Double
}

///|
/// Short name of an actuator type, as shown on a recommendation button.
pub fn GearboxStageKind::display_name(self : GearboxStageKind) -> String {
  match self {
    Planetary => "Planetary"
    SteppedPlanetary => "Stepped"
    Wolfrom => "Wolfrom"
    Cycloidal => "Cycloidal"
    Harmonic => "Harmonic"
    FlatHarmonic => "Flat Harmonic"
  }
}

///|
/// One decimal place, as in `1000.0` or `999.9`.
fn sr_format_ratio(ratio : Double) -> String {
  let tenths = (ratio * 10.0).round().to_int()
  let negative = tenths < 0
  let abs_tenths = if negative { -tenths } else { tenths }
  let sign = if negative { "-" } else { "" }
  "\{sign}\{abs_tenths / 10}.\{abs_tenths % 10}"
}

///|
/// Button name of a recommendation: the actuator type and its reduction to
/// one decimal place, for example `Wolfrom 1000.0` or `Stepped 999.9`.
///
/// ```mbt check
/// test {
///   // The default Wolfrom stage reduces 85:1.
///   let rec = @components.StageRecommendation::{
///     spec: @components.MotorizedStageSpec::wolfrom(),
///     stages: 1,
///     ratio: 85.0,
///   }
///   assert_eq(rec.label(), "Wolfrom 85.0")
/// }
/// ```
pub fn StageRecommendation::label(self : StageRecommendation) -> String {
  "\{self.spec.stage_kind().display_name()} \{sr_format_ratio(self.ratio)}"
}

///|
fn sr_parse_number(part : StringView) -> Double? {
  Some(@string.parse_double(part.trim().to_owned()) catch { _ => return None })
}

///|
/// Parses a reduction a user typed: `1000`, `1000:1`, `1000.5 : 1` or `1:1000`
/// (the larger side is the reduction). `None` when the text is not a number
/// or gives a reduction of 1 or less.
///
/// ```mbt check
/// test {
///   let parse = @components.parse_goal_ratio
///   assert_true(parse("1000:1") == Some(1000.0))
///   assert_true(parse("1000") == Some(1000.0))
///   assert_true(parse("1:1000") == Some(1000.0))
///   assert_true(parse("0.5") == None)
///   assert_true(parse("soon") == None)
/// }
/// ```
pub fn parse_goal_ratio(text : String) -> Double? {
  let parts = text.split(":").collect()
  let a = match sr_parse_number(parts[0]) {
    Some(v) => v
    None => return None
  }
  let mut ratio = a
  if parts.length() > 1 {
    let b = match sr_parse_number(parts[1]) {
      Some(v) => v
      None => return None
    }
    // `1:1000` names the reduction on the right.
    if a < b {
      ratio = b / a
    } else {
      ratio = a / b
    }
  }
  if ratio > 1.0 {
    Some(ratio)
  } else {
    None
  }
}

///|
fn sr_wolfrom_ratio(zs : Int32, zp : Int32, diff : Int32) -> Double {
  let zs_d = zs.to_double()
  let zr1 = (zs + 2 * zp).to_double()
  let d = diff.to_double()
  (zs_d + zr1) * (zr1 + d) / (zs_d * d)
}

///|
fn sr_stepped_ratio(zs : Int32, zp1 : Int32, zp2 : Int32) -> Double {
  let zr = (zs + zp1 + zp2).to_double()
  1.0 + zr * zp1.to_double() / (zs.to_double() * zp2.to_double())
}

///|
/// Sun bore radius a candidate must leave room for: the motor shaft of the
/// first stage when it is wider than the coupling shaft of a second stage.
fn sr_sun_bore(motor_shaft_radius : Double) -> Double {
  // The builder adds 0.1 mm of clearance and never uses less than the
  // default 8 mm coupling shaft.
  let coupling = 8.0 / 2.0 + 0.1
  let shaft = motor_shaft_radius + 0.1
  if shaft > coupling {
    shaft
  } else {
    coupling
  }
}

///|
/// Planet-pin bore radius the builder uses for `spec`'s planet bearing.
fn sr_planet_bore(spec : MotorizedStageSpec) -> Double {
  resolve_flanged_bearing(spec.planet_bearing).outer_mm / 2.0 - 0.03
}

///|
fn sr_stepped_ok(
  base : MotorizedStageSpec,
  sun_bore : Double,
  zs : Int32,
  zp1 : Int32,
  zp2 : Int32,
) -> Bool {
  let s = base.stepped.unwrap()
  @step_stepped.SteppedPlanetaryParams::new(
    module_mm=s.module_mm,
    sun_teeth=zs,
    planet_sun_teeth=zp1,
    planet_ring_teeth=zp2,
    planet_count=s.planet_count,
    sun_bore_radius_mm=sun_bore,
    planet_bore_radius_mm=sr_planet_bore(base),
  )
  is Ok(_)
}

///|
fn sr_wolfrom_ok(
  base : MotorizedStageSpec,
  sun_bore : Double,
  zs : Int32,
  zp : Int32,
  diff : Int32,
) -> Bool {
  let w = base.wolfrom.unwrap()
  @step_wolfrom.WolfromParams::new(
    module_mm=w.module_mm,
    sun_teeth=zs,
    planet_teeth=zp,
    ring_tooth_diff=diff,
    planet_count=w.planet_count,
    sun_bore_radius_mm=sun_bore,
    planet_bore_radius_mm=sr_planet_bore(base),
  )
  is Ok(_)
}

///|
fn sr_cycloidal_ok(
  c : CycloidalStageSpec,
  sun_bore : Double,
  lobes : Int32,
  eccentricity : Double,
) -> Bool {
  @step_cycloidal.CycloidalParams::new(
    num_lobes=lobes,
    pin_circle_radius_mm=c.pin_circle_radius_mm,
    ring_pin_radius_mm=c.ring_pin_radius_mm,
    eccentricity_mm=eccentricity,
    num_disks=c.num_disks,
    disk_thickness_mm=c.disk_thickness_mm,
    disk_gap_mm=c.disk_gap_mm,
    output_pin_count=c.output_pin_count,
    output_pin_circle_radius_mm=c.output_pin_circle_radius_mm,
    output_pin_radius_mm=c.output_pin_radius_mm,
    input_bore_radius_mm=sun_bore,
  )
  is Ok(_)
}

///|
fn sr_harmonic_ok(
  base : MotorizedStageSpec,
  sun_bore : Double,
  flex : Int32,
  diff : Int32,
) -> Bool {
  let h = base.harmonic.unwrap()
  @step_harmonic.HarmonicParams::new(
    module_mm=h.module_mm,
    flexspline_teeth=flex,
    tooth_diff=diff,
    gear_length_mm=h.gear_length_mm,
    cup_length_mm=h.cup_length_mm,
    flex_wall_mm=h.flex_wall_mm,
    input_bore_radius_mm=sun_bore,
  )
  is Ok(_)
}

///|
fn sr_flat_harmonic_ok(
  base : MotorizedStageSpec,
  sun_bore : Double,
  flex : Int32,
  diff : Int32,
) -> Bool {
  let f = base.flat_harmonic.unwrap()
  @step_harmonic.FlatHarmonicParams::new(
    module_mm=f.module_mm,
    flexspline_teeth=flex,
    tooth_diff=diff,
    ring_length_mm=f.ring_length_mm,
    ring_gap_mm=f.ring_gap_mm,
    flex_wall_mm=f.flex_wall_mm,
    input_bore_radius_mm=sun_bore,
  )
  is Ok(_)
}

///|
/// The whole tooth counts either side of `value` (one entry when it is whole).
fn sr_bracket(value : Double) -> Array[Int32] {
  let low = value.floor().to_int()
  let high = value.ceil().to_int()
  let low = if low < 1 { 1 } else { low }
  let high = if high < 1 { 1 } else { high }
  if low == high {
    [low]
  } else {
    [low, high]
  }
}

///|
/// The even tooth counts either side of `value`.
fn sr_bracket_even(value : Double) -> Array[Int32] {
  let mut low = value.floor().to_int()
  let mut high = value.ceil().to_int()
  if low % 2 != 0 {
    low = low - 1
  }
  if high % 2 != 0 {
    high = high + 1
  }
  let low = if low < 2 { 2 } else { low }
  if low == high {
    [low]
  } else {
    [low, high]
  }
}

///|
/// Stages of one actuator type whose reduction lies in `[lo, hi]`.
///
/// Tooth counts come from the closed-form solution for `target` rather than
/// from trying every combination: for a chosen sun the other tooth counts are
/// computed directly and rounded to the whole numbers either side. Everything
/// but the tooth counts comes from `base`.
fn sr_candidates(
  base : MotorizedStageSpec,
  sun_bore : Double,
  target : Double,
  lo : Double,
  hi : Double,
) -> Array[(MotorizedStageSpec, Double)] {
  let out : Array[(MotorizedStageSpec, Double)] = []
  let keep = fn(spec : MotorizedStageSpec, ratio : Double) {
    if ratio >= lo && ratio <= hi {
      out.push((spec, ratio))
    }
  }
  match base.kind {
    Planetary =>
      // ratio = 1 + ring / sun with ring = sun + 2 * planet, so
      // planet = sun * (target - 2) / 2.
      for zs in 8..<=80 {
        for zp in sr_bracket(zs.to_double() * (target - 2.0) / 2.0) {
          let ratio = 1.0 + (zs + 2 * zp).to_double() / zs.to_double()
          if ratio < lo || ratio > hi {
            continue
          }
          // Equally spaced planets need sun + ring divisible by their count.
          if (zs + zs + 2 * zp) % base.planet_count != 0 {
            continue
          }
          if !@step_wolfrom.wolfrom_possible_planets(zs, zp, zs + 2 * zp).contains(
              base.planet_count,
            ) {
            continue
          }
          // The planet bearing sits inside each planet's root circle.
          let planet_root = base.module_mm * (zp.to_double() / 2.0 - 1.25)
          if sr_planet_bore(base) > planet_root - 1.5 {
            continue
          }
          keep({ ..base, sun_teeth: zs, planet_teeth: zp, }, ratio)
        }
      }
    SteppedPlanetary =>
      // With ring = sun + large + small,
      //   ratio - 1 = ring * large / (sun * small),
      // a quadratic in the large planet's tooth count for a chosen sun and
      // small planet:
      //   large^2 + (sun + small) * large - sun * small * (target - 1) = 0.
      for zs in 8..<=60 {
        for zp2 in [8, 10, 12, 14, 16, 20, 24, 30] {
          let small_sum = (zs + zp2).to_double()
          let large = (
              -small_sum +
              Double::sqrt(
                small_sum * small_sum +
                4.0 * zs.to_double() * zp2.to_double() * (target - 1.0),
              )
            ) /
            2.0
          for zp1 in sr_bracket(large) {
            let ratio = sr_stepped_ratio(zs, zp1, zp2)
            if ratio < lo || ratio > hi {
              continue
            }
            // The motorized gearbox spaces the planets of a stepped stage
            // on a circle sized by the sun and large planet: their tooth
            // counts must add to a multiple of the planet count.
            if (zs + zp1) % base.planet_count != 0 {
              continue
            }
            if sr_stepped_ok(base, sun_bore, zs, zp1, zp2) {
              keep(
                {
                  ..base,
                  sun_teeth: zs,
                  planet_teeth: zp1,
                  stepped: Some({
                    ..base.stepped.unwrap(),
                    sun_teeth: zs,
                    planet_sun_teeth: zp1,
                    planet_ring_teeth: zp2,
                  }),
                },
                ratio,
              )
            }
          }
        }
      }
    Wolfrom => {
      let n = base.planet_count
      // With fixed = sun + 2 * planet and output = fixed + diff,
      //   ratio = (sun + fixed) * output / (sun * diff),
      // a quadratic in the fixed ring's tooth count for a chosen sun and
      // difference:
      //   fixed^2 + (sun + diff) * fixed - sun * diff * (target - 1) = 0.
      for zs in 8..<=120 {
        for k in [-3, -2, -1, 1, 2, 3] {
          let diff = k * n
          let zs_d = zs.to_double()
          let d = diff.to_double()
          let discriminant = (zs_d + d) * (zs_d + d) +
            4.0 * zs_d * d * (target - 1.0)
          if discriminant < 0.0 {
            continue
          }
          let fixed = (-(zs_d + d) + Double::sqrt(discriminant)) / 2.0
          for zp in sr_bracket((fixed - zs_d) / 2.0) {
            let ratio = sr_wolfrom_ratio(zs, zp, diff)
            if ratio < lo || ratio > hi {
              continue
            }
            if sr_wolfrom_ok(base, sun_bore, zs, zp, diff) {
              keep(
                {
                  ..base,
                  sun_teeth: zs,
                  planet_teeth: zp,
                  wolfrom: Some({
                    ..base.wolfrom.unwrap(),
                    sun_teeth: zs,
                    planet_teeth: zp,
                    ring_tooth_diff: diff,
                  }),
                },
                ratio,
              )
            }
          }
        }
      }
    }
    Cycloidal => {
      let c = base.cycloidal.unwrap()
      // The reduction is the lobe count.
      for lobes in sr_bracket(target) {
        let ratio = lobes.to_double()
        if ratio < lo || ratio > hi || lobes < 3 {
          continue
        }
        // The tooth size of a cycloidal disk is set by eccentricity times the
        // number of ring pins, so the eccentricity shrinks as lobes are added.
        let eccentricity = c.eccentricity_mm *
          (c.num_lobes + 1).to_double() /
          (lobes + 1).to_double()
        if sr_cycloidal_ok(c, sun_bore, lobes, eccentricity) {
          keep(
            {
              ..base,
              cycloidal: Some({
                ..c,
                num_lobes: lobes,
                eccentricity_mm: eccentricity,
              }),
            },
            ratio,
          )
        }
      }
    }
    Harmonic =>
      // ratio = flexspline / difference, and the flexspline has even teeth.
      for diff in [2, 4, 6, 8, 10, 12] {
        for flex in sr_bracket_even(diff.to_double() * target) {
          let ratio = flex.to_double() / diff.to_double()
          if ratio < lo || ratio > hi {
            continue
          }
          if sr_harmonic_ok(base, sun_bore, flex, diff) {
            keep(
              {
                ..base,
                harmonic: Some({
                  ..base.harmonic.unwrap(),
                  flexspline_teeth: flex,
                  tooth_diff: diff,
                }),
              },
              ratio,
            )
          }
        }
      }
    FlatHarmonic =>
      for diff in [2, 4, 6, 8, 10, 12] {
        for flex in sr_bracket_even(diff.to_double() * target) {
          let ratio = flex.to_double() / diff.to_double()
          if ratio < lo || ratio > hi {
            continue
          }
          if sr_flat_harmonic_ok(base, sun_bore, flex, diff) {
            keep(
              {
                ..base,
                flat_harmonic: Some({
                  ..base.flat_harmonic.unwrap(),
                  flexspline_teeth: flex,
                  tooth_diff: diff,
                }),
              },
              ratio,
            )
          }
        }
      }
  }
  out
}

///|
fn sr_closeness(ratio : Double, goal : Double) -> Double {
  (ratio - goal).abs() / goal
}

///|
/// Finds stage configurations whose reduction comes close to `goal_ratio`.
///
/// Each spec in `base` stands for one actuator type and supplies the module,
/// lengths, planet count and every other setting a recommendation keeps;
/// only tooth counts are varied. A recommendation is kept when its reduction
/// is within `within` of the goal as a fraction (`0.1` is 10 percent), either
/// as a single stage or as two identical stages in a row. At most
/// `max_per_kind` are returned per actuator type, the closest first, and the
/// result is ordered from closest to furthest overall, so `found[0]` is the
/// best match. An empty result means no type comes close.
///
/// Every candidate passes the tooth-count checks the builders use and leaves
/// room for the bores the motorized gearbox needs: the planet bearing named by
/// each base spec, and a sun bore sized for `motor_shaft_radius` (the radius
/// of the motor's shaft) or for the default coupling shaft, whichever is wider.
///
/// ```mbt check
/// test {
///   let base = @components.default_stage_specs()
///   let found = @components.recommend_motorized_stages(goal_ratio=1000.0, base~)
///   assert_true(found.length() > 0)
///   for r in found {
///     // Within 10 percent of the goal, as one stage or as a pair.
///     assert_true((r.ratio - 1000.0).abs() <= 100.0 + 1.0e-9, msg=r.label())
///     assert_true(r.stages == 1 || r.stages == 2)
///   }
///   // The default Wolfrom stage reduces exactly 85:1 and is found exactly.
///   let at_85 = @components.recommend_motorized_stages(goal_ratio=85.0, base~)
///   assert_true(at_85.any(fn(r) { r.label() == "Wolfrom 85.0" }))
///   // A reduction of one or less is no reduction.
///   assert_eq(
///     @components.recommend_motorized_stages(goal_ratio=1.0, base~).length(),
///     0,
///   )
/// }
/// ```
pub fn recommend_motorized_stages(
  goal_ratio~ : Double,
  base~ : Array[MotorizedStageSpec],
  max_per_kind~ : Int32 = 5,
  within~ : Double = 0.1,
  motor_shaft_radius~ : Double = 2.0,
) -> Array[StageRecommendation] {
  if goal_ratio <= 1.0 || within < 0.0 {
    return []
  }
  let sun_bore = sr_sun_bore(motor_shaft_radius)
  let lo = goal_ratio * (1.0 - within)
  let hi = goal_ratio * (1.0 + within)
  let hits : Array[(StageRecommendation, Double)] = []
  for template in base {
    // A stage counts on its own when its reduction is in the band, or as one
    // of a pair when its reduction's square root would be.
    let seen = sr_candidates(template, sun_bore, goal_ratio, lo, hi)
    let square_lo = Double::sqrt(lo)
    let square_hi = Double::sqrt(hi)
    for
      pair in sr_candidates(
        template,
        sun_bore,
        Double::sqrt(goal_ratio),
        square_lo,
        square_hi,
      ) {
      seen.push(pair)
    }
    for (spec, ratio) in seen {
      let close = sr_closeness(ratio, goal_ratio)
      if ratio >= lo && ratio <= hi {
        hits.push(({ spec, stages: 1, ratio, }, close))
      }
      let paired = ratio * ratio
      if paired >= lo && paired <= hi {
        hits.push(
          (
            { spec, stages: 2, ratio: paired, },
            sr_closeness(paired, goal_ratio),
          ),
        )
      }
    }
  }
  // Closest first. Matches that are equally close are ordered so that the
  // simpler one comes first: one stage before two, then the smaller gears.
  let ordered : Array[(StageRecommendation, Double)] = []
  for hit in hits {
    let mut at = ordered.length()
    while at > 0 && sr_before(hit, ordered[at - 1]) {
      at = at - 1
    }
    ordered.insert(at, hit)
  }
  let kinds : Array[GearboxStageKind] = []
  let counts : Array[Int32] = []
  let names : Array[String] = []
  let limit = if max_per_kind < 0 { 0 } else { max_per_kind }
  let out : Array[StageRecommendation] = []
  for (rec, _) in ordered {
    let kind = rec.spec.kind
    let mut index = -1
    for i, k in kinds {
      if k == kind {
        index = i
      }
    }
    if index < 0 {
      kinds.push(kind)
      counts.push(0)
      index = kinds.length() - 1
    }
    let name = rec.label()
    if counts[index] < limit && !names.contains(name) {
      counts[index] = counts[index] + 1
      names.push(name)
      out.push(rec)
    }
  }
  out
}

///|
/// True when recommendation `a` should be listed before `b`.
fn sr_before(
  a : (StageRecommendation, Double),
  b : (StageRecommendation, Double),
) -> Bool {
  let (rec_a, close_a) = a
  let (rec_b, close_b) = b
  if (close_a - close_b).abs() > 1.0e-9 {
    close_a < close_b
  } else if rec_a.stages != rec_b.stages {
    rec_a.stages < rec_b.stages
  } else {
    sr_tooth_count(rec_a.spec) < sr_tooth_count(rec_b.spec)
  }
}

///|
/// Total of a stage's tooth counts: a measure of how large its gears are.
fn sr_tooth_count(spec : MotorizedStageSpec) -> Int32 {
  match spec.kind {
    Planetary | Wolfrom => spec.sun_teeth + spec.planet_teeth
    SteppedPlanetary => spec.sun_teeth + spec.planet_teeth
    Cycloidal => spec.cycloidal.unwrap().num_lobes
    Harmonic => spec.harmonic.unwrap().flexspline_teeth
    FlatHarmonic => spec.flat_harmonic.unwrap().flexspline_teeth
  }
}

///|
/// One default stage of every actuator type, as a starting point for
/// `recommend_motorized_stages`.
pub fn default_stage_specs() -> Array[MotorizedStageSpec] {
  [
    MotorizedStageSpec::new(
      module_mm=2.0,
      sun_teeth=12,
      planet_teeth=20,
      planet_count=4,
      gear_length_mm=10.0,
    ),
    MotorizedStageSpec::stepped_planetary(),
    MotorizedStageSpec::wolfrom(),
    MotorizedStageSpec::cycloidal(),
    MotorizedStageSpec::harmonic(),
    MotorizedStageSpec::flat_harmonic(),
  ]
}
