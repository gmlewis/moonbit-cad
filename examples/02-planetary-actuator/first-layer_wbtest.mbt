///|
test "02-planetary-actuator no 3D-printed part has sharp Z=0 first-layer corners" {
  let act = @components.planetary_bldc_actuator(
    name="bldc_actuator",
    preset="a12_8318_100kv",
    stages=1,
    module_mm=1.5,
    sun_teeth=12,
    planet_teeth=12,
    planet_count=4,
    gear_length_mm=14.0,
    gear_type="spur",
    num_elbows=4,
    motor_source="brushless",
    output_encoder=false,
    output_sensor="none",
    output_shaft_extension_mm=12.0,
    high_torque_output=true,
  )
  let violations = @common.check_component_first_layers(act)
  let cartridge = @components.planetary_actuator_cartridge(
    preset="a12_8318_100kv",
    module_mm=1.5,
    sun_teeth=12,
    planet_teeth=12,
    planet_count=4,
    gear_length_mm=14.0,
    num_elbows=1,
  )
  let cart_design = @cad.orient_print_design(cartridge.to_design())
  for v in @common.find_z0_sharp_corners("PGB-CARTRIDGE", cart_design) {
    violations.push(v)
  }
  if violations.length() > 0 {
    fail("Sharp Z=0 first-layer corners:\n  " + violations.join("\n  "))
  }
}
