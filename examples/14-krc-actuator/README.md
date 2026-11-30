# 14 — KRC Actuator

NOTE that this project has not been built yet and is purely theoretical at this point.

A reproduction of the [KRC Actuator](https://github.com/KoshiroRobot/KRC-Actuator):
a compact outrunner with an integrated **10:1 cycloidal reducer**, a 14-bit
MT6816 magnetic encoder, and the KRC_FOC_v2_6 FOC driver board.

Run it from the repository root:

```bash
./run-example.sh 14 --headless --check
./run-example.sh 14 --headless --package /tmp/krc
./run-example.sh 14 --view --explode      # exploded, colour-coded view
./build-part.sh 14                        # full build package + animated GLB
```

## What is modeled

The upstream MIT-licensed STEP assembly is the source of truth. Standard
hardware is now modeled parametrically in MoonBit; the bespoke parts that are
still being migrated remain vendored as B-Reps under
`components/vendor/`.

| Group | Parametric MoonBit model | Still vendored |
| --- | --- | --- |
| Motor core | — | one `krc-custom-motor.step`: CNC housing, stator lamination, 24-coil windings, rotor bell, 42-pole magnets |
| Housing | 3x ISO 4762 M3x16, 3x ISO 4762 M3x8, 6703 bearing ring | — |
| Rotor | 4x 6703 bearing rings, 2x ISO 4762 M3x30, eccentric shaft (10 segment CSG, OCCT-evaluated) | — |
| Cycloidal stage | two-piece ring housing (inner cup + front dish, CSG, OCCT-evaluated), 2x 6810 bearings, 10x 3x22 mm pins, 20x 5x3x5 mm bushings, 6x ISO 4762 M3x45, disks 1 and 2 from `cycloidal_disk_outline` | — |
| Output | 6x M3 shoulder bolts, 12x 5x3x5 mm bushings, 6x 4.0 mm knurled brass heat-set inserts, printed two-piece output hub (carrier disc + hub) | — |
| Cover | two-piece cover (dish + fan retaining plate, CSG, OCCT-evaluated), 2x ISO 4762 M3x5, 3x 5x8 and 2x 4x5 inserts | 40 mm fan |
| Controller | FR4 outline + measured component envelopes | — |
| Thermal | 7 boxes | — |

The eccentric shaft is authored as real CSG in MoonBit — ten measured
cylindrical segments unioned and drilled with the two stepped M3 passages — and
exported through the OCCT evaluation path, so the assembly carries the trimmed
`6833.7928 mm³` solid. The six output-hub inserts reproduce the upstream
15-flute knurl (`13.3121 mm³` each).

The cover is likewise two physical parts: `KRC-COVER` is the 108.6 mm dished
body (toroidal rim, fan pocket, connector recess, wire slot, three insert
posts) and `KRC-FAN-COVER` is the 63.5 x 40 mm retaining plate that sits in
its seat, with the 40 mm fan sandwiched between them.

The cycloidal ring housing is also two parts: `KRC-HOUSING-IN` is the 108.6 mm
inner cup that carries the ten ring-pin holes and the ten ring pins, and
`KRC-HOUSING-FRONT` is the 108.6 mm front dish with the twelve-lobed stator
cavity and the six flat-sided M3x45 bosses. Both are real CSG evaluated through
OCCT and reproduce the source within `+0.12 mm³`. The two `6810` (50 x 65 x 7 mm)
bearings are the sibling catalogue component; they attach with their `center`
mates to `bearing_in_center` (z = 70.5) and `bearing_front_center` (z = 93.5),
and the front housing attaches to `housing_front_seat` (z = 75.5).

The output hub is split into its two upstream solids as printable parts:

* `KRC-OUTPUT-BOTTOM` (carrier disc, 54 x 10 mm) is printed as modeled. The six
  Ø6 shoulder-bolt counterbores stop 0.2 mm below their shoulder, so each has a
  solid bridge floor that seals it for support-free FDM printing; an M3 bolt
  pops the diaphragm through the Ø3.3 continuation.
* `KRC-OUTPUT-TOP` (hub, 54 x 20 mm) is printed upside down with the 54 mm
  flange on the bed, so the flange shoulder has no overhang and no supports are
  needed.

The motor core is one imported body by request, so its rotor bell and magnets
belong to the fixed motor-core link rather than the revolute rotor link. At
zero joint angle the geometry is similar; the rotor link carries the eccentric
shaft, bearings and cycloidal disks. The single `KRC-CUSTOM-MOTOR` BOM line
replaces the former housing, stator-core, coil, rotor and magnet lines.

The measured assembly:

* Union bounding box
  `(-58.774, -58.774, 21.500) … (58.774, 58.774, 108.500)` mm.
* Mechanical volume `527 196.92 mm³`. The upstream raw B-Rep total is
  `526 859.15 mm³`, but disk 1 carries a face-orientation fault there (its
  B-Rep volume is `13 213 mm³`; the true meshed solid is `16 465 mm³`). The
  parametric disks correct that: `+3 251.99` (disk 1) and `+502.23`
  (disk 2) = `+3 754.22 mm³`. The standard ISO 4762 screws add `+115.40 mm³`
  (5.5 mm heads versus the source's 5.95 mm heads and simplified shanks), and
  the six 0.2 mm print bridges in the output carrier disc add `+33.93 mm³`,
  the two-piece cover adds `+1.20 mm³`, and the two-piece ring housing adds
  `+0.12 mm³`. The two purchased bearings use the sibling parametric envelope
  (two plain rings plus eight 1.5 mm balls, `7 600.78 mm³` each) rather than the
  source's solid-ring envelopes (`9 444.92 mm³` each), which subtracts
  `-3 566.98 mm³`. The contributions account for the total difference.
* The parametric disks reproduce the measured geometry: crest radii
  `38.300 / 38.400 mm`, crest phases `39.27 / 19.27 deg + 40k`, six output
  holes of `r = 5.0 / 4.9 mm` on the `20.5 mm` circle, and the stepped
  `11.52 / 10.5 mm` centre bore (the 1 mm shoulder is a second body so the
  design stays boolean-free and the assembly stays instanced).
* Mass/inertia constants use the measured part volumes where available.
  The two printed output parts use carbon-fiber nylon; the total is
  `1.940 kg`.

Still vendored (2): `krc-custom-motor`, `krc-fan`.

The controller is the one intentionally simplified component. Its board uses
the upstream FR4 outline (43.95 x 57.0 x 1.438 mm, including the two
concave 3.1 mm relief notches) and the visible connectors, bulk capacitors,
inductor and packages are measured envelopes. It is modelled as one purchased
component, as on the real actuator.

## Exploded view

`--explode` (and the build package's `exploded.step`) separates every part
upward from the bottom cover along its removal direction:

* the cover's inserts, fan, retaining plate and two M3x5 screws lift out of the
  dish;
* the controller and thermal pads slide out of the side opening;
* the motor core lifts as one unit: its three internal M3x16 stator/core
  mounting screws (separate purchased hardware, heads recessed in counterbores
  at the top of the motor) stay with it rather than forming their own exploded
  layer;
* the three M3x8 screws that bolt the motor flange into the cover's D5 inserts
  are pulled straight up above the motor core;
* the output stage follows in nesting order — six shoulder bolts and their
  bushings, the `KRC-OUTPUT-BOTTOM` carrier disc, the inner 6810 bearing lifted
  off the carrier, and the `KRC-HOUSING-IN` cup that houses the bearing;
* the `KRC-ECCENTRIC-SHAFT` lifts out with its four 6703 rotor bearings, and
  the two M3x30 screws that clamp it to the motor are pulled straight up into
  the layer directly above the shaft;
* the two nine-lobe disks, ring pins and bushings, front housing, front 6810
  bearing, output hub with its inserts, and six M3x45 screws finish the stack
  at the top.

`build-part.sh` writes `assembly.glb` and `explode.json`; the START-HERE page
animates every part between the assembled and exploded positions.

## Reduction ratio

Ten ring pins mesh with nine-lobe disks. With the ring fixed and the output
taken from the disk carrier, the stage reduction is
`N / (N - L) = 10 / (10 - 9) = 10:1`. The motor rotor joint carries the CAN
control binding with `gear_ratio = 10`; the disk joints mimic the rotor at
`-1.1` (disk spin relative to its orbiting eccentric) and the output joint
mimics it at `-0.1` (the carrier's absolute spin).

## License and attribution

The KRC Actuator CAD, PCB, firmware and host tools are © Koshiro Robot Creator
and released under the MIT license (see `LICENSE`). The upstream STEP assembly
is at <https://github.com/KoshiroRobot/KRC-Actuator>. The vendored
`components/vendor/krc-*.step` files are derived from that assembly and remain
under the same MIT license.
