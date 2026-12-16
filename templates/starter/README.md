# cad-starter

A standalone MoonBit project that depends on `gmlewis/cad` from the registry:
one plate with a bolt circle and a bore, one spacer ring seated on it, and a
small CLI that exports STEP or prints the machine summary. It copies out of
this repository cleanly — nothing here imports this repository's example
harness.

## Copy, update, and then run it

```bash
cp -r templates/starter ~/cad-starter && cd ~/cad-starter  # 1. copy the project out
moon update                                                # 2. import dependency (once)
moon run . -- -o bracket.step                              # 3. run to generate the STEP file
```

`-o` writes the STEP document to a file; without it the document streams to
stdout, so `moon run . > bracket.step` works too. `--inspect-json` prints the
`inspect@1` summary (mass, center of mass, joints, interference) and `--help`
lists every option. `--name` renames the component, which renames the link in
the STEP assembly and the JSON.

Everything you edit lives in `main.mbt`: the plate outline, the four M5
clearance holes on the bolt circle, the central bore, and the spacer's mate
frame. `moon.mod` pins the library version this template was written against;
`moon add gmlewis/cad` in a project of your own resolves the newest one.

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
