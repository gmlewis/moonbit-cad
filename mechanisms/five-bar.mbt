///|
/// A planar five-bar linkage in the X-Z plane: two cranks hinged to fixed
/// ground pivots, each driving a coupler, with both couplers meeting at one
/// shared output joint. This is the standard articulated-leg kinematic loop
/// (for example a pair of thighs and shanks meeting at an ankle).
///
/// Both crank angles use the standard math convention: degrees, measured
/// counter-clockwise from +X. Coupler lengths must be positive; crank lengths
/// may be zero, which degenerates the loop to a four-bar about the remaining
/// crank.
pub(all) struct FiveBarParams {
  /// X of ground pivot A (crank 1 side), in millimeters.
  ax : Double
  /// Z of ground pivot A, in millimeters.
  az : Double
  /// X of ground pivot E (crank 2 side), in millimeters.
  ex : Double
  /// Z of ground pivot E, in millimeters.
  ez : Double
  /// Length of crank 1 (pivot A to coupler joint B), in millimeters; must be >= 0.
  crank1_len_mm : Double
  /// Length of crank 2 (pivot E to coupler joint D), in millimeters; must be >= 0.
  crank2_len_mm : Double
  /// Length of the coupler from B to the output joint P, in millimeters; must be > 0.
  coupler1_len_mm : Double
  /// Length of the coupler from D to the output joint P, in millimeters; must be > 0.
  coupler2_len_mm : Double
  /// When `true`, select the higher-Z circle-circle intersection for P;
  /// otherwise the lower-Z branch is chosen.
  upper_branch : Bool
}

///|
/// Builds a parameter set for a planar five-bar linkage. `upper_branch`
/// defaults to the lower-Z coupler intersection.
pub fn FiveBarParams::new(
  ax~ : Double,
  az~ : Double,
  ex~ : Double,
  ez~ : Double,
  crank1_len_mm~ : Double,
  crank2_len_mm~ : Double,
  coupler1_len_mm~ : Double,
  coupler2_len_mm~ : Double,
  upper_branch~ : Bool = false,
) -> FiveBarParams {
  {
    ax,
    az,
    ex,
    ez,
    crank1_len_mm,
    crank2_len_mm,
    coupler1_len_mm,
    coupler2_len_mm,
    upper_branch,
  }
}

///|
/// Why a five-bar solve failed; carries a human-readable diagnostic message.
#derive(Debug, Eq)
pub(all) enum FiveBarError {
  /// The coupler circles do not intersect (or are concentric with different
  /// radii): the pose is unreachable.
  Unreachable(String)
  /// A parameter value is not usable (negative crank, non-positive coupler).
  InvalidGeometry(String)
}

///|
/// The diagnostic message carried by the error variant.
pub fn FiveBarError::message(self : FiveBarError) -> String {
  match self {
    Unreachable(message) => message
    InvalidGeometry(message) => message
  }
}

///|
/// Shows the underlying diagnostic message, so failures print usefully in
/// assertions and logs.
pub impl Show for FiveBarError with fn output(self, logger) {
  logger.write_string(self.message())
}

///|
/// One closed pose of the five-bar.
pub(all) struct FiveBarSolution {
  /// X of ground pivot A, echoed from the parameters, in millimeters.
  ax : Double
  /// Z of ground pivot A, in millimeters.
  az : Double
  /// X of ground pivot E, in millimeters.
  ex : Double
  /// Z of ground pivot E, in millimeters.
  ez : Double
  /// X of the end of crank 1 (coupler joint B), in millimeters.
  bx : Double
  /// Z of the end of crank 1, in millimeters.
  bz : Double
  /// X of the end of crank 2 (coupler joint D), in millimeters.
  dx : Double
  /// Z of the end of crank 2, in millimeters.
  dz : Double
  /// X of the output joint P where the two couplers meet, in millimeters.
  px : Double
  /// Z of the output joint P, in millimeters.
  pz : Double
  /// Crank 1 angle used for this solve, in degrees (standard math convention).
  crank1_deg : Double
  /// Crank 2 angle used for this solve, in degrees (standard math convention).
  crank2_deg : Double
  /// Interior angle at P between the two couplers, in degrees.
  /// Near 0 or 180 the linkage is singular (folded or straight).
  transmission_deg : Double
}

///|
fn fb_clamp_unit(value : Double) -> Double {
  if value > 1.0 {
    1.0
  } else if value < -1.0 {
    -1.0
  } else {
    value
  }
}

