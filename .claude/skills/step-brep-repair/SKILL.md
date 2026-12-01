---
name: step-brep-repair
description: Diagnose and fix invalid STEP B-Reps in this repo — validate_step.py / OCCT checkshape failures (SelfIntersectingWire, UnorientableShape), bad vendored STEP assets in components/vendor/, and micrometre-scale tangency defects. Also covers authoring collision-free exploded views with @cad.ExplodeStack. Use whenever checkshape fails, a vendor STEP is suspect, or an exploded.step needs fixing.
---

# Diagnose and repair STEP B-Reps

## Triage: your geometry or a vendored asset?

`python3 scripts/validate_step.py --no-mesh <file.step>` runs syntax, reals,
references, shells, topology, orientation, planarity and OCCT `checkshape`.
`checkshape` is `scripts/validate_with_occt.sh` → DRAWEXE `testreadstep` +
`checkshape`. Its message `Faulty shapes in variables faulty_1 to faulty_N`
means N sub-shapes; the lines above name the `BRepCheck_*` statuses.

Before touching any generator, prove where the fault lives:

```bash
scripts/validate_with_occt.sh <raw-vendor>.step     # assets in components/vendor/
scripts/validate_with_occt.sh build/<n>/assembly.step
```

If the raw vendor asset and the untouched `assembly.step` fail identically, the
generated/exploded STEP is innocent. Report that explicitly rather than
"fixing" the writer. Vendored exact B-Reps are placed as-is by
`@cad.BodyPart::imported_step`; this repo does not repair imported geometry by
design (SolidCore/SolidCraft is the engine for that).

## Pinpoint the faulty sub-shape

`OCP` (OpenCASCADE Python bindings) is installed. Read the STEP with
`STEPCAFControl_Reader` (`SetNameMode(True)`, `Transfer`) and walk the XCAF
tree to get per-leaf `(name, shape)`. Then, for each leaf:

```python
from OCP.BRepCheck import BRepCheck_Analyzer, BRepCheck_Status
an = BRepCheck_Analyzer(shape, True)
if not an.IsValid():
    res = an.Result(face)          # or wire / shell / edge
    list(res.Status())            # ints -> BRepCheck_Status names
    # walk with TopExp_Explorer(shape, TopAbs_FACE / TopAbs_WIRE / ...)
    # downcast with TopoDS.Face_s / Wire_s / Edge_s before BRep_Tool calls
```

Print each bad face's bbox, surface type (`BRepAdaptor_Surface.GetType()`),
tolerance, and its wire's ordered edges. `BRepTools_WireExplorer` gives edges
in wire order; `BRepAdaptor_Curve` gives curve type, circle
center/radius and `FirstParameter`/`LastParameter`. Note that
`edge.Orientation()` is `REVERSED` for most STEP edges — flip p0/p1 when
reconstructing the traversal.

A wire-only `BRepCheck_Analyzer(wire).IsValid()` can say `True` for a wire that
the whole-shape analyzer flags: self-intersection needs the face context.

## The defect pattern: split tangent point

Two circular arcs that should be exactly tangent are a classic source of
`BRepCheck_SelfIntersectingWire` (and the resulting
`BRepCheck_UnorientableShape` on the face). Measure the gap; a guess is
unreliable:

```python
d  = hypot(c5.x - c4.x, c5.y - c4.y)
overlap = d - (r4 + r5)     # 0 means exactly tangent
```

A **negative** overlap of only a few nanometres still makes OCCT's exact
intersection test report a crossing — OCCT is not tolerance-based here. Worked
example from `components/vendor/krc-custom-motor.step`: one `CIRCLE` had
`R = 3.00000359999925` instead of `3.0`, so `d - (r4 + r5) = -3.6e-6 mm`
against a neighboring `R = 3.1` circle. The face was 1 of 3081 faces in one
of 86 solids; a single planar face at z = 43.525 with an 8-edge wire around a
concave relief notch. `main.mbt`'s `pcb_board_outline()` documents the same
upstream "split tangent point 1.8 um out of position" and works around it
with chords.

## Surgical STEP text patch (preferred over re-export)

Re-exporting a repaired shape through `STEPControl_Writer` tripled that 4.9 MB
asset to 13.6 MB and preserved the defect. Instead patch the file text —
STEP entities are one `#id=TYPE(args);` record each, often spanning lines:

```python
import re
from pathlib import Path
text = Path(p).read_text()
ents = {int(m.group(1)): m.group(2).strip()
        for m in re.finditer(r'#(\d+)\s*=\s*(.*?);', text, re.S)}
# CIRCLE('',#433395,3.00000359999925) -> resolve AXIS2_PLACEMENT_3D ->
# CARTESIAN_POINT to confirm the center, then replace the radius token.
```

Rules that matter:

- Patch **every occurrence** of the bad value consistently. In the worked
  example the value appeared in one `CYLINDRICAL_SURFACE` and two `CIRCLE`s;
  changing only the circle would put the edge curve off its surface.
- Keep the diff to a few tokens; `diff old new` must show only those lines.
- STEP reals need a decimal point (`3.0`, not `3.`).
- Verify afterwards: `validate_step.py --no-mesh`, and an OCP comparison of
  solid/face/edge counts, bounding box and volume. The worked example changed
  volume by 0.001 mm³ out of 80871.519 (1.3e-8 relative) — acceptable.
- Updating the hardcoded `vendor_volume_mm3` constant is unnecessary at that
  precision; note the tiny drift instead of churning the constant.
- Render the patched asset once with `solidcraft-cli snapshot --view iso` and
  re-run `./build-part.sh <n>` so `build/<n>/*.step` picks it up.

