///|
/// 04-knee-joint — reusable 2-stage (28.44:1) A12 knee actuator library for
/// Galileo X.
///
/// Preserves the high-torque two-stage 4-elbow print-in-place planetary gearbox
/// (m = 2.0, 12/20/52 -> 5.33:1 per stage, 28.44:1 total) with an A12 8318
/// 100KV motor, twin spaced output bearings, a proper 66 mm bolted output
/// flange (6x M4 load holes on 52 mm BCD, 4x M4x10 drive bolts on 28 mm BCD), and
/// a protective `MG-MOTEUS-SHROUD` rear cover.

///|
/// Default knee-joint actuator configuration for `04-knee-joint`.
pub fn default_config() -> @common.GearboxConfig {
  @common.GearboxConfig::new(
    prog="04-knee-joint",
    description="High-torque 2-stage (28.44:1) A12 planetary knee-joint actuator with twin output bearings and moteus C1 shroud.",
    gearbox_name="knee_gearbox",
    links_path="examples/04-knee-joint/supplier-links.txt",
    num_stages=2,
    motor_source="a12",
    no_tire=true,
    proper_output_flange=true,
    output_free_length_mm=0.0,
    dual_output_bearing=true,
    tire_mount_flush=false,
    moteus_shroud=true,
  )
}

///|
/// Builds the assembled `04-knee-joint` component for use in full-robot
/// assemblies.
pub async fn build_knee_joint(
  config~ : @common.GearboxConfig = default_config(),
  detail~ : @step_common.DetailLevel = @step_common.DetailLevel::Simplified,
) -> (@cad.Component, Array[@components.MotorizedStageSpec], String, String) {
  @common.build_gearbox_component(config, detail~)
}

///|
/// Runs the `04-knee-joint` CLI.
pub async fn run_cli() -> Unit {
  @common.run_gearbox_cli(default_config())
}
