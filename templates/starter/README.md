# cad-starter

A standalone MoonBit project that depends on `gmlewis/cad` from the registry:
one rounded plate with a bolt circle and a center bore, one spacer ring seated
on it through a named mate, and a full-featured CLI that exports every format
the library supports. It copies out of this repository cleanly — nothing here
imports this repository's example harness or scripts.

Every curved surface is exact analytical B-Rep geometry (`CYLINDRICAL_SURFACE`
and `CIRCLE` entities in STEP), so the plate corners, M5 clearance holes, center
bore, and spacer walls have zero polygon facets and print silk-smooth.

## Quick start: copy, update, and run it

```bash
cp -r templates/starter ~/cad-starter && cd ~/cad-starter  # 1. copy the project out
moon update                                                # 2. import dependency (once)
moon run . -- -o bracket.step                              # 3. write the STEP file
```

`moon run . > bracket.step` streams the STEP document to stdout too. Every
output is a one-liner — the CLI picks the format from the file extension:

```bash
moon run . -- -o bracket.step    # exact analytical B-Rep STEP
moon run . -- -o bracket.stl     # smooth binary STL (0.01 mm / 5° tessellation)
moon run . -- -o bracket.3mf     # OrcaSlicer-ready 3MF, zero visible tessellation
moon run . -- -o bracket.png     # four-view shaded PNG preview
moon run . -- -o bracket.gltf    # posed Z-up glTF 2.0 with holes preserved
moon run . -- -o bracket.urdf    # URDF XML assembly
moon run . -- --view             # open the design in SolidCraft
moon run . -- --headless         # agent-safe generation to /tmp/starter-plate.step
moon run . -- --inspect-json     # inspect@1 JSON summary on stdout
moon run . -- --help             # full option list
```

`--stl`, `--3mf`, and `--png` may be combined with `-o bracket.step`, or given a
path (`--stl out.stl`, `--3mf=out.3mf`). `--name` renames the component, which
renames the link in the STEP assembly and the JSON. `--bake <path>` writes a
flat, trimmed B-Rep STEP, and `--step <path>` is the explicit STEP spelling.

Everything you edit lives in `main.mbt`: `plate_and_spacer` builds the 80 × 50
mm plate with 6 mm rounded corners, four M5 clearance holes on a 30 mm bolt
circle, a 12 mm center bore, and the 20 mm OD / 12 mm ID spacer. `moon.mod` pins
the library version this template was written against; `moon add gmlewis/cad`
in a project of your own resolves the newest one.

## Where next

The [getting-started tutorial](../../docs/getting-started.mbt.md) takes the same
builders further: a two-part assembly with a mate and a revolute joint, then a
URDF robot and a build package you can inspect. `gmlewis/cad/components` adds
ready-made motors, bearings, fasteners and gearboxes, and the
[repository README](../../README.md) walks the example showcase. If you are an
agent working in this repository, [`AGENTS.md`](../../AGENTS.md) is the contract
for it and `AGENT-CHEATSHEET.md` is the one-page summary of the builder API.

Every design in this repository is a theoretical design: nothing here has been
fabricated, assembled, or physically validated, and the STEP, URDF, glTF, BOM
and assembly outputs describe a proposed part, not a tested one.
