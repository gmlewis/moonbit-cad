///|
fn make_revolute_arm(name : String) -> @cad.Component {
  @cad.Component::new(name).add_body(
    @cad.BodyPart::box_mm(name + "_body", 20.0, 10.0, 10.0),
  )
}

///|
fn make_joint_limit() -> @urdf.JointLimit {
  @urdf.JointLimit::new(
    lower=Some(-1.0),
    upper=Some(1.0),
    effort=10.0,
    velocity=2.0,
  )
}

///|
test "ros2 control yaml and pin map map every binding" {
  let mut base = @cad.Component::new("base")
    .add_body(@cad.BodyPart::box_mm("base_body", 20.0, 20.0, 10.0))
    .attach(
      "arm_joint",
      parent_mate="origin",
      make_revolute_arm("arm"),
      spec=@cad.JointSpec::revolute(make_joint_limit()),
    )
  base = base.add_control_binding(
    @cad.ControlBinding::new(
      "arm_joint",
      actuator="arm",
      channel="can0:1",
      gear_ratio=6.0,
      soft_lower=Some(-1.0),
      soft_upper=Some(1.0),
    ),
  )
  let yaml = base.to_ros2_control_yaml()
  assert_true(yaml.contains("joint_trajectory_controller"))
  assert_true(yaml.contains("\"arm_joint\""))
  assert_true(yaml.contains("channel: \"can0:1\""))
  assert_true(yaml.contains("gear_ratio: 6"))
  assert_true(yaml.contains("sensors:"))
  let csv = base.to_pin_map_csv()
  assert_true(csv.contains("\"joint\",\"actuator\""))
  assert_true(csv.contains("\"arm_joint\",\"arm\",\"can0:1\""))
  assert_eq(base.control_checks().length(), 0)
}

///|
test "control checks require a binding for every commandable joint" {
  let mut base = @cad.Component::new("base")
    .add_body(@cad.BodyPart::box_mm("base_body", 20.0, 20.0, 10.0))
    .attach(
      "arm_a_joint",
      parent_mate="origin",
      make_revolute_arm("arm_a"),
      spec=@cad.JointSpec::revolute(make_joint_limit()),
    )
    .attach(
      "arm_b_joint",
      parent_mate="origin",
      make_revolute_arm("arm_b"),
      spec=@cad.JointSpec::revolute(make_joint_limit()),
    )
  base = base.add_control_binding(
    @cad.ControlBinding::new("arm_a_joint", actuator="arm_a", channel="can0:1"),
  )
  let warnings = base.control_checks()
  let has = fn(needle : String) -> Bool {
    warnings.fold(init=false, fn(acc, warning) {
      acc || warning.contains(needle)
    })
  }
  assert_true(has("arm_b_joint' has no control binding"))
}

///|
test "control checks flag invalid bindings" {
  let mut base = @cad.Component::new("base")
    .add_body(@cad.BodyPart::box_mm("base_body", 20.0, 20.0, 10.0))
    .attach(
      "arm_joint",
      parent_mate="origin",
      make_revolute_arm("arm"),
      spec=@cad.JointSpec::revolute(make_joint_limit()),
    )
  base = base.add_control_binding(
    @cad.ControlBinding::new(
      "ghost_joint",
      actuator="missing_actuator",
      channel="can9:99",
      direction="sideways",
      gear_ratio=0.0,
      soft_lower=Some(2.0),
      soft_upper=Some(1.0),
      homing_input=Some("missing_port"),
    ),
  )
  let warnings = base.control_checks()
  let has = fn(needle : String) -> Bool {
    warnings.fold(init=false, fn(acc, warning) {
      acc || warning.contains(needle)
    })
  }
  assert_true(has("unknown joint 'ghost_joint'"))
  assert_true(has("unknown actuator 'missing_actuator'"))
  assert_true(has("has direction 'sideways'"))
  assert_true(has("has gear ratio 0"))
  assert_true(has("soft lower > upper"))
  assert_true(has("unknown homing input 'missing_port'"))
  assert_true(has("arm_joint' has no control binding"))
}

///|
test "forward kinematics rotates a commanded joint" {
  let base = @cad.Component::new("base")
    .add_body(@cad.BodyPart::box_mm("base_body", 20.0, 20.0, 10.0))
    .attach(
      "arm_joint",
      parent_mate="origin",
      make_revolute_arm("arm"),
      spec=@cad.JointSpec::revolute(make_joint_limit()),
    )
  let robot = base.to_robot()
  let at_zero : Map[String, Double] = Map([])
  let at_one : Map[String, Double] = Map([])
  at_one.set("arm_joint", 1.0)
  let t0 = robot.forward_kinematics(joint_positions=at_zero).get("arm").unwrap()
  let t1 = robot.forward_kinematics(joint_positions=at_one).get("arm").unwrap()
  let delta = (t1.rot.m00 - t0.rot.m00).abs() + (t1.rot.m01 - t0.rot.m01).abs()
  assert_true(delta > 0.1)
}

///|
test "firmware header lists bindings, pins, and sensors" {
  let header = build_test_component().firmware_header()
  assert_true(header.contains("MB_JOINT_COUNT 1"))
  assert_true(header.contains("MB_SENSOR_COUNT 1"))
  assert_true(header.contains("arm_joint"))
  assert_true(header.contains("can0:1"))
  assert_true(header.contains("1.0f"))
  assert_true(header.contains("microswitch"))
}