///|
/// Intersects the circles (c, r1) and (d, r2). Returns the two candidate
/// points and the half-distance-along-the-radical-axis, or `None` when the
/// circles do not intersect. Deterministic: the second candidate is always
/// the reflection of the first across the axis B->D.
fn fb_circle_intersect(
  bx : Double,
  bz : Double,
  dx : Double,
  dz : Double,
  r1 : Double,
  r2 : Double,
) -> ((Double, Double), (Double, Double))? {
  let ddx = dx - bx
  let ddz = dz - bz
  let dist = (ddx * ddx + ddz * ddz).sqrt()
  if dist < 1.0e-9 {
    // Concentric circles: coincide (infinite solutions) or never touch.
    return None
  }
  if dist > r1 + r2 + 1.0e-9 {
    return None
  }
  let r_max = if r1 > r2 { r1 } else { r2 }
  let r_min = if r1 < r2 { r1 } else { r2 }
  if dist < r_max - r_min - 1.0e-9 {
    return None
  }
  let a = (r1 * r1 - r2 * r2 + dist * dist) / (2.0 * dist)
  let h_sq = r1 * r1 - a * a
  let h = if h_sq > 0.0 { h_sq.sqrt() } else { 0.0 }
  let mx = bx + a * ddx / dist
  let mz = bz + a * ddz / dist
  let px = -ddz / dist
  let pz = ddx / dist

  //
  Some(((mx + h * px, mz + h * pz), (mx - h * px, mz - h * pz)))
}

///|
/// Solves the planar five-bar for `crank1_deg` and `crank2_deg` (degrees,
/// standard math convention, counter-clockwise from +X). A zero-length crank
/// is allowed and degenerates the loop to a four-bar about the other pivot.
///
/// Returns `Err(Unreachable(..))` when the two coupler circles do not
/// intersect for the requested crank angles, and `Err(InvalidGeometry(..))`
/// when the parameters themselves are unusable.
///
/// ```mbt check
/// test "five bar solves a home pose" {
///   let params = @mechanisms.FiveBarParams::new(
///     ax=-60.0,
///     az=0.0,
///     ex=60.0,
///     ez=0.0,
///     crank1_len_mm=40.0,
///     crank2_len_mm=40.0,
///     coupler1_len_mm=75.0,
///     coupler2_len_mm=75.0,
///   )
///   match @mechanisms.solve_five_bar(params, 90.0, 90.0) {
///     Ok(solution) =>
///       assert_true(
///         @mechanisms.five_bar_loop_closure_residual(params, solution) < 1.0e-9,
///       )
///     Err(error) => fail(error.message())
///   }
/// }
/// ```
pub fn solve_five_bar(
  params : FiveBarParams,
  crank1_deg : Double,
  crank2_deg : Double,
) -> Result[FiveBarSolution, FiveBarError] {
  if params.coupler1_len_mm <= 0.0 || params.coupler2_len_mm <= 0.0 {
    return Err(InvalidGeometry("coupler lengths must be positive"))
  }
  if params.crank1_len_mm < 0.0 || params.crank2_len_mm < 0.0 {
    return Err(InvalidGeometry("crank lengths must be non-negative"))
  }
  let t1 = crank1_deg * @math.PI / 180.0
  let t2 = crank2_deg * @math.PI / 180.0
  let bx = params.ax + params.crank1_len_mm * @math.cos(t1)
  let bz = params.az + params.crank1_len_mm * @math.sin(t1)
  let dx = params.ex + params.crank2_len_mm * @math.cos(t2)
  let dz = params.ez + params.crank2_len_mm * @math.sin(t2)
  let (p1, p2) = match
    fb_circle_intersect(
      bx,
      bz,
      dx,
      dz,
      params.coupler1_len_mm,
      params.coupler2_len_mm,
    ) {
    Some(pair) => pair
    None => {
      let dd = ((dx - bx) * (dx - bx) + (dz - bz) * (dz - bz)).sqrt()
      return Err(
        Unreachable(
          "couplers cannot reach each other at crank1=\{crank1_deg} deg, crank2=\{crank2_deg} deg (joint separation \{dd} mm, couplers \{params.coupler1_len_mm} + \{params.coupler2_len_mm} mm)",
        ),
      )
    }
  }
  let (px, pz) = if params.upper_branch {
    if p1.1 >= p2.1 {
      p1
    } else {
      p2
    }
  } else if p1.1 <= p2.1 {
    p1
  } else {
    p2
  }
  let u1x = bx - px
  let u1z = bz - pz
  let u2x = dx - px
  let u2z = dz - pz
  let denom = (u1x * u1x + u1z * u1z).sqrt() * (u2x * u2x + u2z * u2z).sqrt()
  let cos_t = if denom > 1.0e-9 {
    fb_clamp_unit((u1x * u2x + u1z * u2z) / denom)
  } else {
    1.0
  }

  //
  Ok({
    ax: params.ax,
    az: params.az,
    ex: params.ex,
    ez: params.ez,
    bx,
    bz,
    dx,
    dz,
    px,
    pz,
    crank1_deg,
    crank2_deg,
    transmission_deg: @math.acos(cos_t) * 180.0 / @math.PI,
  })
}

