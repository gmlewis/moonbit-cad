///|
fn approx_eq(a : Double, b : Double, tol~ : Double = 1.0e-6) -> Bool {
  (a - b).abs() <= tol
}

///|
/// Returns true when `MOON_TEST_SHORT=1` is set (fast local gate, analogous
/// to Go's `go test -short`). CI leaves it unset so all heavy B-Rep tests run.
fn test_short_mode() -> Bool {
  match @env.get_env_vars().get("MOON_TEST_SHORT") {
    Some("1") | Some("true") => true
    _ => false
  }
}

///|
test "gearbox_stage_motions covers all 6 topologies with accurate ratios and exploded support" {
  let specs : Array[(String, @components.MotorizedStageSpec, String, String)] = [
    (
      "planetary",
      @components.MotorizedStageSpec::default(),
      "sun_rad",
      "carrier_rad",
    ),
    (
      "cycloidal",
      @components.MotorizedStageSpec::cycloidal(),
      "input_rad",
      "output_rad",
    ),
    (
      "harmonic",
      @components.MotorizedStageSpec::harmonic(),
      "wave_generator_rad",
      "output_rad",
    ),
    (
      "stepped",
      @components.MotorizedStageSpec::stepped_planetary(),
      "sun_rad",
      "carrier_rad",
    ),
    (
      "wolfrom",
      @components.MotorizedStageSpec::wolfrom(),
      "sun_rad",
      "output_ring_rad",
    ),
    (
      "flat_harmonic",
      @components.MotorizedStageSpec::flat_harmonic(),
      "wave_generator_rad",
      "output_rad",
    ),
  ]

  //
  for entry in specs {
    let (label, spec, in_joint, out_joint) = entry
    let clips = @components.gearbox_stage_motions(
      spec,
      prefix="gb_stage1",
      duration_s=4.0,
      fps=10,
    )
    assert_eq(clips.length(), 4)
    for clip in clips {
      assert_true(clip.supports_exploded())
      assert_true(clip.sample_count() > 1)
    }

    // Verify exact signed reduction ratio at t = 2.0 s (half cycle).
    let sample = clips[0].evaluate(2.0)
    let in_angle = sample.joints.get(in_joint).unwrap()
    let out_angle = sample.joints.get(out_joint).unwrap()
    let expected_ratio = spec.signed_reduction()
    assert_true(
      approx_eq(in_angle / out_angle, expected_ratio, tol=1.0e-4),
      msg="\{label}: expected ratio \{expected_ratio}, got \{in_angle / out_angle}",
    )

    // Verify valid motions.json serialization.
    let json = @step_common.motions_to_json(label, clips)
    assert_true(json.contains("gmlewis/step/motions@1"))
    assert_true(json.contains("\"drive_forward\""))
    assert_true(json.contains("\"supports_exploded\": true"))
  }
}

///|
test "a12_actuator_motions computes exact Willis ratios and JSON" {
  let params = @components.A12ActuatorParams::new(
    detail=@step_common.DetailLevel::Simplified,
  )
  let clips = @components.a12_actuator_motions(params, fps=10)
  assert_eq(clips.map(fn(c) { c.name() }), [
    "drive_forward", "drive_reverse", "slow_inspection", "high_speed",
  ])

  // Verify exact 12/20/52 -> 5.3333:1 Willis ratio.
  let clip = clips[0]
  assert_true(clip.supports_exploded())
  let s = clip.evaluate(2.0)
  let sun_rad = s.joints.get("sun_rad").unwrap()
  let carrier_rad = s.joints.get("carrier_rad").unwrap()
  assert_true(approx_eq(sun_rad / carrier_rad, 1.0 + 52.0 / 12.0, tol=1.0e-5))
  assert_true(
    @step_common.motions_to_json("a12_actuator", clips).contains(
      "gmlewis/step/motions@1",
    ),
  )
}

