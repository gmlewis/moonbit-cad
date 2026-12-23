///|
/// Builds the fixed, ventilated stator housing (`MG-MOTOR-HOUSING`) for the
/// A12 8318 100KV motor.
///
/// Local frame matches world frame relative to Stage 1 bottom (`z = 0.0`):
/// - `z = 0.0`: top flange face meeting Stage 1 with 6x M3 heat-set inserts.
/// - `z = -14.0 .. -6.0`: 45-deg support-free flange flare (`126.8 -> 142.8 mm`).
/// - `z = -42.0 .. -14.0`: `98.0 mm` ID barrel with 6 arched cooling windows.
/// - `z = -45.6 .. -42.0`: strong stator floor (`3.6 mm` solid around 4x M4 CSK)
///   with a `15 mm` central sensor through-bore (`R = 7.5 mm`) and localized
///   `R = 10.5 mm` underside chip pocket (`z = -44.8`) leaving `4.2 mm` inward
///   margin around every M4 stator hole.
/// - `z = -46.8 .. -42.0`: flat printer bed ring (`R = 19.2..63.4`) carrying 4x
///   M3 heat-set inserts at `(±16, ±16)` for the moteus C1 PCB and 4x M5 frame
///   holes with external wrench pockets.
const A12_HOUSING_BARREL_MIN_WALL_MM : Double = 6.0

///|
/// Radial margin outside the frame-mount bolt circle for the A12 housing.
const A12_HOUSING_FRAME_MARGIN_MM : Double = 8.0

///|
/// Shallow axial clearance cut under the rotating stage parts on the A12
/// housing top flange.
const A12_HOUSING_TOP_CLEARANCE_MM : Double = 0.5

///|
/// Clearance between the A12 rotor-adapter flange (r = 15.5 mm) and the
/// central opening through the housing top plate.
const A12_ADAPTER_CLEARANCE_RADIUS_MM : Double = 16.0