///|
test "control constants header and lqr model reflect the tree" {
  let base = analysis_arm(30.0).add_control_binding(
    @cad.ControlBinding::new(
      "arm_joint",
      actuator="arm",
      channel="can0:1",
      gear_ratio=6.0,
    ),
  )
  let header = base.control_params_header()
  assert_true(header.contains("#define ROBOT_TOTAL_MASS_KG 2.0f"))
  assert_true(header.contains("#define ROBOT_COM_X_M 0.5f"))
  assert_true(header.contains("#define ROBOT_IYY_KGM2"))
  assert_true(header.contains("#define ROBOT_GROUND_Z_M 0.0f"))
  assert_true(header.contains("#define ROBOT_JOINT_COUNT 1"))
  assert_true(header.contains("\"arm_joint\""))
  assert_true(header.contains("\"can0:1\""))
  assert_true(header.contains("6.0f"))
  assert_true(header.contains("30.0f"))

  let py = base.lqr_model_python()
  assert_true(py.contains("class RobotConstants"))
  assert_true(py.contains("total_mass_kg: float = 2.0"))
  assert_true(py.contains("ground_z_m: float = 0.0"))
  assert_true(py.contains("class JointConstants"))
  assert_true(py.contains("can_id=\"can0:1\""))
  assert_true(py.contains("def inverted_pendulum_AB"))
  assert_true(
    py.contains("return [[0.0, 1.0], [a, 0.0]], [[0.0], [1.0 / inertia]]"),
  )
}

///|
test "control constants list only commandable joints" {
  let header = analysis_arm(10.0).control_params_header()
  assert_true(header.contains("#define ROBOT_JOINT_COUNT 0"))
  assert_true(!header.contains("arm_joint"))
}

///|
fn lqr_fixture() -> @cad.Component {
  // Pitch about Y so the tip height (and CoM height) changes with joint angle.
  let arm_body = @cad.BodyPart::custom(
    "arm_body",
    @step_cad.Cuboid::new(1.0, 0.1, 0.1).with_name("arm_body"),
    @urdf.Inertial::from_box(
      1.0,
      0.1,
      0.1,
      mass=2.0,
      origin=@urdf.Origin::new(xyz=(0.5, 0.0, 0.0)),
    ),
  )
  let base = @cad.Component::new("lqr_base").add_mate_mm_deg(
    "joint",
    axis=(0.0, 1.0, 0.0),
  )
  let arm = @cad.Component::new("lqr_arm").add_body(arm_body)

  //
  base
  .attach(
    "arm_joint",
    parent_mate="joint",
    arm,
    child_mate="origin",
    spec=@cad.JointSpec::revolute(make_joint_limit()),
  )
  .with_analysis_poses([
    ("high", Map([("arm_joint", -@math.PI / 2.0)])),
    ("low", Map([("arm_joint", 0.0)])),
  ])
}

///|
test "control params header carries the LQR pose table" {
  let header = lqr_fixture().control_params_header()
  assert_true(header.contains("ROBOT_LQR_POSE_COUNT 2"))
  assert_true(header.contains("ROBOT_LQR_POSE_NAMES"))
  assert_true(header.contains("ROBOT_LQR_POSE_COM_HEIGHTS_M"))
  // Sorted by height: low before high.
  let low_at = header.find("\"low\"").unwrap()
  let high_at = header.find("\"high\"").unwrap()
  assert_true(low_at < high_at)
  // Existing ABI is untouched.
  assert_true(header.contains("#define ROBOT_JOINT_COUNT"))
}

///|
test "lqr model embeds a pose table and k_at_height" {
  let py = lqr_fixture().lqr_model_python()
  assert_true(py.contains("POSES = ("))
  assert_true(py.contains("(\"low\","))
  assert_true(py.contains("(\"high\","))
  assert_true(py.contains("def k_at_height(com_height_m):"))
  assert_true(py.contains("if len(POSES) == 1:"))
  // Generated module is deterministic for the same input.
  assert_eq(py, lqr_fixture().lqr_model_python())
}

///|
test "lqr poses are sorted by height and carry finite gains" {
  let poses = lqr_fixture().lqr_poses()
  assert_eq(poses.length(), 2)
  assert_true(poses[0].com_height_m <= poses[1].com_height_m)
  assert_eq(poses[0].name, "low")
  assert_eq(poses[1].name, "high")
  for pose in poses {
    assert_true(pose.k_theta > 0.0)
    assert_true(pose.k_theta_dot > 0.0)
  }
}

///|
test "default component emits a single-pose fallback" {
  let header = analysis_arm(30.0).control_params_header()
  assert_true(header.contains("ROBOT_LQR_POSE_COUNT 1"))
  let py = analysis_arm(30.0).lqr_model_python()
  assert_true(py.contains("POSES = ("))
  assert_true(py.contains("(\"default\","))
}

///|
test "lqr model k_at_height implements the documented interpolation contract" {
  let py = lqr_fixture().lqr_model_python()
  for
    expected in [
      "if len(POSES) == 0:", "raise ValueError(\"no LQR operating points were generated\")",
      "if len(POSES) == 1:", "return POSES[0][2]", "first, last = POSES[0], POSES[-1]",
      "if com_height_m <= first[1]:", "return first[2]", "if com_height_m >= last[1]:",
      "return last[2]", "for lo, hi in zip(POSES, POSES[1:]):", "span = hi[1] - lo[1]",
      "t = 0.0 if span <= 0.0 else (com_height_m - lo[1]) / span", "return tuple(a + t * (b - a) for a, b in zip(lo[2], hi[2]))",
    ] {
    assert_true(py.contains(expected))
  }
  assert_true(py.contains("(\"low\","))
  assert_true(py.contains("(\"high\","))
  let single = analysis_arm(30.0).lqr_model_python()
  assert_true(single.contains("if len(POSES) == 1:"))
  assert_true(single.contains("(\"default\","))
}
