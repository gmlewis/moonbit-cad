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
here is design intent and generated geometry: in general, examples have not yet
been fabricated, assembled, or physically validated.
The STEP, URDF, glTF, BOM and assembly outputs describe a proposed design,
not a tested machine.

## Prerequisites

Three tiers, depending on what you want to do. Only the first is required to
author a component and export a STEP file.

**(a) STEP authoring and export — the MoonBit toolchain alone** (`moon`,
`moonc`, `moonrun`). A plain `-o file.step` export, or
`Component::to_step_file()` from your own module, writes a flat ISO 10303-21
B-Rep file with no external CAD kernel behind it: OCCT and Python OCP are not
needed for it. `./test-all.sh` additionally uses Python 3 for its stdlib-only
test scripts.

**(b) Evaluated STEP (`--bake`), full build package, STL/PNG previews,
`--validate` — Python OCP and/or Open CASCADE.** Python OCP alone is enough
for `--bake`, the documented one-command flat, trimmed B-Rep export; the other
paths need the tools listed:

| Tool | Used for |
| --- | --- |
| Python 3 (3.11–3.14 with current `cadquery-ocp` wheels) | `scripts/step_to_glb.py`, `scripts/check_interferences.py`, and the OCCT/OCP, MuJoCo, and RL test harnesses. |
| Python OCP (`cadquery-ocp`) | `--bake` and `--eval` headless boolean evaluation to a flat, trimmed B-Rep STEP via `scripts/csg_eval.py`; multi-edge and bottom-face chamfers and per-solid colors in the same script; and `scripts/step_to_glb.py`. |
| Open CASCADE (`occt-draw` on Debian/Ubuntu, `DRAWEXE` on macOS) | OCCT `checkshape` and tessellation in `scripts/validate-step`, interference checks, and the DRAW fallback for edge features in `scripts/csg_eval.py` when SolidCraft is absent. |

```bash
# Open CASCADE
brew install opencascade              # macOS: provides DRAWEXE
sudo apt-get install occt-draw        # Debian/Ubuntu

# Python OCP (a virtual environment avoids PEP 668 restrictions)
python3 -m venv ~/.venvs/ocp
~/.venvs/ocp/bin/pip install cadquery-ocp
export PATH="$HOME/.venvs/ocp/bin:$PATH"  # example generation shells out to `python3`
```

`--bake` fails cleanly when Python OCP is missing and never silently
downgrades to a nominal STEP; `scripts/validate-step` fails when OCCT is
missing. CI installs both and pins `cadquery-ocp==8.0.1.1.0`.

**(c) Previews and simulation — SolidCraft, Blender, MuJoCo, gmsh, Inkscape,
`npx`.** Each is needed only for the listed feature:

| Tool | Used for |
| --- | --- |
| `gmsh` + CalculiX (`ccx`) | `scripts/fea-check` structural analysis. |
| SolidCraft (`solidcraft-cli`) | `--view`, `scripts/check-interference`, and `scripts/render-views`. |
| `vectorcraft-cli` / Inkscape | Drawing sheets and four-view composite previews. |
| `sips` (macOS) or ImageMagick | PPM-to-PNG conversion in the preview scripts. |
| Blender | `--blender` / `--bpy` exports. |
| MuJoCo | RL simulation and `scripts/watch_rl.py`. |
| Node.js (`npx`) + `@gltf-transform/cli` | Draco compression of glTF exports. |
| `pandoc` | Rendered `START-HERE.html` in `./build-part.sh`. |

## Platforms

The toolchain and library work on any platform the MoonBit native target
supports, but this repository's own helper scripts are bash and its preview
path uses macOS-specific tools, so contributors need Linux or macOS (WSL and
Git Bash are untested).

## Quick start

A module of your own can depend on this library and export a STEP file with
the MoonBit toolchain alone — no checkout of this repository, no Open
CASCADE, no Python, no SolidCraft:

```bash
moon new cad-playground      # 1. create a module
cd cad-playground
moon add gmlewis/cad         # 2. depend on this library
# 3. set preferred_target = "native" in moon.mod, then write
#    src/moon.pkg and src/main.mbt (below)
moon run src > bracket.step  # 4. write the STEP file
# 5. open bracket.step in any STEP viewer
```

`src/moon.pkg`:

```moonbit nocheck
import {
  "gmlewis/cad",
}

pkgtype(kind: "executable")
```

`src/main.mbt`, the eight-line program that exports one body:

```moonbit nocheck
///|
fn main {
  let step = @cad.Component::new("bracket", description="first part")
    .add_body(@cad.BodyPart::box_mm("block", 40.0, 30.0, 20.0))
    .to_step_file()
  eprintln("bracket.step: \{step.length()} bytes")
  println(step)
}
```