///|
/// Builds the fixed, ventilated stator housing (`MG-MOTOR-HOUSING`) for the
/// A12 8318 100KV motor. `top_recess_radius_mm` cuts a shallow clearance
/// recess on the top face under the stage's rotating parts while leaving the
/// outer annulus intact to seat the stage casing.
pub fn a12_motor_mount(
  name~ : String,
  casing_outer~ : Double,
  flange_outer_radius~ : Double,
  casing_bolt_radius~ : Double,
  frame_bolt_circle_mm~ : Double,
  housing_part~ : @cad.PartMeta,
  heat_set_inserts~ : Bool = true,
  moteus_shroud~ : Bool = false,
  top_recess_radius_mm~ : Double = 0.0,
  detail~ : @step_common.DetailLevel = @step_common.DetailLevel::Simplified,
) -> @cad.Component {
  let stator_z = -42.0
  let floor_bottom_z = -45.6
  let center_pocket_z = -44.8
  let pcb_standoff_z = -46.8
  let barrel_inner_r = 49.0
  let barrel_outer_r = casing_outer
    .max(barrel_inner_r + A12_HOUSING_BARREL_MIN_WALL_MM)
    .max(frame_bolt_circle_mm / 2.0 + A12_HOUSING_FRAME_MARGIN_MM)
  let housing_top_outer_r = flange_outer_radius.max(barrel_outer_r)
  let sensor_bore_r = 7.5
  let chip_pocket_r = 10.5
  let relief_r = 19.2
  let flare_start_z = -14.0
  let top_flange_bottom_z = -6.0
  let housing_name = name + "_motor_housing"
  let shell_profile = @step_cad.RevolvedProfile::polyline(
      [
        (sensor_bore_r, center_pocket_z),
        (chip_pocket_r, center_pocket_z),
        (chip_pocket_r, floor_bottom_z),
        (relief_r, floor_bottom_z),
        (relief_r, pcb_standoff_z),
        (barrel_outer_r, pcb_standoff_z),
        (barrel_outer_r, flare_start_z),
        (housing_top_outer_r, top_flange_bottom_z),
        (housing_top_outer_r, 0.0),
        (A12_ADAPTER_CLEARANCE_RADIUS_MM, 0.0),
        (A12_ADAPTER_CLEARANCE_RADIUS_MM, top_flange_bottom_z),
        (barrel_inner_r, top_flange_bottom_z),
        (barrel_inner_r, stator_z),
        (sensor_bore_r, stator_z),
      ],
      closed=true,
    )
    .as_shape()
    .with_name(housing_name + "_shell")
  let cutters : Array[@step_cad.SceneNode] = []
  // 6x top-flange M3 heat-set insert pockets (depth 4.2 mm from z = 0).
  for i in 0..<6 {
    let theta = 2.0 * @math.PI * i.to_double() / 6.0
    cutters.push(
      @step_cad.Cylinder::new(4.3, 4.7)
      .with_name("top_insert_cut_\{i}")
      .translate(
        x=casing_bolt_radius * @math.cos(theta),
        y=casing_bolt_radius * @math.sin(theta),
        z=-4.2,
      ),
    )
  }
  // 6 arched support-free cooling / inspection / cable windows at 30 + k*60 deg.
  let win_half_w = 7.0
  let win_z0 = -36.5
  let win_z1 = -22.5
  let win_peak = win_z1 + win_half_w
  let win_r0 = barrel_inner_r - 4.0
  let win_radial_len = barrel_outer_r - barrel_inner_r + 12.0
  for i in 0..<6 {
    let angle_deg = 30.0 + 60.0 * i.to_double()
    let angle_rad = angle_deg * @math.PI / 180.0
    let win = @step_cad.ExtrudedProfile::new(
        [
          (-win_half_w, win_z0),
          (win_half_w, win_z0),
          (win_half_w, win_z1),
          (0.0, win_peak),
          (-win_half_w, win_z1),
        ],
        win_radial_len,
      )
      .with_name("cooling_win_\{i}")
      .rotate_x(90.0)
      .rotate_z(90.0 + angle_deg)
      .translate(
        x=win_r0 * @math.cos(angle_rad),
        y=win_r0 * @math.sin(angle_rad),
      )
    cutters.push(win)
  }
  // 4x frame M5 mounting holes with external support-free U-wrench pockets.
  let frame_r = frame_bolt_circle_mm / 2.0
  let slot_half_w = 5.2
  let slot_z0 = -40.8
  let slot_z1 = -20.5
  let slot_peak = slot_z1 + slot_half_w
  let slot_r0 = frame_r - 5.2
  for i in 0..<4 {
    let theta = 2.0 * @math.PI * (i.to_double() + 0.5) / 4.0
    let fx = frame_r * @math.cos(theta)
    let fy = frame_r * @math.sin(theta)
    cutters.push(
      @step_cad.Cylinder::new(5.5, 9.0)
      .with_name("frame_hole_\{i}")
      .translate(x=fx, y=fy, z=-47.5),
    )
    let angle_deg = 45.0 + 90.0 * i.to_double()
    let pocket = @step_cad.ExtrudedProfile::new(
        [
          (-slot_half_w, slot_z0),
          (slot_half_w, slot_z0),
          (slot_half_w, slot_z1),
          (0.0, slot_peak),
          (-slot_half_w, slot_z1),
        ],
        barrel_outer_r - frame_r + 14.0,
      )
      .with_name("frame_wrench_slot_\{i}")
      .rotate_x(90.0)
      .rotate_z(90.0 + angle_deg)
      .translate(x=slot_r0 * @math.cos(theta), y=slot_r0 * @math.sin(theta))
    cutters.push(pocket)
  }
  // 4x A12 stator M4 countersunk mounting bores at exact stator-mount-hole-m4 angles.
  let spec = @step_motors.a12_motor_100kv_spec()
  let m4_r = spec.mount_m4_circle_diameter_mm / 2.0
  for i in 0..<spec.mount_m4_count {
    let angle = (
        spec.mount_hole_phase_deg +
        45.0 +
        360.0 * i.to_double() / spec.mount_m4_count.to_double()
      ) *
      @math.PI /
      180.0
    let mx = m4_r * @math.sin(angle)
    let my = m4_r * @math.cos(angle)
    cutters.push(
      @step_cad.Cylinder::new(4.5, 5.5)
      .with_name("a12_m4_through_\{i}")
      .translate(x=mx, y=my, z=-46.5),
    )
    cutters.push(
      @step_cad.Cylinder::new(8.6, 2.0)
      .with_name("a12_m4_recess_\{i}")
      .translate(x=mx, y=my, z=-47.5),
    )
    let cone = @step_cad.RevolvedProfile::frustum(4.4, 2.25, 2.15)
      .as_shape()
      .with_name("a12_m4_csk_\{i}")
      .translate(x=mx, y=my, z=-45.7)
    cutters.push(cone)
  }
  // 4x moteus C1 M3 heat-set insert pockets at (±16, ±16), plus the
  // optional shroud insert pockets on the 35 mm bolt circle.
  for node in moteus_rear_mount_cutters(moteus_shroud) {
    cutters.push(node)
  }
  if top_recess_radius_mm > 0.0 {
    cutters.push(
      @step_cad.Cylinder::new(
        2.0 * top_recess_radius_mm,
        A12_HOUSING_TOP_CLEARANCE_MM + 0.5,
      )
      .with_name("stage_top_clearance_recess")
      .translate(z=-A12_HOUSING_TOP_CLEARANCE_MM),
    )
  }
  let housing_color = @step_cad.Rgb::new(0.20, 0.22, 0.28)
  let housing_node = @step_cad.difference(
    shell_profile,
    cutters,
    name=housing_name + "_body",
  ).with_color(housing_color)
  let mut comp = @cad.Component::new(
      housing_name,
      description="Fixed ventilated A12 stator housing with centered moteus C1 sensor mount",
    )
    .with_part(housing_part)
    .add_body(
      @cad.BodyPart::from_scene_node(
        housing_node,
        density=@urdf.Density::carbon_fiber(),
        part=Some(housing_part),
      ),
    )
    .add_mate_mm_deg("top")
    .add_mate_mm_deg("motor_mount", z=stator_z, axis=(0.0, 0.0, -1.0))
    .add_mate_mm_deg("frame_mount", z=pcb_standoff_z, axis=(0.0, 0.0, -1.0))
  for i in 0..<4 {
    let theta = 2.0 * @math.PI * (i.to_double() + 0.5) / 4.0
    comp = comp.add_mate_mm_deg(
      "frame_mount_\{i}",
      x=frame_r * @math.cos(theta),
      y=frame_r * @math.sin(theta),
      z=pcb_standoff_z,
      axis=(0.0, 0.0, -1.0),
    )
  }
  // Attach 6x M3 inserts in top flange and 4x M3 inserts on moteus corners.
  if heat_set_inserts {
    for i in 0..<6 {
      let theta = 2.0 * @math.PI * i.to_double() / 6.0
      comp = comp
        .add_mate_mm_deg(
          "top_insert_\{i}",
          x=casing_bolt_radius * @math.cos(theta),
          y=casing_bolt_radius * @math.sin(theta),
          z=0.0,
          rx_deg=180.0,
        )
        .attach(
          "\{housing_name}_top_insert_merge_\{i}",
          parent_mate="top_insert_\{i}",
          mg_tag_bodies(
            "\{name}_motor_housing_top_insert_\{i}",
            heat_set_insert(
              name="\{housing_name}_top_insert_\{i}",
              outer_diam_mm=4.5,
              inner_diam_mm=3.0,
              length_mm=4.0,
            ),
          ),
          child_mate="seat",
          spec=@cad.JointSpec::merge_rigid(),
        )
    }
  }
  // 4x ISO 10642 M4x8 countersunk stator bolts flush at floor underside.
  for i in 0..<spec.mount_m4_count {
    let angle = (
        spec.mount_hole_phase_deg +
        45.0 +
        360.0 * i.to_double() / spec.mount_m4_count.to_double()
      ) *
      @math.PI /
      180.0
    let mx = m4_r * @math.sin(angle)
    let my = m4_r * @math.cos(angle)
    comp = comp
      .add_mate_mm_deg(
        "a12_stator_bolt_\{i}",
        x=mx,
        y=my,
        z=floor_bottom_z,
        rx_deg=180.0,
      )
      .attach(
        "\{housing_name}_stator_screw_merge_\{i}",
        parent_mate="a12_stator_bolt_\{i}",
        mg_tag_bodies(
          "\{name}_motor_stator_screw_\{i}",
          iso_cs_screw(
            name="\{name}_motor_stator_screw_\{i}",
            size=@step_standards.M4,
            length_mm=8.0,
            detail~,
          ),
        ),
        child_mate="head_top",
        spec=@cad.JointSpec::merge_rigid(),
      )
  }
  // Moteus C1 rear mount: PCB inserts, PCB screws, and the optional shroud.
  comp = moteus_rear_mount(
    comp,
    name~,
    pcb_standoff_z~,
    heat_set_inserts~,
    shroud=moteus_shroud,
    detail~,
    housing_color~,
  )

  //
  comp
}

