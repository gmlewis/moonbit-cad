///|
fn revolute_limit() -> @urdf.JointLimit {
  @urdf.JointLimit::new(
    effort=10.0,
    velocity=5.0,
    lower=Some(-@math.PI / 2.0),
    upper=Some(@math.PI / 2.0),
  )
}

///|
fn two_link_arm() -> @cad.Component {
  let base = @cad.Component::new("base")
    .add_body(@cad.BodyPart::box_mm("base_body", 100.0, 100.0, 20.0))
    .add_mate_mm_deg("shoulder", x=50.0)
  let arm = @cad.Component::new("arm")
    .add_body(@cad.BodyPart::box_mm("arm_body", 100.0, 20.0, 20.0, x_mm=50.0))
    .add_mate_mm_deg("tip", x=100.0)

  //
  base.attach(
    "shoulder_joint",
    parent_mate="shoulder",
    arm,
    child_mate="origin",
    spec=@cad.JointSpec::revolute(revolute_limit()),
  )
}

///|
test "two link robot has two links and one joint" {
  let robot = two_link_arm().to_robot()
  assert_eq(robot.links.length(), 2)
  assert_eq(robot.links[0].name, "base")
  assert_eq(robot.links[1].name, "arm")
  assert_eq(robot.joints.length(), 1)
  assert_false(robot.has_errors())
  assert_eq(robot.joints[0].name, "shoulder_joint")
  assert_eq(robot.joints[0].parent, "base")
  assert_eq(robot.joints[0].child, "arm")
  // The joint sits at the parent mate, 50 mm along +X.
  assert_true((robot.joints[0].origin.xyz.0 - 0.05).abs() < 1.0e-9)
}

///|
test "primitive visuals are emitted per body" {
  let robot = two_link_arm().to_robot()
  let base = robot.get_link("base").unwrap()
  assert_eq(base.visuals.length(), 1)
  assert_true(base.inertial is Some(_))
  assert_eq(base.collisions.length(), 1)
}

///|
test "merge rigid folds bodies into one link" {
  let base = @cad.Component::new("base")
    .add_body(@cad.BodyPart::box_mm("base_body", 40.0, 40.0, 10.0))
    .add_mate_mm_deg("top", z=5.0)
  let bracket = @cad.Component::new("bracket").add_body(
    @cad.BodyPart::box_mm("bracket_body", 20.0, 20.0, 5.0),
  )
  let comp = base.attach(
    "merge_joint",
    parent_mate="top",
    bracket,
    spec=@cad.JointSpec::merge_rigid(),
  )
  let (links, joints, _) = comp.compile_links()
  assert_eq(links.length(), 1)
  assert_eq(joints.length(), 0)
  assert_eq(links[0].bodies.length(), 2)
  let robot = comp.to_robot()
  assert_eq(robot.links.length(), 1)
  assert_eq(robot.joints.length(), 0)
  assert_false(robot.has_errors())
  let merged_mass = robot.links[0].inertial.unwrap().mass
  let expected = base.bodies[0].inertial.mass + bracket.bodies[0].inertial.mass
  assert_true((merged_mass - expected).abs() < 1.0e-12)
  // The bracket body was moved up to the parent's top mate.
  let bbox = links[0].bodies[1].node.bounding_box()
  assert_true((bbox.4 - 2.5).abs() < 1.0e-9)
  assert_true((bbox.5 - 7.5).abs() < 1.0e-9)
}

