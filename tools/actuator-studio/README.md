# Actuator & Gearbox Studio

A native GPU-rendered (gpui) interactive designer for motorized gearbox
actuators.

## Exports

All STEP exports emit pure analytic `ADVANCED_BREP_SHAPE_REPRESENTATION` solids
directly from MoonBit (`to_step_file()`) with zero external CAD kernel calls, so
exports are fast and every part (including herringbone sun/planet gears and the
flush output plate with real bolt holes) loads directly in SolidCraft and all
standard STEP viewers.

- **Export STEP…** (`actuator-<motor>-<kind>.step`) writes the assembled
  actuator STEP file with a flush, unobstructed output transmission plate
  clamped radially onto the shaft and an enclosing motor housing barrel.
- **Exploded STEP…** (`actuator-<motor>-<kind>-exploded.step`) writes an
  axially exploded view of the actuator. Print-in-place herringbone gear
  cartridges (`num_elbows > 0` for Planetary, Stepped, and Wolfrom) remain
  intact inside their casing ring, external manufactured bearings always
  explode away from 3D-printed parts with dashed CAD insertion lines, and the
  motor housing sits outermost below the motor.
- **Gearbox Only STEP…** (`actuator-<motor>-<kind>-gearbox-only.step`) writes
  just the gear train of each stage without the casing, motor, bearings, or
  fasteners.
- **Export MBT…** (`actuator-<motor>-<kind>.mbt`) writes a standalone MoonBit
  program that regenerates the same assembled STEP file.

For support-free 3D printing of two-tier gearboxes (Stepped Planetary and
Wolfrom 3K) without unremovable internal supports, see the native MoonBit
two-piece snap-together cartridge generator in
[`scripts/snap-cartridge/`](../../scripts/snap-cartridge/README.md).

Headless CLI exports are also supported:

```
./run.sh --export-step <file.step>
./run.sh --export-exploded <file-exploded.step>
./run.sh --export-gearbox <file-gearbox.step>
./run.sh --export-svg <frame.svg> [--kind <topology>] [--angle <rad>]
```

## Prerequisites

- [MoonBit](https://www.moonbitlang.com/download/) (`moon`)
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

Save dialogs open in the repository root.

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
