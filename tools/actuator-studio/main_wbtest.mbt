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
    let involute = state.supports_elbows()
    assert_eq(spec.num_elbows, if involute { 4 } else { 0 })
  }
}

///|
test "number of elbows reaches the stage spec and its generated source" {
  let state = ActuatorState::new()
  for
    k in [
      @components.GearboxStageKind::Planetary,
      @components.GearboxStageKind::SteppedPlanetary,
      @components.GearboxStageKind::Wolfrom,
    ] {
    state.kind = k
    state.num_elbows = 0
    assert_eq(state.stage_spec().num_elbows, 0)
    assert_true(state.stage_spec_src().contains("num_elbows=0"))
    state.num_elbows = 6
    assert_eq(state.stage_spec().num_elbows, 6)
    assert_true(state.stage_spec_src().contains("num_elbows=6"))
  }
}

///|
test "goal ratio search lists close, distinctly named recommendations" {
  let state = ActuatorState::new()
  for goal in ["1000", "1000:1", "10", "85"] {
    state.goal_text = goal
    state.refresh_recommendations()
    let wanted = @components.parse_goal_ratio(goal).unwrap()
    let names = state.recommendations.map(fn(r) { r.label() })
    assert_false(names.is_empty(), msg="no recommendations for \{goal}")
    // Every name appears once, and every match is within 10 percent.
    for name in names {
      let mut seen = 0
      for other in names {
        if other == name {
          seen = seen + 1
        }
      }
      assert_eq(seen, 1)
    }
    for r in state.recommendations {
      assert_true((r.ratio - wanted).abs() <= wanted * 0.1 + 1.0e-9)
    }
    // Closest first.
    let first = state.recommendations[0]
    for r in state.recommendations {
      assert_true(
        (first.ratio - wanted).abs() <= (r.ratio - wanted).abs() + 1.0e-6,
      )
    }
  }
  // At most five per actuator type.
  for r in state.recommendations {
    let same_kind = state.recommendations.filter(fn(o) {
      o.spec.kind == r.spec.kind
    })
    assert_true(same_kind.length() <= 5)
  }
  // Not a ratio: nothing to offer.
  state.goal_text = "soon"
  state.refresh_recommendations()
  assert_eq(state.recommendations.length(), 0)
}

///|
test "a recommendation loads every setting of its stage" {
  let state = ActuatorState::new()
  state.goal_text = "10"
  state.refresh_recommendations()
  for rec in state.recommendations {
    state.apply_recommendation(rec)
    assert_true(state.kind == rec.spec.kind)
    assert_eq(state.num_stages, rec.stages)
    // The settings now in the studio give the promised reduction.
    let loaded = state.current_ratio()
    assert_true(
      (loaded - rec.ratio).abs() < 1.0e-6,
      msg="\{rec.label()} loaded as \{loaded}",
    )
    // And the loaded stage is the recommended one.
    assert_eq(state.stage_spec().sun_teeth, rec.spec.sun_teeth)
    assert_eq(state.stage_spec().planet_count, rec.spec.planet_count)
  }
}

///|
test "recommended actuators build" {
  let state = ActuatorState::new()
  for goal in ["10", "1000"] {
    state.goal_text = goal
    state.refresh_recommendations()
    let built_kinds : Array[@components.GearboxStageKind] = []
    for rec in state.recommendations {
      if built_kinds.contains(rec.spec.kind) {
        continue
      }
      built_kinds.push(rec.spec.kind)
      state.apply_recommendation(rec)
      // An invalid recommended stage would abort the builder.
      let _ = state.build_component()
    }
    // One build per actuator type that had a recommendation.
    for rec in state.recommendations {
      assert_true(built_kinds.contains(rec.spec.kind))
    }
    assert_eq(built_kinds.length() > 0, true)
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
