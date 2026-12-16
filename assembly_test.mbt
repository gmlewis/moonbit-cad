///|
test "bom aggregates parts, fasteners, and internal children" {
  let body_part = @cad.PartMeta::new(
    "BODY-1",
    description="body",
    material="6061-T6",
    process="CNC",
    unit_cost_usd=2.0,
  )
  let child_part = @cad.PartMeta::new(
    "CHILD-1",
    description="child",
    unit_cost_usd=5.0,
  )
  let fastener_part = @cad.PartMeta::new(
    "SCREW-M3x10",
    description="screw",
    unit_cost_usd=0.5,
  )
  let motor_part = @cad.PartMeta::new(
    "MOTOR-1",
    description="motor",
    unit_cost_usd=10.0,
  )
  let rotor = @cad.Component::new("rotor").add_body(
    @cad.BodyPart::box_mm("rotor_body", 5.0, 5.0, 5.0),
  )
  let motor = @cad.Component::new("motor")
    .add_body(@cad.BodyPart::box_mm("motor_body", 20.0, 20.0, 20.0))
    .with_part(motor_part)
    .attach(
      "rotor_joint",
      parent_mate="origin",
      rotor,
      child_mate="origin",
      bom_external=false,
    )
  let external = @cad.Component::new("external").add_body(
    @cad.BodyPart::box_mm("external_body", 5.0, 5.0, 5.0).with_part(child_part),
  )
  let root = @cad.Component::new("root")
    .add_body(
      @cad.BodyPart::box_mm("root_body", 10.0, 10.0, 10.0).with_part(body_part),
    )
    .add_body(@cad.BodyPart::box_mm("plain_body", 5.0, 5.0, 5.0))
    .add_fastener(
      @cad.Fastener::new(
        "bolts",
        @cad.FastenerKind::Screw,
        thread="M3",
        length_mm=10.0,
        quantity=2,
        part=Some(fastener_part),
      ),
    )
    .attach("motor_mount", parent_mate="origin", motor, child_mate="origin")
    .attach(
      "external_mount",
      parent_mate="origin",
      external,
      child_mate="origin",
    )
  let bom = root.bom()
  assert_eq(bom.unassigned, 1)
  let mut body_qty = 0
  let mut child_qty = 0
  let mut screw_qty = 0
  let mut motor_qty = 0
  for line in bom.lines {
    match line.part_number {
      "BODY-1" => body_qty = line.quantity
      "CHILD-1" => child_qty = line.quantity
      "SCREW-M3x10" => screw_qty = line.quantity
      "MOTOR-1" => motor_qty = line.quantity
      _ => ()
    }
  }
  assert_eq(body_qty, 1)
  assert_eq(child_qty, 1)
  assert_eq(screw_qty, 2)
  assert_eq(motor_qty, 1)
  let csv = root.to_bom_csv()
  assert_true(csv.contains("part_number"))
  assert_true(csv.contains("BODY-1"))
  assert_true(csv.contains("UNASSIGNED"))
}

///|
test "assembly plan builds subassemblies before attach steps" {
  let bolt_part = @cad.PartMeta::new(
    "SCREW-M3x10",
    description="screw",
    unit_cost_usd=0.5,
  )
  let child = @cad.Component::new("child")
    .add_body(@cad.BodyPart::box_mm("child_body", 10.0, 10.0, 10.0))
    .add_fastener(
      @cad.Fastener::new(
        "child_bolts",
        @cad.FastenerKind::Screw,
        thread="M3",
        length_mm=10.0,
        engagement_mm=5.0,
        torque_nm=1.0,
        references=["child_body"],
        part=Some(bolt_part),
      ),
    )
    .add_fastener(
      @cad.Fastener::new(
        "mount_bolts",
        @cad.FastenerKind::Screw,
        thread="M4",
        length_mm=12.0,
        engagement_mm=6.0,
        torque_nm=2.0,
        references=["base", "child_mount"],
        part=Some(bolt_part),
      ),
    )
  let base = @cad.Component::new("base")
    .add_body(@cad.BodyPart::box_mm("base_body", 20.0, 20.0, 20.0))
    .add_fastener(
      @cad.Fastener::new(
        "base_bolts",
        @cad.FastenerKind::Screw,
        thread="M3",
        length_mm=8.0,
        engagement_mm=4.0,
        torque_nm=1.0,
        references=["base_body"],
        part=Some(bolt_part),
      ),
    )
    .attach("child_mount", parent_mate="origin", child, child_mate="origin")
  let steps = base.assembly_plan()
  assert_eq(steps.length(), 3)
  assert_eq(steps[0].title, "Install base_bolts")
  assert_eq(steps[1].title, "Install child_bolts")
  assert_eq(steps[1].component, "base/child")
  assert_eq(steps[2].title, "Attach child to base")
  let joint = match steps[2].joint {
    Some(name) => name
    None => ""
  }
  assert_eq(joint, "child_mount")
  assert_true(steps[2].fasteners.contains("mount_bolts"))
  let text = base.assembly_plan_text()
  assert_true(text.contains("Attach child to base"))
  assert_true(text.contains("2.5 mm hex key"))
}

