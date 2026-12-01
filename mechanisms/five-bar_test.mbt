///|
fn fb_params() -> @mechanisms.FiveBarParams {
  @mechanisms.FiveBarParams::new(
    ax=-60.0,
    az=0.0,
    ex=60.0,
    ez=0.0,
    crank1_len_mm=40.0,
    crank2_len_mm=40.0,
    coupler1_len_mm=75.0,
    coupler2_len_mm=75.0,
  )
}

///|
fn approx_eq(a : Double, b : Double, tol : Double) -> Bool {
  (a - b).abs() <= tol
}

///|
test "degenerate five-bar matches the four-bar with the same linkage" {
  // With crank 2 of zero length, pivot D coincides with ground pivot E and
  // the loop reduces to a four-bar: ground A-E, crank = crank1, coupler =
  // coupler1, rocker = coupler2.
  let five = @mechanisms.FiveBarParams::new(
    ax=0.0,
    az=0.0,
    ex=60.0,
    ez=0.0,
    crank1_len_mm=30.0,
    crank2_len_mm=0.0,
    coupler1_len_mm=52.0,
    coupler2_len_mm=48.0,
  )
  let four = @mechanisms.FourBarParams::new(
    ax=0.0,
    az=0.0,
    cx=60.0,
    cz=0.0,
    crank_len_mm=30.0,
    coupler_len_mm=52.0,
    guide_len_mm=48.0,
    output_len_mm=10.0,
  )
  // Four-bar angles are measured downward from -X; a standard math angle
  // phi maps to hip_deg = phi + 180.
  let phi_deg = 210.0
  let four_sol = @mechanisms.solve_four_bar(four, phi_deg + 180.0)
  let five_sol = @mechanisms.solve_five_bar(five, phi_deg, 0.0)
  match (four_sol, five_sol) {
    (Ok(f), Ok(v)) => {
      assert_true(approx_eq(f.bx, v.bx, 1.0e-9))
      assert_true(approx_eq(f.bz, v.bz, 1.0e-9))
      // The four-bar's coupler/rocker joint D corresponds to the five-bar's output P.
      assert_true(approx_eq(f.dx, v.px, 1.0e-9))
      assert_true(approx_eq(f.dz, v.pz, 1.0e-9))
      assert_true(@mechanisms.five_bar_loop_closure_residual(five, v) < 1.0e-9)
    }
    _ => fail("expected both solvers to succeed")
  }
}

///|
test "unreachable pose returns an Unreachable error" {
  let params = @mechanisms.FiveBarParams::new(
    ax=0.0,
    az=0.0,
    ex=100.0,
    ez=0.0,
    crank1_len_mm=20.0,
    crank2_len_mm=20.0,
    coupler1_len_mm=10.0,
    coupler2_len_mm=10.0,
  )
  match @mechanisms.solve_five_bar(params, 0.0, 180.0) {
    Err(@mechanisms.FiveBarError::Unreachable(_)) => ()
    _ => fail("expected an Unreachable error")
  }
}

///|
test "invalid geometry is rejected before solving" {
  let params = @mechanisms.FiveBarParams::new(
    ax=0.0,
    az=0.0,
    ex=100.0,
    ez=0.0,
    crank1_len_mm=20.0,
    crank2_len_mm=20.0,
    coupler1_len_mm=0.0,
    coupler2_len_mm=10.0,
  )
  match @mechanisms.solve_five_bar(params, 0.0, 0.0) {
    Err(@mechanisms.FiveBarError::InvalidGeometry(_)) => ()
    _ => fail("expected an InvalidGeometry error")
  }
}

///|
test "error equality and message are stable" {
  let a = @mechanisms.FiveBarError::Unreachable("cannot reach")
  let b = @mechanisms.FiveBarError::Unreachable("cannot reach")
  let c = @mechanisms.FiveBarError::InvalidGeometry("bad")
  assert_eq(a, b)
  assert_true(a != c)
  assert_true(a.message().contains("cannot reach"))
  assert_true(c.message().contains("bad"))
  assert_true("\{a}".contains("cannot reach"))
}

///|
test "solution mirrors across the ground axis" {
  // az == ez == 0 and symmetric link lengths: reflecting both crank angles
  // negates Z while keeping X and the transmission angle unchanged.
  let params = fb_params()
  let sol_pos = match @mechanisms.solve_five_bar(params, 35.0, 120.0) {
    Ok(s) => s
    Err(e) => fail(e.message())
  }
  let mirrored = @mechanisms.FiveBarParams::new(
    ax=params.ax,
    az=params.az,
    ex=params.ex,
    ez=params.ez,
    crank1_len_mm=params.crank1_len_mm,
    crank2_len_mm=params.crank2_len_mm,
    coupler1_len_mm=params.coupler1_len_mm,
    coupler2_len_mm=params.coupler2_len_mm,
    upper_branch=true,
  )
  let sol_neg = match @mechanisms.solve_five_bar(mirrored, -35.0, -120.0) {
    Ok(s) => s
    Err(e) => fail(e.message())
  }
  assert_true(approx_eq(sol_pos.px, sol_neg.px, 1.0e-9))
  assert_true(approx_eq(sol_pos.pz, -sol_neg.pz, 1.0e-9))
  assert_true(approx_eq(sol_pos.bx, sol_neg.bx, 1.0e-9))
  assert_true(approx_eq(sol_pos.bz, -sol_neg.bz, 1.0e-9))
  assert_true(
    approx_eq(sol_pos.transmission_deg, sol_neg.transmission_deg, 1.0e-9),
  )
}

