///|
fn two_link_motion_fixture() -> @cad.Component {
  let arm = @cad.Component::new("arm")
    .add_body(@cad.BodyPart::box_mm("beam", 100.0, 20.0, 20.0, x_mm=50.0))
    .add_mate_mm_deg("pivot")
  let base = @cad.Component::new("base")
    .add_body(@cad.BodyPart::box_mm("stand", 40.0, 40.0, 40.0))
    .add_mate_mm_deg("hinge", z=20.0)
    .attach(
      "arm_joint",
      parent_mate="hinge",
      arm,
      child_mate="pivot",
      spec=@cad.JointSpec::revolute_deg(
        lower_deg=-90.0,
        upper_deg=90.0,
        effort=10.0,
        velocity=5.0,
      ),
    )
    .add_control_binding(
      @cad.ControlBinding::new(
        "arm_joint",
        actuator="arm_motor",
        gear_ratio=1.0,
      ),
    )
    .with_rl_task(@cad.RlTaskSpec::new(hip_joints=["arm_joint"]))

  //
  base
}

///|
test "with_motion and with_motions preserve immutability and serialize json" {
  let base = @cad.Component::new("spinner").add_body(
    @cad.BodyPart::cylinder_mm("disk", 40.0, 10.0),
  )
  let clip = @cad.MotionClip::from_callback(
    name="spin",
    label="Spin",
    description="Continuous Z spin",
    duration_s=2.0,
    fps=10,
    fn(t) {
      @cad.MotionSample::empty().with_part(
        @cad.MotionPartTransform::rotation_about(
          "spinner_disk",
          angle_rad=t * 3.141592653589793,
        ),
      )
    },
  )

  //
  let animated = base.with_motion(clip)
  assert_eq(base.motions().length(), 0)
  assert_eq(animated.motions().length(), 1)
  assert_eq(animated.motions().keys().collect(), ["spin"])
  assert_true(animated.motions().get("spin") is Some(_))

  // Duplicate name overwrites cleanly, preserves insertion order, and returned
  // map is a shallow copy.
  let clip2 = @cad.MotionClip::from_joints(
    name="wobble",
    label="Wobble",
    duration_s=1.0,
    fps=4,
    fn(t) { Map([("q", t)]) },
  )
  let updated_spin = @cad.MotionClip::from_joints(
    name="spin",
    label="Spin v2",
    duration_s=1.0,
    fps=4,
    fn(t) { Map([("q", t * 2.0)]) },
  )
  let both = animated.with_motions([clip2, updated_spin])
  let copy_map = both.motions()
  assert_eq(copy_map.keys().collect(), ["spin", "wobble"])
  assert_eq(copy_map.get("spin").unwrap().label(), "Spin v2")
  copy_map.remove("spin")
  assert_eq(both.motions().keys().collect(), ["spin", "wobble"])

  //
  let json_text = animated.motions_json()
  assert_true(json_text.contains("\"schema\": \"gmlewis/step/motions@1\""))
  assert_true(json_text.contains("\"component\": \"spinner\""))
  assert_true(json_text.contains("\"name\": \"spin\""))
  assert_true(json_text.contains("\"spinner_disk\""))
}

///|
test "with_joint_motion bakes link prefix transforms and preserves joints" {
  let base = two_link_motion_fixture()
  let sweep = @cad.MotionClip::from_joints(
    name="sweep",
    label="Arm Sweep",
    description="Sweep the arm joint to 90 degrees",
    duration_s=1.0,
    fps=4,
    fn(t) { Map([("arm_joint", t * 1.5707963267948966)]) },
  )

  //
  let animated = base.with_joint_motion(sweep)
  assert_eq(animated.motions().keys().collect(), ["sweep"])
  let baked = animated.motions().get("sweep").unwrap()
  let sample = baked.evaluate(1.0)
  assert_eq(sample.joints.get("arm_joint"), Some(1.5707963267948966))
  assert_eq(sample.parts.length(), 1)
  assert_eq(sample.parts[0].target, "arm_")
  assert_eq(sample.parts[0].match_mode, @cad.MotionMatchMode::Prefix)
  assert_eq(sample.parts[0].pivot_mode, @cad.MotionPivotMode::World)

  //
  let json_text = animated.motions_json()
  assert_true(json_text.contains("\"arm_\""))
  assert_true(json_text.contains("\"prefix\""))
  assert_true(json_text.contains("\"arm_joint\""))
}

///|
test "rl_task_json includes motion_names and optional motions_path" {
  let base = two_link_motion_fixture()
  let plain_json = base.rl_task_json()
  assert_true(plain_json.contains("\"motion_names\":[]"))
  assert_false(plain_json.contains("\"motions_path\""))

  //
  let sweep = @cad.MotionClip::from_joints(
    name="sweep",
    duration_s=1.0,
    fps=4,
    fn(t) { Map([("arm_joint", t * 0.5)]) },
  )
  let animated = base.with_joint_motion(sweep)
  let animated_json = animated.rl_task_json()
  assert_true(animated_json.contains("\"motion_names\":[\"sweep\"]"))
  assert_true(animated_json.contains("\"motions_path\":\"motions.json\""))
}

///|
test "to_urdf_bundle and build_package_files include motions.json and MJCF keyframes" {
  let base = two_link_motion_fixture()
  let plain_bundle = base.to_urdf_bundle(include_step_parts=false)
  assert_true(plain_bundle.motions_json() is None)

  //
  let sweep = @cad.MotionClip::from_joints(
    name="sweep",
    duration_s=1.0,
    fps=4,
    fn(t) { Map([("arm_joint", t * 0.5)]) },
  )
  let animated = base.with_joint_motion(sweep)
  let bundle = animated.to_urdf_bundle(include_step_parts=false)
  assert_true(bundle.motions_json() is Some(_))

  //
  let bundle_files = bundle.files()
  let mut has_motions_file = false
  let mut mjcf_text = ""
  for entry in bundle_files {
    let (rel_path, bytes) = entry
    if rel_path == "motions.json" {
      has_motions_file = true
    } else if rel_path.has_prefix("mjcf/") && rel_path.has_suffix(".xml") {
      mjcf_text = @encoding/utf8.decode(bytes) catch { _ => "" }
    }
  }
  assert_true(has_motions_file)
  assert_true(mjcf_text.contains("<keyframe>"))
  assert_true(mjcf_text.contains("sweep_"))

  //
  let pkg_files = animated.build_package_files()
  assert_true(pkg_files.iter().any(fn(f) { f.path == "motions.json" }))
  let plain_pkg_files = base.build_package_files()
  assert_false(plain_pkg_files.iter().any(fn(f) { f.path == "motions.json" }))
}