///|
test "assembly checks flag hardware problems" {
  let comp = @cad.Component::new("bad")
    .add_body(@cad.BodyPart::box_mm("plain_body", 10.0, 10.0, 10.0))
    .add_fastener(
      @cad.Fastener::new(
        "short_bolt",
        @cad.FastenerKind::Screw,
        thread="M3",
        length_mm=8.0,
        engagement_mm=10.0,
        quantity=1,
        torque_nm=1.0,
        references=["plain_body"],
      ),
    )
    .add_port(@cad.Port::new("power", @cad.PortKind::Power))
    .add_port(@cad.Port::new("power", @cad.PortKind::Signal))
    .add_fit(
      @cad.Fit::new(
        "loose",
        @cad.FitClass::Clearance,
        nominal_mm=10.0,
        min_mm=4.0,
        max_mm=6.0,
      ),
    )
  let warnings = comp.assembly_checks()
  let has = fn(needle : String) -> Bool {
    warnings.fold(init=false, fn(acc, warning) {
      acc || warning.contains(needle)
    })
  }
  assert_true(has("engages"))
  assert_true(has("has no PartMeta"))
  assert_true(has("duplicate port name"))
  assert_true(has("is outside"))
}

///|
test "revolute_deg converts degrees to radians" {
  let spec = @cad.JointSpec::revolute_deg(
    lower_deg=-90.0,
    upper_deg=15.0,
    effort=90.0,
    velocity=15.0,
  )
  match spec.kind {
    @cad.Revolute(limit) =>
      match (limit.lower, limit.upper) {
        (Some(lower), Some(upper)) => {
          assert_true((lower - -@math.PI / 2.0).abs() < 1.0e-12)
          assert_true((upper - 15.0 * @math.PI / 180.0).abs() < 1.0e-12)
        }
        _ => fail("expected both joint limits")
      }
    _ => fail("expected a revolute joint")
  }
  match spec.kind {
    @cad.Revolute(limit) => {
      assert_true(limit.effort == 90.0)
      assert_true(limit.velocity == 15.0)
    }
    _ => fail("expected a revolute joint")
  }
}

///|
/// The four-gap fixture: every fit is a range whose nominal sits inside it, so
/// its half-range is `(max_mm - min_mm) / 2`.
fn stack_up_fixture() -> @cad.Component {
  @cad.Component::new("stack")
  .add_fit(
    @cad.Fit::new(
      "bore",
      @cad.FitClass::Clearance,
      nominal_mm=10.02,
      min_mm=10.00,
      max_mm=10.04,
    ),
  )
  .add_fit(
    @cad.Fit::new(
      "pin",
      @cad.FitClass::Clearance,
      nominal_mm=10.01,
      min_mm=9.96,
      max_mm=10.06,
    ),
  )
  .add_fit(
    @cad.Fit::new(
      "spacer",
      @cad.FitClass::Nominal,
      nominal_mm=5.00,
      min_mm=4.99,
      max_mm=5.01,
    ),
  )
  .add_fit(
    @cad.Fit::new(
      "washer",
      @cad.FitClass::Transition,
      nominal_mm=1.44,
      min_mm=1.40,
      max_mm=1.48,
    ),
  )
}

