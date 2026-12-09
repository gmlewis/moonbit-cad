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

1. Pop off the magnetic front cover (held by four pairs of N42 disc magnets,
   no screws).
2. Squeeze the top thumb-release tabs on the two spring-loaded pinch idler
   arms (`HB-IDLER-ARM-L` and `HB-IDLER-ARM-R`) and lay both intact cords
   straight into the **open-front U-slots** cut through the top wall, bay
   divider, and floor.
3. Release the idler arms and snap the front cover back on. The two `688-2RS`
   pinch rollers press the vertical cords firmly into the central drive
   wheel's O-ring traction tire (`HB-DRIVE-WHEEL-01`).
4. Turning the drive wheel one way pulls one cord down while feeding the other
   up; turning it the other way reverses the motion. Both intact white plastic
   tassels hang completely free below the pod and never wrap or tangle.
5. Manual tilting works with zero power applied: the DRV8313 driver sleeps in
   Hi-Z and the herringbone planetary (or the direct-drive variant) back-drives
   smoothly by hand.

## Layout (`X = 0` is the flat drywall to the left of the window)

- **Coordinate frame**: `+X` into the room, `+Y` rightward toward the window
  opening, `+Z` vertically up (`Z = 0` is the motor/drive-wheel axis).
- **Pod**: a compact flat-wall enclosure split into an upper drive bay and a
  lower electronics bay, closed on the front by a magnetically latched cover
  (`HB-COVER-01`) that carries the AS5600 encoder directly over the drive
  wheel's sense magnet.
- **Drive bay**:
  - Stator-only motor mount bolted to `chassis_backplate` with four M3 screws
    (no bell clamp — every supported motor is a spinning-bell outrunner). The
    stator is held off the backplate by printed standoff posts so its rear
    phase wires can escape from behind the stator; there is no way to route
    them out of a flush-mounted motor.
  - Print-in-place herringbone planetary cartridge (`PGB-CARTRIDGE.step`) with
    four `MR74-2RS` miniature ball bearings pressed into the planet bores, and
    a two-piece printed carrier: `HB-CARRIER-01` is the plate with integral
    planet pins and inner-race standoff collars (keeping the plate clear of the
    sun and planet gear faces), and `HB-CARRIER-HUB-01` is the output journal
    (riding in a `688-2RS` bearing in `HB-GEAR-WEB-01`) with the hex drive nose
    that mates directly into `HB-DRIVE-WHEEL-01`. The hub's spigot press-fits
    into the carrier plate's central socket; no adhesive is used.
  - Two mirror-symmetric spring-loaded pinch idler arms
    (`HB-IDLER-ARM-L` / `HB-IDLER-ARM-R`) on M3 pivot screws, loaded by
    compression springs and M3 tension screws through the side walls.
  - One wire-grommet hole in the bay divider: the motor phase leads and the
    I2C/encoder harness from the electronics bay pass through it. Dress the
    harness along the side wall and over the top of the gear bay on its way to
    the cover-mounted AS5600.
- **Electronics bay**:
  - Two `14500` Li-Ion cells in series, retained by the printed
    `HB-CELL-RETAINER-01` bar (screwed up into M3 inserts in the bay divider).
  - An ESP32-C3 SuperMini and a SimpleFOC Mini (DRV8313), both seated in
    integral printed backplate pocket rails and edge-clamped with M2 pan-head
    screws (zero VHB tape, zero glue).
  - A 2S USB-C charger/BMS facing a floor slot so the pack charges from below;
    the BMS board is screwed to printed bosses.
- **Exact dimensions, fastener lengths, and quantities** are generated into
  `build/13/` (`bom.csv`, print profiles, `START-HERE.md`).

## Motor variants (`--motor`)

All motors bolt strictly by their stationary rear stator flange to
`chassis_backplate` with four M3 screws:

- `micro3ph` (default): CrocSee Micro 3-Phase generator + herringbone
  planetary stage + hex drive nose.
- `a2212`: A2212 outrunner + the same herringbone planetary + hex drive nose.
- `5010`: 5010 pancake outrunner, direct drive with no gearbox —
  `HB-DRIVE-WHEEL-01` bolts straight onto the rotor face with four M3 screws.

## Building and printing

```bash
./run-example.sh 13 --check --analyze
./run-example.sh 13 --motor a2212 --check --analyze
./run-example.sh 13 --motor 5010 --check --analyze
./run-example.sh 13 --showBlinds --package /tmp/13-home-blinds-package
./build-part.sh 13
```

The package contains the printable parts (`HB-CHASSIS-01`, `PGB-CARTRIDGE.step`
for the geared variants, `HB-CARRIER-01`, `HB-CARRIER-HUB-01`,
`HB-GEAR-WEB-01`, `HB-DRIVE-WHEEL-01`, `HB-IDLER-ARM-L`, `HB-IDLER-ARM-R`,
`HB-CELL-RETAINER-01`, `HB-COVER-01`), the print profile table,
`bom.csv` / `sourcing.csv` with purchasing links, `fasteners.csv`, and a
generated assembly walkthrough (`START-HERE.md`).

Every printed part is laid out to print without support material: the chassis
on its backplate, the cover faceplate-down, the carrier plate pins-up, the hub
journal-down, and the drive wheel's groove walls as 45-degree cones. The
print-in-place herringbone cartridge is designed to self-support.

## Wiring

Cells to BMS `B+`/`B-`, BMS output to driver `VM`/`GND`, driver 5 V rail to
ESP32-C3 `5V`/`GND`, driver `U/V/W` to motor phase leads, `GPIO2/3/4` to
`U/V/W`, `GPIO5` to `nSLEEP`, `GPIO8/9` to AS5600 `SDA`/`SCL`. Route the
harness through the divider grommet: motor phases on the grommet's lower
side, I2C/encoder alongside. The firmware sleeps between moves; the driver
idles in Hi-Z so the cords always turn freely by hand. All three PCBs
(SimpleFOC, ESP32, AS5600) are edge-clamped with M2 screws into printed
bosses, leaving solder-side and connector access unobstructed.

## Assembly notes

- Press the `HB-CARRIER-HUB-01` spigot into the `HB-CARRIER-01` central socket
  until it stops on the socket's two-layer bridging floor. The fit is a light
  interference fit; ream the socket lightly if the print is tight. No adhesive
  is used anywhere in the assembly.
- Install the countersunk drive-wheel retainer screw into the carrier hex nose
  before pressing the diametric sense magnet coaxially into the wheel hub's
  press-fit pocket (on the `5010` variant, bolt the four rotor screws first,
  then press the magnet into the four-jaw center collet).
- Press the four chassis-side cover magnets into the printed collars on the
  chassis front rim, and the four cover magnets into the collars on the cover
  inner face, with opposing polarity. The collars are a light press fit; no
  adhesive is used.
- Seat the ESP32-C3 SuperMini, SimpleFOC Mini, and AS5600 in their printed
  pocket rails and secure each with two M2 pan-head edge-clamp screws. Screw
  the BMS board to its floor bosses, drop the cells in, fasten the cell
  retainer bar to the bay divider, and route wires before snapping on the
  magnetic front cover.

## Safety

- This is a light-duty tilt actuator, not a lift motor. It is not for raising
  or lowering blinds, and it is not a toy for children or pets.
- Use only with intact faux-wood blinds. If the tilt feels stiff, select the
  `a2212` or `5010` motor option — do not force the mechanism.
- Keep fingers clear of the drive wheel, pinch rollers, and gears while the
  motor is powered.
- Charge with any 5 V USB-C supply. Do not charge unattended or with cells
  that are swollen, hot, or damaged.
