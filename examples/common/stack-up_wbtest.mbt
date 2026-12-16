///|
/// The `--check` report for a declared tolerance stack-up: one line per gap,
/// then the arithmetic worst case, the root-sum-square total, and the verdict
/// against the declared limit.
test "stack up report lines name every gap and both totals" {
  let comp = @cad.Component::new("stack")
    .add_fit(
      @cad.Fit::new(
        "bore",
        @cad.FitClass::Clearance,
        nominal_mm=10.0,
        min_mm=9.98,
        max_mm=10.02,
      ),
    )
    .add_fit(
      @cad.Fit::new(
        "pin",
        @cad.FitClass::Clearance,
        nominal_mm=5.0,
        min_mm=4.95,
        max_mm=5.05,
      ),
    )
    .with_stack_chain(names=["bore", "pin"], limit_mm=0.1)
  let lines = stack_up_lines(comp.stack_up())
  // Half-ranges 0.02 and 0.05 mm: worst case 0.07 mm, RSS
  // sqrt(0.0004 + 0.0025) = 0.0538516... mm, which the report rounds to three
  // decimals.
  assert_eq(lines.length(), 5)
  assert_eq(lines[0], "stack-up gap 'bore': nominal 10 mm, half-range 0.02 mm")
  assert_eq(lines[1], "stack-up gap 'pin': nominal 5 mm, half-range 0.05 mm")
  assert_eq(lines[2], "stack-up worst case: 0.07 mm")
  assert_eq(lines[3], "stack-up RSS: 0.054 mm")
  assert_eq(lines[4], "stack-up limit: 0.1 mm, worst case within the limit")
}

///|
/// `--check` counts a failure per reported error and one more when the worst
/// case exceeds the declared limit; a component without a chain prints nothing
/// and counts nothing.
async test "check counts a stack up failure per error and for an exceeded limit" {
  let comp = @cad.Component::new("count")
    .add_fit(
      @cad.Fit::new(
        "bore",
        @cad.FitClass::Clearance,
        nominal_mm=10.0,
        min_mm=9.95,
        max_mm=10.05,
      ),
    )
    .with_stack_chain(names=["bore", "missing"], limit_mm=0.01)
  // The 0.05 mm half-range exceeds the 0.01 mm limit (one failure) and the
  // chain names a fit the component does not have (a second failure).
  let failures = print_stack_up(comp)
  assert_eq(failures, 2)
  let plain = @cad.Component::new("plain")
  let none = print_stack_up(plain)
  assert_eq(none, 0)
}

///|
/// A broken gap is named in the report, and the verdict flips when the worst
/// case exceeds the limit.
test "stack up report lines name a broken gap and an exceeded limit" {
  let comp = @cad.Component::new("broken")
    .add_fit(
      @cad.Fit::new(
        "bore",
        @cad.FitClass::Clearance,
        nominal_mm=10.0,
        min_mm=9.99,
        max_mm=10.01,
      ),
    )
    .with_stack_chain(names=["bore", "missing"], limit_mm=0.005)
  let lines = stack_up_lines(comp.stack_up())
  assert_eq(lines.length(), 5)
  assert_eq(lines[0], "stack-up gap 'bore': nominal 10 mm, half-range 0.01 mm")
  assert_eq(
    lines[1],
    "stack-up error: gap 'missing' names no fit on this component",
  )
  assert_eq(lines[2], "stack-up worst case: 0.01 mm")
  assert_eq(lines[4], "stack-up limit: 0.005 mm, worst case exceeds the limit")
}
