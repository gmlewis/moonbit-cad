///|
// Characterization tests for the motorized gearbox: they pin down the
// current structure (parts, bodies, joints, BOM) so the A12 primitive
// extraction can be verified as a pure refactor. They intentionally avoid
// floating-point geometry internals; they pin names, counts and quantities.

///|
fn char_stage() -> @components.MotorizedStageSpec {
  @components.MotorizedStageSpec::new(
    module_mm=2.0,
    sun_teeth=12,
    planet_teeth=20,
    planet_count=4,
    gear_length_mm=10.0,
  )
}

///|
fn joint_names(comp : @cad.Component) -> Array[String] {
  let names : Array[String] = []
  fn walk(c : @cad.Component) -> Unit {
    for att in c.attachments {
      names.push(att.joint_name)
      walk(att.child)
    }
  }
  walk(comp)

  //
  names
}

///|
test "motorized gearbox structure snapshot (1-stage low-KV BLDC)" {
  let comp = @components.motorized_gearbox(name="char_gb", stages=[char_stage()])
  inspect(
    comp.link_parts_csv(),
    content=(
      #|"link","part_numbers","body_count","fabricated"
      #|"char_gb_casing","",0,"false"
      #|"char_gb_stage1_casing_module","MG-CASING-1",4,"true"
      #|"char_gb_stage1_sun","MG-SUN-1; SET-M3x6.0",3,"true"
      #|"char_gb_stage1_carrier","MG-CARRIER-1",1,"true"
      #|"char_gb_stage1_carrier_shaft_component","SHAFT-12.7x60.9",1,"false"
      #|"char_gb_stage1_carrier_pins_component","DOWEL-12.7x18.5",4,"false"
      #|"char_gb_stage1_planet_0","MG-PLANET-1",1,"true"
      #|"char_gb_stage1_planet_0_bearing","BEARING-FR8-2RS",11,"false"
      #|"char_gb_stage1_planet_1","MG-PLANET-1",1,"true"
      #|"char_gb_stage1_planet_1_bearing","BEARING-FR8-2RS",11,"false"
      #|"char_gb_stage1_planet_2","MG-PLANET-1",1,"true"
      #|"char_gb_stage1_planet_2_bearing","BEARING-FR8-2RS",11,"false"
      #|"char_gb_stage1_planet_3","MG-PLANET-1",1,"true"
      #|"char_gb_stage1_planet_3_bearing","BEARING-FR8-2RS",11,"false"
      #|"char_gb_output_hub","MG-OUTPUT-HUB",1,"true"
      #|"char_gb_output_hub_collar","COLLAR-12.7-25.4",1,"false"
      #|"char_gb_motor_cap_component","MG-MOTOR-CAP",1,"true"
      #|"char_gb_motor_stator","BLDC-5010_360kv",4,"false"
      #|"char_gb_motor_rotor","BLDC-ROTOR-5010_360kv",1,"false"
      #|"char_gb_motor_rotor_sensor_magnet","MAG-8x2-DIA",1,"false"
      #|"char_gb_output_cap_component","MG-OUTPUT-CAP",1,"true"
      #|"char_gb_output_bearing","BEARING-FR8-2RS",11,"false"
      #|"char_gb_stage1_top_insert_0","INSERT-3",1,"false"
      #|"char_gb_stage1_top_insert_1","INSERT-3",1,"false"
      #|"char_gb_stage1_top_insert_2","INSERT-3",1,"false"
      #|"char_gb_stage1_top_insert_3","INSERT-3",1,"false"
      #|"char_gb_stage1_top_insert_4","INSERT-3",1,"false"
      #|"char_gb_stage1_top_insert_5","INSERT-3",1,"false"
      #|"char_gb_stage1_bottom_insert_0","INSERT-3",1,"false"
      #|"char_gb_stage1_bottom_insert_1","INSERT-3",1,"false"
      #|"char_gb_stage1_bottom_insert_2","INSERT-3",1,"false"
      #|"char_gb_stage1_bottom_insert_3","INSERT-3",1,"false"
      #|"char_gb_stage1_bottom_insert_4","INSERT-3",1,"false"
      #|"char_gb_stage1_bottom_insert_5","INSERT-3",1,"false"
      #|"char_gb_motor_cap_screw_0","ISO4762-M3x12",1,"false"
      #|"char_gb_motor_cap_screw_1","ISO4762-M3x12",1,"false"
      #|"char_gb_motor_cap_screw_2","ISO4762-M3x12",1,"false"
      #|"char_gb_motor_cap_screw_3","ISO4762-M3x12",1,"false"
      #|"char_gb_motor_cap_screw_4","ISO4762-M3x12",1,"false"
      #|"char_gb_motor_cap_screw_5","ISO4762-M3x12",1,"false"
      #|"char_gb_output_cap_screw_0","ISO4762-M3x16",1,"false"
      #|"char_gb_output_cap_screw_1","ISO4762-M3x16",1,"false"
      #|"char_gb_output_cap_screw_2","ISO4762-M3x16",1,"false"
      #|"char_gb_output_cap_screw_3","ISO4762-M3x16",1,"false"
      #|"char_gb_output_cap_screw_4","ISO4762-M3x16",1,"false"
      #|"char_gb_output_cap_screw_5","ISO4762-M3x16",1,"false"
      #|
    ),
  )
  inspect(
    comp.to_bom_csv(),
    content=(
      #|"part_number","description","quantity","supplier","supplier_url","material","process","finish","unit_cost_usd","total_cost_usd","notes"
      #|"ISO4762-M3x10.0","ISO 4762 socket head cap screw M3 x 10.0 mm",4,"generic","","steel","purchased","","0.35","1.4",""
      #|"MG-CASING-1","Printed stage 1 casing module with integrated internal ring gear, carrier bore, and joint flanges",1,"in-house","","carbon fiber nylon","3D print","","16","16",""
      #|"MG-SUN-1","Printed planetary sun gear with integral input hub; drill/tap the radial set-screw hole",1,"in-house","","carbon fiber nylon","3D print","","4","4",""
      #|"SET-M3x6.0","M3 x 6.0 socket set screw",1,"generic","","steel","purchased","","0.15","0.15",""
      #|"MG-CARRIER-1","Printed planetary carrier plate with full-thickness shaft bore; press the steel dowel pins and bond/press-fit the steel output shaft",1,"in-house","","carbon fiber nylon","3D print","","8","8",""
      #|"SHAFT-12.7x60.9","Steel carrier output shaft 12.7 x 60.9 mm",1,"generic","","steel","purchased","","2.5","2.5",""
      #|"DOWEL-12.7x18.5","Hardened dowel pin 12.7 x 18.5 mm",4,"generic","","steel","purchased","","0.8","3.2",""
      #|"MG-PLANET-1","Printed planetary planet gear; press the flanged bearing into the counterbore from the top face until it seats flush",4,"in-house","","carbon fiber nylon","3D print","","3","12",""
      #|"BEARING-FR8-2RS","Flanged sealed ball bearing FR8-2RS (12.7 x 28.575 x 7.9375 mm, flange 31.75 mm); friction-press into the gear from above, flange flush with the top face",5,"generic","https://www.mcmaster.com/ball-bearings/","steel","purchased","","3.5","17.5",""
      #|"MG-OUTPUT-HUB","Printed output flange hub with a 40 mm bolt circle for wheels, knees, hips, and other driven links, plus an optional three-hole tire-mount interface with heat-set inserts; retained by the shaft collar",1,"in-house","","carbon fiber nylon","3D print","","8","8",""
      #|"COLLAR-12.7-25.4","Shaft collar 12.7 x 25.4 mm",1,"generic","https://www.mcmaster.com/shaft-collars/","aluminum","purchased","","1.5","1.5",""
      #|"MG-MOTOR-CAP","Printed motor end cap with motor bolt pattern, motor-bearing clearance bore, casing screws, and frame mounting holes",1,"in-house","","carbon fiber nylon","3D print","","12","12",""
      #|"BLDC-5010_360kv","Low-KV brushless outrunner 5010_360kv (360 KV)",1,"generic","https://www.hobbyking.com/","mixed","purchased","","16","16",""
      #|"MAG-8x2-DIA","Diametrically magnetized NdFeB disc, 8 x 2 mm; bonds to the rotor shaft end behind the rear endbell",1,"generic","https://mjbots.com/products/diametric-disc-magnet","NdFeB","purchased","","2","2",""
      #|"MG-OUTPUT-CAP","Printed output end cap with the output bearing seat, casing screws, and frame mounting holes",1,"in-house","","carbon fiber nylon","3D print","","12","12",""
      #|"INSERT-3","Heat-set insert 3 mm",12,"generic","","brass","purchased","","0.08","0.96",""
      #|"ISO4762-M3x12","ISO 4762 socket head cap screw M3 x 12 mm",6,"generic","https://www.mcmaster.com/screws/socket-head-cap-screws/","steel","purchased","","0.35","2.1",""
      #|"ISO4762-M3x16","ISO 4762 socket head cap screw M3 x 16 mm",6,"generic","https://www.mcmaster.com/screws/socket-head-cap-screws/","steel","purchased","","0.35","2.1",""
      #|
    ),
  )
  inspect(
    joint_names(comp).join(","),
    content=(
      #|char_gb_stage1_casing_module_merge,char_gb_stage1_sun_joint,char_gb_stage1_carrier_joint,char_gb_stage1_carrier_shaft_merge,char_gb_stage1_carrier_pins_merge,char_gb_stage1_planet_0_joint,char_gb_stage1_planet_0_bearing_merge,char_gb_stage1_planet_1_joint,char_gb_stage1_planet_1_bearing_merge,char_gb_stage1_planet_2_joint,char_gb_stage1_planet_2_bearing_merge,char_gb_stage1_planet_3_joint,char_gb_stage1_planet_3_bearing_merge,char_gb_output_hub_joint,char_gb_output_hub_collar_joint,char_gb_motor_cap_merge,char_gb_motor_mount_joint,char_gb_motor_rotor_joint,rotor_magnet_merge,char_gb_output_cap_merge,char_gb_output_bearing_merge,char_gb_stage1_top_insert_merge_0,char_gb_stage1_top_insert_merge_1,char_gb_stage1_top_insert_merge_2,char_gb_stage1_top_insert_merge_3,char_gb_stage1_top_insert_merge_4,char_gb_stage1_top_insert_merge_5,char_gb_stage1_bottom_insert_merge_0,char_gb_stage1_bottom_insert_merge_1,char_gb_stage1_bottom_insert_merge_2,char_gb_stage1_bottom_insert_merge_3,char_gb_stage1_bottom_insert_merge_4,char_gb_stage1_bottom_insert_merge_5,char_gb_motor_cap_screw_merge_0,char_gb_motor_cap_screw_merge_1,char_gb_motor_cap_screw_merge_2,char_gb_motor_cap_screw_merge_3,char_gb_motor_cap_screw_merge_4,char_gb_motor_cap_screw_merge_5,char_gb_output_cap_screw_merge_0,char_gb_output_cap_screw_merge_1,char_gb_output_cap_screw_merge_2,char_gb_output_cap_screw_merge_3,char_gb_output_cap_screw_merge_4,char_gb_output_cap_screw_merge_5
    ),
  )
  assert_eq(comp.assembly_checks(), [])
}