///|
test "urdf bundle contains gltf meshes and step parts" {
  let comp = two_link_arm()
  let bundle = comp.to_urdf_bundle(package_name="testbot")
  assert_eq(bundle.package_name, "testbot")
  let gltf_paths : Array[String] = []
  let step_paths : Array[String] = []
  for asset in bundle.meshes {
    if asset.rel_path.has_suffix(".gltf") {
      gltf_paths.push(asset.rel_path)
      let text = @encoding/utf8.decode(asset.bytes)
      assert_true(text.contains("\"asset\""))
      assert_true(text.contains("\"2.0\""))
    } else if asset.rel_path.has_suffix(".step") {
      step_paths.push(asset.rel_path)
      let text = @encoding/utf8.decode(asset.bytes)
      assert_true(text.contains("ISO-10303-21;"))
    }
  }
  assert_eq(gltf_paths.length(), 2)
  assert_eq(step_paths.length(), 2)
  assert_true(gltf_paths.contains("meshes/base.gltf"))
  assert_true(gltf_paths.contains("meshes/arm.gltf"))
  assert_true(step_paths.contains("parts/base.step"))
  let xml = bundle.robot.to_urdf_xml()
  assert_true(xml.contains("package://testbot/meshes/base.gltf"))
  assert_true(xml.contains("scale=\"0.001 0.001 0.001\""))
}

///|
test "component loop constraints reach the robot in meters" {
  let comp = @cad.Component::new("base")
    .add_body(@cad.BodyPart::box_mm("base_body", 10.0, 10.0, 10.0))
    .add_loop_constraint(
      name="pivot_d",
      body1="base",
      anchor1=(10.0, 0.0, 0.0),
      body2="base",
      anchor2=(20.0, 0.0, 0.0),
    )
  let robot = comp.to_robot()
  assert_eq(robot.loop_constraints.length(), 1)
  let constraint = robot.loop_constraints[0]
  assert_eq(constraint.name, "pivot_d")
  assert_true((constraint.anchor1.0 - 0.01).abs() < 1.0e-12)
  assert_true((constraint.anchor2.0 - 0.02).abs() < 1.0e-12)
}

///|
test "link design returns bodies in local frame" {
  let comp = two_link_arm()
  assert_true(comp.link_design("base") is Some(_))
  assert_true(comp.link_design("missing") is None)
}

///|
test "robot_name names the exported robot and bundle, not the root link" {
  let comp = two_link_arm().with_robot_name("arm_robot")
  let robot = comp.to_robot()
  assert_eq(robot.name, "arm_robot")
  assert_eq(robot.links[0].name, "base")
  let bundle = comp.to_urdf_bundle()
  assert_eq(bundle.package_name, "arm_robot")
  assert_eq(bundle.robot.name, "arm_robot")
}

///|
test "with_collision_cylinder replaces body collisions" {
  let comp = @cad.Component::new("wheel")
    .add_body(@cad.BodyPart::box_mm("rim", 50.0, 50.0, 20.0))
    .add_body(@cad.BodyPart::box_mm("tire", 100.0, 100.0, 30.0))
    .with_collision_cylinder_mm(radius_mm=50.0, length_mm=20.0, rx_deg=90.0)
  let robot = comp.to_robot()
  let link = robot.get_link("wheel").unwrap()
  assert_eq(link.collisions.length(), 1)
  match link.collisions[0].geometry {
    @urdf.Geometry::Cylinder(radius, length) => {
      assert_true((radius - 0.05).abs() < 1.0e-9)
      assert_true((length - 0.02).abs() < 1.0e-9)
    }
    _ => fail("expected a cylinder collision")
  }
}

///|
test "bundle MJCF options follow the control bindings and home pose" {
  let mut comp = two_link_arm().add_control_binding(
    @cad.ControlBinding::new(
      "shoulder_joint",
      actuator="shoulder_drive",
      channel="can0:1",
    ),
  )
  comp = comp.with_robot_name("arm_robot")
  let positions : Map[String, Double] = Map([])
  positions.set("shoulder_joint", 0.5)
  let bundle = comp.to_urdf_bundle(joint_positions=positions)
  let options = bundle.mjcf_options.unwrap()
  assert_eq(options.actuators.length(), 1)
  assert_true(
    (options.home_qpos.get("shoulder_joint").unwrap() - 0.5).abs() < 1.0e-12,
  )
  assert_eq(options.default_damping, 0.5)
  assert_eq(options.default_armature, 0.01)
  assert_true(options.exclude_adjacent_contacts)
  assert_eq(bundle.robot.name, "arm_robot")
}
