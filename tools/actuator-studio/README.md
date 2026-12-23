# Actuator & Gearbox Studio

A native GPU-rendered (gpui) interactive designer for motorized gearbox
actuators. It supports all six gearbox topologies, five low-KV BLDC presets
plus the measured A12 8318 100KV outrunner (`a12`), and eight common NEMA
stepper presets (`nema8`, `nema11`, `nema14`, `nema17`, `nema23`, `nema24`,
`nema34`, `nema42`); a NEMA selection mounts the stepper on the motor cap and
scales the first stage only when needed to clear its shaft. Selecting A12
uses its measured motor, ventilated stator housing, and bolted rotor adapter.

## Exports

STEP exports write a flat, trimmed B-Rep (`scripts/csg_eval.py` evaluates the
native boolean tree with SolidCraft's SMLib, falling back to Open CASCADE) so
SolidCraft and slicers load every cut already applied. When a design has booleans, the native `CSG_SOLID` /
`BOOLEAN_RESULT` tree is kept beside the flat file as `<stem>-csg.step` for
CSG-capable consumers. The 3MF export evaluates the STEP the same way and
then converts it through `scripts/step-to-3mf` for OCCT tessellation and
3MF packaging, so the mesh is ready to slice.

GUI exports run in a background child process, so the canvas keeps animating
while files are generated; the status line updates when the job finishes.

- **Export STEP…** (`actuator-<motor>-<kind>.step`) writes the assembled
  actuator STEP file with a flush, unobstructed output transmission plate
  clamped radially onto the shaft and an enclosing motor housing barrel.
- **Export 3MF…** (`actuator-<motor>-<kind>.3mf`) writes an OrcaSlicer-ready
  3MF file by evaluating the assembled actuator STEP and converting it through
  `scripts/step-to-3mf` (OCCT tessellation + native MoonBit 3MF packaging).
- **Export MBTX…** (`actuator-<motor>-<kind>.mbtx`) writes a standalone MoonBit
  CLI program using `gmlewis/cad/cli`. It accepts the same common flags as the
  showcase examples: `-o/--out`, `--step`, `--stl`, `--3mf`, `--png`, `--view`
  (live SolidCraft build), `--headless`, `--bake`, `--gltf`, `--blend`,
  `--bpy`, `--urdf`, `--bundle`, `--package`, `--bom`, `--plan`, `--report`,
  `--control`, `--pins`, `--print-parts`, `--posed-parts`, `--assembly`,
  inspection/check flags, and `--help`. Run it with
  `moon run <file>.mbtx -- [options]`; with no output flags it writes STEP to
  stdout.
- **Exploded STEP…** (`actuator-<motor>-<kind>-exploded.step`) writes an
  axially exploded view of the actuator. Print-in-place herringbone gear
  cartridges (`num_elbows > 0` for Planetary, Stepped, and Wolfrom) remain
  intact inside their casing ring, external manufactured bearings always
  explode away from 3D-printed parts with dashed CAD insertion lines, and the
  motor housing sits outermost below the motor.
- **Gearbox Only STEP…** (`actuator-<motor>-<kind>-gearbox-only.step`) writes
  just the gear train of each stage without the casing, motor, bearings, or
  fasteners.
- **Printable Halves…** (`--export-cartridge <dir>`) writes the two-piece
  support-free print-in-place cartridge for Stepped Planetary and Wolfrom:
  `bottom-print`, `top-print`, `assembled`, and `exploded` STEP files (flat,
  with the native tree beside each as `<stem>-csg.step`) carrying the official
  slotted snap pins and cut snap sockets.
- **Animated GIF export** (`--export-gifs`) auto-captures the live Studio UI and
  regenerates all six README animations in pure MoonBit.

For support-free 3D printing of two-tier gearboxes (Stepped Planetary and
Wolfrom 3K) without unremovable internal supports, see the native MoonBit
two-piece snap-together cartridge generator in
[`scripts/snap-cartridge/`](../../scripts/snap-cartridge/README.md).

Headless CLI exports are also supported:

```
./run.sh --kind stepped --export-step <file.step>
./run.sh --kind stepped --export-3mf <file.3mf>
./run.sh --kind planetary --export-mbtx <file.mbtx>
./run.sh --kind wolfrom --motor nema17 --export-exploded <file-exploded.step>
./run.sh --kind stepped --export-gearbox <file-gearbox.step>
./run.sh --kind stepped --export-cartridge <dir>
./run.sh --export-svg <frame.svg> [--kind <topology>] [--angle <rad>] [--motor <preset>]
./run.sh --export-gifs
./run.sh --export-gifs --kind harmonic
./run.sh --export-gifs --out-dir /tmp/gifs --target-mb 3.0
```

`--export-gifs` auto-captures the live Studio UI, growing the window if needed
and trimming unused bottom space to the rendered UI's full extents, renders
deterministic 1×-speed frames in pure MoonBit (`@gpui.rasterize_paths` +
`@gif.encode_all`), and writes
`assets/actuator-<kind>.gif` (or `<out-dir>/actuator-<kind>.gif`). `--kind`
limits the export to one topology; `--target-mb` sets the size budget (default
`3.0`). On macOS, `capture_window_png` needs Screen Recording permission for
the terminal/app that launches the studio.

For a slicer-ready mesh, convert any exported STEP with the CSG-aware
converter (it evaluates the boolean tree, then tessellates with OCCT):

```
moon run --release scripts/step-to-3mf -- --repo-dir . <file.step> <file.3mf>
```

## Prerequisites

- [MoonBit](https://www.moonbitlang.com/download/) (`moon`)
- Python 3 with `cadquery-ocp` (Open CASCADE) — needed for evaluated STEP and
  3MF exports
- Rust via [rustup](https://rustup.rs) (`cargo`) — only needed once, to build
  the gpui shim
- macOS, or Linux with `libxkbcommon-dev libfontconfig-dev libfreetype-dev`

## Run

```
git clone <this repository>
cd <repo>/tools/actuator-studio
./run.sh
```

The **first** run compiles the gpui Rust shim (several minutes, a few GB)
into a per-user cache (`~/Library/Caches/moonbit-gpui` on macOS,
`~/.cache/moonbit-gpui` on Linux); later runs reuse it.

Save dialogs open in the last export directory, or the directory from which
`run.sh` was launched before the first export.

## Goal ratio

The studio has two ways of working. In the main window you set every parameter
by hand. The **Enter Goal Ratio…** button opens a second window where you
choose by reduction instead.

In the goal window, type a reduction in the field, for example `1000` or
`1000:1`. It then lists up to five configurations for each actuator type whose
reduction is within 10% of it, closest first. Each button is named with the
type and its reduction, for example `Wolfrom 85.0` or `Stepped 10.0`. Clicking
a button sets every setting in the main window to that configuration and
closes the goal window; **Cancel** closes it without changing anything.

A button stands for one stage, or for two identical stages in a row when
that is the closer match; the number of stages is set to match. The search
varies tooth counts only and keeps the module, lengths and planet count you
have set for each type. If a type cannot come within 10% it has no button.

## How it builds against this repository

The studio is its own MoonBit module because it needs the GUI library `gpui`,
which the repository root does not depend on. The committed `moon.work` in
this directory lists the studio and the repository root as members of one
workspace, so the studio builds against the `gmlewis/cad` source in this
repository rather than a published copy. Keep the studio inside the repository
clone; it does not build on its own.

`gmlewis/step` is a separate library and comes from the version pinned in the
repository's `moon.mod`. To try the studio against a `gmlewis/step` checkout
that is not published yet, temporarily add its path to the `members` of the
`moon.work` in this directory, and remove it again before committing.
