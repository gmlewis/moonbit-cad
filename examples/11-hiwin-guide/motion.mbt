///|
/// Motion clips for `11-hiwin-guide`.
///
/// Implements smooth prismatic carriage motion along the Hiwin HGR15 rail axis
/// (`+X`) within the safe travel envelope, emitting the `rail_to_carriage`
/// prismatic joint track (in meters) for URDF/MuJoCo and baked world-frame
/// transforms for the HGH15CA carriage link.

///|
/// Smooth cubic ease-in-out interpolation between `a` and `b` for `u` in
/// `[0.0, 1.0]`.
fn smoothstep(a : Double, b : Double, u : Double) -> Double {
  let clamped = if u < 0.0 { 0.0 } else if u > 1.0 { 1.0 } else { u }
  let s = clamped * clamped * (3.0 - 2.0 * clamped)

  //
  a + (b - a) * s
}

///|
/// Builds the prismatic joint-space motion clips (`slide_cycle`,
/// `slow_traverse`, `step_positions`) for `11-hiwin-guide`.
///
/// Designed to be attached with `Component::with_joint_motions(...)`, which
/// bakes `carriage_` prefix transforms via URDF forward kinematics while
/// preserving the `rail_to_carriage` joint position track (meters). All clips
/// set `supports_exploded = true`.
pub fn hiwin_guide_motions(
  length_mm~ : Double = 400.0,
  travel_mm~ : Double = 180.0,
) -> Array[@cad.MotionClip] {
  let two_pi = 2.0 * @math.PI
  let duration_s = 4.0
  let fps : Int32 = 30
  let carriage_len_mm = 63.4
  let end_margin_mm = 10.0

  //
  // Compute safe carriage displacement bounds relative to initial `travel_mm`.
  let raw_min_mm = -travel_mm + end_margin_mm
  let raw_max_mm = length_mm - carriage_len_mm - travel_mm - end_margin_mm
  let min_mm = if raw_min_mm < 0.0 { raw_min_mm } else { 0.0 }
  let max_mm = if raw_max_mm > 0.0 { raw_max_mm } else { 0.0 }
  let mid_mm = (min_mm + max_mm) / 2.0
  let half_span_mm = (max_mm - min_mm) / 2.0

  //
  // 1. Continuous smooth back-and-forth slide cycle starting and ending at 0.
  let slide_cycle = @cad.MotionClip::from_joints(
    name="slide_cycle",
    label="Slide Cycle",
    description="Smooth sinusoidal back-and-forth traverse of the HGH15CA carriage along the HGR15 rail.",
    duration_s~,
    fps~,
    default_loop=true,
    reversible=true,
    supports_exploded=true,
    tags=["linear", "prismatic", "guide"],
    fn(t) {
      let phase = two_pi * t / duration_s
      let pos_mm = if half_span_mm > 0.0 {
        // Start at 0, sweep to max, then min, then back to 0 smoothly.
        let s = @math.sin(phase)
        if s >= 0.0 {
          s * max_mm
        } else {
          -s * min_mm
        }
      } else {
        0.0
      }
      Map([("rail_to_carriage", pos_mm / 1000.0)])
    },
  )

  //
  // 2. Slow inspection traverse.
  let slow_traverse = slide_cycle.time_scaled(
    0.35,
    name="slow_traverse",
    label="Slow Traverse",
  )

  //
  // 3. Stepped indexing positions with smooth transitions and dwells.
  let step_duration_s = 6.0
  let step_positions = @cad.MotionClip::from_joints(
    name="step_positions",
    label="Step Positions",
    description="Indexed step-and-dwell positioning sequence along the HGR15 linear rail.",
    duration_s=step_duration_s,
    fps~,
    default_loop=true,
    reversible=true,
    supports_exploded=true,
    tags=["linear", "prismatic", "indexing"],
    fn(t) {
      let u = t / step_duration_s
      let pos_mm = if u < 0.15 {
        smoothstep(0.0, min_mm, u / 0.15)
      } else if u < 0.25 {
        min_mm
      } else if u < 0.40 {
        smoothstep(min_mm, mid_mm, (u - 0.25) / 0.15)
      } else if u < 0.50 {
        mid_mm
      } else if u < 0.65 {
        smoothstep(mid_mm, max_mm, (u - 0.50) / 0.15)
      } else if u < 0.75 {
        max_mm
      } else if u < 0.90 {
        smoothstep(max_mm, 0.0, (u - 0.75) / 0.15)
      } else {
        0.0
      }
      Map([("rail_to_carriage", pos_mm / 1000.0)])
    },
  )

  //
  [slide_cycle, slow_traverse, step_positions]
}