///|
test "motorized gearbox structure snapshot (1-stage A12)" {
  let comp = @components.motorized_gearbox(
    name="char_a12",
    stages=[char_stage()],
    motor_source="a12",
  )
  inspect(
    comp.link_parts_csv(),
    content=(
      #|"link","part_numbers","body_count","fabricated"
      #|"char_a12_casing","",0,"false"
      #|"char_a12_stage1_casing_module","MG-CASING-1",2,"true"
      #|"char_a12_stage1_carrier","MG-CARRIER-1",1,"true"
      #|"char_a12_stage1_carrier_shaft_component","SHAFT-12.7x60.9",1,"false"
      #|"char_a12_stage1_carrier_pins_component","DOWEL-12.7x18.5",4,"false"
      #|"char_a12_stage1_planet_0","MG-PLANET-1",1,"true"
      #|"char_a12_stage1_planet_0_bearing","BEARING-FR8-2RS",11,"false"
      #|"char_a12_stage1_planet_1","MG-PLANET-1",1,"true"
      #|"char_a12_stage1_planet_1_bearing","BEARING-FR8-2RS",11,"false"
      #|"char_a12_stage1_planet_2","MG-PLANET-1",1,"true"
      #|"char_a12_stage1_planet_2_bearing","BEARING-FR8-2RS",11,"false"
      #|"char_a12_stage1_planet_3","MG-PLANET-1",1,"true"
      #|"char_a12_stage1_planet_3_bearing","BEARING-FR8-2RS",11,"false"
      #|"char_a12_output_hub","MG-OUTPUT-HUB",1,"true"
      #|"char_a12_output_hub_collar","COLLAR-12.7-25.4",1,"false"
      #|"char_a12_motor_housing","MG-MOTOR-HOUSING",1,"true"
      #|"char_a12_motor_housing_top_insert_0","INSERT-3",1,"false"
      #|"char_a12_motor_housing_top_insert_1","INSERT-3",1,"false"
      #|"char_a12_motor_housing_top_insert_2","INSERT-3",1,"false"
      #|"char_a12_motor_housing_top_insert_3","INSERT-3",1,"false"
      #|"char_a12_motor_housing_top_insert_4","INSERT-3",1,"false"
      #|"char_a12_motor_housing_top_insert_5","INSERT-3",1,"false"
      #|"char_a12_motor_stator_screw_0","ISO10642-M4x8",1,"false"
      #|"char_a12_motor_stator_screw_1","ISO10642-M4x8",1,"false"
      #|"char_a12_motor_stator_screw_2","ISO10642-M4x8",1,"false"
      #|"char_a12_motor_stator_screw_3","ISO10642-M4x8",1,"false"
      #|"char_a12_motor_housing_moteus_insert_0","INSERT-3",1,"false"
      #|"char_a12_motor_housing_moteus_insert_1","INSERT-3",1,"false"
      #|"char_a12_motor_housing_moteus_insert_2","INSERT-3",1,"false"
      #|"char_a12_motor_housing_moteus_insert_3","INSERT-3",1,"false"
      #|"char_a12_moteus_screw_0","ISO4762-M3x6",1,"false"
      #|"char_a12_moteus_screw_1","ISO4762-M3x6",1,"false"
      #|"char_a12_moteus_screw_2","ISO4762-M3x6",1,"false"
      #|"char_a12_moteus_screw_3","ISO4762-M3x6",1,"false"
      #|"char_a12_motor_stator","BLDC-A12-8318",41,"false"
      #|"char_a12_motor_rotor","",51,"false"
      #|"char_a12_rotor_magnet","MAG-8x2-DIA",1,"false"
      #|"char_a12_rotor_adapter","MG-ROTOR-ADAPTER",1,"true"
      #|"char_a12_rotor_adapter_screw_0","ISO4762-M4x8",1,"false"
      #|"char_a12_rotor_adapter_screw_1","ISO4762-M4x8",1,"false"
      #|"char_a12_rotor_adapter_screw_2","ISO4762-M4x8",1,"false"
      #|"char_a12_rotor_adapter_screw_3","ISO4762-M4x8",1,"false"
      #|"char_a12_rotor_adapter_pin_0","DOWEL-3.0x12.0",1,"false"
      #|"char_a12_rotor_adapter_pin_1","DOWEL-3.0x12.0",1,"false"
      #|"char_a12_rotor_adapter_sun_insert","INSERT-4",1,"false"
      #|"char_a12_stage1_sun","MG-SUN-1",1,"true"
      #|"char_a12_stage1_sun_bolt","ISO4762-M4x12",1,"false"
      #|"char_a12_output_cap_component","MG-OUTPUT-CAP",1,"true"
      #|"char_a12_output_bearing","BEARING-FR8-2RS",11,"false"
      #|"char_a12_stage1_top_insert_0","INSERT-3",1,"false"
      #|"char_a12_stage1_top_insert_1","INSERT-3",1,"false"
      #|"char_a12_stage1_top_insert_2","INSERT-3",1,"false"
      #|"char_a12_stage1_top_insert_3","INSERT-3",1,"false"
      #|"char_a12_stage1_top_insert_4","INSERT-3",1,"false"
      #|"char_a12_stage1_top_insert_5","INSERT-3",1,"false"
      #|"char_a12_motor_cap_screw_0","ISO4762-M3x10",1,"false"
      #|"char_a12_motor_cap_screw_1","ISO4762-M3x10",1,"false"
      #|"char_a12_motor_cap_screw_2","ISO4762-M3x10",1,"false"
      #|"char_a12_motor_cap_screw_3","ISO4762-M3x10",1,"false"
      #|"char_a12_motor_cap_screw_4","ISO4762-M3x10",1,"false"
      #|"char_a12_motor_cap_screw_5","ISO4762-M3x10",1,"false"
      #|"char_a12_output_cap_screw_0","ISO4762-M3x16",1,"false"
      #|"char_a12_output_cap_screw_1","ISO4762-M3x16",1,"false"
      #|"char_a12_output_cap_screw_2","ISO4762-M3x16",1,"false"
      #|"char_a12_output_cap_screw_3","ISO4762-M3x16",1,"false"
      #|"char_a12_output_cap_screw_4","ISO4762-M3x16",1,"false"
      #|"char_a12_output_cap_screw_5","ISO4762-M3x16",1,"false"
      #|
    ),
  )
  inspect(
    comp.to_bom_csv(),
    content=(
      #|"part_number","description","quantity","supplier","supplier_url","material","process","finish","unit_cost_usd","total_cost_usd","notes"
      #|"MG-CASING-1","Printed stage 1 casing module with integrated internal ring gear, carrier bore, and joint flanges",1,"in-house","","carbon fiber nylon","3D print","","16","16",""
      #|"MG-CARRIER-1","Printed planetary carrier plate with full-thickness shaft bore; press the steel dowel pins and bond/press-fit the steel output shaft",1,"in-house","","carbon fiber nylon","3D print","","8","8",""
      #|"SHAFT-12.7x60.9","Steel carrier output shaft 12.7 x 60.9 mm",1,"generic","","steel","purchased","","2.5","2.5",""
      #|"DOWEL-12.7x18.5","Hardened dowel pin 12.7 x 18.5 mm",4,"generic","","steel","purchased","","0.8","3.2",""
      #|"MG-PLANET-1","Printed planetary planet gear; press the flanged bearing into the counterbore from the top face until it seats flush",4,"in-house","","carbon fiber nylon","3D print","","3","12",""
      #|"BEARING-FR8-2RS","Flanged sealed ball bearing FR8-2RS (12.7 x 28.575 x 7.9375 mm, flange 31.75 mm); friction-press into the gear from above, flange flush with the top face",5,"generic","https://www.mcmaster.com/ball-bearings/","steel","purchased","","3.5","17.5",""
      #|"MG-OUTPUT-HUB","Printed output flange hub with a 40 mm bolt circle for wheels, knees, hips, and other driven links, plus an optional three-hole tire-mount interface with heat-set inserts; retained by the shaft collar",1,"in-house","","carbon fiber nylon","3D print","","8","8",""
      #|"COLLAR-12.7-25.4","Shaft collar 12.7 x 25.4 mm",1,"generic","https://www.mcmaster.com/shaft-collars/","aluminum","purchased","","1.5","1.5",""
      #|"MG-MOTOR-HOUSING","Printed ventilated A12 stator housing (126.8 mm barrel, 6 cooling windows, 15 mm sensor bore, strong M4 CSK stator mount, and centered M3 moteus C1 standoffs)",1,"in-house","","carbon fiber nylon","3D print","","28","28",""
      #|"INSERT-3","Heat-set insert 3 mm",16,"generic","","brass","purchased","","0.08","1.28",""
      #|"ISO10642-M4x8","ISO 10642 countersunk socket head cap screw M4 x 8 mm",4,"generic","https://www.mcmaster.com/screws/flat-head-socket-cap-screws/","steel","purchased","","0.35","1.4",""
      #|"ISO4762-M3x6","ISO 4762 socket head cap screw M3 x 6 mm",4,"generic","https://www.mcmaster.com/screws/socket-head-cap-screws/","steel","purchased","","0.35","1.4",""
      #|"BLDC-A12-8318","A12 8318 100KV brushless outrunner motor (91 mm OD, 12 mm shaft, 32 mm M4 / 30 mm M3 mount, 23 mm M4 prop adapter)",1,"FreeRcHobby","https://www.freerchobby.cc/","mixed","purchased","","159","159",""
      #|"MAG-8x2-DIA","Diametrically magnetized NdFeB encoder magnet 8 x 2 mm",1,"generic","","NdFeB N42","purchased","","1.2","1.2",""
      #|"MG-ROTOR-ADAPTER","Printed rotor-to-sun drive adapter (12.5 mm pilot, 23 mm 4xM4 flange, 15 mm boss with 2x3 mm steel drive pins and central M4 insert)",1,"in-house","","carbon fiber nylon","3D print","","6","6",""
      #|"ISO4762-M4x8","ISO 4762 socket head cap screw M4 x 8 mm",4,"generic","https://www.mcmaster.com/screws/socket-head-cap-screws/","steel","purchased","","0.35","1.4",""
      #|"DOWEL-3.0x12.0","Hardened steel dowel pin 3.0 x 12.0 mm (rotor-to-sun torque drive)",2,"generic","","steel","purchased","","0.35","0.7",""
      #|"INSERT-4","Heat-set insert 4 mm",1,"generic","","brass","purchased","","0.08","0.08",""
      #|"MG-SUN-1","Printed planetary sun gear with integral input hub; drill/tap the radial set-screw hole",1,"in-house","","carbon fiber nylon","3D print","","4","4",""
      #|"ISO4762-M4x12","ISO 4762 socket head cap screw M4 x 12 mm",1,"generic","https://www.mcmaster.com/screws/socket-head-cap-screws/","steel","purchased","","0.35","0.35",""
      #|"MG-OUTPUT-CAP","Printed output end cap with the output bearing seat, casing screws, and frame mounting holes",1,"in-house","","carbon fiber nylon","3D print","","12","12",""
      #|"ISO4762-M3x10","ISO 4762 socket head cap screw M3 x 10 mm",6,"generic","https://www.mcmaster.com/screws/socket-head-cap-screws/","steel","purchased","","0.35","2.1",""
      #|"ISO4762-M3x16","ISO 4762 socket head cap screw M3 x 16 mm",6,"generic","https://www.mcmaster.com/screws/socket-head-cap-screws/","steel","purchased","","0.35","2.1",""
      #|
    ),
  )
  inspect(
    joint_names(comp).join(","),
    content=(
      #|char_a12_stage1_casing_module_merge,char_a12_stage1_carrier_joint,char_a12_stage1_carrier_shaft_merge,char_a12_stage1_carrier_pins_merge,char_a12_stage1_planet_0_joint,char_a12_stage1_planet_0_bearing_merge,char_a12_stage1_planet_1_joint,char_a12_stage1_planet_1_bearing_merge,char_a12_stage1_planet_2_joint,char_a12_stage1_planet_2_bearing_merge,char_a12_stage1_planet_3_joint,char_a12_stage1_planet_3_bearing_merge,char_a12_output_hub_joint,char_a12_output_hub_collar_joint,char_a12_motor_housing_merge,char_a12_motor_housing_top_insert_merge_0,char_a12_motor_housing_top_insert_merge_1,char_a12_motor_housing_top_insert_merge_2,char_a12_motor_housing_top_insert_merge_3,char_a12_motor_housing_top_insert_merge_4,char_a12_motor_housing_top_insert_merge_5,char_a12_motor_housing_stator_screw_merge_0,char_a12_motor_housing_stator_screw_merge_1,char_a12_motor_housing_stator_screw_merge_2,char_a12_motor_housing_stator_screw_merge_3,char_a12_motor_housing_moteus_insert_merge_0,char_a12_motor_housing_moteus_insert_merge_1,char_a12_motor_housing_moteus_insert_merge_2,char_a12_motor_housing_moteus_insert_merge_3,char_a12_motor_housing_moteus_screw_merge_0,char_a12_motor_housing_moteus_screw_merge_1,char_a12_motor_housing_moteus_screw_merge_2,char_a12_motor_housing_moteus_screw_merge_3,char_a12_motor_mount_joint,char_a12_motor_rotor_joint,char_a12_rotor_magnet_merge,char_a12_rotor_adapter_merge,char_a12_rotor_adapter_rotor_screw_merge_0,char_a12_rotor_adapter_rotor_screw_merge_1,char_a12_rotor_adapter_rotor_screw_merge_2,char_a12_rotor_adapter_rotor_screw_merge_3,char_a12_rotor_adapter_pin_merge_0,char_a12_rotor_adapter_pin_merge_1,char_a12_rotor_adapter_insert_merge,char_a12_stage1_sun_joint,char_a12_stage1_sun_bolt_merge,char_a12_output_cap_merge,char_a12_output_bearing_merge,char_a12_stage1_top_insert_merge_0,char_a12_stage1_top_insert_merge_1,char_a12_stage1_top_insert_merge_2,char_a12_stage1_top_insert_merge_3,char_a12_stage1_top_insert_merge_4,char_a12_stage1_top_insert_merge_5,char_a12_motor_cap_screw_merge_0,char_a12_motor_cap_screw_merge_1,char_a12_motor_cap_screw_merge_2,char_a12_motor_cap_screw_merge_3,char_a12_motor_cap_screw_merge_4,char_a12_motor_cap_screw_merge_5,char_a12_output_cap_screw_merge_0,char_a12_output_cap_screw_merge_1,char_a12_output_cap_screw_merge_2,char_a12_output_cap_screw_merge_3,char_a12_output_cap_screw_merge_4,char_a12_output_cap_screw_merge_5
    ),
  )
  assert_eq(comp.assembly_checks(), [])
}