`moon run src` prints the byte count on stderr and streams the STEP document on
stdout, so the redirect leaves `bracket.step` behind: a flat ISO 10303-21
B-Rep file that any STEP viewer or CAD tool opens. Replace the body with
`cylinder_mm`, `extruded_sketch_mm`, `imported_step`, or a component from
`gmlewis/cad/components`, and attach parts under named mates to grow the model.

Imported vendor STEP bodies also expose a query/edit layer over their parsed
repository: `imported_step_summary`, `imported_step_products`,
`imported_step_colors`, `imported_step_planar_faces`, and
`imported_step_text` inspect the entities, while `edit_imported_step` (on a
`BodyPart`, or named on a `Component`) renames a product, changes a color or
point/direction, or removes an unreferenced entity and recomputes the body's
bounding box, mass properties, and collision primitive. These are
repository-level edits; trimming, healing, and topology repair remain CAD
engine work.

Rather not type it out? Copy the [starter project](templates/starter/): the same
registry dependency, a small project of its own with `--help`, `-o` and
`--inspect-json`, and one file to edit.

Next: the [getting-started tutorial](docs/getting-started.mbt.md) builds a
two-part assembly with a mate and a revolute joint, then inspects a build
package.

## Explore the examples

This repository's own showcase walks the whole pipeline; it uses the tier (b)
tools.

```bash
./test-all.sh
./build-part.sh 02
./run-example.sh 02 --view
```

Open `build/02/START-HERE.html`: it covers what to print, what to buy, and how
to assemble. `--view` opens the model in SolidCraft (streaming a SolidCraft
build script when the design has booleans or edge trimming: pieces render
first, then joins/cuts run last); `-o model.step` writes a STEP file instead
and needs only the MoonBit toolchain.
`./run-example.sh <n> --help` lists every shared and example-specific flag. The
numbered examples live in `examples/`, each with its own README.

Treat each package under `build/<n>/` as the source of truth for parts,
quantities, supplier links, assembly steps, mass/inertia, control constants
and views — `bom.csv`, `assembly.txt`, `inspect.json`, `control_params.h`,
`START-HERE.html`, and the STEP/URDF/glTF outputs.

## Exploded views

An exploded view is a stack of `ExplodeLayer` values, and a build package
carries the matching offsets in `explode.json`. The example below is compiled
and run by `moon test`, so the API shown here always works:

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
- `--assembly-detail simplified|detailed|fully-modeled` — cap assembly and
  exploded STEP detail independently of `--detail`; use it to keep very large
  assemblies small without changing printable parts.
- `--threads none|cosmetic|helical` — thread representation override.
- `--print-parts <dir>` — standalone 3D-printable STEP parts and
  `print-list.csv`, each in its own local datum frame, with purchased motors,
  screws, bearings and PCBs excluded. Boolean parts are baked to a flat,
  trimmed STEP through the same headless evaluator as `--bake`; the raw CSG
  tree is kept as `<name>-csg.step`. Bakes are cached by content, and all
  operands import in one STEP document for fast evaluation.
- `--bake <path>` — write the whole component as a flat, trimmed B-Rep STEP
  using the headless OCCT/OCP evaluator (`scripts/csg_eval.py`). This is the
  documented default whenever an output claims trimmed B-Rep; it needs Python
  OCP (`cadquery-ocp`) only and never needs SolidCraft. `--print-parts` and
  `--package` use the same headless path for boolean printable parts.
- `--posed-parts <dir>` — world-posed per-link STEP files for interference
  analysis.
- `--collisions` — conservative OBB/AABB collision and interference audit.
- `--analyze` — whole-robot mass, CoM, inertia, static joint torque margins,
  and wheel/foot ground-contact alignment.
- `--inspect-json` — deterministic JSON summary on stdout; `--package` also
  writes the same document to `inspect.json`.
- `--rl-task` — print the RL observation/action/reward contract (also written
  to `rl_task.json` by `--package`).
- `--json-errors` — report a failure as one
  `{"schema":"gmlewis/cad/error@1", …}` line on stderr instead of `error: …`
  prose, so a script can branch on a stable code.
- `-o`, `--assembly`, `--assembly-instanced`, `--gltf`, `--blender`, `--urdf`,
  `--bundle`, `--package`, `--bom`, `--plan`, `--report`, `--control`,
  `--pins`, and `--check`.

## Viewing assemblies

A build package's `assembly.glb` embeds a standard glTF `Assemble / Explode`
animation (translation keyframes honoring the per-part explode windows), and
`explode.json` carries the same offsets plus role-coded colors. The package's
Three.js viewer also offers an explode slider, camera fit transitions and a
Real/Role color toggle; `scripts/step_to_glb.py --animate-only` refreshes the
embedded animation in an existing GLB.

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
`BodyPart` keeps the millimeter/degree CAD solid and the meter/radian inertia
together so they cannot drift.

