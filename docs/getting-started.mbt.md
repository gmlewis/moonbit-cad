# Getting started with gmlewis/cad

This guide takes you from an empty module to a two-part assembly with a
moving joint, then to a build package you can inspect. It needs only the
MoonBit toolchain: no CAD kernel, no Python, no viewer SDK.

Every model in this repository is a theoretical design. No part has been
fabricated, assembled, or physically validated; the STEP, URDF, glTF, BOM and
assembly output describes a proposed design.

The MoonBit in this guide is compiled and run by `moon test`, so it cannot
drift away from the API.

## 1. Install the toolchain and create a module

Install `moon`, `moonc`, and `moonrun` with the instructions at
[moonbitlang.com](https://www.moonbitlang.com/download/). Then create a module
and add this library:

```bash
moon new cad-playground
cd cad-playground
moon add gmlewis/cad
```

`moon new` writes a `moon.mod` and a placeholder `src` package. Two edits turn
it into a CAD module: set `preferred_target = "native"` in `moon.mod`, and
replace `src/moon.pkg` with

```text
import {
  "gmlewis/cad",
}

pkgtype(kind: "executable")
```

The `gmlewis/cad` dependency arrives with `gmlewis/step` and `gmlewis/urdf`
already resolved, so `src/moon.pkg` names only the package you import directly.
The repository README's Quick start is the same recipe; the rest of this guide
replaces the placeholder program one section at a time.

## 2. A first body and a STEP file

A `Component` is one reusable module: bodies, named mates, and the parts
attached to them. Bodies come from constructors such as `box_mm`,
`cylinder_mm`, `tube_mm`, `extruded_sketch_mm`, `extruded_profile_mm`, and
`imported_step`. Compiling a component to STEP is one call, and the result is
a string.

```mbt check
///|
/// The whole program: one body, exported as one STEP document.
fn bracket() -> String {
  @cad.Component::new("bracket", description="first part")
  .add_body(@cad.BodyPart::box_mm("block", 40.0, 30.0, 20.0))
  .to_step_file()
}

///|
test "the first body is one STEP document" {
  let step = bracket()
  assert_true(step.contains("ISO-10303-21;"))
  assert_true(step.contains("END-ISO-10303-21;"))
  assert_true(step.contains("bracket"))
}
```

In `src/main.mbt` that builder plus a one-line entry point is the program:

`fn main { println(bracket()) }`

Run it with `moon run src > bracket.step`, which leaves a flat ISO 10303-21
file that any STEP viewer or CAD package opens. The file holds one analytic
solid; nothing needed trimming, so nothing was deferred.

A sketch extrudes into a body the same way, which is the shortest route to a
part that is not a box:

```mbt check
///|
test "a sketched profile is a body too" {
  let sketch = @step_cad.Sketch2D::rounded_rect(80.0, 50.0, 8.0).with_hole_circle(
    0.0,
    0.0,
    diam=6.0,
  )
  let body = @cad.BodyPart::extruded_sketch_mm(
    "plate",
    sketch,
    @step_cad.Plane::XY,
    6.0,
  )
  let (x0, x1, _y0, _y1, z0, z1) = body.node.bounding_box()
  assert_true(x1 - x0 > 0.0)
  assert_true(z1 - z0 > 0.0)
}
```

## 3. A second body and a mate

`attach` joins a child component to a named mate on the parent:
`parent_mate~` names the frame on the parent, `child_mate~` names the frame on
the child, and the child's frame is snapped onto the parent's. The joint kind
is a `JointSpec`; `JointSpec::fixed()` emits a fixed URDF joint, while
`JointSpec::merge_rigid()` folds the child's bodies into the parent link and
emits no joint at all.

The rule that keeps assemblies predictable: put every mate origin on the
contact plane it represents — a bore's mouth, a shaft's tip, a pad's top face —
with zero offset and zero twist. Then a snap with no extra parameters lands
the part in its final pose, and the mate definition, not the call site, holds
the geometry.

The example below is a plate with a raised pad and a bracket that stands on
the pad. The arithmetic that makes the default snap correct sits in the
comments beside the numbers:

```mbt check
///|
fn pad_assembly() -> @cad.Component {
  // The plate is centered on its own origin: 60 x 40 x 6 spans z = -3..3.
  let base = @cad.Component::new("base", description="mounting plate")
    .add_body(@cad.BodyPart::box_mm("plate", 60.0, 40.0, 6.0))
    // The pad sits on the plate: 20 x 20 x 4 centered at z = 5 spans z = 3..7.
    .add_body(@cad.BodyPart::box_mm("pad", 20.0, 20.0, 4.0, z_mm=5.0))
    // The mate origin is the pad's top contact face, not the plate's.
    .add_mate_mm_deg("pad_face", z=7.0)
  let bracket = @cad.Component::new("bracket")
    // The arm is centered: 30 x 12 x 8 spans z = -4..4 in its own frame.
    .add_body(@cad.BodyPart::box_mm("arm", 30.0, 12.0, 8.0))
    // Its contact face is its bottom face, so the mate goes there.
    .add_mate_mm_deg("bottom", z=-4.0, axis=(0.0, 0.0, 1.0))
  base.attach(
    "bracket_mount",
    parent_mate="pad_face",
    bracket,
    child_mate="bottom",
  )
}

///|
/// Finds a placed body by the name the compiler gives it:
/// `<component>_<body>`.
fn body_box(
  design : @step_cad.Design,
  name : String,
) -> (Double, Double, Double, Double, Double, Double)? {
  for node in design.nodes {
    if node.name == name {
      return Some(node.bounding_box())
    }
  }
  None
}

///|
test "the mate origins land the bracket on the pad" {
  let design = pad_assembly().to_design()
  let (_, _, _, _, z0, z1) = body_box(design, "bracket_arm").unwrap()
  // The arm's bottom face is on the pad face at z = 7, so it spans 7..15.
  assert_true((z0 - 7.0).abs() < 1.0e-9)
  assert_true((z1 - 15.0).abs() < 1.0e-9)
  // The default spec is a fixed joint, so the two parts keep that pose.
  assert_true(
    pad_assembly().to_robot().to_urdf_xml().contains("type=\"fixed\""),
  )
}
```

If the bracket had landed in the wrong place, the repair would be to move the
mate origin to the real contact face, not to pass an offset to `attach`. An
offset at the call site hides which face the part is meant to bolt to.

## 4. A joint that moves

`JointSpec::revolute_deg` takes degree limits and the effort and velocity a
motor can supply, and the compiler converts the limits to radians for URDF.
The joint frame is the parent mate, and the joint axis is that mate's axis, so
the hinge behaves the way the mate says it should.

```mbt check
///|
fn hinged_lid() -> @cad.Component {
  // The chest is centered: 80 x 60 x 30 spans z = -15..15.
  let chest = @cad.Component::new("chest")
    .add_body(@cad.BodyPart::box_mm("shell", 80.0, 60.0, 30.0))
    // The hinge line runs along +Y at the top rear edge.
    .add_mate_mm_deg("hinge", y=30.0, z=15.0, axis=(0.0, 1.0, 0.0))
  let lid = @cad.Component::new("lid")
    // The panel is centered: 80 x 60 x 3 spans z = -1.5..1.5.
    .add_body(@cad.BodyPart::box_mm("panel", 80.0, 60.0, 3.0))
    // Its hinge mate is the panel's bottom face at the same edge.
    .add_mate_mm_deg("hinge", y=30.0, z=-1.5, axis=(0.0, 1.0, 0.0))
  chest.attach(
    "lid_hinge",
    parent_mate="hinge",
    lid,
    child_mate="hinge",
    spec=@cad.JointSpec::revolute_deg(
      lower_deg=0.0,
      upper_deg=110.0,
      effort=2.0,
      velocity=3.0,
    ),
  )
}

///|
test "the revolute joint reaches the URDF as a limited revolute" {
  let xml = hinged_lid().to_robot().to_urdf_xml()
  assert_true(xml.contains("<joint name=\"lid_hinge\" type=\"revolute\">"))
  assert_true(xml.contains("<axis xyz=\"0 1 0\"/>"))
  // 110 degrees, in radians, as the URDF limit element states it.
  assert_true(xml.contains("lower=\"0\" upper=\"1.91986"))
}
```

The `<origin>` of that joint is the parent mate frame, `<axis>` is the mate
axis, and `<limit>` carries the converted bounds with `effort` and `velocity`
passed through. A joint the model cannot move is a `JointSpec::fixed()`; one
that turns without stops is `JointSpec::continuous_limit(effort~, velocity~)`.

## 5. What the library trims, and what it does not

The library authors exact analytic B-Rep and deterministic text. Its flat STEP
writer concatenates the faces of a boolean's children rather than trimming
them, and its mass properties are analytic where the shape family is analytic.
Ask it to author a bracket, a gearbox, a mate frame, or a fastener and write
STEP, and it answers alone. Trimming and evaluation, real blend surfaces,
repair of a vendor solid, exact interference, drawings, and stress results are
the engine's work, because each needs a kernel that the library does not
contain. The [architecture note](architecture.md) names those tools and the
layer boundaries they sit behind.

When you do want the flat, trimmed B-Rep, use the one-command headless
`--bake`: it runs the OCCT/OCP evaluator (`scripts/csg_eval.py`) and needs only
Python OCP (`cadquery-ocp`), never SolidCraft:

```bash
./run-example.sh 02 --bake /tmp/baked.step
```

## 6. A build package you can inspect

The example CLI turns any component into a package: posed STEP, URDF, glTF,
BOM, assembly steps, fastener torque table, control files, printable parts,
and one JSON summary. Example 02 in this repository is the shortest way to see
the whole set:

```bash
./run-example.sh 02 --package /tmp/build-02
```

Three flags answer three different questions about the same design.

`--check` asks whether the design is self-consistent: it runs the assembly,
hardware, control, harness, and wiring checks and prints one `warning:` line
per problem plus a count. Warnings do not change the exit status; design
errors do.

```bash
./run-example.sh 02 --check
```

`--analyze` asks what the machine weighs and whether it can hold itself up: a
whole-robot statics table with total mass, center of mass, inertia, the static
torque at every joint, and the margin against the rated effort, evaluated at
the requested joint positions.

```bash
./run-example.sh 02 --analyze
```

`--inspect-json` asks for the same facts as one deterministic JSON document on
stdout, which `--package` also writes to `inspect.json`: mass, pose, torque
margins, printable parts with bed fit, the conservative interference summary,
and an `analysis` block that names the assumptions behind the numbers.

```bash
./run-example.sh 02 --inspect-json
```

Every example exits `0` on success, `1` when a design check, validation, or
file step fails, and `2` on a usage error such as an unknown flag. Add
`--json-errors` to replace the `error: …` prose on stderr with one
machine-readable failure line carrying a stable code, so a script can branch
on the code instead of the message.

## 7. Where next

- **Example 02**,
  [`02-planetary-actuator`](../examples/02-planetary-actuator/README.md), is a
  complete motorized actuator: a motorized gearbox, a joint, a BOM, and a build
  package. It is the reference for how the pieces in this guide scale up.
- **The architecture note**, [`architecture.md`](architecture.md), names the
  tools that do the work the library leaves to the engine.
- **The cheat sheet for coding agents.** A one-page summary of the builder API,
  compilers, mate and joint conventions, and the shared flags is written for an
  agent working in this checkout rather than for a person learning CAD; the
  handbook for that audience, [`AGENTS.md`](../AGENTS.md), points at it.
