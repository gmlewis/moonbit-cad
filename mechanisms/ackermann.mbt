///|
/// Ackermann steering geometry for a steered front axle, modeled with the
/// classic bicycle-model equations (kingpin inclination and scrub radius are
/// intentionally out of scope — this is the steering-linkage level model).
///
/// Sign conventions: angles are in degrees. A positive commanded turn radius
/// steers *left* (counter-clockwise seen from above); negative steers right.
/// Inner wheel is the one on the inside of the turn. Linear dimensions are in
/// millimeters.
pub(all) struct AckermannParams {
  /// Wheelbase (front axle to rear axle), in millimeters; must be > 0.
  wheelbase_mm : Double
  /// Track (lateral kingpin spacing), in millimeters; must be > 0.
  track_mm : Double
  /// Steering arm length (kingpin to tie-rod pickup), in millimeters; must be > 0.
  arm_length_mm : Double
  /// Steering-arm rake at neutral: the angle between the arm and the lateral
  /// (axle) axis, in degrees; positive rakes the arm tips toward the rear of
  /// the vehicle. Rack displacement grows with `sin(arm_angle_deg + steer)`.
  arm_angle_deg : Double
}

///|
/// Builds an Ackermann steering parameter set. `arm_angle_deg` defaults to 0
/// (arms perpendicular to the vehicle's forward axis, i.e. parallel-steer
/// kinematics with Ackermann wheel angles still reported separately).
pub fn AckermannParams::new(
  wheelbase_mm~ : Double,
  track_mm~ : Double,
  arm_length_mm~ : Double,
  arm_angle_deg~ : Double = 0.0,
) -> AckermannParams {
  { wheelbase_mm, track_mm, arm_length_mm, arm_angle_deg, }
}

///|
/// Why an Ackermann solve failed; carries a human-readable diagnostic message.
#derive(Debug, Eq)
pub(all) enum AckermannError {
  /// A parameter value is not usable (non-positive dimension, NaN).
  InvalidGeometry(String)
  /// The commanded turn radius is tighter than the track allows; the inner
  /// wheel would need a steer angle of 90 degrees or more.
  TurnTooTight(String)
}

///|
/// The diagnostic message carried by the error variant.
pub fn AckermannError::message(self : AckermannError) -> String {
  match self {
    InvalidGeometry(message) => message
    TurnTooTight(message) => message
  }
}

///|
/// Shows the underlying diagnostic message, so failures print usefully in
/// assertions and logs.
pub impl Show for AckermannError with fn output(self, logger) {
  logger.write_string(self.message())
}

///|
/// The steering solution for one commanded turn radius.
pub(all) struct AckermannSolution {
  /// Steer angle of the inner (inside) wheel, in degrees; always positive.
  inner_deg : Double
  /// Steer angle of the outer (outside) wheel, in degrees; always positive and
  /// less than `inner_deg`.
  outer_deg : Double
  /// Rack travel from the centered position needed to command the inner
  /// wheel's angle, in millimeters. Positive when steering left; the magnitude
  /// is what a rack-and-pinion must supply. Computed from the steering-arm
  /// geometry, i.e. `arm_length_mm * |sin(arm_angle_deg + inner) − sin(arm_angle_deg)|`.
  rack_mm : Double
}

///|
fn finite(value : Double) -> Bool {
  value == value && value <= 1.0e300 && value >= -1.0e300
}

