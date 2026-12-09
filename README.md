# gmlewis/cad (MoonBit)

![moonbit step mascot](assets/moonbit-step-mascot.png)

A pluggable parametric CAD and robotics component library for MoonBit. One
parametric `Component` tree compiles to a STEP assembly, a glTF scene, a URDF
robot, a ROS 2 bundle, or a complete build package. It combines the STEP
B-Rep kernel from [`gmlewis/step`](https://github.com/gmlewis/moonbit-step)
with the URDF kinematics and inertia model from
[`gmlewis/urdf`](https://github.com/gmlewis/moonbit-urdf).

## Project status

This repository is a MoonBit experiment in authoring parametric CAD. Everything
here is design intent and generated geometry: no part has been fabricated,
assembled, or physically validated, and none of the examples has a physical
prototype. The STEP, URDF, glTF, BOM and assembly outputs describe a proposed
design, not a tested machine.

## Quick start

```bash
./test-all.sh
./build-part.sh 02
./run-example.sh 02 --view
```

Open `build/02/START-HERE.html`: it covers what to print, what to buy, and how
to assemble. `--view` opens the model in SolidCraft; `-o model.step` writes a
STEP file instead. `./run-example.sh <n> --help` lists every shared and
example-specific flag. The numbered examples live in `examples/`, each with its
own README.

Treat each package under `build/<n>/` as the source of truth for parts,
quantities, supplier links, assembly steps, mass/inertia, control constants
and views — `bom.csv`, `assembly.txt`, `inspect.json`, `control_params.h`,
`START-HERE.html`, and the STEP/URDF/glTF outputs.

An exploded view is a stack of `ExplodeLayer` values. The example below is
compiled and run by `moon test`, so the API shown here always works:

```mbt check
///|
test {
  let layer = @cad.ExplodeLayer::new(label="bearing", patterns=["bearing"]).exact()
  let stack = @cad.ExplodeStack::z_axis(anchor="base", gap_mm=10.0).group(layer)
  let design = @step_cad.Design::new(name="es")
    .add(@step_cad.Cylinder::new(10.0, 5.0).with_name("base").translate(z=0.0))
    .add(
      @step_cad.Cylinder::new(8.0, 4.0).with_name("bearing").translate(z=7.0),
    )
  inspect(stack.diagnostics(design).is_ok(), content="true")
}
```

## Shared output flags

Every example accepts the same output flags. `./run-example.sh <n> --help`
prints the full list, including the example-specific options.

- `--detail simplified|detailed|fully-modeled` — geometry detail.
- `--threads none|cosmetic|helical` — thread representation override.
- `--print-parts <dir>` — standalone 3D-printable STEP parts and
  `print-list.csv`, each in its own local datum frame, with purchased motors,
  screws, bearings and PCBs excluded.
- `--posed-parts <dir>` — world-posed per-link STEP files for interference
  analysis.
- `--collisions` — conservative OBB/AABB collision and interference audit.
- `--analyze` — whole-robot mass, CoM, inertia, static joint torque margins,
  and wheel/foot ground-contact alignment.
- `--inspect-json` — deterministic JSON summary on stdout; `--package` also
  writes the same document to `inspect.json`.
- `--rl-task` — print the RL observation/action/reward contract (also written
  to `rl_task.json` by `--package`).
- `-o`, `--assembly`, `--assembly-instanced`, `--gltf`, `--blender`, `--urdf`,
  `--bundle`, `--package`, `--bom`, `--plan`, `--report`, `--control`,
  `--pins`, and `--check`.

## Generated file metadata

Every STEP and 3MF file written by this repository records this repository's
version (from `get_version()`) and the command line that produced it in the
file's metadata section. STEP files carry a HEADER comment block; 3MF archives
carry `<metadata>` tags and `Metadata/provenance.json`. The `gmlewis/step`
writer also stamps its own version, so a model documents both layers. Printed
parts additionally embed their slicer settings (`maker`, layer height, infill,
support type, nozzle diameter) in a `maker=...` STEP HEADER comment; the 3MF
exporter lifts those values into `CadMaker` / `CadLayerHeightMm` /
`CadInfillPct` / `CadSupport` / `CadNozzleMm` metadata tags and a
`print_settings` object in `Metadata/provenance.json`.

## Architecture

A `Component` is a reusable parameterized module with bodies (STEP geometry
plus inertia), named mates, child attachments and joints, and purchasing
metadata (`PartMeta`, fasteners, fits, ports, actuator/sensor/PCB specs,
wiring and control bindings). `JointSpec::merge_rigid()` folds a child's bodies
into the parent link; the other joint types emit kinematic URDF joints. A
`BodyPart` keeps the millimeter/degree CAD solid and the metre/radian inertia
together so they cannot drift.

- CAD (`@step_cad`): millimeters, degrees (`R = Rz * Ry * Rx`).
- URDF (`@urdf`): metres, radians, inertia in `kg·m²`.
- URDF primitives are centered on their frame; the `centered_*` bridges keep the
  CAD primitives centered too.

Three tiers: `gmlewis/step/components/*` (hardware primitives),
`gmlewis/cad/components` (reusable mechatronic subassemblies), and `examples/`
(end-to-end models). Every builder accepts `detail~` and, for threaded
hardware, `threads?`. See [`docs/architecture.md`](docs/architecture.md) for
the layer boundaries.

## Tools

| Command | Purpose |
| --- | --- |
| `./build-part.sh <n>` | Complete build package under `build/<n>/`. |
| `./run-example.sh <n> --view` | Open one example in SolidCraft. |
| `./run-example.sh <n> -o model.step` | Write a STEP assembly for one example. |
| `./run-example.sh <n> --package <dir>` | Write the full build package to a directory of your choice. |
| `./test-all.sh` | `moon fmt`, `moon info`, and the full unit suite. |
| `./customize.sh <n>` | Local parameter editor for one example. |
| `./train-rl.sh <n>` | Train a policy for examples with an `RlTaskSpec`. |
| `scripts/new-example.sh <name>` | Scaffold a new example. |
| `scripts/validate_step.py --no-mesh <file.step>` | STEP topology and OCCT `checkshape` checks. |
| `moon run scripts/validate-urdf -- --check-meshes <file.urdf>` | URDF structural and mesh checks. |
| `scripts/check_interferences.py --parts-dir <dir>` | OCCT solid-solid interference. |
| `scripts/make_drawings.py build/<n>` | A3 drawing sheets. |
| `scripts/fea_check.py build/<n>` | Optional gmsh/CalculiX structural check. |
| `./view-md.sh <file.md>` | Render Markdown to a self-contained HTML page. |

Validation and rendering helpers live in `scripts/`; each documents its own
external requirements.

## API documentation

Doc comments on every public declaration feed hover docs in editors and the
command line:

```bash
moon doc                             # static site into _build/doc/
moon doc --serve                     # ... served locally
moon ide doc 'Component::add_body'   # signature + doc for one symbol
moon ide doc 'Component'             # a type and its methods
moon ide doc ''                      # every symbol in the package
```

`moon info` regenerates `pkg.generated.mbti`, the committed public-API
surface; CI fails on unreviewed changes to it.

## License

Apache-2.0

## Status

The code has been updated to support compiler:

```bash
$ moon version --all
moon 0.1.20261207 (454d7df 2026-12-07) ~/.moon/bin/moon
moonc v1.0.0-rc2+ca74ebe6d (2026-12-04) ~/.moon/bin/moonc
moonrun 0.1.20261207 (454d7df 2026-12-07) ~/.moon/bin/moonrun

```