///|
test "stack up reports per-gap half ranges and both totals" {
  // Hand arithmetic for the four declared gaps:
  //   bore   [10.00, 10.04]  half-range (10.04 - 10.00) / 2 = 0.02
  //   pin    [ 9.96, 10.06]  half-range (10.06 -  9.96) / 2 = 0.05
  //   spacer [ 4.99,  5.01]  half-range ( 5.01 -  4.99) / 2 = 0.01
  //   washer [ 1.40,  1.48]  half-range ( 1.48 -  1.40) / 2 = 0.04
  // Worst case is the arithmetic sum:
  //   0.02 + 0.05 + 0.01 + 0.04 = 0.12 mm
  // RSS is the root sum square:
  //   sqrt(0.02^2 + 0.05^2 + 0.01^2 + 0.04^2)
  //   = sqrt(0.0004 + 0.0025 + 0.0001 + 0.0016)
  //   = sqrt(0.0046) = 0.0678233... mm
  let declared_ranges = [
    (10.00, 10.04),
    (9.96, 10.06),
    (4.99, 5.01),
    (1.40, 1.48),
  ]
  let half_ranges = [0.02, 0.05, 0.01, 0.04]
  let expected_worst_case = half_ranges.fold(init=0.0, fn(sum, h) { sum + h })
  let expected_rss = half_ranges
    .fold(init=0.0, fn(sum, h) { sum + h * h })
    .sqrt()
  let stack = stack_up_fixture()
    .with_stack_chain(names=["bore", "pin", "spacer", "washer"], limit_mm=0.15)
    .stack_up()
  let gaps = stack.gaps
  assert_eq(gaps.length(), 4)
  assert_eq(gaps[0].name, "bore")
  assert_eq(gaps[1].name, "pin")
  assert_eq(gaps[2].name, "spacer")
  assert_eq(gaps[3].name, "washer")
  assert_eq(stack.errors, [])
  for i, gap in gaps {
    // The half-range is the interval width about the nominal, which is the
    // contribution each gap adds to both totals.
    assert_true((gap.half_range_mm - half_ranges[i]).abs() < 1.0e-12)
    let (min_mm, max_mm) = declared_ranges[i]
    assert_true((gap.half_range_mm - (max_mm - min_mm) / 2.0).abs() < 1.0e-12)
  }
  assert_true((gaps[0].nominal_mm - 10.02).abs() < 1.0e-12)
  assert_true((stack.worst_case_mm - expected_worst_case).abs() < 1.0e-12)
  assert_true((stack.worst_case_mm - 0.12).abs() < 1.0e-12)
  assert_true((stack.rss_mm - expected_rss).abs() < 1.0e-12)
  assert_true((stack.rss_mm - 0.0046.sqrt()).abs() < 1.0e-9)
  // RSS is always below the arithmetic worst case for more than one gap.
  assert_true(stack.rss_mm < stack.worst_case_mm)
  match stack.limit_mm {
    Some(limit) => assert_true((limit - 0.15).abs() < 1.0e-12)
    None => fail("expected the declared limit to be reported")
  }
  // 0.12 mm worst case is inside the declared 0.15 mm limit.
  assert_true(stack.ok)
}

///|
test "stack up fails the verdict when the worst case exceeds the limit" {
  let stack = stack_up_fixture()
    .with_stack_chain(names=["bore", "pin", "spacer", "washer"], limit_mm=0.10)
    .stack_up()
  assert_true((stack.worst_case_mm - 0.12).abs() < 1.0e-12)
  assert_true(stack.worst_case_mm > 0.10)
  assert_false(stack.ok)
}

///|
test "stack up reports a missing or inverted fit instead of a silent zero" {
  let comp = @cad.Component::new("broken_stack")
    .add_fit(
      @cad.Fit::new(
        "good",
        @cad.FitClass::Clearance,
        nominal_mm=10.00,
        min_mm=9.98,
        max_mm=10.02,
      ),
    )
    .add_fit(
      @cad.Fit::new(
        "inverted",
        @cad.FitClass::Interference,
        nominal_mm=5.03,
        min_mm=5.06,
        max_mm=5.00,
      ),
    )
    .with_stack_chain(names=["good", "missing", "inverted"])
  let stack = comp.stack_up()
  // Only the well-formed gap contributes: a name with no fit and a range with
  // min above max are reported errors, not zeros that quietly shrink the
  // totals.
  assert_eq(stack.gaps.length(), 1)
  assert_eq(stack.gaps[0].name, "good")
  assert_eq(stack.errors.length(), 2)
  let mentions = fn(name : String) -> Bool {
    stack.errors.fold(init=false, fn(acc, error) { acc || error.contains(name) })
  }
  assert_true(mentions("missing"))
  assert_true(mentions("inverted"))
  assert_true((stack.worst_case_mm - 0.02).abs() < 1.0e-12)
  assert_true((stack.rss_mm - 0.02).abs() < 1.0e-12)
  assert_false(stack.ok)
}

///|
test "stack up without a declared chain reports nothing" {
  let stack = stack_up_fixture().stack_up()
  assert_eq(stack.gaps.length(), 0)
  assert_eq(stack.errors, [])
  assert_true(stack.limit_mm is None)
  // Nothing is auto-discovered from the component's fits.
  assert_eq(stack.worst_case_mm, 0.0)
  assert_eq(stack.rss_mm, 0.0)
  assert_true(stack.ok)
}

///|
test "continuous_limit builds an unbounded continuous joint" {
  let spec = @cad.JointSpec::continuous_limit(effort=12.0, velocity=3.0)
  match spec.kind {
    @cad.Continuous(Some(limit)) => {
      assert_true(limit.lower is None)
      assert_true(limit.upper is None)
      assert_true(limit.effort == 12.0)
      assert_true(limit.velocity == 3.0)
    }
    _ => fail("expected a continuous joint with an effort/velocity limit")
  }
}
