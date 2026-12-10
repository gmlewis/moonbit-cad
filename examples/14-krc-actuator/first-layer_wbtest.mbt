///|
test "14-krc-actuator no 3D-printed part has sharp Z=0 first-layer corners" {
  let bottom_part = @cad.PartMeta::new(
    "KRC-OUTPUT-BOTTOM",
    description="FDM output carrier disc",
    material="carbon fiber nylon",
    process="3D print",
    print_bed_orient=@cad.PrintBedOrient::KeepAsIs,
  )
  let top_part = @cad.PartMeta::new(
    "KRC-OUTPUT-TOP",
    description="FDM output hub",
    material="carbon fiber nylon",
    process="3D print",
    print_bed_orient=@cad.PrintBedOrient::RotateDeg(180.0, 0.0, 0.0),
  )
  let output_color = @step_cad.Rgb::new(0.10, 0.72, 0.85)
  let comp = @cad.Component::new("krc_output")
    .add_body(
      printed_output_body(
        "output_body_bottom",
        output_bottom_profile(),
        [],
        11898.8,
        66.0,
        76.0,
        10.5,
        27.0,
        @urdf.Density::carbon_fiber(),
        output_color,
        bottom_part,
      ),
    )
    .add_body(
      printed_output_body(
        "output_body_top",
        output_top_profile(),
        [],
        23371.6,
        88.0,
        108.0,
        10.5,
        27.0,
        @urdf.Density::carbon_fiber(),
        output_color,
        top_part,
      ),
    )
  let violations = @common.check_component_first_layers(comp)
  if violations.length() > 0 {
    fail("Sharp Z=0 first-layer corners:\n  " + violations.join("\n  "))
  }
}