## Approaches that did not fix it (already tried)

| Attempt | Outcome |
| --- | --- |
| `UNCERTAINTY_MEASURE_WITH_UNIT(LENGTH_MEASURE(0.01), …)` → tighter | no effect; the defect is geometric, not a declared tolerance |
| OCCT `ShapeFix_Shape` | still invalid, 3× larger file |
| `ShapeFix_Wire::FixSelfIntersection()` / rebuild face | returns `False`, rebuilt face still invalid |
| `solidcraft-cli run --in … --out …step` / `file.export_step` | original wire preserved |
| `body.repair` | refused: SMLib already accepts the part |

## SolidCraft's automatic correction

`solidcraft-cli eval --in <file> --json-out <out>.json` reports the engine's
import diagnostics. For the worked asset:

> `solid 'housing1': the file states a tolerance of 0.01 mm, but the part has
> edges as short as 1.913e-3 mm: read at 4.782e-4 mm`

SolidCraft re-reads at a ~21× tighter tolerance, imports all 86 solids
`closed: true` with `open_bodies_skipped: 0`, and measures the volume exactly.
`body.repair` answers "nothing to repair: SMLib takes the part, its check
passes and it has no gaps or holes". Raw OCCT `checkshape` is therefore
stricter than SMLib: a red `checkshape` can be an upstream B-Rep quirk that the
CAD engine already tolerates. Either repair the asset (see above) or report the
result as a pre-existing vendor quirk; the generator and the validator stay as
they are.

## Exploded views (STEP authoring)

Use the root-package helper `explode-stack.mbt`, exported as
`@cad.ExplodeStack`. `group()` takes exactly one `@cad.ExplodeLayer` value, built
with `ExplodeLayer::new(label~, patterns~)` and fluent `with_*` methods. It
measures each layer's real Z extent from `SceneNode::bounding_box()` and spaces
layers collision-free from an anchor; all bodies in a layer get the **same**
offset, so subassemblies (a bearing on its shaft, a bushing on its pin, a disk
with its shoulder ring) stay intact.

```moonbit
let stack = @cad.ExplodeStack::z_axis(
  anchor="krc_cover_cover_body", gap_mm=EXPLODE_GAP,
)
.group(
  @cad.ExplodeLayer::new(label="gear train", patterns=["gear", "bearing"])
  .with_reason("lift off housing"),
)
.group(
  @cad.ExplodeLayer::new(label="fan cover", patterns=["krc_cover_fan"])
  .with_predicate(fn(n) { !n.name.contains("fan_cover") }),
)
.group(
  @cad.ExplodeLayer::new(
    label="controller",
    patterns=["krc_pcb_", "krc_thermal_pad_"],
  )
  .with_side(@cad.ExplodeSide::Below)
  .with_slide((0.0, SLIDE_Y, 0.0)),
)
let offsets = stack.offsets(design)   // strict; Array[(String, (dx,dy,dz))], node order
```

Traps and rules learned:

- `group()` takes one `ExplodeLayer`. Options live on the layer value:
  `with_side`, `exact`/`glob`/`with_match_mode`, `with_predicate`,
  `with_slide`, `with_color`, `with_host`, `with_reason`, `with_gap`. There is
  one way to declare a layer — no `above_*`/`below_*` helpers.
- **Name-prefix collisions.** Layers are matched in declaration order and the
  first match wins. `"krc_cover_fan"` also matches `krc_cover_fan_cover`. Use
  `with_predicate` (or put the specific pattern first, or `.exact()`) when a
  shorter name is a prefix of a longer one.
- **Strict by default.** `offsets()` and `apply()` raise `ExplodeError` on
  unclassified nodes, empty layers, or a broken `with_host` assertion — an
  unmatched node is an error, not a silent zero offset. Declare intentionally
  stationary parts with `allow_unmatched()`, and use `diagnostics()`,
  `placements()`, `describe()` and `plan_json()` for introspection that must not
  raise.
- **Side-mounted parts** keep their layer but may need an extra slide; declare
  it with `with_slide` on the layer (and give the layer a `label` so the slide
  is documented). Put the board and its thermal pads in the same layer so they
  stay attached.
- **Assembly order** (verified against the physical model): bottom cover is
  the base; fan above it; fan cover above the fan; each screw group leaves
  along its insertion axis (motor-clamping screws above the motor); each
  bearing is pulled up out of the housing it seats in; long clamping screws
  leave from the top; the controller slides sideways.
- **Colors** attach per layer with `with_color`; they must match the fully
  qualified `to_design()` node names (they look like `krc_pcb_pcb_mcu`).
- `build/<n>/explode.json` is emitted by `scripts/step_to_glb.py` from the
  declared `explode-offsets.json` (node names must match the assembled STEP
  product structure, which is why imported bodies are renamed to their design
  node names); its `center` values are **volume centroids**, not
  bounding-box centers. Regenerate the whole package with `./build-part.sh <n>`
  so STEP, JSON, glTF, views and the guide agree.

## Acceptance checklist

1. `python3 scripts/validate_step.py --no-mesh <step>` passes for the raw
   asset, `build/<n>/assembly.step` **and** `build/<n>/exploded.step`.
2. `./test-all.sh` (moon fmt, moon info, 1441 tests) passes.
3. `solidcraft-cli snapshot` renders from six orthographic views plus angled
   and zoomed shots (`--no-grid --no-axes`), headless — never raise the GUI,
   always pass `--headless` to `run-example.sh`.
4. Generated artifacts stay out of the repo; ad-hoc STEP/PNG/scripts go to
   `/tmp`. Only `components/vendor/*.step` and source files are committed.
