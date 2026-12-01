///|
fn truck_params() -> @mechanisms.AckermannParams {
  @mechanisms.AckermannParams::new(
    wheelbase_mm=2800.0,
    track_mm=1600.0,
    arm_length_mm=120.0,
    arm_angle_deg=10.0,
  )
}

///|
test "straight ahead is zero steer and zero rack travel" {
  let huge = 1.0e15
  match @mechanisms.ackermann_turn(truck_params(), huge) {
    Ok(sol) => {
      assert_true(sol.inner_deg.abs() < 1.0e-6)
      assert_true(sol.outer_deg.abs() < 1.0e-6)
      assert_true(sol.rack_mm.abs() < 1.0e-9)
    }
    Err(e) => fail(e.message())
  }
}

///|
test "inner wheel always steers more than the outer wheel" {
  let params = truck_params()
  for radius in [5.0e3, 8.0e3, 12.0e3, 25.0e3, 100.0e3] {
    match @mechanisms.ackermann_turn(params, radius) {
      Ok(sol) => {
        assert_true(sol.inner_deg > sol.outer_deg)
        assert_true(sol.outer_deg > 0.0)
      }
      Err(e) => fail(e.message())
    }
  }
}

///|
test "ackermann solution matches bicycle-model closed forms" {
  let params = truck_params()
  let radius = 10.0e3
  match @mechanisms.ackermann_turn(params, radius) {
    Ok(sol) => {
      let half_track = params.track_mm / 2.0
      let expected_inner = @math.atan(
          params.wheelbase_mm / (radius - half_track),
        ) *
        180.0 /
        @math.PI
      let expected_outer = @math.atan(
          params.wheelbase_mm / (radius + half_track),
        ) *
        180.0 /
        @math.PI
      assert_true(approx_eq(sol.inner_deg, expected_inner, 1.0e-9))
      assert_true(approx_eq(sol.outer_deg, expected_outer, 1.0e-9))
    }
    Err(e) => fail(e.message())
  }
}

///|
test "turn radius round-trips through both wheel angles" {
  let params = truck_params()
  let radius = 12.0e3
  match @mechanisms.ackermann_turn(params, radius) {
    Ok(sol) => {
      let half_track = params.track_mm / 2.0
      let inner_rad = sol.inner_deg * @math.PI / 180.0
      let outer_rad = sol.outer_deg * @math.PI / 180.0
      let from_inner = params.wheelbase_mm / @math.tan(inner_rad) + half_track
      let from_outer = params.wheelbase_mm / @math.tan(outer_rad) - half_track
      assert_true(approx_eq(from_inner, radius, 1.0e-6))
      assert_true(approx_eq(from_outer, radius, 1.0e-6))
    }
    Err(e) => fail(e.message())
  }
}

///|
test "right turn mirrors left turn" {
  let params = truck_params()
  match
    (
      @mechanisms.ackermann_turn(params, 10.0e3),
      @mechanisms.ackermann_turn(params, -10.0e3),
    ) {
    (Ok(left), Ok(right)) => {
      assert_true(approx_eq(left.inner_deg, right.inner_deg, 1.0e-12))
      assert_true(approx_eq(left.outer_deg, right.outer_deg, 1.0e-12))
      assert_true(approx_eq(left.rack_mm, -right.rack_mm, 1.0e-12))
    }
    _ => fail("expected both turns to solve")
  }
}

///|
test "ideal arm angle equalizes tie-rod travel" {
  let params = truck_params()
  let radius = 8.0e3
  let ideal = match params.ackermann_arm_angle_deg(radius) {
    Ok(deg) => deg
    Err(e) => fail(e.message())
  }
  let tuned = @mechanisms.AckermannParams::new(
    wheelbase_mm=params.wheelbase_mm,
    track_mm=params.track_mm,
    arm_length_mm=params.arm_length_mm,
    arm_angle_deg=ideal,
  )
  match @mechanisms.ackermann_turn(tuned, radius) {
    Ok(sol) => {
      let half_track = params.track_mm / 2.0
      assert_true(half_track > 0.0)
      let inner = sol.inner_deg * @math.PI / 180.0
      let outer = sol.outer_deg * @math.PI / 180.0
      let alpha = ideal * @math.PI / 180.0
      let travel = fn(delta : Double) -> Double {
        params.arm_length_mm *
        (@math.sin(alpha + delta) - @math.sin(alpha)).abs()
      }
      assert_true(approx_eq(travel(inner), travel(outer), 1.0e-9))
      // The same travel is what the rack reports.
      assert_true(approx_eq(sol.rack_mm, travel(inner), 1.0e-9))
    }
    Err(e) => fail(e.message())
  }
}

///|
test "rack travel grows monotonically as the turn tightens" {
  let params = truck_params()
  let mut previous = 0.0
  for radius in [1.0e5, 3.0e4, 1.5e4, 9.0e3, 6.0e3] {
    match @mechanisms.ackermann_turn(params, radius) {
      Ok(sol) => {
        assert_true(sol.rack_mm > previous)
        previous = sol.rack_mm
      }
      Err(e) => fail(e.message())
    }
  }
}

///|
test "turns tighter than half the track are rejected" {
  let params = truck_params()
  match @mechanisms.ackermann_turn(params, 800.0) {
    Err(@mechanisms.AckermannError::TurnTooTight(_)) => ()
    _ => fail("expected TurnTooTight")
  }
  match @mechanisms.ackermann_turn(params, -800.0) {
    Err(@mechanisms.AckermannError::TurnTooTight(_)) => ()
    _ => fail("expected TurnTooTight")
  }
}

///|
test "invalid geometry is rejected" {
  let bad = @mechanisms.AckermannParams::new(
    wheelbase_mm=0.0,
    track_mm=1600.0,
    arm_length_mm=120.0,
  )
  match @mechanisms.ackermann_turn(bad, 10.0e3) {
    Err(@mechanisms.AckermannError::InvalidGeometry(_)) => ()
    _ => fail("expected InvalidGeometry")
  }
  let bad_arm = @mechanisms.AckermannParams::new(
    wheelbase_mm=2800.0,
    track_mm=1600.0,
    arm_length_mm=0.0,
  )
  match @mechanisms.ackermann_turn(bad_arm, 10.0e3) {
    Err(@mechanisms.AckermannError::InvalidGeometry(_)) => ()
    _ => fail("expected InvalidGeometry")
  }
}

///|
test "error equality and messages are stable" {
  let a = @mechanisms.AckermannError::TurnTooTight("too tight")
  let b = @mechanisms.AckermannError::TurnTooTight("too tight")
  let c = @mechanisms.AckermannError::InvalidGeometry("bad")
  assert_eq(a, b)
  assert_true(a != c)
  assert_true(a.message().contains("too tight"))
  assert_true("\{a}".contains("too tight"))
}

///|
test "arm angle helper matches the ackermann condition" {
  let params = truck_params()
  let radius = 10.0e3
  let sol = match @mechanisms.ackermann_turn(params, radius) {
    Ok(s) => s
    Err(e) => fail(e.message())
  }
  let alpha = match params.ackermann_arm_angle_deg(radius) {
    Ok(a) => a
    Err(e) => fail(e.message())
  }
  let expected = 90.0 - (sol.inner_deg + sol.outer_deg) / 2.0
  assert_true(approx_eq(alpha, expected, 1.0e-12))
  // Sanity: the equal-travel solution is a steep rake in this model.
  assert_true(alpha > 0.0 && alpha < 90.0)
}