- CAD (`@step_cad`): millimeters, degrees (`R = Rz * Ry * Rx`).
- URDF (`@urdf`): meters, radians, inertia in `kg·m²`.
- URDF primitives are centered on their frame; the `centered_*` bridges keep the
  CAD primitives centered too.

Three tiers: `gmlewis/step/components/*` (hardware primitives),
`gmlewis/cad/components` (reusable mechatronic subassemblies), and `examples/`
(complete models). Every builder accepts `detail~` and, for threaded
hardware, `threads?`. See [`docs/architecture.md`](docs/architecture.md) for
the layer boundaries.

## Tools

| Command | Purpose |
| --- | --- |
| `./build-part.sh <n>` | Complete build package under `build/<n>/`. |
| `./run-example.sh <n> --view` | Open one example in SolidCraft. |
| `./run-example.sh <n> -o model.step` | Write a STEP assembly for one example. |
| `./run-example.sh <n> --package <dir>` | Write the full build package to a directory of your choice. |
| `./test-all.sh` | `moon fmt`, `moon check`, `moon info`, the unit suite, and repository checks. |
| `./customize.sh <n>` | Local parameter editor for one example. |
| `./train-rl.sh <n>` | Train a policy for examples with an `RlTaskSpec`. |
| `scripts/new-example.sh <name>` | Scaffold a new example. |
| `moon run scripts/validate-step -- --no-mesh <file.step>` | STEP topology and OCCT `checkshape`; omit `--no-mesh` for tessellation. |
| `moon run scripts/validate-urdf -- --check-meshes <file.urdf>` | URDF structural and mesh checks. |
| `scripts/check_interferences.py --parts-dir <dir>` | OCCT solid-solid interference. |
| `moon run scripts/make-drawings -- build/<n>` | A3 drawing sheets with nominal dimensions, top-view hole callouts, and `dimensions.json` including modeled print clearances and component parameters; GD&T stays with the CAD engine. |
| `moon run scripts/cad-mcp` | Stdio MCP server exposing `inspect`, `export_step`, `measure`, `validate`, and `snapshot` over the CLI; missing OCCT or SolidCraft returns a tool error. |
| `moon run scripts/fea-check -- build/<n>` | Optional gmsh/CalculiX structural check. |
| `./view-md.sh <file.md>` | Render Markdown to a self-contained HTML page. |
| `./tools/actuator-studio/run.sh` | Launch the native GPUI Actuator & Gearbox Studio. |

Every example exits `0` on success, `1` when a design check, validation, or
file step fails, and `2` on a usage error such as an unknown flag. Add
`--json-errors` to replace the `error: …` prose on stderr with one
machine-readable failure line carrying a stable code.

Validation and rendering helpers live in `scripts/`; the
[Prerequisites](#prerequisites) section lists what each one needs.

## Interactive Actuator & Gearbox Studio

`tools/actuator-studio` is a native GPU-rendered interactive designer for
`gmlewis/cad/components::motorized_gearbox` built with `gmlewis/gpui`. Choose
among all 6 BLDC motor presets (`5010`, `5008`, `5208`, `5065`, `6354`, and
the measured `A12` 8318 100KV) and 8 NEMA stepper presets (`nema8` through
`nema42`), switch
between all 6 gearbox topologies, tune stage parameters and actuator options
(`1 Stage` / `2 Stages`, output hub, heat-set inserts, Moteus shroud), inspect
live reduction ratio, efficiency, no-load RPM, and rated/peak output torque,
and export assembled or exploded ISO 10303-21 STEP files and slicer-ready 3MF files directly:

```bash
./tools/actuator-studio/run.sh
```

| Planetary | Stepped Planetary |
| :---: | :---: |
| ![Planetary Gearbox](assets/actuator-planetary.gif) | ![Stepped Planetary Gearbox](assets/actuator-stepped.gif) |
| **Wolfrom (3K) Differential** | **Cycloidal Drive** |
| ![Wolfrom 3K Gearbox](assets/actuator-wolfrom.gif) | ![Cycloidal Drive](assets/actuator-cycloidal.gif) |
| **Cup Harmonic (Strain-Wave)** | **Flat / Pancake Harmonic** |
| ![Cup Harmonic Drive](assets/actuator-harmonic.gif) | ![Flat Harmonic Drive](assets/actuator-flat-harmonic.gif) |

Regenerate all six GIFs from the live Studio UI in pure MoonBit with
`./tools/actuator-studio/run.sh --export-gifs` (add `--kind harmonic` for one
topology, or `--out-dir <dir> --target-mb 3.0` to override the output).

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
moon 0.1.20261218 (6ec65ea 2026-12-18) ~/.moon/bin/moon
moonc v1.0.0-rc3+59b6157b9 (2026-12-22) ~/.moon/bin/moonc
moonrun 0.1.20261218 (6ec65ea 2026-12-18) ~/.moon/bin/moonrun

```