///|
test "upper branch selects the higher intersection" {
  let lower = @mechanisms.FiveBarParams::new(
    ax=-60.0,
    az=0.0,
    ex=60.0,
    ez=0.0,
    crank1_len_mm=40.0,
    crank2_len_mm=40.0,
    coupler1_len_mm=75.0,
    coupler2_len_mm=75.0,
  )
  let upper = @mechanisms.FiveBarParams::new(
    ax=-60.0,
    az=0.0,
    ex=60.0,
    ez=0.0,
    crank1_len_mm=40.0,
    crank2_len_mm=40.0,
    coupler1_len_mm=75.0,
    coupler2_len_mm=75.0,
    upper_branch=true,
  )
  match
    (
      @mechanisms.solve_five_bar(lower, 90.0, 90.0),
      @mechanisms.solve_five_bar(upper, 90.0, 90.0),
    ) {
    (Ok(lo), Ok(hi)) => {
      assert_true(hi.pz > lo.pz)
      assert_true(approx_eq(hi.px, lo.px, 1.0e-9))
    }
    _ => fail("expected both branches to solve")
  }
}

///|
test "sweep solves everywhere a compact linkage can reach" {
  let params = @mechanisms.FiveBarParams::new(
    ax=-30.0,
    az=0.0,
    ex=30.0,
    ez=0.0,
    crank1_len_mm=40.0,
    crank2_len_mm=40.0,
    coupler1_len_mm=75.0,
    coupler2_len_mm=75.0,
  )
  // Max possible B-to-D distance is 140 mm, below the 150 mm coupler sum.
  let sweep = @mechanisms.sweep_five_bar(
    params,
    crank2_deg=100.0,
    start_deg=0.0,
    end_deg=360.0,
    steps=72,
  )
  assert_eq(sweep.errors.length(), 0)
  assert_eq(sweep.solutions.length(), 73)
  assert_eq(sweep.failed_angles_deg.length(), 0)
  assert_true(sweep.max_transmission_deg >= sweep.min_transmission_deg)
  for solution in sweep.solutions {
    assert_true(
      @mechanisms.five_bar_loop_closure_residual(params, solution) < 1.0e-9,
    )
  }
}

///|
test "sweep records dead zones when the linkage cannot reach" {
  let params = @mechanisms.FiveBarParams::new(
    ax=0.0,
    az=0.0,
    ex=140.0,
    ez=0.0,
    crank1_len_mm=30.0,
    crank2_len_mm=25.0,
    coupler1_len_mm=25.0,
    coupler2_len_mm=25.0,
  )
  // Every pose here is out of reach (coupler sum 50 mm << required distance).
  let sweep = @mechanisms.sweep_five_bar(
    params,
    crank2_deg=180.0,
    start_deg=0.0,
    end_deg=180.0,
    steps=18,
  )
  assert_eq(sweep.solutions.length(), 0)
  assert_true(sweep.errors.length() > 0)
  assert_eq(sweep.failed_angles_deg.length(), sweep.errors.length())
  assert_true(sweep.has_warnings())
  // Failed angles ascend through the sweep range.
  for i in 1..<sweep.failed_angles_deg.length() {
    assert_true(sweep.failed_angles_deg[i] > sweep.failed_angles_deg[i - 1])
  }
}

///|
test "sweep results match direct solves at the same crank angles" {
  let params = fb_params()
  let sweep = @mechanisms.sweep_five_bar(
    params,
    crank2_deg=180.0,
    start_deg=-60.0,
    end_deg=60.0,
    steps=24,
  )
  assert_eq(sweep.errors.length(), 0)
  assert_eq(sweep.solutions.length(), 25)
  for solution in sweep.solutions {
    match @mechanisms.solve_five_bar(params, solution.crank1_deg, 180.0) {
      Ok(direct) => {
        assert_true(approx_eq(direct.px, solution.px, 1.0e-12))
        assert_true(approx_eq(direct.pz, solution.pz, 1.0e-12))
      }
      Err(e) => fail(e.message())
    }
  }
}

///|
test "reachability predicate agrees with the solver" {
  let params = fb_params()
  assert_true(@mechanisms.five_bar_reachable(params, 90.0, 90.0))
  let tight = @mechanisms.FiveBarParams::new(
    ax=0.0,
    az=0.0,
    ex=400.0,
    ez=0.0,
    crank1_len_mm=10.0,
    crank2_len_mm=10.0,
    coupler1_len_mm=10.0,
    coupler2_len_mm=10.0,
  )
  assert_false(@mechanisms.five_bar_reachable(tight, 0.0, 0.0))
}
