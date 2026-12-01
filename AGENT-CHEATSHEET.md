# Agent Cheatsheet — gmlewis/cad

One page of the names, conventions, and commands an agent needs in this
workspace. The three sibling repos are linked by `moon.work`:

| Repo | Role |
| --- | --- |
| `moonbit-17-step` (`gmlewis/step`) | STEP/AP214 B-Rep kernel, glTF, parametric components, `Sketch2D` |
| `moonbit-18-urdf` (`gmlewis/urdf`) | URDF model/XML, inertia, FK, diagnostics, MJCF |
| `moonbit-19-cad` (`gmlewis/cad`) | Intent tree → STEP/URDF/glTF/BOM/control/build package |

## Conventions

- Units: **millimeters and degrees** at the CAD boundary; URDF and glTF are
  metres/radians (the compilers convert). Masses are kg, torques N·m.
- Axes: **+X forward, +Y left, +Z up**. STEP preserves Z-up; glTF viewers
  rotate the model −90° about X.
- STEP files are authored in the flat/nominal writer. Trimming, fillets, and
  evaluated B-Rep are the SolidCraft/OCCT engine's job (`--eval`,
  `Design::write_step_evaluated()`), not this repo's.
- One `Component` = one intent tree. Keep builders free of CLI concerns; pass
  `@cad.Component` values between examples.
- Write temporary artifacts to `/tmp`; never commit generated STEP/PNG/STL.
- Always pass `--headless` to `run-example.sh`; never raise SolidCraft's GUI.

## Core builders (`@cad`)

```moonbit
@cad.Component::new("base_link", description="...")
  .add_body(@cad.BodyPart::box_mm("block", 40.0, 30.0, 20.0))
  .add_body(@cad.BodyPart::cylinder_mm("boss", 20.0, 8.0, z_mm=10.0))
  .add_body(@cad.BodyPart::tube_mm("bushing", 16.0, 8.0, 6.0))
  .add_body(@cad.BodyPart::extruded_profile_mm("plate", points, 5.0))
  .add_body(@cad.BodyPart::imported_step("vendor_part", step_text))
  .with_part(@cad.PartMeta::new("PLATE-1", process="print", material="PLA"))
```

Mates and joints:

```moonbit
.add_mate_mm_deg("axis", x=10.0, z=20.0, axis=(0.0, 1.0, 0.0))
.attach("arm_joint", parent_mate="axis", child, child_mate="origin",
  spec=@cad.JointSpec::revolute_deg(
    lower_deg=-90.0, upper_deg=15.0, effort=30.0, velocity=10.0))
```

- `JointSpec::fixed()`, `revolute(limit)`, `continuous_limit(effort~, velocity~)`,
  `prismatic(limit)`, `merge_rigid()` (fuses bodies into the parent link).
- `add_loop_constraint(name~, body1~, anchor1~, body2~, anchor2~)` for closed
  chains (URDF extension; MJCF emits `<equality><connect>`).
- `ExplodeSpec::along_mate(distance_mm~)` / `offset_mm(dx~, dy~, dz~)` on
  `attach`; `--package` writes `exploded.step` automatically when any exists.
- Put each mate origin on the physical contact plane so a snap needs no
  offset or twist.

`Sketch2D` (`@step_cad`) for non-box profiles:

```moonbit
let sketch = @step_cad.Sketch2D::rounded_rect(60.0, 40.0, 6.0)
  .with_hole_circle(0.0, 0.0, diam~=8.0)
  .with_bolt_circle(0.0, 0.0, count~=4, bcd~=40.0, hole_diam~=3.4)
  .validate_edge_margins(2.0)   // returns warnings, does not raise
@cad.BodyPart::extruded_sketch_mm(
  "bracket", sketch, @step_cad.Plane::XY, 5.0)
```

`@step_common.MateConnector` carries a mate frame and an optional
`HolePattern` (`BoltCircle`, `BearingSeat`, `SingleBore`); use
`MateConnector::with_hole_pattern` and `Sketch2D::punch_mate_holes`.

Density presets (`@urdf.Density`): `pla`, `petg`, `abs`, `tpu`,
`carbon_fiber`, `cf_nylon`, `aluminum_6061`, `steel_mild`, `steel`, `titanium`,
`brass`, `delrin`, `rubber`, `lipo_battery`, `fr4_pcb`.

## Outputs and CLI

Every example accepts the shared flags (see `examples/common/output.mbt`):

