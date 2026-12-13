///|
/// Support-free two-piece print-in-place snap-together gearbox cartridges for
/// multi-tier gearboxes (Stepped Planetary and Wolfrom 3K).
///
/// Multi-tier herringbone gearboxes cannot be printed in one piece without
/// impossible-to-remove internal supports. Each builder here splits the stage
/// along its inter-tier plane into two flat, support-free print-in-place
/// cartridges joined by 45-degree revolved `@step_fasteners.AxialSnapFit`
/// connectors:
///
/// - `bottom_print`: printed flat on `z = 0` in normal `+Z` orientation with
///   **female snap sockets** opening upward on the mating plane.
/// - `top_print`: printed flipped `Z`-down flat on `z = 0` with **male snap
///   pins** protruding upward (`+Z`) from the mating plane.
/// - `assembled`: both halves snapped together in operating pose.
/// - `exploded`: both halves separated along `Z` with dashed alignment lines.

///|
/// Complete printable and reference views of a two-piece snap-together
/// print-in-place gearbox cartridge.
pub struct SnapCartridgePair {
  name : String
  kind : String
  /// Bottom cartridge printed flat on `z = 0` (`+Z` up) with female sockets.
  bottom_print : @step_cad.Design
  /// Top cartridge printed flipped `Z`-down flat on `z = 0` with male pins.
  top_print : @step_cad.Design
  /// Both halves snapped together in operating pose.
  assembled : @step_cad.Design
  /// Both halves separated axially with dashed snap-alignment lines.
  exploded : @step_cad.Design
  /// Split plane height in assembled coordinates, in millimeters.
  z_split_mm : Double
  /// Total assembled axial height, in millimeters.
  total_length_mm : Double
  /// Total number of snap-fit pin/socket pairs.
  snap_count : Int32
}

///|
/// Pure analytic 45-degree revolved male snap-fit pin protruding `-Z` from
/// `z_mating` (with an optional `spacer_mm` inter-tier standoff collar built
/// into its base). Emits a closed `ADVANCED_BREP_SHAPE_REPRESENTATION` with
/// zero CSG booleans so SolidCraft renders it directly.
fn analytic_snap_pin_body(
  name : String,
  x : Double,
  y : Double,
  z_mating : Double,
  base_r : Double,
  spacer_mm : Double,
  part : @cad.PartMeta,
) -> @cad.BodyPart {
  let neck_r = (base_r * 0.78).max(0.70)
  let undercut = (base_r * 0.14).min(0.26).max(0.16)
  let head_r = neck_r + undercut
  let tip_r = (neck_r * 0.65).max(0.45)
  let flare_h = (base_r - neck_r).max(0.18)
  let neck_h = 2.2
  let lead_h = (head_r - tip_r).max(0.25)
  let z0 = 0.0
  let z_sp = -spacer_mm
  let z_fl = z_sp - flare_h
  let z_nk = z_fl - neck_h
  let z_hd = z_nk - undercut
  let z_tip = z_hd - lead_h
  // CCW in the (r, z) half-plane: bottom tip up the outer profile to z = 0,
  // then back down the axis.
  let pts : Array[(Double, Double)] = [
    (0.0, z_tip),
    (tip_r, z_tip),
    (head_r, z_hd),
    (neck_r, z_nk),
    (neck_r, z_fl),
    (base_r, z_sp),
  ]
  if spacer_mm > 0.0 {
    let sp_r = base_r + 0.30
    pts.push((sp_r, z_sp))
    pts.push((sp_r, z0))
    pts.push((0.0, z0))
  } else {
    pts.push((0.0, z0))
  }
  let node = @step_cad.RevolvedProfile::polyline(pts, closed=true)
    .as_shape()
    .with_name(name)
    .with_color(@step_cad.Rgb::new(0.18, 0.78, 0.72))
    .translate(x~, y~, z=z_mating)
  @cad.BodyPart::from_scene_node(
    node,
    density=@urdf.Density::petg(),
    part=Some(part),
  )
}

