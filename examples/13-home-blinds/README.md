# 13 — Home blinds tilter

All examples are theoretical designs; no physical prototype has been built. See the [project status](../../README.md#project-status).

A battery-powered, ESP32-controlled, **100% non-destructive**, **flat-wall-mounted**
tilt actuator for 2-inch faux-wood Venetian blinds with cord tilt. It mounts
flush to the flat drywall to the left of the window (using two `#8` wall-anchor
screws or heavy-duty Command strips) and turns the blind's tilt mechanism by
pinching both intact hanging cords against a central O-ring-tired drive wheel —
**no cutting cords, no removing tassels, and no headrail clip**.

## How it moves the blind (Non-Destructive Dual-Tangent Pinch-Capstan)

A Venetian tilt cord hangs down from the headrail as two parallel legs, each
ending in a white plastic tassel. Pulling one leg rotates the tilt drum inside
the headrail one way; pulling the other leg rotates it back.

1. Pop off the magnetic front cover (held by 4 pairs of `Ø8×1.5 mm` N42
   magnets, no screws).
2. Squeeze the top thumb-release tabs on the two spring-loaded pinch idler
   arms (`HB-IDLER-ARM-L` and `HB-IDLER-ARM-R`) and lay both intact cords
   straight into the **open-front U-slots** cut through the top wall, bay
   divider, and floor.
3. Release the idler arms and snap the front cover back on. Both `688-2RS`
   pinch rollers (`Y = ±22.5 mm`) press the vertical cords (`Y = ±13.9 mm`)
   firmly into the central `Ø26 mm` drive wheel's `Ø22×2.5 mm` silicone/nitrile
   O-ring traction tire (`HB-DRIVE-WHEEL-01`).
4. Turning the drive wheel CW pulls the right cord (`+Y`) down while feeding
   the left cord (`-Y`) up; turning CCW does the reverse. Both intact white
   plastic tassels hang completely free below the pod and never wrap or tangle.
5. Manual tilting works with zero power applied: the DRV8313 driver sleeps in
   Hi-Z and the 4:1 herringbone planetary (or 1:1 direct-drive 5010)
   back-drives smoothly by hand.

## Layout (`X = 0` is the flat drywall to the left of the window)

- **Coordinate frame**: `+X` into the room, `+Y` rightward toward the window
  opening, `+Z` vertically up (`Z = 0` is the motor/drive-wheel axis).
- **Pod footprint**: `68 mm` wide (`Y ∈ [-34, +34]`) to house the central
  `Ø26 mm` drive wheel and both `Ø16 mm` `688-2RS` pinch idler rollers cleanly
  inside `3 mm` PETG walls.
- **Drive bay (top, `Z ∈ [-23, +27 mm]`)**:
  - Stator-only motor mount bolted directly to `chassis_backplate` with 4× M3
    screws (no bell clamp — every supported motor is a spinning-bell outrunner).
  - Print-in-place 4:1 herringbone planetary cartridge (`PGB-CARTRIDGE.step`)
    and printed carrier (`HB-CARRIER-01`) with integral planet pins, integral
    `Ø8 mm` bearing journal (riding in a `688-2RS` bearing in `HB-GEAR-WEB-01`),
    and integral **6 mm hex drive nose** mating directly into `HB-DRIVE-WHEEL-01`
    (zero hardened-steel shaft drilling).
  - Two mirror-symmetric spring-loaded pinch idler arms (`HB-IDLER-ARM-L` /
    `HB-IDLER-ARM-R`) pivoting on `M3×16` screws at `Y = ±25 mm, Z = -16 mm`,
    loaded by `Ø5×15 mm` compression springs (`SPRING-5x15`) and `M3×12` tension
    screws through the side walls.
- **Electronics bay (bottom, `Z ∈ [-81, -26 mm]`)**:
  - Two `14500` Li-Ion cells (`2S`, `7.4 V`), an ESP32-C3 SuperMini, a
    SimpleFOC Mini (DRV8313) driver, and a 2S USB-C charger/BMS (facing the
    rear floor slot for charging from below) all tucked cleanly in the rear
    (`X ∈ [3.5, 21.5 mm]`), well behind the vertical cords (`X ≥ 29 mm`).
- **Front cover (`HB-COVER-01`)**:
  - Snaps on with four magnet pairs, carries the AS5600 encoder directly over
    the drive-wheel sense magnet, and closes the open-front cord slots without
    touching the vertical cords.

## Motor variants (`--motor`)

All three motors bolt strictly by their stationary rear stator flange to
`chassis_backplate` with 4× `M3×8` screws:

- `micro3ph` (default): CrocSee Micro 3-Phase generator (`30×30 mm` flange,
  `24×24 mm` M3 pattern) + 4:1 herringbone planetary + 6 mm hex drive nose.
- `a2212`: A2212 1000KV outrunner (X-mount cross bracket, `±12 mm` at `±45°` /
  `Ø34 mm` bolt circle) + same 4:1 herringbone planetary + 6 mm hex drive nose.
- `5010`: 5010-360KV pancake outrunner (`19×19 mm` stator base, `Ø19 mm` bolt
  circle), 1:1 direct drive (no gearbox) — `HB-DRIVE-WHEEL-01` has a `Ø4.2 mm`
  centering bore and 4× `Ø3.2 mm` holes on a `Ø12 mm` bolt circle that bolt
  directly onto the 5010's 4-bolt rotor face with 4× `M3×10` screws.

## Building and printing

```bash
./run-example.sh 13 --check --analyze
./run-example.sh 13 --motor a2212 --check --analyze
./run-example.sh 13 --motor 5010 --check --analyze
./run-example.sh 13 --showBlinds --package /tmp/13-home-blinds-package
```

The package contains the printable parts (`HB-CHASSIS-01`, `PGB-CARTRIDGE.step`
for geared variants, `HB-CARRIER-01`, `HB-GEAR-WEB-01`, `HB-DRIVE-WHEEL-01`,
`HB-IDLER-ARM-L`, `HB-IDLER-ARM-R`, `HB-COVER-01`), the print profile table,
`bom.csv` / `sourcing.csv` with purchasing links, `fasteners.csv`, and a
generated assembly walkthrough (`START-HERE.md`).

## Wiring

Cells to BMS `B+`/`B-`, BMS output to driver `VM`/`GND`, driver 5 V rail to
ESP32-C3 `5V`/`GND`, driver `U/V/W` to motor phase leads, `GPIO2/3/4` to
`U/V/W`, `GPIO5` to `nSLEEP`, `GPIO8/9` to AS5600 `SDA`/`SCL`. The firmware
sleeps between moves (`<100 µA`); the driver idles in Hi-Z so the cords always
turn freely by hand.

## Safety

- This is a light-duty tilt actuator, not a lift motor. It is not for raising
  or lowering blinds, and it is not a toy for children or pets.
- Use only with intact faux-wood blinds. If the tilt feels stiff, select the
  `a2212` or `5010` motor option — do not force the mechanism.
- Keep fingers clear of the drive wheel, pinch rollers, and gears while the
  motor is powered.
- Charge with any 5 V USB-C supply. Do not charge unattended or with cells
  that are swollen, hot, or damaged.
