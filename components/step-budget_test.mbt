///|
/// STEP size budgets (AGENTS.md, "STEP size budget"). The recorded sizes are
/// the default-detail STEP bytes on 2026-12-16; the test fails on a >110%
/// regression. `--assembly-detail simplified|detailed|fully-modeled` is the
/// documented escape hatch when an assembly is deliberately exported larger.
const PLANETARY_DEFAULT_RECORDED_BYTES : Int32 = 37_323_839

///|
const PLANETARY_DEFAULT_BUDGET_BYTES : Int32 = 41_056_223

///|
const PLANETARY_EXAMPLE02_RECORDED_BYTES : Int32 = 33_129_185

///|
const PLANETARY_EXAMPLE02_BUDGET_BYTES : Int32 = 36_442_104

///|
test "step size budget: default planetary actuator stays within 110%" {
  let bytes = @components.planetary_bldc_actuator().to_step_file().length()
  if bytes > PLANETARY_DEFAULT_BUDGET_BYTES {
    fail(
      "default-detail STEP for planetary_bldc_actuator() is \{bytes} bytes; " +
      "the budget is \{PLANETARY_DEFAULT_BUDGET_BYTES} bytes (110% of the recorded " +
      "\{PLANETARY_DEFAULT_RECORDED_BYTES}). See AGENTS.md 'STEP size budget'; " +
      "use --assembly-detail simplified|detailed|fully-modeled to cap large exports.",
    )
  }
}

///|
test "step size budget: example 02 actuator reference stays within 110%" {
  let comp = @components.planetary_bldc_actuator(
    preset="a12_8318_100kv",
    stages=1,
    module_mm=1.5,
    sun_teeth=12,
    planet_teeth=18,
    planet_count=4,
    gear_length_mm=10.0,
    gear_type="herringbone",
    num_elbows=4,
    motor_source="brushless",
    output_encoder=false,
    output_sensor="none",
    output_shaft_extension_mm=12.0,
    high_torque_output=true,
  )
  let bytes = comp.to_step_file().length()
  if bytes > PLANETARY_EXAMPLE02_BUDGET_BYTES {
    fail(
      "default-detail STEP for the example-02 actuator reference is \{bytes} bytes; " +
      "the budget is \{PLANETARY_EXAMPLE02_BUDGET_BYTES} bytes (110% of the recorded " +
      "\{PLANETARY_EXAMPLE02_RECORDED_BYTES}). See AGENTS.md 'STEP size budget'; " +
      "use --assembly-detail simplified|detailed|fully-modeled to cap large exports.",
    )
  }
}