///|
/// Pure analytic chamfered female snap-socket collar seated at `z_mating` on
/// the bottom tier's mating face, opening `+Z` to receive the mating male pin.
/// Emits a closed annular `ADVANCED_BREP_SHAPE_REPRESENTATION` with zero CSG
/// booleans.
fn analytic_snap_socket_body(
  name : String,
  x : Double,
  y : Double,
  z_mating : Double,
  base_r : Double,
  part : @cad.PartMeta,
) -> @cad.BodyPart {
  let neck_r = (base_r * 0.78).max(0.70)
  let inner_r = neck_r + 0.12
  let mouth_r = base_r + 0.12
  let outer_r = base_r + 0.70
  let chamfer_h = (mouth_r - inner_r).max(0.20)
  let depth = 1.6
  // CCW in the (r, z) half-plane: bottom flat, outer wall up to z = 0, top
  // rim inward to chamfered mouth, then inner bore back down to -depth.
  let pts : Array[(Double, Double)] = [
    (inner_r, -depth),
    (outer_r, -depth),
    (outer_r, 0.0),
    (mouth_r, 0.0),
    (inner_r, -chamfer_h),
  ]
  let node = @step_cad.RevolvedProfile::polyline(pts, closed=true)
    .as_shape()
    .with_name(name)
    .with_color(@step_cad.Rgb::new(0.92, 0.68, 0.16))
    .translate(x~, y~, z=z_mating)
  @cad.BodyPart::from_scene_node(
    node,
    density=@urdf.Density::petg(),
    part=Some(part),
  )
}

///|
fn snap_auto_pin_params(
  max_radius_mm : Double,
  max_depth_mm : Double,
) -> Result[@step_fasteners.AxialSnapPinParams, @step_common.SpecError] {
  let base_r = max_radius_mm.min(2.2).max(1.25)
  let neck_r = (base_r * 0.78).max(0.95)
  let undercut = (base_r * 0.11).min(0.28).max(0.18)
  let tip_r = (neck_r * 0.68).max(0.65)
  let flare_h = (base_r - neck_r).abs().max(0.2)
  let lead_h = (neck_r + undercut - tip_r).max(0.3)
  let avail_neck = (max_depth_mm - flare_h - lead_h - 0.6).min(3.5).max(1.6)
  @step_fasteners.AxialSnapPinParams::new(
    base_radius_mm=base_r,
    neck_radius_mm=neck_r,
    neck_height_mm=avail_neck,
    undercut_mm=undercut,
    tip_radius_mm=tip_r,
    flare_angle_deg=45.0,
    lead_in_angle_deg=45.0,
    clearance_mm=0.12,
    top_clearance_mm=0.35,
    mouth_chamfer_mm=0.30,
    num_slots=2,
    slot_width_mm=(neck_r * 0.34).min(0.9).max(0.55),
    slot_bottom_z_mm=avail_neck * 0.35,
    embed_mm=0.5,
  )
}

///|
fn snap_layer_node(
  comp : @step_common.Component,
  layer_name : String,
  node_name : String,
  color : @step_cad.Rgb,
) -> @step_cad.SceneNode {
  let cad_comp = @cad.Component::from_step_layer(
    node_name,
    comp,
    layer_name,
    density=@urdf.Density::petg(),
    include_connectors=false,
    apply_placement=true,
  )
  if cad_comp.bodies.length() != 1 {
    abort("expected one body for layer \{layer_name} in \{node_name}")
  }
  cad_comp.bodies[0].node.with_name(node_name).with_color(color)
}

///|
/// Flips a top-half node 180 degrees around X and translates it so that the
/// assembled top plane (`z = total_len`) sits flat on the build plate (`z = 0`)
/// and `(x, y)` mirrors to `(x, -y)` to match the top-half male snap pins.
fn flip_top_to_bed(
  node : @step_cad.SceneNode,
  total_len : Double,
) -> @step_cad.SceneNode {
  let (_, _, y0, y1, _, z1) = node.bounding_box()
  let cy = (y0 + y1) / 2.0
  let flipped = node.rotate_x(180.0)
  let (_, _, fy0, fy1, fz0, _) = flipped.bounding_box()
  let fcy = (fy0 + fy1) / 2.0
  flipped.translate(y=-cy - fcy, z=-fz0 + (total_len - z1))
}