///|
test "motorized gearbox structure snapshot (2-stage with output hub)" {
  let comp = @components.motorized_gearbox(name="char_gb2", stages=[
    char_stage(),
    char_stage(),
  ])
  inspect(
    comp.link_parts_csv(),
    content=(
      #|"link","part_numbers","body_count","fabricated"
      #|"char_gb2_casing","",0,"false"
      #|"char_gb2_stage1_casing_module","MG-CASING-1",4,"true"
      #|"char_gb2_stage1_sun","MG-SUN-1; SET-M3x6.0",3,"true"
      #|"char_gb2_stage1_carrier","MG-CARRIER-1",1,"true"
      #|"char_gb2_stage1_carrier_shaft_component","SHAFT-8.0x31.0",1,"false"
      #|"char_gb2_stage1_carrier_pins_component","DOWEL-12.7x18.5",4,"false"
      #|"char_gb2_stage1_planet_0","MG-PLANET-1",1,"true"
      #|"char_gb2_stage1_planet_0_bearing","BEARING-FR8-2RS",11,"false"
      #|"char_gb2_stage1_planet_1","MG-PLANET-1",1,"true"
      #|"char_gb2_stage1_planet_1_bearing","BEARING-FR8-2RS",11,"false"
      #|"char_gb2_stage1_planet_2","MG-PLANET-1",1,"true"
      #|"char_gb2_stage1_planet_2_bearing","BEARING-FR8-2RS",11,"false"
      #|"char_gb2_stage1_planet_3","MG-PLANET-1",1,"true"
      #|"char_gb2_stage1_planet_3_bearing","BEARING-FR8-2RS",11,"false"
      #|"char_gb2_stage2_casing_module","MG-CASING-2",4,"true"
      #|"char_gb2_stage2_sun","MG-SUN-2; SET-M3x6.0",3,"true"
      #|"char_gb2_stage2_carrier","MG-CARRIER-2",1,"true"
      #|"char_gb2_stage2_carrier_shaft_component","SHAFT-12.7x60.9",1,"false"
      #|"char_gb2_stage2_carrier_pins_component","DOWEL-12.7x18.5",4,"false"
      #|"char_gb2_stage2_planet_0","MG-PLANET-2",1,"true"
      #|"char_gb2_stage2_planet_0_bearing","BEARING-FR8-2RS",11,"false"
      #|"char_gb2_stage2_planet_1","MG-PLANET-2",1,"true"
      #|"char_gb2_stage2_planet_1_bearing","BEARING-FR8-2RS",11,"false"
      #|"char_gb2_stage2_planet_2","MG-PLANET-2",1,"true"
      #|"char_gb2_stage2_planet_2_bearing","BEARING-FR8-2RS",11,"false"
      #|"char_gb2_stage2_planet_3","MG-PLANET-2",1,"true"
      #|"char_gb2_stage2_planet_3_bearing","BEARING-FR8-2RS",11,"false"
      #|"char_gb2_output_hub","MG-OUTPUT-HUB",1,"true"
      #|"char_gb2_output_hub_collar","COLLAR-12.7-25.4",1,"false"
      #|"char_gb2_motor_cap_component","MG-MOTOR-CAP",1,"true"
      #|"char_gb2_motor_stator","BLDC-5010_360kv",4,"false"
      #|"char_gb2_motor_rotor","BLDC-ROTOR-5010_360kv",1,"false"
      #|"char_gb2_motor_rotor_sensor_magnet","MAG-8x2-DIA",1,"false"
      #|"char_gb2_output_cap_component","MG-OUTPUT-CAP",1,"true"
      #|"char_gb2_output_bearing","BEARING-FR8-2RS",11,"false"
      #|"char_gb2_stage1_top_insert_0","INSERT-3",1,"false"
      #|"char_gb2_stage1_top_insert_1","INSERT-3",1,"false"
      #|"char_gb2_stage1_top_insert_2","INSERT-3",1,"false"
      #|"char_gb2_stage1_top_insert_3","INSERT-3",1,"false"
      #|"char_gb2_stage1_top_insert_4","INSERT-3",1,"false"
      #|"char_gb2_stage1_top_insert_5","INSERT-3",1,"false"
      #|"char_gb2_stage2_top_insert_0","INSERT-3",1,"false"
      #|"char_gb2_stage2_top_insert_1","INSERT-3",1,"false"
      #|"char_gb2_stage2_top_insert_2","INSERT-3",1,"false"
      #|"char_gb2_stage2_top_insert_3","INSERT-3",1,"false"
      #|"char_gb2_stage2_top_insert_4","INSERT-3",1,"false"
      #|"char_gb2_stage2_top_insert_5","INSERT-3",1,"false"
      #|"char_gb2_stage1_bottom_insert_0","INSERT-3",1,"false"
      #|"char_gb2_stage1_bottom_insert_1","INSERT-3",1,"false"
      #|"char_gb2_stage1_bottom_insert_2","INSERT-3",1,"false"
      #|"char_gb2_stage1_bottom_insert_3","INSERT-3",1,"false"
      #|"char_gb2_stage1_bottom_insert_4","INSERT-3",1,"false"
      #|"char_gb2_stage1_bottom_insert_5","INSERT-3",1,"false"
      #|"char_gb2_motor_cap_screw_0","ISO4762-M3x12",1,"false"
      #|"char_gb2_motor_cap_screw_1","ISO4762-M3x12",1,"false"
      #|"char_gb2_motor_cap_screw_2","ISO4762-M3x12",1,"false"
      #|"char_gb2_motor_cap_screw_3","ISO4762-M3x12",1,"false"
      #|"char_gb2_motor_cap_screw_4","ISO4762-M3x12",1,"false"
      #|"char_gb2_motor_cap_screw_5","ISO4762-M3x12",1,"false"
      #|"char_gb2_stage2_joint_screw_0","ISO4762-M3x12",1,"false"
      #|"char_gb2_stage2_joint_screw_1","ISO4762-M3x12",1,"false"
      #|"char_gb2_stage2_joint_screw_2","ISO4762-M3x12",1,"false"
      #|"char_gb2_stage2_joint_screw_3","ISO4762-M3x12",1,"false"
      #|"char_gb2_stage2_joint_screw_4","ISO4762-M3x12",1,"false"
      #|"char_gb2_stage2_joint_screw_5","ISO4762-M3x12",1,"false"
      #|"char_gb2_output_cap_screw_0","ISO4762-M3x16",1,"false"
      #|"char_gb2_output_cap_screw_1","ISO4762-M3x16",1,"false"
      #|"char_gb2_output_cap_screw_2","ISO4762-M3x16",1,"false"
      #|"char_gb2_output_cap_screw_3","ISO4762-M3x16",1,"false"
      #|"char_gb2_output_cap_screw_4","ISO4762-M3x16",1,"false"
      #|"char_gb2_output_cap_screw_5","ISO4762-M3x16",1,"false"
      #|
    ),
  )
  inspect(
    joint_names(comp).join(","),
    content=(
      #|char_gb2_stage1_casing_module_merge,char_gb2_stage1_sun_joint,char_gb2_stage1_carrier_joint,char_gb2_stage1_carrier_shaft_merge,char_gb2_stage1_carrier_pins_merge,char_gb2_stage1_planet_0_joint,char_gb2_stage1_planet_0_bearing_merge,char_gb2_stage1_planet_1_joint,char_gb2_stage1_planet_1_bearing_merge,char_gb2_stage1_planet_2_joint,char_gb2_stage1_planet_2_bearing_merge,char_gb2_stage1_planet_3_joint,char_gb2_stage1_planet_3_bearing_merge,char_gb2_stage2_casing_module_merge,char_gb2_stage2_sun_joint,char_gb2_stage2_carrier_joint,char_gb2_stage2_carrier_shaft_merge,char_gb2_stage2_carrier_pins_merge,char_gb2_stage2_planet_0_joint,char_gb2_stage2_planet_0_bearing_merge,char_gb2_stage2_planet_1_joint,char_gb2_stage2_planet_1_bearing_merge,char_gb2_stage2_planet_2_joint,char_gb2_stage2_planet_2_bearing_merge,char_gb2_stage2_planet_3_joint,char_gb2_stage2_planet_3_bearing_merge,char_gb2_output_hub_joint,char_gb2_output_hub_collar_joint,char_gb2_motor_cap_merge,char_gb2_motor_mount_joint,char_gb2_motor_rotor_joint,rotor_magnet_merge,char_gb2_output_cap_merge,char_gb2_output_bearing_merge,char_gb2_stage1_top_insert_merge_0,char_gb2_stage1_top_insert_merge_1,char_gb2_stage1_top_insert_merge_2,char_gb2_stage1_top_insert_merge_3,char_gb2_stage1_top_insert_merge_4,char_gb2_stage1_top_insert_merge_5,char_gb2_stage2_top_insert_merge_0,char_gb2_stage2_top_insert_merge_1,char_gb2_stage2_top_insert_merge_2,char_gb2_stage2_top_insert_merge_3,char_gb2_stage2_top_insert_merge_4,char_gb2_stage2_top_insert_merge_5,char_gb2_stage1_bottom_insert_merge_0,char_gb2_stage1_bottom_insert_merge_1,char_gb2_stage1_bottom_insert_merge_2,char_gb2_stage1_bottom_insert_merge_3,char_gb2_stage1_bottom_insert_merge_4,char_gb2_stage1_bottom_insert_merge_5,char_gb2_motor_cap_screw_merge_0,char_gb2_motor_cap_screw_merge_1,char_gb2_motor_cap_screw_merge_2,char_gb2_motor_cap_screw_merge_3,char_gb2_motor_cap_screw_merge_4,char_gb2_motor_cap_screw_merge_5,char_gb2_stage2_joint_screw_merge_0,char_gb2_stage2_joint_screw_merge_1,char_gb2_stage2_joint_screw_merge_2,char_gb2_stage2_joint_screw_merge_3,char_gb2_stage2_joint_screw_merge_4,char_gb2_stage2_joint_screw_merge_5,char_gb2_output_cap_screw_merge_0,char_gb2_output_cap_screw_merge_1,char_gb2_output_cap_screw_merge_2,char_gb2_output_cap_screw_merge_3,char_gb2_output_cap_screw_merge_4,char_gb2_output_cap_screw_merge_5
    ),
  )
  assert_eq(comp.assembly_checks(), [])
}