| Flag | Result |
| --- | --- |
| `-o/--out`, `--assembly`, `--assembly-instanced` | STEP variants |
| `--gltf`, `--urdf`, `--bundle <dir>` | glTF, URDF, ROS 2 bundle |
| `--package <dir>` | complete build package (printable parts, BOM, control, `inspect.json`, `assembly.gltf`, `viewer.js`) |
| `--bom`, `--plan`, `--report`, `--control`, `--pins` | CSV/YAML/text outputs |
| `--print-parts <dir>`, `--posed-parts <dir>` | printable and world-posed STEP |
| `--detail simplified\|detailed\|fully-modeled` | geometry detail |
| `--assembly-detail simplified\|detailed\|fully-modeled` | cap assembly/exploded STEP exports to bodies at or below that detail (bodies tagged above the cap via `PartMeta::with_detail` are omitted); printables are unaffected and always build at `max(--detail, detailed)` |
| `--check` | assembly/control/harness/wiring warnings |
| `--analyze` | mass, CoM, inertia, static torque margins |
| `--inspect-json` | JSON summary on stdout (also `inspect.json` in a package). `interference_summary` carries `pairs` (worst `{a, b, volume_mm3}` overlaps, cap 25, sorted desc) and `min_clearance_mm` (smallest positive separation, `null` when none); `views` lists view names and `view_files` the matching `views/*.png` paths |
| `--collisions` | conservative OBB/AABB overlap audit |

Key package files: `control_params.h` (mass/CoM/inertia, commandable joint
limits, gear ratios, CAN IDs, pose table), `lqr_model.py` (same constants plus
`inverted_pendulum_AB()` and a height-scheduled LQR gain table with
`k_at_height(com_height_m)` interpolated between the analysis poses),
`inspect.json` (deterministic machine summary),
`START-HERE.html` (print/buy/assemble guide with an interactive 3D viewer).

Printable parts embed their FDM settings (`maker`, `layer_height_mm`,
`infill_pct`, `support`, `nozzle_mm`) as a `maker=...` comment line in the STEP
header (`Component::print_settings_line`). `./build-part.sh <n> --3mf` /
`scripts/export_printable_meshes.py` parse it and embed it as `CadMaker` /
`CadLayerHeightMm` / `CadInfillPct` / `CadSupport` / `CadNozzleMm` 3MF metadata
and a `print_settings` object in `Metadata/provenance.json`. Verify with
`python3 scripts/export_printable_meshes.py --inspect <part.3mf>`.

Poses for analysis and LQR scheduling come from `Component::analysis_poses()`
/ `.with_analysis_poses([("standing", pose_map), ...])`; the default is a
single `"default"` zero pose. Example 08 declares `crouched`/`standing`/
`tall` at the same hip angles as `--pose`. `control_params.h` gains additive
`ROBOT_LQR_POSE_COUNT` / `ROBOT_LQR_POSE_NAMES` / `ROBOT_LQR_POSE_COM_HEIGHTS_M`
declarations; C consumers see no struct changes.

Useful commands:

```bash
./test-all.sh
./run-example.sh 08 --headless --check
./run-example.sh 08 --headless --analyze
./run-example.sh 08 --headless --package /tmp/08-package
./build-part.sh 08
python3 scripts/validate_step.py --no-mesh /tmp/08.step
python3 scripts/validate_urdf.py build/08/bundle/urdf/wbr_biped.urdf
python3 scripts/check_interferences.py --parts-dir /tmp/08-posed
python3 scripts/customize_test.py
scripts/new-example.sh 09-demo-arm
./customize.sh 08 --no-open
```

Inspection and rendering:

```bash
solidcraft-cli snapshot --in file.step --out /tmp/view.png --view iso --no-grid
solidcraft-cli eval --in file.step --out /tmp/evaluated.step
scripts/render_views.py build/08
```

`solidcraft-cli snapshot`/`eval` and `mcp__solidcraft__*` run headless. Never
open or activate the SolidCraft GUI from an agent.

## API docs & IDE

- `moon doc` → static site in `_build/doc/<module>/`; `moon doc --serve`
  serves it locally. It never fails on missing docs — the gate is
  `python3 scripts/check_doc_coverage.py --all` (must print 0 problems).
- `moon ide doc 'Component::add_body'` / `moon ide doc 'Component'` /
  `moon ide doc ''` (current package) — hover-grade docs in the terminal.
  Globs work: `moon ide doc 'Component::*explode*'`. Also:
  `moon ide outline <file>`, `peek-def`, `find-references`, `hover`.
- `moon info` regenerates `pkg.generated.mbti`; review the diff, never edit it.
- `README.md` → symlink to `README.mbt.md`; ` ```mbt check ` fences run
  under `moon test`.
- New `pub`/`pub(all)` items and `pub(all)` fields ship with a real `///`
  doc (contract, not name-restatement); non-obvious APIs get a checked
  `mbt check` example.

## RL / MuJoCo

Examples with an `RlTaskSpec` write `rl_task.json` and a sim-clean
`bundle/mjcf/<robot>.xml` (`mujoco 4.0.1` + `numpy` only):