///|
fn snap_alignment_dashes(
  prefix : String,
  positions : Array[(Double, Double)],
  z_lo : Double,
  z_hi : Double,
) -> Array[@step_cad.SceneNode] {
  let out : Array[@step_cad.SceneNode] = []
  let span = z_hi - z_lo
  if span < 5.0 {
    return out
  }
  let margin = 2.0
  let dash = 4.0
  let gap = 3.0
  for idx, pos in positions {
    let (x, y) = pos
    let mut s = z_lo + margin
    let mut k = 0
    while s + dash <= z_hi - margin {
      out.push(
        @step_cad.Cylinder::new(0.7, dash)
        .with_name("\{prefix}_line_\{idx}_\{k}")
        .with_color(@step_cad.Rgb::new(0.32, 0.36, 0.44))
        .translate(x~, y~, z=s),
      )
      s = s + dash + gap
      k = k + 1
    }
  }
  out
}

///|
/// Builds a two-piece support-free print-in-place snap-together Stepped
/// Planetary cartridge split at `z_split = tier1_length + tier_gap`:
///
/// - **Bottom half** (`bottom_print`, normal `+Z` on `z = 0`): fixed
///   `ring-sleeve` with 6 poka-yoke perimeter female snap sockets, captive
///   herringbone sun, and captive Tier-1 large planets with integral spacer
///   bosses and female snap sockets.
/// - **Top half** (`top_print`, flipped `Z`-down on `z = 0`): fixed
///   herringbone Tier-2 ring with 6 matching perimeter male snap pins and
///   captive Tier-2 small planets with matching male snap pins.
pub fn stepped_snap_cartridge(
  params : @step_stepped.SteppedPlanetaryParams,
  explode_gap_mm~ : Double = 24.0,
) -> Result[SnapCartridgePair, @step_common.SpecError] {
  // Use a solid planet core (minimal bore) when the Tier-2 planet is small so
  // the axial snap pin/socket has full structural wall thickness.
  let layout0 = @step_stepped.stepped_planetary_layout(params)
  let p2_root_r = params.module_mm *
    (params.planet_ring_teeth.to_double() / 2.0 - 1.25)
  let ring_snap_r = ((params.outer_wall_mm - 1.6) / 2.0).min(2.0).max(1.25)
  let z_split = params.tier1_length_mm + params.tier_gap_mm
  let ring_pin_params = match
    snap_auto_pin_params(
      ring_snap_r,
      (z_split - 1.8).min(params.tier2_length_mm - 1.8),
    ) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  // Planet snap pins: if Tier-2 planet annulus fits 3 poka-yoke pins around
  // the bore, use 3 pins; otherwise use a single coaxial pin with solid core.
  let annulus = p2_root_r - params.planet_bore_radius_mm
  let use_planet_ring = annulus >= 4.2
  let eff_params = if use_planet_ring {
    params
  } else {
    match
      @step_stepped.SteppedPlanetaryParams::new(
        module_mm=params.module_mm,
        sun_teeth=params.sun_teeth,
        planet_sun_teeth=params.planet_sun_teeth,
        planet_ring_teeth=params.planet_ring_teeth,
        planet_count=params.planet_count,
        tier1_length_mm=params.tier1_length_mm,
        tier2_length_mm=params.tier2_length_mm,
        tier_gap_mm=params.tier_gap_mm,
        pressure_angle_deg=params.pressure_angle_deg,
        num_elbows=params.num_elbows,
        helix_angle_deg=params.helix_angle_deg,
        sun_bore_radius_mm=params.sun_bore_radius_mm,
        planet_bore_radius_mm=0.6,
        outer_wall_mm=params.outer_wall_mm,
        tolerance_mm=params.tolerance_mm,
      ) {
      Ok(p) => p
      Err(e) => return Err(e)
    }
  }
  let planet_pin_max_r = if use_planet_ring {
    ((annulus - 1.4) / 2.0).min(1.8).max(1.25)
  } else {
    (p2_root_r - 1.6).min(2.2).max(1.25)
  }
  let planet_pin_params = match
    snap_auto_pin_params(
      planet_pin_max_r,
      (params.tier1_length_mm - 1.5).min(params.tier2_length_mm - 1.5),
    ) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  let stage_comp = match @step_stepped.stepped_planetary_gearbox(eff_params) {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  let layout = @step_stepped.stepped_planetary_layout(eff_params)
  let total_len = layout.total_length_mm
  let h_top = total_len - z_split

  // 6 poka-yoke perimeter housing snap positions (asymmetric at 55 deg).
  let housing_r = layout.casing_inner_envelope_mm + params.outer_wall_mm / 2.0
  let housing_angles_deg : Array[Double] = [
    0.0, 55.0, 120.0, 180.0, 240.0, 300.0,
  ]
  let housing_pts_bot : Array[(Double, Double)] = []
  let housing_pts_top : Array[(Double, Double)] = []
  for deg in housing_angles_deg {
    let rad = deg * @math.PI / 180.0
    let hx = housing_r * @math.cos(rad)
    let hy = housing_r * @math.sin(rad)
    housing_pts_bot.push((hx, hy))
    housing_pts_top.push((hx, -hy))
  }
  let housing_snap_bot = @step_fasteners.AxialSnapFit::at_points(
    ring_pin_params, housing_pts_bot,
  )
  let housing_snap_top = @step_fasteners.AxialSnapFit::at_points(
    ring_pin_params, housing_pts_top,
  )

  let name = "stepped-snap-z\{params.sun_teeth}-\{params.planet_sun_teeth}-\{params.planet_ring_teeth}-\{params.planet_count}p"
  let mut bottom_print = @step_cad.Design::new(
    name=name + "-bottom-print",
    description="Stepped planetary bottom half (print flat on z = 0, +Z up, zero supports) with female snap sockets",
  )
  let mut top_print = @step_cad.Design::new(
    name=name + "-top-print",
    description="Stepped planetary top half (print flipped Z-down flat on z = 0, zero supports) with male snap pins",
  )
  let mut assembled = @step_cad.Design::new(
    name=name + "-assembled",
    description="Stepped planetary two-piece snap-together cartridge in assembled pose",
  )
  let mut exploded = @step_cad.Design::new(
    name=name + "-exploded",
    description="Stepped planetary two-piece snap-together cartridge in exploded view",
  )

  // Bottom housing sleeve with female sockets opening +Z at z_split.
  let raw_sleeve = snap_layer_node(
    stage_comp,
    "ring-sleeve",
    name + "_bottom_ring_sleeve",
    @step_cad.Rgb::grey(),
  )
  let sleeve_female = housing_snap_bot.cut_female_from(
    raw_sleeve,
    z_mm=z_split,
    flip_z=true,
    name=name + "_bottom_ring_sleeve",
  )
  bottom_print = bottom_print.add(sleeve_female)
  assembled = assembled.add(sleeve_female)
  exploded = exploded.add(sleeve_female)

  // Bottom captive sun gear.
  let sun_node = snap_layer_node(
    stage_comp,
    "sun",
    name + "_sun",
    @step_cad.Rgb::orange(),
  )
  bottom_print = bottom_print.add(sun_node)
  assembled = assembled.add(sun_node)
  exploded = exploded.add(sun_node)

  // Top fixed ring (flipped Z-down for print) with male snap pins pointing +Z.
  let raw_ring = snap_layer_node(
    stage_comp,
    "ring",
    name + "_top_ring",
    @step_cad.Rgb::new(0.25, 0.30, 0.36),
  )
  let ring_flipped = flip_top_to_bed(raw_ring, total_len)
  let ring_male_print = housing_snap_top.attach_male_to(
    ring_flipped,
    z_mm=h_top,
    flip_z=false,
    name=name + "_top_ring",
  )
  let ring_male_asm = housing_snap_bot.attach_male_to(
    raw_ring,
    z_mm=z_split,
    flip_z=true,
    name=name + "_top_ring",
  )
  top_print = top_print.add(ring_male_print)
  assembled = assembled.add(ring_male_asm)
  exploded = exploded.add(ring_male_asm.translate(z=explode_gap_mm))

  // Planets: bottom Tier-1 + spacer boss with female sockets; top Tier-2 (flipped)
  // with male snap pins.
  let all_snap_pts : Array[(Double, Double)] = housing_pts_bot.copy()
  let spacer_r = (p2_root_r - 0.1).max(planet_pin_max_r + 1.0)
  for i in 0..<layout.planets.length() {
    let (px, py) = layout.planets[i]
    let p_pts_bot : Array[(Double, Double)] = []
    let p_pts_top : Array[(Double, Double)] = []
    if use_planet_ring {
      let bcd_r = (params.planet_bore_radius_mm + p2_root_r) / 2.0
      for deg in [0.0, 110.0, 230.0] {
        let rad = deg * @math.PI / 180.0
        let sx = px + bcd_r * @math.cos(rad)
        let sy = py + bcd_r * @math.sin(rad)
        p_pts_bot.push((sx, sy))
        p_pts_top.push((sx, -sy))
        all_snap_pts.push((sx, sy))
      }
    } else {
      p_pts_bot.push((px, py))
      p_pts_top.push((px, -py))
      all_snap_pts.push((px, py))
    }
    let p_snap_bot = @step_fasteners.AxialSnapFit::at_points(
      planet_pin_params, p_pts_bot,
    )
    let p_snap_top = @step_fasteners.AxialSnapFit::at_points(
      planet_pin_params, p_pts_top,
    )
    let raw_p1 = snap_layer_node(
      stage_comp,
      "planet-\{i + 1}-tier1",
      name + "_planet_\{i + 1}_t1",
      @step_cad.Rgb::blue(),
    )
    let p1_with_spacer = if params.tier_gap_mm > 0.0 {
      let spacer = @step_cad.Cylinder::new(
          spacer_r * 2.0,
          params.tier_gap_mm + 0.4,
        )
        .with_name(name + "_planet_\{i + 1}_spacer")
        .translate(x=px, y=py, z=params.tier1_length_mm - 0.4)
      @step_cad.union_all([raw_p1, spacer], name=name + "_planet_\{i + 1}_t1").with_color(
        @step_cad.Rgb::blue(),
      )
    } else {
      raw_p1
    }
    let p1_female = p_snap_bot.cut_female_from(
      p1_with_spacer,
      z_mm=z_split,
      flip_z=true,
      name=name + "_planet_\{i + 1}_t1",
    )
    bottom_print = bottom_print.add(p1_female)
    assembled = assembled.add(p1_female)
    exploded = exploded.add(p1_female)

    let raw_p2 = snap_layer_node(
      stage_comp,
      "planet-\{i + 1}-tier2",
      name + "_planet_\{i + 1}_t2",
      @step_cad.Rgb::new(0.20, 0.72, 0.65),
    )
    let p2_flipped = flip_top_to_bed(raw_p2, total_len)
    let p2_male_print = p_snap_top.attach_male_to(
      p2_flipped,
      z_mm=h_top,
      flip_z=false,
      name=name + "_planet_\{i + 1}_t2",
    )
    let p2_male_asm = p_snap_bot.attach_male_to(
      raw_p2,
      z_mm=z_split,
      flip_z=true,
      name=name + "_planet_\{i + 1}_t2",
    )
    top_print = top_print.add(p2_male_print)
    assembled = assembled.add(p2_male_asm)
    exploded = exploded.add(p2_male_asm.translate(z=explode_gap_mm))
  }
  for
    dash in snap_alignment_dashes(
      name + "_snap",
      all_snap_pts,
      z_split,
      z_split + explode_gap_mm,
    ) {
    exploded = exploded.add(dash)
  }
  let _ = layout0
  Ok({
    name,
    kind: "stepped",
    bottom_print,
    top_print,
    assembled,
    exploded,
    z_split_mm: z_split,
    total_length_mm: total_len,
    snap_count: all_snap_pts.length(),
  })
}

///|
/// Builds a two-piece support-free print-in-place snap-together Wolfrom (3K)
/// cartridge split at `z_split = fixed_ring_length + ring_gap`:
///
/// - **Bottom half** (`bottom_print`, normal `+Z` on `z = 0`): fixed
///   herringbone ring, captive sun, and captive fixed-side planets with
///   integral neck spacers and 3 poka-yoke (`0 / 110 / 230 deg`) female snap
///   sockets per planet.
/// - **Top half** (`top_print`, flipped `Z`-down on `z = 0`): rotating
///   herringbone output ring (never snapped to the fixed ring!) and captive
///   output-side planets with matching poka-yoke male snap pins.
pub fn wolfrom_snap_cartridge(
  params : @step_wolfrom.WolfromParams,
  explode_gap_mm~ : Double = 24.0,
) -> Result[SnapCartridgePair, @step_common.SpecError] {
  let layout = @step_wolfrom.wolfrom_layout(params)
  let stage_comp = match @step_wolfrom.wolfrom_gearbox(params) {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  let z_split = params.fixed_ring_length_mm + params.ring_gap_mm
  let total_len = layout.total_length_mm
  let h_top = total_len - z_split
  let p_out_root = layout.output_ring_module_mm *
    (params.planet_teeth.to_double() / 2.0 - 1.25)
  let annulus = p_out_root - params.planet_bore_radius_mm
  let use_ring = annulus >= 4.2
  let pin_max_r = if use_ring {
    ((annulus - 1.4) / 2.0).min(1.9).max(1.25)
  } else {
    (p_out_root - 1.6).min(2.2).max(1.25)
  }
  let pin_params = match
    snap_auto_pin_params(
      pin_max_r,
      (params.fixed_ring_length_mm - 1.5).min(
        params.output_ring_length_mm - 1.5,
      ),
    ) {
    Ok(p) => p
    Err(e) => return Err(e)
  }

  let name = "wolfrom-snap-z\{params.sun_teeth}-\{params.planet_teeth}-d\{params.ring_tooth_diff}-\{params.planet_count}p"
  let mut bottom_print = @step_cad.Design::new(
    name=name + "-bottom-print",
    description="Wolfrom 3K bottom half (print flat on z = 0, +Z up, zero supports) with female planet snap sockets",
  )
  let mut top_print = @step_cad.Design::new(
    name=name + "-top-print",
    description="Wolfrom 3K top half (print flipped Z-down flat on z = 0, zero supports) with male planet snap pins and free output ring",
  )
  let mut assembled = @step_cad.Design::new(
    name=name + "-assembled",
    description="Wolfrom 3K two-piece snap-together cartridge in assembled pose",
  )
  let mut exploded = @step_cad.Design::new(
    name=name + "-exploded",
    description="Wolfrom 3K two-piece snap-together cartridge in exploded view",
  )

  // Bottom fixed ring & sun.
  let fixed_ring = snap_layer_node(
    stage_comp,
    "ring-fixed",
    name + "_ring_fixed",
    @step_cad.Rgb::grey(),
  )
  let sun_node = snap_layer_node(
    stage_comp,
    "sun",
    name + "_sun",
    @step_cad.Rgb::orange(),
  )
  bottom_print = bottom_print.add(fixed_ring).add(sun_node)
  assembled = assembled.add(fixed_ring).add(sun_node)
  exploded = exploded.add(fixed_ring).add(sun_node)

  // Top rotating output ring (free from fixed ring by ring_gap_mm!).
  let out_ring = snap_layer_node(
    stage_comp,
    "ring-output",
    name + "_ring_output",
    @step_cad.Rgb::new(0.85, 0.62, 0.14),
  )
  let out_ring_print = flip_top_to_bed(out_ring, total_len)
  top_print = top_print.add(out_ring_print)
  assembled = assembled.add(out_ring)
  exploded = exploded.add(out_ring.translate(z=explode_gap_mm))

  // Planets: bottom fixed-half + neck with female sockets; top output-half
  // (flipped Z-down for print) with poka-yoke male snap pins.
  let all_snap_pts : Array[(Double, Double)] = []
  for i in 0..<layout.planets.length() {
    let (px, py) = layout.planets[i]
    let p_pts_bot : Array[(Double, Double)] = []
    let p_pts_top : Array[(Double, Double)] = []
    if use_ring {
      let bcd_r = (params.planet_bore_radius_mm + p_out_root) / 2.0
      for deg in [0.0, 110.0, 230.0] {
        let rad = deg * @math.PI / 180.0
        let sx = px + bcd_r * @math.cos(rad)
        let sy = py + bcd_r * @math.sin(rad)
        p_pts_bot.push((sx, sy))
        p_pts_top.push((sx, -sy))
        all_snap_pts.push((sx, sy))
      }
    } else {
      p_pts_bot.push((px, py))
      p_pts_top.push((px, -py))
      all_snap_pts.push((px, py))
    }
    let p_snap_bot = @step_fasteners.AxialSnapFit::at_points(
      pin_params, p_pts_bot,
    )
    let p_snap_top = @step_fasteners.AxialSnapFit::at_points(
      pin_params, p_pts_top,
    )
    let raw_p_fixed = snap_layer_node(
      stage_comp,
      "planet-\{i + 1}-fixed",
      name + "_planet_\{i + 1}_fixed",
      @step_cad.Rgb::blue(),
    )
    let p_bot_base = if params.ring_gap_mm > 0.0 {
      let neck = snap_layer_node(
        stage_comp,
        "planet-\{i + 1}-neck",
        name + "_planet_\{i + 1}_neck",
        @step_cad.Rgb::blue(),
      )
      @step_cad.union_all(
        [raw_p_fixed, neck],
        name=name + "_planet_\{i + 1}_fixed",
      ).with_color(@step_cad.Rgb::blue())
    } else {
      raw_p_fixed
    }
    let p_bot_female = p_snap_bot.cut_female_from(
      p_bot_base,
      z_mm=z_split,
      flip_z=true,
      name=name + "_planet_\{i + 1}_fixed",
    )
    bottom_print = bottom_print.add(p_bot_female)
    assembled = assembled.add(p_bot_female)
    exploded = exploded.add(p_bot_female)

    let raw_p_out = snap_layer_node(
      stage_comp,
      "planet-\{i + 1}-output",
      name + "_planet_\{i + 1}_output",
      @step_cad.Rgb::new(0.20, 0.72, 0.65),
    )
    let p_out_flipped = flip_top_to_bed(raw_p_out, total_len)
    let p_out_male_print = p_snap_top.attach_male_to(
      p_out_flipped,
      z_mm=h_top,
      flip_z=false,
      name=name + "_planet_\{i + 1}_output",
    )
    let p_out_male_asm = p_snap_bot.attach_male_to(
      raw_p_out,
      z_mm=z_split,
      flip_z=true,
      name=name + "_planet_\{i + 1}_output",
    )
    top_print = top_print.add(p_out_male_print)
    assembled = assembled.add(p_out_male_asm)
    exploded = exploded.add(p_out_male_asm.translate(z=explode_gap_mm))
  }
  for
    dash in snap_alignment_dashes(
      name + "_snap",
      all_snap_pts,
      z_split,
      z_split + explode_gap_mm,
    ) {
    exploded = exploded.add(dash)
  }
  Ok({
    name,
    kind: "wolfrom",
    bottom_print,
    top_print,
    assembled,
    exploded,
    z_split_mm: z_split,
    total_length_mm: total_len,
    snap_count: all_snap_pts.length(),
  })
}