///|
/// Solves the Ackermann steering geometry for a commanded turn radius measured
/// at the midpoint of the rear axle. A positive radius steers left, a
/// negative radius steers right; magnitudes are returned for the steer angles.
///
/// Returns `Err(InvalidGeometry(..))` for non-positive dimensions or non-finite
/// input, and `Err(TurnTooTight(..))` when `|radius_mm| <= track_mm / 2` (the
/// inner wheel would need 90° or more of steer).
///
/// ```mbt check
/// test "ackermann straightens out" {
///   let params = @mechanisms.AckermannParams::new(
///     wheelbase_mm=2800.0,
///     track_mm=1600.0,
///     arm_length_mm=120.0,
///   )
///   match @mechanisms.ackermann_turn(params, 10000.0) {
///     Ok(sol) => {
///       assert_true(sol.inner_deg > sol.outer_deg)
///       assert_true(sol.rack_mm > 0.0)
///     }
///     Err(err) => fail(err.message())
///   }
/// }
/// ```
pub fn ackermann_turn(
  params : AckermannParams,
  radius_mm : Double,
) -> Result[AckermannSolution, AckermannError] {
  if !finite(params.wheelbase_mm) ||
    !finite(params.track_mm) ||
    !finite(params.arm_length_mm) ||
    !finite(params.arm_angle_deg) {
    return Err(InvalidGeometry("steering parameters must be finite"))
  }
  if params.wheelbase_mm <= 0.0 {
    return Err(InvalidGeometry("wheelbase must be positive"))
  }
  if params.track_mm <= 0.0 {
    return Err(InvalidGeometry("track must be positive"))
  }
  if params.arm_length_mm <= 0.0 {
    return Err(InvalidGeometry("arm length must be positive"))
  }
  if !finite(radius_mm) {
    return Err(InvalidGeometry("turn radius must be finite"))
  }
  let radius = radius_mm.abs()
  let half_track = params.track_mm / 2.0
  if radius <= half_track {
    return Err(
      TurnTooTight(
        "turn radius \{radius_mm} mm needs at least \{half_track} mm; inner wheel would exceed 90 deg of steer",
      ),
    )
  }
  let inner = @math.atan(params.wheelbase_mm / (radius - half_track)) *
    180.0 /
    @math.PI
  let outer = @math.atan(params.wheelbase_mm / (radius + half_track)) *
    180.0 /
    @math.PI
  let inner_rad = inner * @math.PI / 180.0
  let arm_rad = params.arm_angle_deg * @math.PI / 180.0
  let travel = params.arm_length_mm *
    (@math.sin(arm_rad + inner_rad) - @math.sin(arm_rad)).abs()
  let rack = if radius_mm >= 0.0 { travel } else { -travel }

  //
  Ok({ inner_deg: inner, outer_deg: outer, rack_mm: rack, })
}

///|
/// The arm rake angle, in degrees, at which the inner and outer tie-rod
/// pickup points travel the same distance for this turn radius, i.e. the
/// arms are "Ackermann-correct" for one design radius. Under this module's
/// travel model `a * (sin(alpha + delta) - sin alpha)`, equal travel requires
/// `sin(alpha + inner) == sin(alpha + outer)`, whose solution on
/// `0 deg < alpha < 90 deg` is `alpha = 90 deg - (inner + outer) / 2`.
/// Note this is very different from a high-leverage arm angle — it is the
/// equal-travel design point, not a recommendation for steering effort.
/// Returns 90.0 for a straight-ahead command (zero travel).
pub fn AckermannParams::ackermann_arm_angle_deg(
  self : AckermannParams,
  radius_mm : Double,
) -> Result[Double, AckermannError] {
  let solution = match ackermann_turn(self, radius_mm) {
    Ok(sol) => sol
    Err(e) => return Err(e)
  }

  //
  Ok(90.0 - (solution.inner_deg + solution.outer_deg) / 2.0)
}

///|
/// Rack travel in millimeters for a commanded turn radius. Positive when
/// steering left, negative when steering right. Convenience wrapper over
/// `ackermann_turn`.
pub fn AckermannParams::rack_travel_mm(
  self : AckermannParams,
  radius_mm : Double,
) -> Result[Double, AckermannError] {
  match ackermann_turn(self, radius_mm) {
    Ok(sol) => Ok(sol.rack_mm)
    Err(e) => Err(e)
  }
}
