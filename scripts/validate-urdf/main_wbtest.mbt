///|
fn valid_urdf() -> String {
  let lines = [
    "<?xml version=\"1.0\"?>", "<robot name=\"demo\">", "  <link name=\"base\">",
    "    <inertial>", "      <origin xyz=\"0 0 0\" rpy=\"0 0 0\"/>", "      <mass value=\"1\"/>",
    "      <inertia ixx=\"1\" ixy=\"0\" ixz=\"0\" iyy=\"1\" iyz=\"0\" izz=\"1\"/>",
    "    </inertial>", "    <visual>", "      <geometry><box size=\"0.1 0.1 0.1\"/></geometry>",
    "      <material name=\"red\"><color rgba=\"1 0 0 1\"/></material>", "    </visual>",
    "    <collision>", "      <geometry><box size=\"0.1 0.1 0.1\"/></geometry>",
    "    </collision>", "  </link>", "  <link name=\"arm\">", "    <inertial>", "      <mass value=\"0.5\"/>",
    "      <inertia ixx=\"0.1\" ixy=\"0\" ixz=\"0\" iyy=\"0.1\" iyz=\"0\" izz=\"0.1\"/>",
    "    </inertial>", "  </link>", "  <joint name=\"j\" type=\"revolute\">", "    <origin xyz=\"0 0 0\" rpy=\"0 0 0\"/>",
    "    <parent link=\"base\"/>", "    <child link=\"arm\"/>", "    <axis xyz=\"0 0 1\"/>",
    "    <limit lower=\"-1\" upper=\"1\" effort=\"1\" velocity=\"1\"/>", "  </joint>",
    "</robot>",
  ]
  lines.join("\n") + "\n"
}

///|
fn find_check(result : ValidationResult, name : String) -> Check? {
  for c in result.checks {
    if c.name == name {
      return Some(c)
    }
  }
  None
}

///|
test "valid urdf passes" {
  let result = validate_text_sync(valid_urdf())
  assert_true(result.is_ok())
  assert_true(find_check(result, "xml_syntax") is Some(_))
  assert_true(find_check(result, "links") is Some(_))
  assert_true(find_check(result, "joints") is Some(_))
  assert_true(find_check(result, "topology") is Some(_))
}

///|
test "loop constraint comment is ignored" {
  let text = valid_urdf().replace(
    old="</robot>",
    new="  <!-- loop_constraint: pivot_d body1=arm anchor1=0.1 0 0 body2=base anchor2=0.05 0 0 -->\n</robot>",
  )
  let result = validate_text_sync(text)
  assert_true(result.is_ok())
}

///|
test "malformed xml fails xml_syntax" {
  let result = validate_text_sync("<robot name=\"r\"><link></robot>")
  assert_false(result.is_ok())
  assert_false(find_check(result, "xml_syntax").unwrap().ok)
}

///|
test "missing robot name fails xml_syntax" {
  let result = validate_text_sync("<robot><link name=\"a\"/></robot>")
  assert_false(result.is_ok())
  assert_false(find_check(result, "xml_syntax").unwrap().ok)
}

///|
test "duplicate link names fail links" {
  let text = valid_urdf().replace(
    old="<link name=\"arm\">",
    new="<link name=\"base\">",
  )
  let result = validate_text_sync(text)
  assert_false(find_check(result, "links").unwrap().ok)
}

///|
test "invalid inertia triangle inequality fails links" {
  let text = valid_urdf().replace(
    old="ixx=\"0.1\" ixy=\"0\" ixz=\"0\" iyy=\"0.1\" iyz=\"0\" izz=\"0.1\"",
    new="ixx=\"0.1\" ixy=\"0\" ixz=\"0\" iyy=\"0.1\" iyz=\"0\" izz=\"5\"",
  )
  let result = validate_text_sync(text)
  assert_false(find_check(result, "links").unwrap().ok)
}

///|
test "unknown joint parent fails joints" {
  let text = valid_urdf().replace(
    old="<parent link=\"base\"/>",
    new="<parent link=\"ghost\"/>",
  )
  let result = validate_text_sync(text)
  assert_false(find_check(result, "joints").unwrap().ok)
}

///|
test "zero axis fails joints" {
  let text = valid_urdf().replace(
    old="<axis xyz=\"0 0 1\"/>",
    new="<axis xyz=\"0 0 0\"/>",
  )
  let result = validate_text_sync(text)
  assert_false(find_check(result, "joints").unwrap().ok)
}

///|
test "missing limit on revolute fails joints" {
  let text = valid_urdf().replace(
    old="<limit lower=\"-1\" upper=\"1\" effort=\"1\" velocity=\"1\"/>",
    new="",
  )
  let result = validate_text_sync(text)
  assert_false(find_check(result, "joints").unwrap().ok)
}

///|
test "two roots fail topology" {
  let text = "<?xml version=\"1.0\"?>\n<robot name=\"split\">\n  <link name=\"a\"/>\n  <link name=\"b\"/>\n</robot>\n"
  let result = validate_text_sync(text)
  assert_false(find_check(result, "topology").unwrap().ok)
}

///|
test "cycle fails topology" {
  let text = valid_urdf().replace(
    old="<child link=\"arm\"/>",
    new="<child link=\"base\"/>",
  )
  let result = validate_text_sync(text)
  assert_false(find_check(result, "topology").unwrap().ok)
}

///|
test "resolve_mesh handles package, absolute, and relative paths" {
  assert_eq(
    resolve_mesh("package://pkg/meshes/a.gltf", "/tmp/x/urdf", None),
    "/tmp/x/meshes/a.gltf",
  )
  assert_eq(
    resolve_mesh("package://pkg/meshes/a.gltf", "/tmp/x/urdf", Some("/opt/pkg")),
    "/opt/pkg/meshes/a.gltf",
  )
  assert_eq(resolve_mesh("/abs/a.stl", "/tmp/x/urdf", None), "/abs/a.stl")
  assert_eq(
    resolve_mesh("meshes/a.stl", "/tmp/x/urdf", None),
    "/tmp/x/urdf/meshes/a.stl",
  )
}

///|
async test "mesh check passes when present and fails when missing" {
  let tmp = @fs.tmpdir(prefix="validate-urdf-test-")
  let urdf_dir = tmp + "/urdf"
  let mesh_dir = tmp + "/meshes"
  @fs.mkdir(urdf_dir, recursive=true, allow_exist=true)
  @fs.mkdir(mesh_dir, recursive=true, allow_exist=true)
  let mesh_path = mesh_dir + "/a.gltf"
  @fs.write_file(mesh_path, "{}", create_mode=CreateOrTruncate)
  let text = valid_urdf().replace(
    old="<geometry><box size=\"0.1 0.1 0.1\"/></geometry>",
    new="<geometry><mesh filename=\"package://pkg/meshes/a.gltf\"/></geometry>",
  )
  let urdf_path = urdf_dir + "/demo.urdf"
  @fs.write_file(urdf_path, text, create_mode=CreateOrTruncate)
  let good = validate_file(
    urdf_path,
    check_mesh_files=true,
    package_root=Some(tmp),
  )
  assert_true(good.is_ok())
  @fs.remove(mesh_path, allow_missing=true)
  let bad = validate_file(
    urdf_path,
    check_mesh_files=true,
    package_root=Some(tmp),
  )
  assert_false(find_check(bad, "meshes").unwrap().ok)
  @fs.rmdir(tmp, recursive=true, allow_missing=true)
}
