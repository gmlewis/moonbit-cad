///|
test "all 6 gearbox topologies produce valid stages and telemetry" {
  let state = ActuatorState::new()
  let kinds : Array[@components.GearboxStageKind] = [
    @components.GearboxStageKind::Planetary,
    @components.GearboxStageKind::SteppedPlanetary,
    @components.GearboxStageKind::Wolfrom,
    @components.GearboxStageKind::Cycloidal,
    @components.GearboxStageKind::Harmonic,
    @components.GearboxStageKind::FlatHarmonic,
  ]
  for k in kinds {
    state.kind = k
    let spec = state.stage_spec()
    assert_true(spec.signed_reduction().abs() > 2.0)
    assert_true(spec.efficiency() > 0.5 && spec.efficiency() <= 1.0)
  }
}

///|
test "all 5 BLDC motor presets resolve cleanly" {
  let names = @components.bldc_preset_names()
  assert_true(names.length() >= 5)
  for name in names {
    assert_true(@components.bldc_preset(name) is Some(_))
  }
}

///|
test "fit_planets supports 2 through 6 planets" {
  for n in 2..<=6 {
    let (zs, zp) = fit_planets(12, 20, n)
    let valid = @wolfrom.wolfrom_possible_planets(zs, zp, zs + 2 * zp)
    assert_true(valid.contains(n))
  }
}

///|
test "all 6 gearbox topologies export valid ISO STEP files" {
  let state = ActuatorState::new()
  let kinds : Array[@components.GearboxStageKind] = [
    @components.GearboxStageKind::Planetary,
    @components.GearboxStageKind::SteppedPlanetary,
    @components.GearboxStageKind::Wolfrom,
    @components.GearboxStageKind::Cycloidal,
    @components.GearboxStageKind::Harmonic,
    @components.GearboxStageKind::FlatHarmonic,
  ]
  for k in kinds {
    state.kind = k
    let step_text = state.build_component().to_step_file()
    assert_true(step_text.contains("ISO-10303-21;"))
    assert_true(step_text.contains("ADVANCED_BREP_SHAPE_REPRESENTATION"))
  }
}
