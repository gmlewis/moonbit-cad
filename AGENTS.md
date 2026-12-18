# Project Agents.md Guide

This is a [MoonBit](https://docs.moonbitlang.com) project.

## Project Structure

- MoonBit packages are organized per directory, for each directory, there is a
  `moon.pkg` file listing its dependencies. Each package has its files and
  blackbox test files (common, ending in `_test.mbt`) and whitebox test files
  (ending in `_wbtest.mbt`).

- In the toplevel directory, this is a `moon.mod` file listing about the
  module and some meta information.

- **Workspace Preference**: Avoid creating separate `moon.mod` files for
  new examples unless absolutely necessary (e.g., when requiring a large
  dependency like a specific font data package that shouldn't be in the root).
  If an example can run using only root dependencies, keep it as part of the
  main workspace.
- **Programs that need the current repository**: a package of the root module
  imports `gmlewis/cad/...` without a version and gets this repository's code.
  A program that must be its own module, such as `tools/actuator-studio`,
  commits a `moon.work` in its own directory listing itself and the repository
  root as members, with paths inside the repository. `moon.work` files are
  part of the repository: keep them valid for a checkout of this repository
  alone, and do not commit one that points at sibling repositories.

## Architectural Principles (CAD Package)

The `cad` package follows an **intent-based architecture**. Do not revert to eager B-Rep generation.

1. **Separation of Intent and Implementation**:
   - `Shape` and `SceneNode` capture *what* the user wants (e.g., "a cube at (10,0,0)").
   - `Design` stores a Scene Graph (`Array[SceneNode]`).
   - Compilation to STEP entities is deferred until `Design::compile()` is called.

2. **Decentralized Compilers**:
   - Each shape has its own compiler (e.g., `compiler_cuboid.mbt`).
   - Compilers take a `StepContext` and return a `@step.Ref` to the generated B-Rep solid.

3. **StepContext & Deduplication**:
   - Use `StepContext` for all repository operations.
   - Always use `ctx.direction()`, `ctx.vector()`, and `ctx.cartesian_point()` to ensure geometric primitives are deduplicated, keeping the STEP file efficient.

4. **Fluent API**:
   - Maintain the builder pattern (`Shape::new().with_name().translate()`).
   - All transformations should return a new `SceneNode` or `Shape` intent, never mutate the repository directly.

5. **The kernel boundary is deliberate — SolidCraft is the CAD engine**:
   - This repository is kernel-free **by design**. It authors intent and exact
     STEP; it does not implement a CAD kernel. **SolidCore / SolidCraft is the
     required engine** for boolean trimming, fillets/chamfers, tessellation,
     interactive edits, and vendor-part repair.
   - The layer boundaries, data flow, and conventions are described in
     [`docs/architecture.md`](docs/architecture.md).
   - `difference()`/`union_all()` concatenate child faces in the flat writer.
     That is the kernel-free nominal representation, **not a defect**. Do not
     "fix" it by attempting real CSG in this repo; resolve it with the engine
     (`--bake <path>` for a one-command flat, trimmed B-Rep STEP, `--view`,
     `Design::write_step_evaluated()`, or SolidCraft).
   - A boolean nested inside another boolean contributes no faces and is
     reported as an error by `Design::diagnostics()`.
   - Designs containing a nominal boolean carry a one-line notice in the STEP
     header; `Design::to_step_file_checked()` refuses error designs.
   - **Exact vendor STEP parts:** `@cad.BodyPart::imported_step` (backed by
     `@cad.ImportedStep` in `../moonbit-17-step`) places a static vendor B-Rep
     exactly. The flat writer seeds its repository with the parsed STEP and
     bakes the body's rigid transform into the imported points/directions, and
     rewrites the file's shape-representation placement to the identity so it
     is not applied twice; multiple imported STEP files per design are
     supported (the compiler merges them with disjoint entity ids). URDF,
     collision checks, and the glTF fallback use the imported solid's bounding
     box. The imported repository also has a query/edit layer:
     `BodyPart::imported_step_summary/products/colors/planar_faces/...` inspect
     the entity graph, and `BodyPart::edit_imported_step` (or
     `Component::edit_imported_step`) applies entity-level edits such as a
     product rename, color change, point/direction update, or removal of an
     unreferenced entity, rebuilding the body's bounding box, inertial, and
     collision primitive. This is repository editing, not a kernel: do not
     expect trimming, repair, healing, or topology re-authoring of imported
     geometry.
   - **Library STEP output stays kernel-free; tools may evaluate it:** the
     library's STEP writers must not invoke OCCT (`to_step_evaluated()`,
     `eval_boolean_component()`, or `csg_eval.py`). Use
     `Design::to_csg_step()` / `Component::to_csg_step()` for any design that
     contains booleans so the file carries native STEP `CSG_SOLID` /
     `BOOLEAN_RESULT` trees. `to_step_file()` is the flat/nominal writer: it
     concatenates boolean children's faces and never trims them, so use it only
     for boolean-free designs. The **headless** SolidCraft 0.62 CLI/MCP does
     not import STEP CSG (a CSG-only file reports "no bodies"; a mixed file
     imports only its flat leaves; `reader: cadmpeg` imports the leaves as
     separate uncut bodies), so an end-user tool such as a studio may run
     `scripts/csg_eval.py` after export to write a flat, trimmed STEP for
     SolidCraft and slicers, keeping the CSG tree beside it. `--bake <path>` is
     the documented headless default for anything claiming trimmed B-Rep: it
     shells out to the same `scripts/csg_eval.py` evaluator, which now falls
     back to Python OCP (`cadquery-ocp`) alone when SolidCraft and DRAWEXE are
     absent; `--eval` and `--print-parts` share that path. Native SolidCraft
     command scripts (`write_solidcraft_script`) are evaluated by the engine on
     load; that is a different path from STEP CSG. The desktop GUI's STEP
     import may evaluate CSG where the headless CLI does not — verify a
     CSG-only file in the GUI before relying on it.
   - **Mate connectors snap to contact planes:** put each mate's origin on the
     face or end of the feature it represents (a bore's mouth, a shaft's tip, a
     plane's contact face) with zero offset/twist, so `merge_rigid()` or a CAD
     snap with no extra parameters lands the part in its final pose. Offsets,
     twists and re-phased mates at the call site are a smell; fix the mate
     definition instead. Expose mate connectors only on open, user-facing
     mounting interfaces (holes already occupied by assembly screws should model
     the fastener and omit mate connectors), and validate spoked-plate hole
     clearances in 2D so cooling air gaps are not pushed outward by 1D radial
     checks.
   - **Reporting rule:** never present nominal booleans, or the flat writer's
     lack of trimming, as a defect, limitation, caveat, or warning in
     user-facing reports. It is the intended kernel boundary. Mention it only
     when the user explicitly asks about boolean evaluation, or when a feature
     specifically requires trimmed B-Rep, and then name the engine path that
     provides it.

## Coding convention

- All source code and markdown files should end in a newline.

- MoonBit code is organized in block style, each block is separated by `///|`,
  the order of each block is irrelevant. In some refactorings, you can process
  block by block independently.

- Prefer **functional-style programming**:
  - Use `map`, `filter`, `fold`, etc., over manual `for i = 0...` loops.
  - For simple iteration, use the idiomatic `for x in array { ... }` or `for i in 0..<n { ... }`.
  - **Range Precedence**: To ensure `moon fmt` doesn't break range logic, use explicit parentheses: `0..<(n - 1)`.

- Try to keep deprecated blocks in file called `deprecated.mbt` in each
  directory.

- Try to keep filenames relatively short and consistent; 30+
  characters in a filename is starting to feel pretty long.

- Please keep `using` statement contents lexicographically sorted for fast
  visual recognition.

- Please keep imports within `moon.pkg` and dependencies within `moon.mod`
  lexicographically sorted.

## Tooling & Verification

- `moon fmt` is used to format your code properly.
- `./test-all.sh`: Blazing fast unit tests and format checks. Run this frequently.
- New repo automation (helper scripts, checkers, codemods) is written in
  MoonBit, never as new Python/shell files. Use one of two shapes:
  - **Standalone scripts** that need no library code: `.mbtx` script mode
    (`moon run scripts/<name>.mbtx`). Note that script-mode resolution pulls
    imports from the registry — it cannot see the local module.
  - **Tools that use the library**: an executable package under `scripts/`
    importing `gmlewis/cad` (see `scripts/explode-plan/`), run with
    `moon run scripts/<name>`.
  Convert an existing Python/shell script only when you are already touching
  it and it has no OCCT/MuJoCo/NumPy dependency. Python remains for
  OCCT/OCCT-subprocess tooling and `test-all.sh` pytest-style glue.
- `./test-all.sh` runs both the MoonBit suite and the remaining Python tool
  tests.
- **Two-tier CI invariant (`check.yml` vs `step-validation.yml`)**:
  - `check.yml` (and `moon test`) must remain **pure-MoonBit** with **no external CAD kernel** (`solidcraft-cli`, `occt-draw`, `DRAWEXE`, or Python OCP). Never add OCCT/OCP installation back to `check.yml`, and never add unguarded kernel-dependent tests to `moon test`. Either place kernel-dependent integration tests in `scripts/*` run by `step-validation.yml`, or guard them to skip when no kernel is present unless `REQUIRE_CAD_KERNEL=1` is set (and run them with `REQUIRE_CAD_KERNEL=1` in `step-validation.yml`).
  - `step-validation.yml` (pinned `ubuntu-24.04`) installs `occt-draw` and `cadquery-ocp` for example generation, baking, and STEP/URDF validation; those steps fail loudly when OCCT or OCP is missing rather than writing nominal output.
- `moon run scripts/validate-step -- <file.step>`: STEP syntax/reference
  checks, per-shell
  edge topology and orientation, PLANE planarity, OCCT checkshape, and
  watertight tessellation (`--no-mesh` skips tessellation; `--gmsh` adds a
  second mesher).
- `scripts/render_step.py <file.step> <out.png>`: Four-view OCCT preview
  (isometric/top/front/side) composited into one PNG. Requires OCCT `DRAWEXE`,
  Inkscape, and `sips` (macOS) or ImageMagick. Smoke test only — never use it to
  judge whether a model looks right or matches a reference photo; inspect geometry
  in SolidCraft instead (see the `solidcraft-inspect` skill). Agents use the
  headless `mcp__solidcraft__*` tools or `solidcraft-cli snapshot` /
  `solidcraft-cli eval` directly, never open the GUI, and cross-check
  `.connectors.tsv` sidecars against straight-on renders. When matching photos,
  calibrate `px/mm` and overlay candidate contours on a scratch copy first.
  - **macOS Rendering Quirk**: `DRAWEXE` must be called via a STDIN pipe (not a
    script file or `-c`) to properly initialize the Cocoa event loop. It emits
    `.ppm`; the script converts it with `sips` or ImageMagick.
- `moon run scripts/render-solidcraft -- <file.step> <out.png>`: Shaded
  four-view
  preview using `solidcraft-cli snapshot`, composited with Inkscape. Requires
  SolidCraft and Inkscape. Use as a quick overview only — for defect analysis,
  capture full-resolution multi-angle, zoomed `--camera`, and `--section`
  SolidCraft 3D screenshots directly (`solidcraft-cli snapshot` or
  `mcp__solidcraft__screenshot`) as described in `solidcraft-inspect`.
- `scripts/csg_eval.py <file.step> -o <out.step>`: Evaluates a CSG STEP
  boolean tree into a flat B-Rep through OCCT `DRAWEXE`.
- `moon run scripts/validate-urdf -- <file.urdf>`: URDF structural and
  physical checks; `--check-meshes` also verifies referenced mesh files.
- `./build-part.sh <n>` also runs
  `moon run scripts/check-supplier-links -- build/<n>`. Every
  purchased BOM line must have a real supplier and URL in the example's
  `supplier-links.txt`; follow `.claude/skills/sourcing-parts/SKILL.md` when
  filling or refreshing those links.
- `scripts/check_interferences.py --parts-dir <dir>`: exact positive-volume
  overlap between world-posed per-link STEP files, compared solid-by-solid
  (generate them with `--posed-parts <dir>`). Uses OCCT `bcommon`; the component collision package
  is the conservative in-library first pass (`--collisions`).
- Design checks, run on an assembled `Component` through the shared example
  CLI: `moon run scripts/design-check -- <n> [options]` runs all of them on one
  example (and `scripts/check-bom` on its build package). The individual flags:
  - `--audit [--audit-filter TEXT]`: every body's world bounding box and
    mass; errors on a stale placeholder inertia (a body built from a 1 mm
    placeholder and given a new node) and advises on bodies that touch
    nothing. `--fit-near TEXT [--fit-radius MM]` lists what sits within a
    radius of the named bodies.
  - `--holes [--min-wall MM]`: the world entry/exit center of every profile
    hole, plus profile validity; a hole that crosses its profile boundary is
    an error because the STEP writer emits nothing for that profile.
  - `--fit`: `scripts/check_interferences.py` on world-posed per-link STEP
    files written to a scratch directory, so no manual `--posed-parts` step.
  - Build a plate with `BodyPart::from_scene_node(node, density~, part~)`
    after placing its node, never by replacing `node` on a `box_mm`
    placeholder.
- `scripts/check-bom [build/<n>]`: cross-checks `bom.csv`, `fasteners.csv`,
  and the example's `supplier-links.txt` (links both ways, unit costs, screw
  length against its part number, fastener counts against stock).
- `scripts/snap <file.step> <name fragment> [--section x|y|z] [--flip]
  [--zoom F] [--out DIR]`: `solidcraft-cli snapshot` aimed at the named
  bodies, cut open through their center by default so interior parts show.
- `moon run scripts/cad-mcp`: stdio MCP server over the existing CLI exposing
  `inspect`, `export_step`, `measure`, `validate`, and `snapshot`. It never
  imports the library, returns `inspect@1` documents as its inspect contract,
  and turns missing OCCT or SolidCraft into a clear MCP tool error.
  `moon run scripts/mcp-test` is the hermetic round-trip contract test.
- Note that an agent should _NEVER_ have to call `./update.sh` as that is used
  by the package maintainer when it is known that external dependencies have been updated.

### Error and exit-code contract

Every shared example CLI (`examples/common/output.mbt`) reports a failure
through one helper, `report_failure`, and never through `abort`, whose
`PanicError` trace and exit 134 cannot be told apart from a crash by a script.

| Exit | Meaning |
| --- | --- |
| 0 | success |
| 1 | design-check, validation, or I/O failure |
| 2 | usage error: unknown flag, bad value, missing argument |

Without `--json-errors`, a failure prints one `error: <message>` line per
detail on stderr (a design check can report several). With `--json-errors` it
prints exactly one line:

`{"schema":"gmlewis/cad/error@1","code":"<code>","message":"<one line>"}`

The stable codes are `unknown_flag`, `usage_error`, `invalid_value`,
`bad_output_path`, `bad_export`, `input_read_failed`, `part_build_failed`,
`assembly_failed`, `design_check_failed`, `step_validation_failed`,
`urdf_validation_failed`, `no_rl_task`, `explode_failed`,
`explode_check_failed`, `chamfer_failed`, and `bake_failed`. Branch on `code`, never on the
message text; the message is one line and may be reworded. Examples call
`@common.parse_args` rather than `@cli.parse`: `@cli.parse` panics on a usage
error, while `parse_args` detects an undeclared flag and reports every usage
error as exit 2.

`bad_output_path` covers every output path in `OutputPaths`: a file output
whose parent directory is missing or is not a directory, and a directory
output (`--package`, `--bundle`, `--print-parts`, `--posed-parts`) whose path
already exists as a regular file. It is reported before anything is written,
so a rejected path never leaves half a build package behind. `bad_export`
covers an output the requested format cannot represent: the released Blender
exporter aborts on an imported vendor STEP solid, so `--bpy`, `--blender` and
`--blend` reject such a design and name the body; `-o`, `--bake` or `--eval`
carry the imported B-Rep instead.

The contract covers every example entry point: the shared writer
(`examples/common/output.mbt`), the gearbox CLI
(`examples/common/gearbox-cli.mbt`), and each example's own flag validation in
`examples/*/main.mbt`. Exit 2 marks a failure the command line caused (a bad
flag value or combination, a pose that cannot be assembled, a rejected gear
parameter); exit 1 marks a design, validation, I/O, or explode-plan failure.
A shared helper several frames below `main` has no `OutputPaths` to read, so
it takes the flag from `@common.json_errors_flag()` instead of threading it
through every signature.

`moon run scripts/dev-ux-test` walks `examples/**/*.mbt` and fails on any `abort(`
that is not in its allow-list, and fails on an allow-list entry that no longer
matches anything. A new panic site therefore cannot slip back in. The
allow-list is for internal invariants only, such as a lookup whose argument is
a literal in the same file; a failure a flag can reach is a `report_failure`
with the status above.

### Agent execution rules

`README.md` and every `examples/*/README.md` are written for human users: they
show `--view`, `-o`, `--package`, `--check` and `--analyze` invocations and
deliberately contain no agent instructions. When running a command copied from
a README, add `--headless` first.

- **Always pass `--headless`** to `./run-example.sh` for every example run and
  every validation. `run-example.sh` documents it as the agent replacement for
  `--view`: it generates only, writes to `/tmp/<example>.step` (or the `-o`
  path), and never opens or raises SolidCraft.
- Never use `--view`, `open -a SolidCraft`, `osascript ... activate`, or any
  other GUI-raising path. Use the headless `mcp__solidcraft__*` tools or
  `solidcraft-cli snapshot` / `solidcraft-cli eval` directly.
- `--headless` never raises the GUI — that is its whole meaning. It is
  allowed with every output (`-o`, `--gltf`, `--urdf`, `--blend`, `--bpy`,
  `--bundle`, `--package`), and it is refused with `--view`, which exists to
  open the GUI: `--headless --view` exits 1 before anything runs.
- `--view` chooses its output from the design via `design_needs_kernel`: a
  design with no boolean join/cut or edge trim writes a flat STEP and opens it
  directly in SolidCraft; one that needs a kernel writes a SolidCraft JSON
  command script plus STEP leaf pieces under `<base>.leaves/` and streams the
  script live. The emitter keeps all body creation/transforms and appearance
  commands first and all `solid.combine` commands last, so SolidCraft renders
  every piece before running the joins/cuts. Never route a design that needs a
  kernel to the flat STEP writer for a view; agents still use `--headless`
  and never `--view`.
- `AGENT-CHEATSHEET.md` is the agent quick reference for the builder API,
  `Component` compilers, mates and joints, shared CLI flags, and inspection
  commands. Humans typically do not read it.
- `./test-all.sh` (moon fmt, moon info, full unit suite) is the fast check;
  run it frequently. After a geometry change run
  `moon run scripts/validate-step -- --no-mesh <file.step>`; full tessellation
  and the evaluated export path are the slowest steps and are only for tasks
  that need them.
- Keep `README.md` free of agent rules. Put agent-only guidance in this file,
  not in user-facing docs.

### Disk usage

Keep the working tree light. `moon` rebuilds quickly, so build caches and
generated artifacts are disposable.

- Do **not** regenerate every example after every change. Validate the changed
  artifact(s) directly, e.g.
  `./run-example.sh 02-planetary-actuator --headless --check`
  followed by `moon run scripts/validate-step -- --no-mesh /tmp/<file>.step`.
  Run the full example matrix only at a meaningful checkpoint or when asked.
- `_build/` (the MoonBit build cache) can grow to gigabytes. Delete it when it
  is large; it is generated and safe to remove. Do not leave multi-gigabyte
  caches or repeated generated copies around.
- **Where scratch files go** (the one canonical rule; other docs point here):
  - Plain STEP/PNG/STL artifacts you generate and inspect yourself go to
    `/tmp`.
  - Anything SolidCraft itself must *open* — `mcp__solidcraft__open`,
    `solidcraft-cli snapshot --in`, `solidcraft-cli eval --in` — goes under the
    repository's ignored `target/` (e.g. `target/solidcraft/in.step`), because
    SolidCraft's headless server refuses `/tmp`. `run-example.sh --view`
    already writes inside the repository (`_build/solidcraft-view/`).
  - Never write generated artifacts into tracked directories and never commit
    them.
- Do not use OCCT/DRAWEXE tessellation or the evaluated export path unless the
  task needs it; they are the slowest and largest steps.

### STEP size budget

Default-detail STEP sizes for the reference actuators are recorded so an
accidental geometry blow-up fails `moon test` at >110% of the recorded bytes
(`components/step_budget_test.mbt`):

| Reference | Recorded bytes | Budget (110%) |
| --- | ---: | ---: |
| `planetary_bldc_actuator()` default | 37,323,839 | 41,056,223 |
| example-02 actuator (`a12_8318_100kv`, herringbone) | 33,129,185 | 36,442,104 |

When an assembly is deliberately larger, pass
`--assembly-detail simplified|detailed|fully-modeled` to cap the
assembly/exploded STEP export instead of raising the budget. The budget is a
regression guard, not a geometry requirement: do not change the recorded
numbers without an explicit decision to change the STEP size contract.

## Documentation

- [`docs/getting-started.mbt.md`](docs/getting-started.mbt.md) is the user
  tutorial. Its MoonBit blocks are `mbt check` fences compiled by `moon test`,
  so a snippet that stops compiling fails CI. Update the snippet and the prose
  together.
- `scripts/build_apidocs.sh` builds the static API-doc site (`moon doc` for
  all three modules) into `_site/api/`; `moon run scripts/build-gh-pages`
  expects that directory to be produced by the former when the site should
  ship API docs. Neither script publishes anything — copying `_site/` into the GitHub
  Pages artifact is a separate, human-triggered step.
- `README.md` and `examples/*/README.md` are user-facing documentation, not an
  agent handbook. Keep them concise, task-focused, and free of progress logs,
  dated change notes, first-person narratives, and any instructions addressed
  to agents (including `--headless` and SolidCraft window rules). Keep them
  useful to new users: retain run/build commands, validation commands, and
  pointers to `--help`. Put agent-only guidance in this file under
  "Agent execution rules".
- All examples are theoretical designs: no part has been fabricated, assembled,
  or physically validated. State this once in the top-level `README.md` and
  point to it from the example READMEs. Do not describe models as measured,
  exact, precise, or validated against hardware; avoid grandiose claims about
  precision and exactness.
- `templates/starter/` is the standalone project a new user copies instead of
  typing the Quick start program: its own `moon.mod`, its own small CLI, and no
  import of `examples/common`. Its `gmlewis/cad@<version>` pin must equal the
  latest release, the newest `## [v<version>]` heading in `CHANGELOG.md`;
  `moon run scripts/onboarding-test` updates a stale pin in place and reports
  the change instead of failing, so a release updates the pin with the
  changelog and the template keeps compiling against a published version.
- Never restate quantities, dimensions, ratios, masses, volumes, part counts,
  layer orders, or vendor status in committed Markdown. Those come from the
  generated `build/<n>/` output and from the code.
- Always preserve the `## Status` / `$ moon version --all` compiler-version
  block in the top-level `README.md`. The script
  `~/tools/bin/update-moonbit-version-readme.go` rewrites that block across
  every `../moonbit*` repository; removing or reformatting it breaks the
  update. Do not treat it as a dated status note.
- Exploded views are declared with `@cad.ExplodeStack`. `group()` takes exactly
  one `@cad.ExplodeLayer` value: build it with
  `ExplodeLayer::new(label~, patterns~)` and its fluent `with_*` methods
  (`with_side`, `exact`/`glob`/`with_match_mode`, `with_predicate`,
  `with_slide`, `with_color`, `with_host`, `with_reason`, `with_gap`). Give every
  layer a `label` and `reason`; use `with_host` on fastener layers.
  `offsets()` and `apply()` are strict by default: they raise `ExplodeError` on
  unclassified nodes, empty layers, or a broken host assertion; use
  `allow_unmatched()` for intentionally stationary nodes, and
  `placements()`/`diagnostics()`/`plan_json()` for
  introspection that must not raise. Stack-based views never hand-write
  `if name.contains(...)` offset or color chains — declare an `ExplodeLayer`
  instead.
  The one deliberate exception is the wheel/gearbox family (examples 01/03/04):
  `gearbox_exploded_design()` in `examples/common/occt-eval.mbt` uses a
  hand-tuned radial layout (fixed Z tiers, per-node radial fan-out and dashed
  trace sticks) that a coaxial stack cannot represent. Its classification is
  pinned by `examples/common/gearbox-explode_wbtest.mbt`, so any future cleanup
  is caught by golden tests rather than a silent zero offset or default gray.
- All three explode mechanisms declare one canonical output, defined by
  the `explode-plan` module (`explode-offsets.json`, schema
  `gmlewis/cad/explode-offsets@1`): explicit per-node offsets with optional
  color and assembled center. Emit it with `@cad.ExplodeOffsets::coaxial/freeform`
  and `ExplodeStack::to_offsets()`. Nothing is reconstructed by comparing
  assembly STEP against exploded STEP; `explode.json` is glTF animation data
  only. One plan builder and one checker path consume the offsets, with
  `layout` (`coaxial` | `freeform`) selecting geometric rules. Duplicate node
  names are valid — instanced STEP solids share a product name.
  `Component::explode_diagnostics()` validates joint-tree specs; only
  non-finite offsets and duplicate links fail `--check-explode`, while
  ineffective specs and order regressions are advisory.
- Every example that emits `exploded.step` also emits `explode-plan.json`
  into `build/<n>/`. Stack-authored plans carry labels,
  hosts and reasons; `moon run scripts/explode-plan` derives one from the
  declared `explode-offsets.json` for examples exploded from joint
  `ExplodeSpec`s instead of a declared stack (`./build-part.sh` runs it).
  `moon run scripts/check-explode --` validates every plan, and
  `moon run scripts/explode-strip` prints the layer strip. Do not restate
  layer order in committed Markdown. `--check-explode` is handled by the
  shared `write_output`.
- `./test-all.sh` also runs the remaining Python tool tests,
  `moon run scripts/check-docs`, and `moon run scripts/check-explode -- --all`.
- User documentation lives in `README.md`, `ROADMAP.md`, and `docs/`.
- Development-only reference material lives in the ignored scratch files and is
  not published.

## Documentation & IDE

- `moon doc` builds a static site from `///` doc comments into
  `_build/doc/<module>/` (one HTML page per source file plus a sidebar and a
  copy of `README.md`). It **never fails** on missing docs, so coverage is
  enforced separately: `moon run scripts/check-doc-coverage --all` must print
  `doc coverage: OK`. Serve the site locally with `moon doc --serve` (e.g.
  `moon doc --serve --bind 127.0.0.1 --port 3000`) and open the printed URL.
- `moon ide doc` is the fastest way to inspect API docs from a terminal:
  ```
  moon ide doc ''                        # symbols in the current package
  moon ide doc 'Component'               # a type and its methods
  moon ide doc 'Component::add_body'     # one method
  moon ide doc 'Component::*explode*'    # glob across a type's methods
  ```
  Also useful: `moon ide outline <file>`, `moon ide peek-def`,
  `moon ide find-references`, `moon ide hover`. Prefer these over ad-hoc
  grep for "where is/uses X".
- `moon info` regenerates `pkg.generated.mbti`. Review its diff like an API
  changelog; CI runs `moon info && git diff --exit-code`. Never hand-edit
  `.mbti` files.
- `README.mbt.md` is both Markdown and a black-box test file: fenced
  ` ```mbt check ` blocks run under `moon test`. In this repo `README.mbt.md`
  is a symlink to `README.md`; in the satellite repos the convention is
  reversed (`README.md` is the symlink). Use `mbt nocheck` for snippets that
  must not execute.
- Every new `pub`/`pub(all)` declaration and every `pub(all)` field ships
  with a real `///` doc: state the contract, units, and error behavior, not
  a restatement of the name. New or non-obvious public APIs also get at
  least one `mbt check` doc example.

## Error Handling

- **CLI/Main**: Never use `println` for errors. Report a user-facing failure
  through `@common.report_failure(json_errors, status, code, [msg])`: exit 1 for
  a design, validation, or I/O failure and 2 for a usage error, so the exit
  code and the `--json-errors` line stay documented. `@cli.eprintln` plus
  `abort("")` is only for an internal invariant a flag cannot reach, and every
  such site belongs in the allow-list in `scripts/dev-ux-test`.
- **Library**: Use `Result` or `raise` for internal logic errors.

## Geometry Pitfalls (`@step_cad.SceneNode` Transform Order)

- `@step_cad.SceneNode` stores flat `(tx, ty, tz, rx, ry, rz)` Euler fields and
  ALWAYS evaluates **rotations (`Rz * Ry * Rx`) BEFORE translation
  (`Translate(tx, ty, tz)`)**, regardless of the method-chaining order of
  `.translate(...)` and `.rotate_x/y/z(...)`.
- Never rely on `.translate(...).rotate_x(...)` to pre-center a profile before
  rotating (e.g., centering an `ExtrudedProfile` of width `w` along `z` before
  `rotate_x(90)`): the translation is applied *after* the rotation in world
  coordinates. Instead, keep the 2D profile in local coordinates, write
  `.rotate_*()` before `.translate()` to reflect actual evaluation order,
  compute the post-rotation world `(tx, ty, tz)` offset explicitly, and
  visually verify with `solidcraft-cli snapshot` when adding rotated features.
