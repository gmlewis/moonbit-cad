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
test "printable cartridge halves are offered only for two-piece cartridges" {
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
    let expected = k == @components.GearboxStageKind::SteppedPlanetary ||
      k == @components.GearboxStageKind::Wolfrom
    assert_eq(
      state.supports_cartridge_pair(),
      expected,
      msg="printable halves visibility for \{state.kind_slug()}",
    )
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
test "exploded and gearbox-only exports handle herringbone, bearings, and flush output hub" {
  let state = ActuatorState::new()
  let kinds = [
    @components.GearboxStageKind::Planetary,
    @components.GearboxStageKind::SteppedPlanetary,
    @components.GearboxStageKind::Wolfrom,
    @components.GearboxStageKind::Cycloidal,
    @components.GearboxStageKind::Harmonic,
    @components.GearboxStageKind::FlatHarmonic,
  ]
  for k in kinds {
    state.kind = k
    state.num_elbows = 4
    let design = state.build_component().to_design()
    let assembled = design.nodes()
    let herringbone_pip = state.supports_elbows() && state.num_elbows > 0
    // Output transmission plate is flush: no obstructing collar above it, and
    // the output shaft does not protrude past the output plate's top face.
    assert_false(
      assembled.any(fn(n) { n.name.contains("output_hub_collar") }),
      msg="obstructing collar found on \{state.kind_slug()}",
    )
    assert_true(
      assembled.any(fn(n) { n.name.contains("output_hub_body") }),
      msg="missing output flange hub on \{state.kind_slug()}",
    )
    let mut hub_top = -1.0e9
    let mut shaft_top = -1.0e9
    for n in assembled {
      let (_, _, _, _, _, z1) = n.bounding_box()
      if n.name.contains("output_hub_body") && z1 > hub_top {
        hub_top = z1
      }
      if n.name.contains("output_shaft") && z1 > shaft_top {
        shaft_top = z1
      }
    }
    assert_true(
      hub_top >= shaft_top,
      msg="output shaft (\{shaft_top}) protrudes above output hub (\{hub_top}) for \{state.kind_slug()}",
    )
    // The real build keeps its cuts as native CSG booleans so SolidCraft
    // evaluates them on load and the STEP is print-ready.
    let mut has_boolean = false
    for n in assembled {
      match n.shape {
        @step_cad.Shape::Difference(_) | @step_cad.Shape::Union(_) =>
          has_boolean = true
        _ => ()
      }
    }
    assert_true(
      has_boolean,
      msg="no CSG boolean in \{state.kind_slug()} actuator",
    )
    let assembled_tz : Map[String, Double] = Map([])
    for n in assembled {
      assembled_tz.set(n.name, n.tz)
    }
    // Every part is placed in the exploded stack, and external bearings always
    // explode away from 3D-printed parts with dashed CAD insertion lines.
    let exploded = match explode_design(design, kind=k, herringbone_pip~) {
      Ok(d) => d.nodes()
      Err(why) => fail("exploded view of \{state.kind_slug()}: " + why)
    }
    assert_true(
      exploded.any(fn(n) { n.name.contains("insertion_line_") }),
      msg="missing dashed bearing insertion lines for \{state.kind_slug()}",
    )
    // Top flange sits strictly ABOVE all gearbox mechanisms (gears and carrier).
    let mut top_flange_min_z = 1.0e9
    let mut max_mech_z = -1.0e9
    for n in exploded {
      let (_, _, _, _, z0, z1) = n.bounding_box()
      if n.name.contains("_top_flange") && z0 < top_flange_min_z {
        top_flange_min_z = z0
      }
      if (
          n.name.contains("_sun") ||
          n.name.contains("_planet") ||
          n.name.contains("cycloid_disk") ||
          n.name.contains("flexspline")
        ) &&
        !n.name.contains("bearing") &&
        z1 > max_mech_z {
        max_mech_z = z1
      }
    }
    if top_flange_min_z < 1.0e8 && max_mech_z > -1.0e8 {
      assert_true(
        max_mech_z < top_flange_min_z,
        msg="gearbox mechanism (\{max_mech_z}) sits above top_flange (\{top_flange_min_z}) for \{state.kind_slug()}",
      )
    }
    for n in exploded {
      let dz = n.tz - assembled_tz.get(n.name).unwrap_or(0.0)
      if n.name.contains("_bearing") {
        assert_true(
          dz > 0.0,
          msg="bearing \{n.name} did not explode for \{state.kind_slug()} (dz=\{dz})",
        )
      }
      if herringbone_pip && k == @components.GearboxStageKind::Planetary {
        if (n.name.contains("_sun") || n.name.contains("_planet")) &&
          !n.name.contains("bearing") {
          assert_true(
            dz.abs() < 1.0e-9,
            msg="print-in-place planetary gear \{n.name} should stay anchored (dz=\{dz})",
          )
        }
      } else if herringbone_pip &&
        k == @components.GearboxStageKind::SteppedPlanetary {
        if (n.name.contains("_sun") || n.name.contains("_t1")) &&
          !n.name.contains("bearing") {
          assert_true(
            dz.abs() < 1.0e-9,
            msg="stepped bottom half \{n.name} should stay anchored (dz=\{dz})",
          )
        }
        if n.name.contains("_t2") {
          assert_true(
            dz > 0.0,
            msg="stepped top half \{n.name} should explode separately (dz=\{dz})",
          )
        }
      } else if herringbone_pip && k == @components.GearboxStageKind::Wolfrom {
        if (
            n.name.contains("_sun") ||
            n.name.contains("_fixed") ||
            n.name.contains("_neck")
          ) &&
          !n.name.contains("bearing") {
          assert_true(
            dz.abs() < 1.0e-9,
            msg="wolfrom bottom half \{n.name} should stay anchored (dz=\{dz})",
          )
        }
        if n.name.contains("wolfrom_ring_output") ||
          (n.name.contains("wolfrom_planet") && n.name.contains("_output")) {
          assert_true(
            dz > 0.0,
            msg="wolfrom top half \{n.name} should explode separately (dz=\{dz})",
          )
        }
      }
    }
    // Straight involute gears (num_elbows == 0) DO explode axially out of the ring.
    if state.supports_elbows() {
      state.num_elbows = 0
      let straight_design = state.build_component().to_design()
      let straight_tz : Map[String, Double] = Map([])
      for n in straight_design.nodes() {
        straight_tz.set(n.name, n.tz)
      }
      let straight_exploded = match
        explode_design(straight_design, kind=k, herringbone_pip=false) {
        Ok(d) => d.nodes()
        Err(why) =>
          fail("straight exploded view of \{state.kind_slug()}: " + why)
      }
      assert_true(
        straight_exploded.any(fn(n) {
          let dz = n.tz - straight_tz.get(n.name).unwrap_or(0.0)
          (n.name.contains("_sun") || n.name.contains("_planet")) &&
          !n.name.contains("bearing") &&
          dz > 0.0
        }),
        msg="straight gears did not explode for \{state.kind_slug()}",
      )
      state.num_elbows = 4
    }
    // The gear train is a strict subset of the actuator: stages only.
    let gearbox = gearbox_of(design).nodes()
    assert_true(
      gearbox.length() > 0,
      msg="no gear train for \{state.kind_slug()}",
    )
    assert_true(gearbox.length() < assembled.length())
    for n in gearbox {
      assert_true(is_gearbox_part(n.name), msg=n.name)
    }
  }
  // The housing is left out of the gear train and the mechanism is kept.
  assert_false(is_gearbox_part("actuator_studio_casing_stage1_casing_shell"))
  assert_false(is_gearbox_part("actuator_studio_motor_cap"))
  assert_false(
    is_gearbox_part("actuator_studio_stage1_planet_0_bearing-FR8-2RS"),
  )
  assert_true(is_gearbox_part("actuator_studio_stage1_sun_gear"))
  assert_true(is_gearbox_part("actuator_studio_stage2_carrier_flexspline_cup"))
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
test "A12 motor preset uses the measured A12 geometry in the studio" {
  let state = ActuatorState::new()
  state.motor_preset = "a12"
  assert_eq(state.motor_source(), "a12")
  let comp = state.build_component()
  assert_true(comp.total_mass_kg() > 0.0)
  let has_stator_screw = comp.to_design().nodes
    .iter()
    .any(fn(n) { n.name.contains("motor_stator_screw_0") })
  assert_true(has_stator_screw, msg="expected A12 housing stator bolts")
  let program = state.to_mbt_program()
  assert_true(program.contains("preset=\"a12\""))
  assert_true(program.contains("motor_source=\"a12\""))
  state.motor_preset = "a12_8318_100kv"
  assert_eq(state.motor_source(), "a12")
}

///|
test "all common NEMA stepper presets build in the studio" {
  let state = ActuatorState::new()
  let names = @components.nema_preset_names()
  assert_eq(names.length(), 8)
  for name in names {
    assert_true(@components.nema_preset(name) is Some(_))
    state.motor_preset = name
    let comp = state.build_component()
    assert_true(comp.get_mate("nema_mount") is Some(_))
    assert_true(comp.get_mate("motor_mount") is Some(_))
    assert_true(comp.total_mass_kg() > 0.0)
    assert_true(comp.to_design().nodes.length() > 0)
    assert_true(state.to_mbt_program().contains("preset=\"\{name}\""))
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
    let step_text = state.build_component().to_design().to_csg_step()
    assert_true(step_text.contains("ISO-10303-21;"))
    assert_true(step_text.contains("ADVANCED_BREP_SHAPE_REPRESENTATION"))
    assert_true(
      step_text.contains("BOOLEAN_RESULT("),
      msg="expected native CSG booleans for \{state.kind_slug()}",
    )
  }
}

///|
test "stepped and Wolfrom printable cartridge halves carry CSG cuts" {
  let state = ActuatorState::new()
  let kinds = [
    @components.GearboxStageKind::SteppedPlanetary,
    @components.GearboxStageKind::Wolfrom,
  ]
  for k in kinds {
    state.kind = k
    let pair = match state.cartridge_pair() {
      Ok(p) => p
      Err(e) => fail("cartridge build failed for \{state.kind_slug()}: " + e)
    }
    assert_true(pair.snap_count >= 9)
    for design in [pair.bottom_print, pair.top_print] {
      let step_text = design.to_csg_step()
      assert_true(step_text.contains("ISO-10303-21;"))
      assert_true(
        step_text.contains("BOOLEAN_RESULT("),
        msg="expected CSG cuts in \{state.kind_slug()} cartridge half",
      )
    }
  }
  state.kind = @components.GearboxStageKind::Planetary
  assert_true(state.cartridge_pair() is Err(_))
}

///|
test "export dialogs remember the last chosen directory" {
  let state = ActuatorState::new()
  state.repo_dir = "/tmp/cad-repo"
  // run.sh supplies the caller's pwd as the initial export directory.
  state.export_dir = "/Users/me/launch"
  assert_eq(state.export_directory(), "/Users/me/launch")
  state.export_dir = ""
  assert_eq(state.export_directory(), "/tmp/cad-repo")
  state.remember_export_path("/Users/me/Downloads/actuator.step")
  assert_eq(state.export_directory(), "/Users/me/Downloads")
  // A bare filename keeps the previous directory.
  state.remember_export_path("actuator.mbtx")
  assert_eq(state.export_directory(), "/Users/me/Downloads")
  assert_eq(export_path_parent("/actuator.step"), "/")
  assert_eq(export_path_parent("actuator.step"), "")
}

///|
test "exported MBTX template declares script imports in frontmatter" {
  let state = ActuatorState::new()
  let src = state.to_mbt_program()
  assert_true(src.has_prefix("---\nimport {"))
  assert_true(src.contains("\"gmlewis/cad/cli\","))
  assert_true(src.contains("\"gmlewis/cad/components\","))
  assert_true(src.contains("async fn main {"))
  assert_true(src.contains("@cli.run("))
  assert_true(src.contains("default_name=\"actuator-"))
}

///|
test "background export state round-trips through JSON" {
  let state = ActuatorState::new()
  state.motor_preset = "custom_motor"
  state.kind = @components.GearboxStageKind::Wolfrom
  state.num_stages = 3
  state.num_elbows = 6
  state.plan_module_mm = 1.75
  state.step_p1_teeth = 25
  state.wolf_ring_diff = 4
  state.cyc_lobes = 13
  state.harm_wall_mm = 1.4
  state.fharm_ring_len_mm = 9.5
  state.output_hub = false
  state.heat_set_inserts = false
  state.moteus_shroud = true
  state.input_angle_rad = 1.25
  state.repo_dir = "/tmp/cad-repo"
  let back = ActuatorState::from_export_json(state.to_export_json())
  assert_eq(back.motor_preset, "custom_motor")
  assert_true(back.kind == @components.GearboxStageKind::Wolfrom)
  assert_eq(back.num_stages, 3)
  assert_eq(back.num_elbows, 6)
  assert_eq(back.plan_module_mm, 1.75)
  assert_eq(back.step_p1_teeth, 25)
  assert_eq(back.wolf_ring_diff, 4)
  assert_eq(back.cyc_lobes, 13)
  assert_eq(back.harm_wall_mm, 1.4)
  assert_eq(back.fharm_ring_len_mm, 9.5)
  assert_false(back.output_hub)
  assert_false(back.heat_set_inserts)
  assert_true(back.moteus_shroud)
  assert_eq(back.input_angle_rad, 1.25)
  assert_eq(back.repo_dir, "/tmp/cad-repo")
}