///|
test "planetary_bldc_actuator attaches cascaded motions" {
  let act = @components.planetary_bldc_actuator(
    stages=2,
    sun_teeth=12,
    planet_teeth=12,
    detail=@step_common.DetailLevel::Simplified,
  )
  assert_eq(act.motions().keys().collect(), [
    "drive_forward", "drive_reverse", "slow_inspection", "high_speed",
  ])

  // Verify 2-stage 4:1 * 4:1 = 16:1 reduction ratio.
  let clip = act.motions().get("drive_forward").unwrap()
  assert_true(clip.supports_exploded())
  let s = clip.evaluate(2.0)
  let rotor_rad = s.joints.get("bldc_actuator_motor_rotor_joint").unwrap()
  let out_rad = s.joints.get("output_rad").unwrap()
  assert_true(approx_eq(rotor_rad / out_rad, 16.0, tol=1.0e-5))
}

///|
test "motorized_gearbox_motions computes cascaded multi-stage ratios" {
  let stages = [
    @components.MotorizedStageSpec::default(),
    @components.MotorizedStageSpec::harmonic(),
  ]
  let clips = @components.motorized_gearbox_motions(stages, fps=10)
  assert_eq(clips.map(fn(c) { c.name() }), [
    "drive_forward", "drive_reverse", "slow_inspection", "high_speed",
  ])

  // Verify combined signed reduction: (1 + 52/12) * (-30) = -160.
  let clip = clips[0]
  assert_true(clip.supports_exploded())
  let s = clip.evaluate(2.0)
  let rotor_rad = s.joints.get("motorized_gearbox_motor_rotor_joint").unwrap()
  let out_rad = s.joints.get("output_rad").unwrap()
  assert_true(
    approx_eq(rotor_rad / out_rad, (1.0 + 52.0 / 12.0) * -30.0, tol=1.0e-4),
  )
}

///|
test "planetary_gearbox attaches motions" {
  if test_short_mode() {
    return
  }

  //
  let gb = @components.planetary_gearbox(
    detail=@step_common.DetailLevel::Simplified,
  )
  assert_eq(gb.motions().keys().collect(), [
    "drive_forward", "drive_reverse", "slow_inspection", "high_speed",
  ])
  assert_true(gb.motions().get("drive_forward").unwrap().supports_exploded())
}

///|
test "stepped_snap_cartridge and wolfrom_snap_cartridge attach motions" {
  if test_short_mode() {
    return
  }

  //
  let stepped_params = @step_stepped.SteppedPlanetaryParams::new(num_elbows=4).unwrap()
  let stepped_pair = @components.stepped_snap_cartridge(stepped_params).unwrap()
  assert_eq(stepped_pair.motions().keys().collect(), [
    "drive_forward", "drive_reverse", "slow_inspection", "high_speed",
  ])
  assert_true(
    stepped_pair.motions().get("drive_forward").unwrap().supports_exploded(),
  )

  //
  let wolfrom_params = @step_wolfrom.WolfromParams::new(num_elbows=4).unwrap()
  let wolfrom_pair = @components.wolfrom_snap_cartridge(wolfrom_params).unwrap()
  assert_eq(wolfrom_pair.motions().keys().collect(), [
    "drive_forward", "drive_reverse", "slow_inspection", "high_speed",
  ])
  assert_true(
    wolfrom_pair.motions().get("drive_forward").unwrap().supports_exploded(),
  )
}

///|
test "robotics_drive_motions covers all 5 drive kinds" {
  let kinds = [
    "ball_screw", "bevel_differential", "capstan", "timing_belt", "worm_drive",
  ]
  for kind in kinds {
    let clips = @components.robotics_drive_motions(
      kind,
      ratio=6.0,
      name=kind,
      duration_s=4.0,
      fps=10,
    )
    assert_eq(clips.length(), 4)
    for clip in clips {
      assert_true(clip.supports_exploded())
      assert_true(clip.sample_count() > 1)
    }
    let json = @step_common.motions_to_json(kind, clips)
    assert_true(json.contains("gmlewis/step/motions@1"))
  }

  // Verify component constructors also attach motions (skipped in short mode).
  if test_short_mode() {
    return
  }

  //
  assert_true(@components.capstan_drive_component().motions().length() > 0)
  assert_true(@components.worm_drive_component().motions().length() > 0)
  assert_true(@components.bevel_differential_component().motions().length() > 0)
  assert_true(@components.timing_belt_drive_component().motions().length() > 0)
  assert_true(
    @components.ball_screw_actuator_component().motions().length() > 0,
  )
}