///|
/// Returns `true` when the pose solves, `false` when the couplers cannot reach.
pub fn five_bar_reachable(
  params : FiveBarParams,
  crank1_deg : Double,
  crank2_deg : Double,
) -> Bool {
  match solve_five_bar(params, crank1_deg, crank2_deg) {
    Ok(_) => true
    Err(_) => false
  }
}

///|
/// Maximum loop-closure error in millimeters for one solution.
pub fn five_bar_loop_closure_residual(
  params : FiveBarParams,
  solution : FiveBarSolution,
) -> Double {
  let d1 = ((solution.bx - solution.px) * (solution.bx - solution.px) +
  (solution.bz - solution.pz) * (solution.bz - solution.pz)).sqrt()
  let d2 = ((solution.dx - solution.px) * (solution.dx - solution.px) +
  (solution.dz - solution.pz) * (solution.dz - solution.pz)).sqrt()
  let e1 = (d1 - params.coupler1_len_mm).abs()
  let e2 = (d2 - params.coupler2_len_mm).abs()

  //
  if e1 > e2 {
    e1
  } else {
    e2
  }
}

///|
/// A crank-1 sweep with joint-limit reachability and singularity diagnostics.
pub(all) struct FiveBarSweep {
  /// Successfully solved poses, in sweep order.
  solutions : Array[FiveBarSolution]
  /// Per-pose failure messages for crank angles the couplers cannot reach.
  errors : Array[String]
  /// Crank-1 angles, in degrees, that failed to solve; these are the
  /// joint-limit dead zones within the swept range.
  failed_angles_deg : Array[Double]
  /// Smallest transmission angle across solved poses, in degrees; 0 when no pose solved.
  min_transmission_deg : Double
  /// Largest transmission angle across solved poses, in degrees; 0 when no pose solved.
  max_transmission_deg : Double
  /// Human-readable diagnostics: weak transmission angles and dead zones.
  warnings : Array[String]
}

///|
/// True when the sweep recorded any failed pose or diagnostic warning.
pub fn FiveBarSweep::has_warnings(self : FiveBarSweep) -> Bool {
  self.warnings.length() > 0 || self.errors.length() > 0
}

///|
/// Sweeps crank 1 from `start_deg` to `end_deg` (crank 2 held at `crank2_deg`)
/// and reports reachability and transmission-angle diagnostics.
pub fn sweep_five_bar(
  params : FiveBarParams,
  crank2_deg~ : Double,
  start_deg~ : Double,
  end_deg~ : Double,
  steps~ : Int32 = 24,
) -> FiveBarSweep {
  let n = if steps < 1 { 1 } else { steps }
  let solutions : Array[FiveBarSolution] = []
  let errors : Array[String] = []
  let failed_angles_deg : Array[Double] = []
  let mut min_t = 1.0e18
  let mut max_t = -1.0e18
  for i in 0..<=n {
    let t = i.to_double() / n.to_double()
    let crank1_deg = start_deg + (end_deg - start_deg) * t
    match solve_five_bar(params, crank1_deg, crank2_deg) {
      Ok(solution) => {
        solutions.push(solution)
        if solution.transmission_deg < min_t {
          min_t = solution.transmission_deg
        }
        if solution.transmission_deg > max_t {
          max_t = solution.transmission_deg
        }
      }
      Err(error) => {
        errors.push(error.message())
        failed_angles_deg.push(crank1_deg)
      }
    }
  }
  if solutions.length() == 0 {
    min_t = 0.0
    max_t = 0.0
  }
  let warnings : Array[String] = []
  if solutions.length() > 0 && min_t < 30.0 {
    warnings.push(
      "minimum transmission angle " + min_t.to_string() + " deg is below 30 deg",
    )
  }
  if solutions.length() > 0 && max_t > 150.0 {
    warnings.push(
      "maximum transmission angle " +
      max_t.to_string() +
      " deg is above 150 deg",
    )
  }
  if errors.length() > 0 {
    warnings.push(
      errors.length().to_string() +
      " crank angle(s) are unreachable (joint-limit dead zone)",
    )
  }

  //
  {
    solutions,
    errors,
    failed_angles_deg,
    min_transmission_deg: min_t,
    max_transmission_deg: max_t,
    warnings,
  }
}
