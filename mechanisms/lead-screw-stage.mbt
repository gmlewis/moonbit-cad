///|
/// Lead-screw linear stage: trapezoidal screw, flanged nut, flexible shaft
/// coupler, two bearing end supports, and the nut (plus an optional
/// anti-backlash preload nut). The stage is built along +Z with the screw
/// axis on the origin; rotate at the call site for horizontal layouts.
///
/// The screw rotation is the only real degree of freedom; the carriage is a
/// prismatic joint coupled to the screw through an exact mimic multiplier of
/// `lead_mm / (2 * pi)` in meters per radian (URDF convention). The component
/// carries these parameters for downstream tooling:
///
/// - `drive_type` = `"lead_screw"`
/// - `lead_mm` — axial travel per revolution, in millimeters
/// - `travel_mm` — usable nut travel after subtracting the nut length
/// - `efficiency_note` — datasheet guidance for the declared thread
/// - `dof` — `"1 (screw rotation; carriage coupled via mimic)"`
/// - `anti_backlash` — `"true"`/`"false"`
///
/// Efficiency note: a single-start trapezoidal/ACME drive delivers roughly
/// 0.25–0.5 depending on lead angle and lubrication; expect the low end with
/// anti-backlash preload. Ball screws reach 0.85–0.90. Verify against your
/// thread standard and lubrication before quoting drive torque.
pub fn lead_screw_stage(
  name~ : String = "lead_screw_stage",
  screw_diameter_mm~ : Double = 8.0,
  screw_length_mm~ : Double = 200.0,
  lead_mm~ : Double = 2.0,
  nut_length_mm~ : Double = 22.0,
  nut_outer_diameter_mm~ : Double = 15.0,
  anti_backlash~ : Bool = false,
  bearing~ : String = "625",
) -> Result[@cad.Component, String] {
  if !(screw_diameter_mm > 0.0) {
    return Err("screw diameter must be positive")
  }
  if !(screw_length_mm > 0.0) {
    return Err("screw length must be positive")
  }
  if !(lead_mm > 0.0) {
    return Err("lead must be positive")
  }
  if !(nut_length_mm > 0.0) {
    return Err("nut length must be positive")
  }
  if !(nut_outer_diameter_mm > screw_diameter_mm) {
    return Err("nut outer diameter must exceed the screw diameter")
  }
  let bsize = match @step_motion.bearing_size(bearing) {
    Ok(b) => b
    Err(e) => return Err(e.message())
  }
  // An anti-backlash (split, spring-loaded) nut is taller than a plain
  // flanged nut; account for the longer stack when computing travel.
  let ab_nut_extra = if anti_backlash { 10.0 } else { 0.0 }
  let travel = match
    @step_mechanisms.lead_screw_travel_mm(
      screw_length_mm,
      nut_length_mm + ab_nut_extra,
    ) {
    Ok(t) => t
    Err(_) =>
      return Err(
        "screw is shorter than the nut stack (\{nut_length_mm + ab_nut_extra} mm)",
      )
  }

  let screw_pn = "TR\{fmt_mm(screw_diameter_mm)}x\{fmt_mm(lead_mm)}-\{fmt_mm(screw_length_mm)}"
  let nut_pn = screw_pn + "-NUT"
  let coupler_pn = "COUPLER-5x\{fmt_mm(screw_diameter_mm)}"

  let screw_part = @cad.PartMeta::new(
    screw_pn,
    description="Trapezoidal lead screw TR\{fmt_mm(screw_diameter_mm)}x\{fmt_mm(lead_mm)}, \{fmt_mm(screw_length_mm)} mm long",
    supplier="MISUMI / generic",
    supplier_url="https://www.misumi-ec.com/",
    material="C45 steel, rolled thread",
    process="purchased",
    unit_cost_usd=12.0,
  )
  let nut_part = @cad.PartMeta::new(
    if anti_backlash {
      nut_pn + "-AB"
    } else {
      nut_pn
    },
    description=if anti_backlash {
      "Anti-backlash (spring-loaded split) flanged lead screw nut for TR\{fmt_mm(screw_diameter_mm)}x\{fmt_mm(lead_mm)}"
    } else {
      "Flanged lead screw nut for TR\{fmt_mm(screw_diameter_mm)}x\{fmt_mm(lead_mm)}"
    },
    supplier="MISUMI / generic",
    supplier_url="https://www.misumi-ec.com/",
    material="brass",
    process="purchased",
    unit_cost_usd=4.5,
  )
  let coupler_part = @cad.PartMeta::new(
    coupler_pn,
    description="Flexible shaft coupler, 5 mm bore (motor) to \{fmt_mm(screw_diameter_mm)} mm bore (screw)",
    supplier="MISUMI / generic",
    supplier_url="https://www.misumi-ec.com/",
    material="aluminum 6061",
    process="purchased",
    unit_cost_usd=6.0,
  )
  let bearing_part = @cad.PartMeta::new(
    bearing,
    description="Deep-groove ball bearing \{bearing} (bore \{fmt_mm(bsize.bore_mm)} mm)",
    supplier="vxb.com / generic",
    supplier_url="https://www.vxb.com/",
    material="chrome steel",
    process="purchased",
    unit_cost_usd=1.2,
  )
  let support_part = @cad.PartMeta::new(
    name + "-SUPPORT",
    description="Lead screw end support block",
    supplier="in-house",
    material="PETG",
    process="FDM print",
    unit_cost_usd=1.0,
    notes="print two; press bearing in from the outside face",
  )

  let screw = match
    @step_mechanisms.lead_screw(screw_diameter_mm, screw_length_mm, lead_mm~) {
    Ok(step) =>
      @cad.Component::from_step_component(
        name + "_screw",
        step,
        density=@urdf.Density::steel_mild(),
        include_connectors=false,
      )
    Err(e) => return Err(e.message())
  }
  let screw = screw.add_mate_mm_deg("origin").with_part(screw_part)

  let nut = match
    @step_mechanisms.lead_screw_nut(
      nut_outer_diameter_mm,
      nut_length_mm,
      nut_outer_diameter_mm + 6.0,
      5.0,
      screw_diameter_mm,
      lead_mm,
    ) {
    Ok(step) =>
      @cad.Component::from_step_component(
        name + "_nut",
        step,
        density=@urdf.Density::brass(),
        include_connectors=false,
      )
    Err(e) => return Err(e.message())
  }
  let nut = nut
    .add_mate_mm_deg("origin", z=screw_length_mm / 2.0)
    .with_part(nut_part)

  let coupler = @cad.Component::new(
      name + "_coupler",
      description="Flexible jaw/helical coupler between motor shaft and screw",
    )
    .add_body(
      @cad.BodyPart::cylinder_mm(
        name + "_coupler_body",
        19.0,
        25.0,
        z_mm=-12.5,
        density=@urdf.Density::aluminum_6061(),
        color=@step_cad.Rgb::grey(),
      ).with_part(coupler_part),
    )
    .add_mate_mm_deg("origin", z=0.0)
    .with_part(coupler_part)

  // Printed end supports: one at each end of the screw, each holding one bearing.
  let support_block = fn(suffix : String, at_z : Double) -> @cad.Component {
    @cad.Component::new(
      name + suffix,
      description="Lead screw end support block",
    )
    .add_body(
      @cad.BodyPart::box_mm(
        name + suffix + "_block",
        30.0,
        30.0,
        10.0,
        z_mm=at_z,
        density=@urdf.Density::petg(),
        color=@step_cad.Rgb::black(),
      ).with_part(support_part),
    )
    .add_mate_mm_deg("origin", z=at_z)
    .with_part(support_part)
  }
  let support_bottom = support_block("_support_a", 0.0)
  let support_top = support_block("_support_b", screw_length_mm)

  let bearing_at = fn(
    suffix : String,
    at_z : Double,
  ) -> Result[@cad.Component, String] {
    match @step_motion.deep_groove_bearing(bsize) {
      Ok(step) => {
        let comp = @cad.Component::from_step_component(
            name + suffix,
            step,
            density=@urdf.Density::steel_mild(),
          )
          .add_mate_mm_deg("origin", z=at_z)
          .with_part(bearing_part)
        Ok(comp)
      }
      Err(e) => Err(e.message())
    }
  }
  let bearing_a = match bearing_at("_bearing_a", 0.0) {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  let bearing_b = match bearing_at("_bearing_b", screw_length_mm) {
    Ok(c) => c
    Err(e) => return Err(e)
  }

  let lead_m = lead_mm / 1000.0
  let mimic = @urdf.JointMimic::new(
    name + "_screw_joint",
    multiplier=lead_m / (2.0 * @math.PI),
  )
  let stage = @cad.Component::new(
      name,
      description="Trapezoidal lead screw stage, TR\{fmt_mm(screw_diameter_mm)}x\{fmt_mm(lead_mm)}",
    )
    .add_mate_mm_deg("origin", z=0.0)
    .add_mate_mm_deg("carriage_mount", z=screw_length_mm / 2.0)
    .add_mate_mm_deg("motor_mount", z=0.0)
    .attach(
      name + "_screw_mount",
      parent_mate="origin",
      screw,
      child_mate="origin",
      spec=@cad.JointSpec::continuous(
        limit=Some(@urdf.JointLimit::new(effort=2.0, velocity=120.0)),
      ),
    )
    .attach(
      name + "_coupler_merge",
      parent_mate="motor_mount",
      coupler,
      child_mate="origin",
      spec=@cad.JointSpec::merge_rigid(),
    )
    .attach(
      name + "_support_a_merge",
      parent_mate="origin",
      support_bottom,
      child_mate="origin",
      spec=@cad.JointSpec::merge_rigid(),
    )
    .attach(
      name + "_support_b_merge",
      parent_mate="origin",
      support_top,
      child_mate="origin",
      spec=@cad.JointSpec::merge_rigid(),
    )
    .attach(
      name + "_bearing_a_merge",
      parent_mate="origin",
      bearing_a,
      child_mate="origin",
      spec=@cad.JointSpec::merge_rigid(),
    )
    .attach(
      name + "_bearing_b_merge",
      parent_mate="origin",
      bearing_b,
      child_mate="origin",
      spec=@cad.JointSpec::merge_rigid(),
    )
    .attach(
      name + "_carriage_joint",
      parent_mate="carriage_mount",
      nut,
      child_mate="origin",
      spec=@cad.JointSpec::prismatic(
        @urdf.JointLimit::new(
          lower=Some(0.0),
          upper=Some(travel / 1000.0),
          effort=2000.0,
          velocity=0.05,
        ),
        mimic=Some(mimic),
      ),
    )
    .add_fastener(
      @cad.Fastener::new(
        "support_screws",
        @cad.FastenerKind::Screw,
        thread="M4",
        length_mm=12.0,
        engagement_mm=8.0,
        quantity=8,
        torque_nm=1.2,
        references=[name + "_support_a", name + "_support_b"],
        part=Some(
          @cad.PartMeta::new(
            "ISO4762-M4x12",
            description="Socket head cap screw M4 x 12",
            supplier="MISUMI / McMaster-Carr",
            supplier_url="https://www.mcmaster.com/",
            material="alloy steel, black oxide",
            process="purchased",
            unit_cost_usd=0.15,
          ),
        ),
      ),
    )
    .add_fastener(
      @cad.Fastener::new(
        "coupler_set_screws",
        @cad.FastenerKind::Screw,
        thread="M3",
        length_mm=5.0,
        engagement_mm=3.0,
        quantity=4,
        torque_nm=0.5,
        references=[name + "_coupler"],
        part=Some(
          @cad.PartMeta::new(
            "ISO4762-M3x5",
            description="Socket head set screw M3 x 5",
            supplier="MISUMI / McMaster-Carr",
            supplier_url="https://www.mcmaster.com/",
            material="alloy steel",
            process="purchased",
            unit_cost_usd=0.1,
          ),
        ),
      ),
    )
    .with_param("drive_type", "lead_screw")
    .with_param("lead_mm", lead_mm.to_string())
    .with_param("travel_mm", travel.to_string())
    .with_param(
      "efficiency_note", "0.25-0.5 for trapezoidal/ACME screws (lower with anti-backlash preload); 0.85-0.90 for ball screws",
    )
    .with_param("dof", "1 (screw rotation; carriage coupled via mimic)")
    .with_param("anti_backlash", if anti_backlash { "true" } else { "false" })
    .with_param("command_joint", name + "_screw_joint")
    .with_param("output_joint", name + "_carriage_joint")

  //
  Ok(stage)
}

///|
fn fmt_mm(value : Double) -> String {
  if value == value.floor() {
    value.to_int().to_string()
  } else {
    value.to_string()
  }
}
