# 13 — Home blinds tilter

All examples are theoretical designs; no physical prototype has been built. See the [project status](../../README.md#project-status).

A battery-powered, ESP32-controlled tilt motor for faux-wood Venetian blinds
with cord tilt, driven through a small print-in-place herringbone planetary
gearbox. It mounts on the window jamb next to the blind's left end, below the
headrail, and turns the tilt mechanism by winding the two hanging cord legs
around a motor-driven drum.

## How it moves the blind

A Venetian tilt cord is a single continuous loop that hangs down from the
headrail in two parallel legs, joined at the bottom by a tassel. Pulling one
leg rotates the tilt drum inside the headrail; pulling the other rotates it
the other way.

This pod replaces that pulling hand with a motor-driven capstan drum:

1. Both cord legs drop through two guide eyelets on the top of the pod,
   one above each half of the drum.
2. Each leg wraps around its own half of the drum (separated by a centre
   fin) and is anchored in a hole in the groove — **the tassel is removed
   and each leg is knotted into the drum**.
3. The two grooves wind in opposite senses. Rotating the drum one way reels
   leg 1 in while leg 2 pays out (slats tilt one way); rotating it the other
   way does the reverse. The cord travel is proportional to the drum rotation,
   which the firmware reads from an AS5600 on the drum face.
4. Manual override works by feel: grasp either leg and pull. The herringbone
   gear stage back-drives freely (the driver is in Hi-Z sleep), so a hand on
   either cord tilts the blind with ordinary finger force.

Because the cords are anchored in the drum, do not re-tie the legs into a
loop with the tassel after anchoring them.

## Layout

- **Drive bay (top)** — motor, a print-in-place herringbone planetary stage
  (generated from `moonbit-17-step`, printed as one piece), a printed carrier
  with integral planet pins driving a steel dowel shaft, a ball bearing in a
  printed web plate, and the capstan drum.
- **Electronics bay (bottom)** — an ESP32-C3 board, a SimpleFOC (DRV8313)
  driver, and a 2S 14500 Li-Ion pack wired through a 2S USB-C charger/BMS
  whose receptacle faces the floor slot (charge from below), plus the AS5600
  encoder watching the drum magnet through the cover.
- **Cover** — snaps on with four magnet pairs (no fasteners); carries the
  AS5600 over the drum magnet.

The ring gear is trapped between the motor-side rib and the web plate; an M3
set screw through the top wall bears on the ring's crown to stop it creeping
(tighten until the ring will not turn by hand, then back off an eighth turn).

## Motor variants (`--motor`)

- `micro3ph` (default): CrocSee Micro 3-Phase generator with the herringbone
  stage. Quietest; good for typical faux-wood tilt torque.
- `a2212`: A2212 outrunner with the same gear stage. More torque,
  same drivetrain.
- `5010`: 5010 class pancake outrunner, no gearbox (direct drive). Highest
  torque, simplest drivetrain — bolts straight to the chassis rib with M3
  screws instead of the clamp collar and gear stage.

## Building and printing

```bash
./run-example.sh 13 --check --analyze
./run-example.sh 13 --package /tmp/13-home-blinds-package
```

The package contains the printable parts (chassis, gear cartridge, carrier,
capstan, gear web, cover, eyelets, clamp), the print profile table,
`bom.csv` / `sourcing.csv` with purchasing links, `fasteners.csv`, and a
generated assembly walkthrough (`START-HERE.md`). The herringbone gear
cartridge (`PGB-CARTRIDGE.step`) is a print-in-place part: print it flat, do
not try to assemble the gears after printing.

The cord exit spacing is the one blind-specific dimension you must measure on
your blinds: `--cordSpacing` sets the distance between the two legs where
they enter the pod.

## Wiring

Cells to BMS `B+`/`B-`, BMS output to the driver `VM`/`GND`, driver 5 V rail
to the ESP32-C3 `5V`/`GND`, driver `U/V/W` to the motor phase leads,
`GPIO2/3/4` to `U/V/W`, `GPIO5` to `nSLEEP`, `GPIO8/9` to AS5600 `SDA`/`SCL`.
The AS5600 sits on the cover directly over the magnet on the capstan face.
The firmware sleeps between moves; the driver idles in Hi-Z so the cords
always turn freely by hand.

## Safety

- This is a light-duty tilt motor, not a lift motor. It is not for raising
  or lowering blinds, and it is not a toy for children or pets.
- Use only with intact faux-wood blinds. If the tilt feels stiff, the
  higher-torque motor options are the right answer — do not force the
  mechanism.
- Keep fingers clear of the drum and gears while the motor is powered.
- Remove the tilt-cord tassel before anchoring the cords in the drum; do not
  re-knot the legs into a loop.
- Charge with any 5 V USB-C supply. Do not charge unattended or with cells
  that are swollen, hot, or damaged.