```bash
python3 scripts/verify_mjcf_test.py
python3 scripts/rl_env_test.py
python3 scripts/train_rl_test.py
./train-rl.sh 09 --iterations 15 --directions 8 --top-k 4 --episode-steps 150
python3 scripts/train_rl.py --example 09 --eval-only
./watch-rl.sh 09                       # interactive 3D MuJoCo viewer (uses mjpython)
./watch-rl.sh 09 --zero --speed 0.5    # hold home pose in slow motion
./scripts/simulate.sh 09               # open-loop MuJoCo rollout of the built MJCF
./scripts/simulate.sh 08 --steps 300 --traj /tmp/08-traj.csv
```

`./scripts/simulate.sh <example>` steps the built MJCF under gravity and, by
default, fails (exit 1) unless every keyframe stays above 80% of its initial
base height with |pitch| <= 25 deg; `--no-check-balance` reports without
failing, `--traj <file.csv>` dumps per-step `t,com_*,roll_deg,pitch_deg,qpos*`.
It holds the keyframe pose open-loop, so unstable robots (e.g. 08 on its own)
will fail the check — that is the check working. `python3 scripts/simulate_test.py`
covers the checker itself.

- `scripts/rl_env.py` → `CadRlEnv(build_dir)`: Gym-style `reset()`/`step()`,
  normalized observations, domain randomization, task-driven rewards.
- `scripts/train_rl.py` → ARS (`--policy linear|mlp`); optional PPO needs
  `pip install gymnasium stable-baselines3`.
- Outputs: `build/<n>/rl/policy.json`, `policy_weights.h` (C99
  `rl_policy_step(const float *obs, float *act)`), `training_log.csv`.

## SceneNode transform order pitfall

- `@step_cad.SceneNode` stores a single `(tx, ty, tz, rx, ry, rz)` transform
  and ALWAYS applies **rotations (`Rz * Ry * Rx`) BEFORE translation
  (`Translate(tx, ty, tz)`)** — regardless of the order `.translate(...)` and
  `.rotate_x/y/z(...)` are chained!
- **Trap:** Calling `.translate(z=-w/2).rotate_x(90).rotate_z(ang)` does NOT
  center an extruded prism before rotating; it rotates first and then shifts the
  result down by `-w/2` along world Z!
- **Rule:** Always define profiles in local origin-relative coordinates, write
  `.rotate_x/y/z(...)` before `.translate(...)` to match execution order, compute
  the post-rotation world translation explicitly (e.g.
  `tx = -(w/2)*sin(ang), ty = +(w/2)*cos(ang), tz = z_base`), and visually
  verify rotated sub-features with `solidcraft-cli snapshot` before exporting.

## Safety and hygiene

- Never run `./update.sh` (maintainer-only) or `find` on home/toolchain roots.
- Never commit generated artifacts or leave multi-GB build caches.
- Keep source and Markdown files newline-terminated; use `///|` blocks and
  functional style; sort imports and dependencies lexicographically.
- CLI errors: `@cli.eprintln(...)` then `abort("")` (never `println`).

## Field notes (2026-12 hardening)

- `--assembly-detail <level>` caps only bodies whose `PartMeta` carries
  `detail = Some(...)` above the cap; nothing in-tree tags bodies yet, so the
  default is a no-op. Tag printables with `PartMeta::with_detail(...)` to opt
  in; printables always build at `max(--detail, detailed)`.
- Gearbox-family examples (01, 03, 04) get exploded views from the hand-tuned
  `gearbox_exploded_design()` in `examples/common/occt-eval.mbt`; 12-raiway-biped
  uses declarative `ExplodeSpec`s on its attachments. Do not migrate 01/03/04
  to specs without a golden-test first (see `gearbox-explode_wbtest.mbt`).
- `./scripts/simulate.sh` fails its balance check on 08 by design (open-loop
  biped); 09 passes. Use `--no-check-balance` only to inspect, not to ship.
- `control_params.h` (not stdout) carries `ROBOT_LQR_POSE_*`; `--control`
  itself prints the ros2_control YAML only.
- `check_doc_coverage.py` skips `#`-attribute lines between `///` docs and the
  declaration (it previously misreported documented `#derive(...)` types).
- `.mbti` diffs from the audit are purely additive; `pub(all)` structs gained
  fields (`Component::analysis_poses`, `PartMeta::detail`) instead of new
  types.
- `explode_offsets()` names nodes with the same collapsed
  `{link}_{part_group}` rule used by the STEP writer, so multi-body library
  gearsets count once per body for OCCT's occurrence matching. Examples whose
  assembly contains OCCT-evaluated CSG bodies (01, 03, 04 loose boolean parts)
  still fall back to the flat glTF in `START-HERE.html`: OCCT names the
  evaluated product `evaluated`, which cannot be matched to declared offsets.
  This is a pre-existing limitation of the GLB explode-metadata path, not a
  build failure; the exploded STEP and plan are unaffected.
