# Changelog

All notable changes to this module are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/).
Entries start with the most recent releases.

## [Unreleased]

### Added

- Imported STEP query/edit layer on `BodyPart` and `Component`:
  `imported_step_summary`, `imported_step_products`, `imported_step_colors`,
  `imported_step_planar_faces`, `imported_step_dangling_references`,
  `imported_step_entity_ids`, `imported_step_entity_type_name`,
  `imported_step_references_from`, `imported_step_referrers_of`,
  `imported_step_text`, `is_imported_step`, and `edit_imported_step` with
  `ImportedStepEdit` (rename product, change color, update point/direction,
  remove an unreferenced entity). Edits rebuild the body's bounding box,
  inertial, and collision primitive while preserving its placement and
  metadata.
- A standalone `templates/starter/` project.
- `--bake <path>` writes the whole component as a flat, trimmed B-Rep STEP
  through the headless `scripts/csg_eval.py` evaluator, which now falls back to
  Python OCP (`cadquery-ocp`) alone when SolidCraft and DRAWEXE are absent;
  `--bake` is the documented path for trimmed B-Rep.
- Dimensioned drawing sheets: `scripts/make-drawings` annotates nominal overall
  extents and top-view hole callouts and writes `dimensions.json`
  (`gmlewis/cad/dimensions@1`), including component parameters from
  `provenance.json` such as the modeled print-in-place gear clearance
  `tolerance_mm`; GD&T remains with the CAD engine.
- The motorized gearbox, planetary-cartridge, and planetary gearbox components
  record their modeled print-in-place clearance as the `tolerance_mm`
  parameter, so it reaches the STEP header, `provenance.json`, drawing notes,
  and `dimensions.json`.
- An stdio MCP server (`scripts/cad_mcp.py`) exposing `inspect`,
  `export_step`, `measure`, `validate`, and `snapshot` over the existing CLI.
- A STEP size-budget test recording the default-detail sizes of the reference
  actuators and failing above 110%; `--assembly-detail` is documented as the
  escape hatch.

### Changed

- Fix error reporting.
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