///|
/// Builds the bolted coupling (`MG-ROTOR-ADAPTER`) attaching A12's rotating
/// prop adapter to Stage 1's sun gear (`MG-SUN-1`), complete with 4x M4x8
/// mounting bolts, 2x 3x12 steel drive pins, and the central M4 insert.
fn build_a12_rotor_adapter(
  name : String,
  heat_set_inserts : Bool,
  detail : @step_common.DetailLevel,
) -> @cad.Component {
  let adapter_part = fabricated_part(
    "MG-ROTOR-ADAPTER", "Printed rotor-to-sun drive adapter (12.5 mm pilot, 23 mm 4xM4 flange, 15 mm boss with 2x3 mm steel drive pins and central M4 insert)",
    "carbon fiber nylon", "3D print", 6.0,
  )
  let raw_name = name + "_rotor_adapter"
  let base_profile = @step_cad.RevolvedProfile::polyline(
      [
        (2.25, 0.0),
        (15.5, 0.0),
        (15.5, 4.5),
        (7.5, 4.5),
        (7.5, 9.0),
        (2.9, 9.0),
        (2.9, 3.0),
        (2.25, 3.0),
      ],
      closed=true,
    )
    .as_shape()
    .with_name(raw_name + "_base")
  let spec = @step_motors.a12_motor_100kv_spec()
  let prop_r = spec.prop_hole_circle_diameter_mm / 2.0
  let cutters : Array[@step_cad.SceneNode] = [
    @step_cad.Cylinder::new(3.0, 5.5)
    .with_name("drive_pin_hole_pos")
    .translate(y=5.0, z=3.5),
    @step_cad.Cylinder::new(3.0, 5.5)
    .with_name("drive_pin_hole_neg")
    .translate(y=-5.0, z=3.5),
  ]
  for i in 0..<spec.prop_hole_count {
    let angle = (
        spec.prop_hole_phase_deg +
        360.0 * i.to_double() / spec.prop_hole_count.to_double()
      ) *
      @math.PI /
      180.0
    cutters.push(
      @step_cad.Cylinder::new(4.5, 6.0)
      .with_name("prop_bolt_cut_\{i}")
      .translate(
        x=prop_r * @math.sin(angle),
        y=prop_r * @math.cos(angle),
        z=-0.5,
      ),
    )
  }
  let adapter_node = @step_cad.difference(
    base_profile,
    cutters,
    name=raw_name + "_body",
  ).with_color(@step_cad.Rgb::orange())
  let pin_part = purchased_part(
    "DOWEL-3.0x9.0", "Hardened steel dowel pin 3.0 x 9.0 mm (rotor-to-sun torque drive)",
    "steel", 0.26,
  )
  let mut comp = @cad.Component::new(
      raw_name,
      description="Bolted rotor-to-sun drive adapter",
    )
    .with_part(adapter_part)
    .add_body(
      @cad.BodyPart::from_scene_node(
        adapter_node,
        density=@urdf.Density::carbon_fiber(),
        part=Some(adapter_part),
      ),
    )
    .add_mate_mm_deg("rotor_seat")
    .add_mate_mm_deg("sun_seat", z=9.0)
  for i in 0..<spec.prop_hole_count {
    let angle = (
        spec.prop_hole_phase_deg +
        360.0 * i.to_double() / spec.prop_hole_count.to_double()
      ) *
      @math.PI /
      180.0
    let bx = prop_r * @math.sin(angle)
    let by = prop_r * @math.cos(angle)
    comp = comp
      .add_mate_mm_deg("rotor_bolt_\{i}", x=bx, y=by, z=4.5)
      .attach(
        "\{raw_name}_rotor_screw_merge_\{i}",
        parent_mate="rotor_bolt_\{i}",
        mg_tag_bodies(
          "\{raw_name}_screw_\{i}",
          iso_shcs_screw(
            name="\{raw_name}_screw_\{i}",
            size=@step_standards.M4,
            length_mm=8.0,
            detail~,
          ),
        ),
        child_mate="head_seat",
        spec=@cad.JointSpec::merge_rigid(),
      )
  }
  for sign_idx, sy in [5.0, -5.0] {
    let pin_comp = @cad.Component::new(
        "\{raw_name}_pin_\{sign_idx}",
        description="Rotor-to-sun drive dowel pin",
      )
      .with_part(pin_part)
      .add_body(
        @cad.BodyPart::cylinder_mm(
          "\{raw_name}_drive_pin_\{sign_idx}",
          3.0,
          9.0,
          z_mm=4.5,
          density=@urdf.Density::steel_mild(),
          color=@step_cad.Rgb::gray(),
        ).with_part(pin_part),
      )
      .add_mate_mm_deg("base")
    comp = comp
      .add_mate_mm_deg("drive_pin_\{sign_idx}", y=sy, z=4.0)
      .attach(
        "\{raw_name}_pin_merge_\{sign_idx}",
        parent_mate="drive_pin_\{sign_idx}",
        pin_comp,
        child_mate="base",
        spec=@cad.JointSpec::merge_rigid(),
      )
  }
  if heat_set_inserts {
    comp = comp
      .add_mate_mm_deg("sun_insert", z=9.0, rx_deg=180.0)
      .attach(
        raw_name + "_insert_merge",
        parent_mate="sun_insert",
        heat_set_insert(
          name=raw_name + "_sun_insert",
          outer_diam_mm=6.0,
          inner_diam_mm=4.0,
          length_mm=6.0,
        ),
        child_mate="seat",
        spec=@cad.JointSpec::merge_rigid(),
      )
  }

  //
  comp
}
