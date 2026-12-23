# Changelog

All notable changes to this module are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/).
Entries start with the most recent releases.

## [Unreleased]

## [v0.2.97] - 2026-12-23

## [v0.2.96] - 2026-12-22

### Fixed

- Actuator Studio's exported `.mbtx` scripts are now full `gmlewis/cad/cli` programs: they accept the standard example flags (`-o/--out`, `--step`, `--3mf`, `--stl`, `--png`, `--view`, `--headless`, `--bake`, Blender/glTF/URDF/bundle/package outputs, checks, and `--help`) instead of treating the first positional argument as an output path.

## [v0.2.94] - 2026-12-22

### Fixed

- Motorized gearboxes now physically couple every Stage 1 input to its motor: non-A12 stages use an integral clamp hub and set screw; A12 stages cut matching drive-pin pockets and bolt seats into every topology; cycloidal cams are joined by a bored bridge; and motor caps use a shaft-clearance bore with an A12/NEMA pilot counterbore.
- Motorized gearboxes now recess the rotating gear train above the motor cap/A12 housing, bolt the motor cap from the exposed stage flange into cap inserts, and size NEMA cap thickness/screw lengths from the true pilot-plus-shaft reach.
- Output carriers for stepped, Wolfrom, cycloidal, harmonic, and flat-harmonic stages now have shaft and pin bores, shafts that extend through the plate, connected flexspline/output-ring plates, and stepped planet webs; heat-set insert pockets match the modeled insert envelope.
- A12 rotor adapters no longer collide with the motor shaft or prop adapter, drive pins/bolts clear the input bodies, and the A12 motor housing no longer self-inverts on compact stages.
- Motorized gearbox outputs for all 14 motor presets and 6 topologies now include input shaft couplings, connected output plates, and rotating-gear clearance recesses.

## [v0.2.92] - 2026-12-21

- Actuator Studio's default window is wider, giving every motor-preset button (including NEMA42) and the full sidebar room to display without the extra vertical padding below the canvas.
- Actuator Studio GIF capture measures the rendered UI, grows the window if needed, and trims unused bottom space to the full UI extents.
- Actuator Studio adds the measured A12 8318 100KV outrunner (`a12`) as a BLDC motor preset, using its A12 motor, ventilated stator housing, and rotor adapter geometry.

## [v0.2.91] - 2026-12-20

- Actuator Studio `-h`/`--help` prints CLI usage.
- Actuator Studio exports MoonBit `.mbtx` scripts with frontmatter imports.
- Actuator Studio export dialogs start in the caller's directory and remember the last chosen directory.
- Restored local harmonic motion clip support so Actuator Studio builds against `gmlewis/step` 0.2.63.

## [v0.2.87] - 2026-12-20

- NEMA stepper presets and mounting interfaces for NEMA8–NEMA42 across actuator examples and Actuator Studio.
- Actuator Studio 3MF export and reordered export buttons.

## [v0.2.84] - 2026-12-20

## [v0.2.83] - 2026-12-20

## [v0.2.82] - 2026-12-20

## [v0.2.81] - 2026-12-19

## [v0.2.80] - 2026-12-18

## [v0.2.79] - 2026-12-18

## [v0.2.78] - 2026-12-18

## [v0.2.77] - 2026-12-18

## [v0.2.76] - 2026-12-18

## [v0.2.75] - 2026-12-17

### Added

- Pure-MoonBit `--export-gifs` in Actuator Studio regenerates the README GIFs from the live UI.

### Fixed

- Build-package assembly/exploded STEP exports bake boolean nodes because animated glTF now uses trimmed B-Rep.
- STEP reference validation ignores `#` sequences inside quoted strings.

## [v0.2.74] - 2026-12-16

### Added

- Imported STEP query/edit API on `BodyPart` and `Component`.
- Headless `--bake` flat trimmed B-Rep STEP export.
- Dimensioned drawings, `dimensions.json`, and modeled `tolerance_mm` clearances.
- Versioned JSON contracts under `schemas/` with a MoonBit schema checker.
- Stdio MCP server, MoonBit tooling, and CLI contract checker.
- Starter template and STEP size-budget test with `--assembly-detail` escape hatch.

### Changed

- Fix error reporting.
- `--view` streams kernel models live with pieces first and booleans last.
- Examples 03 and 04 wear a proper bolted 66 mm output flange on a shaft-clamp adapter.
- Examples 03 and 04 use a compact output stack with the shaft recessed below the flange face.
- The starter template pins the latest released `gmlewis/cad` version and runs
  from the project root.

## [v0.2.69] - 2026-12-15

### Added

- Tolerance stack-up: `Component::with_stack_chain` plus `Component::stack_up`
  report per-gap half-ranges, a worst case, an RSS total, and a verdict against
  a limit; `--check` prints the report and `inspect.json` carries it.
- A versioned `inspect.json` contract: `schemas/inspect.schema.json`
  (`inspect@1`), a hermetic example, and a harness that checks one against the
  other.
- An `analysis` block in `inspect.json` naming the assumptions behind the
  numbers: bounding-box inertia, gravity-only statics, glTF proxies.
- A getting-started tutorial whose MoonBit snippets the test suite compiles.

### Changed

- The example CLI reports failures with documented exit codes (0 success,
  1 failure, 2 usage) instead of `PanicError` and exit 134, for every example
  and for the shared gearbox CLI; `--json-errors` prints one
  `gmlewis/cad/error@1` line with a stable `code`.
- Documentation gates: a dead helper command, a dead relative link, a stale
  changelog, or an undocumented public declaration fails the suite.

## [v0.2.67] - 2026-12-14

### Fixed

- Exploded-view distances in the hand-tuned wheel and gearbox layout. The layout
  now compacts its fixed Z tiers against the layers that are actually present,
  `scripts/check-explode` reports the violations it finds, and whitebox golden
  tests pin every offset so a future cleanup cannot silently move a part.

## [v0.2.66] - 2026-12-14

### Changed

- Refreshed the actuator-studio animations in `assets/`, and the studio now
  removes the animation button dynamically instead of leaving it in a fixed
  state.

## [v0.2.65] - 2026-12-14

### Added

- The actuator studio exports its canvas through a separate export job, so the
  UI stays responsive while a model is written, and its layout reflows when the
  window is resized.

### Changed

- Dependencies and generated files refreshed.

### Fixed

- Baked STEP output and the `--view` and `--bake` flags.
- A build issue and a duplicate-naming bug in `scripts/step_to_glb.py`, both
  covered by new cases in `scripts/step_to_glb_test.py`.

## [v0.2.61] - 2026-12-13

### Fixed

- The GitHub Pages build: `scripts/build-gh-pages` reuses its cached models per
  tier again, with whitebox tests pinning the tier decisions.
