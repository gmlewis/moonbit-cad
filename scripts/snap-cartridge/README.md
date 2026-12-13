# Snap-Together Print-in-Place Gearbox Cartridge Generator

Generates two-piece, support-free, print-in-place herringbone gearbox
cartridges for multi-tier topologies (**Stepped Planetary** and **Wolfrom 3K**)
using 45-degree revolved axial snap-fit connectors (`@step_fasteners.AxialSnapFit`).

## Why Two Pieces

Multi-tier gearboxes have overlapping axial layers (two planet tiers in Stepped
Planetary; a fixed ring and a floating rotating output ring in Wolfrom 3K) that
cannot be printed in a single print-in-place job without unremovable internal
supports.

Each gearbox is split cleanly at its inter-tier plane:

- **`*-bottom-print.step`**: Prints flat on `z = 0` (`+Z` up) with **female
  snap sockets** opening upward on the mating face.
- **`*-top-print.step`**: Prints flipped `Z`-down flat on `z = 0` with **male
  snap pins** protruding upward (`+Z`, 45-degree overhangs, zero supports).
- **`*-assembled.step`**: Reference pose with both halves snapped together.
- **`*-exploded.step`**: Axially separated view with dashed snap-alignment lines.

After printing both halves with zero supports, flip the top half upside down
and press it straight onto the bottom half until the poka-yoke snap pins click
into the female sockets.

## Usage

```bash
moon run scripts/snap-cartridge -- --kind all --out-dir snap-cartridges
moon run scripts/snap-cartridge -- --kind stepped --elbows 4 --out-dir out
moon run scripts/snap-cartridge -- --kind wolfrom --elbows 4 --out-dir out
```

All exported STEP files use `Design::to_csg_step()` to emit native STEP
`CSG_SOLID` / `BOOLEAN_RESULT` trees with zero external CAD kernel calls.
