# 13 — Home Blinds Automated Tilter

NOTE that this project has not been built yet and is purely theoretical at this point.

A lightweight, unobtrusive, battery-powered, ESP32-controlled blind tilter
designed for standard **2-inch faux-wood Venetian blinds** with dual left-side
tilt cords and tassels.

## Why a Backdrivable Rotary Capstan Instead of Linear Rails?

Standard 2-inch faux-wood blinds use an **internal self-locking worm gear**
inside the headrail driven by the two left-side tilt cords:

- Clamping a motor directly to the internal horizontal tilt rod fights the
  self-locking worm unless you permanently remove the manual tilt-cord
  mechanism (which destroys manual operation).
- Driving the cords with a linear rail requires 200+ mm of bulky wall-mounted
  stroke and binds or locks out manual pulling.

This design solves both problems with a compact, matte-white **under-valance
jamb pod** (`46 × 38 × 112 mm` default) that clips onto the headrail lip behind
the crown valance (or mounts to the left window jamb with a 3M Command strip):

1. **Zero interference with manual operation**: Between commands, the ESP32-C3
   enters deep sleep (`~45 µA`) and asserts `nSLEEP` on the 3-phase BLDC
   driver, floating all three motor phases (Hi-Z). Because the capstan rides on
   a `688-2RS` ball bearing with a `623-2RS` freewheeling idler and a
   backdrivable `4:1` planetary stage (or `1:1` direct drive on `5010`), pulling
   either manual tilt-cord tassel spins the drum effortlessly with negligible
   drag.
2. **No blind disassembly**: An open side slot lets you slip the existing tilt
   cord into the silicone-lined Ø24 mm capstan groove without cutting cords or
   removing tassels.
3. **Closed-loop position tracking across manual overrides**: A Ø6×2.5 mm
   diametric magnet on the capstan front face is read across a 1.5 mm air gap
   by an `AS5600` 12-bit magnetic encoder mounted inside the cover.
4. **~12-month battery life**: A compact `2S 14500` Li-Ion pack (`7.4 V,
   900 mAh`) fits inside the lower bay with a bottom USB-C 2S charger/BMS port.
   At 2 tilt cycles/day (~4 s × 0.45 A ≈ 1 mAh/day) plus ESP32-C3 deep sleep
   (~1.1 mAh/day), a single charge lasts over a year.

## Comparing Your Three On-Hand Brushless Motors

All three motors are parameterized via `--motor`:

| Flag | Motor | Size | Reduction | Est. Peak Cord Force | Best For |
| --- | --- | --- | --- | --- | --- |
| `--motor micro3ph` *(default)* | CrocSee Micro 3-Phase Generator | Ø30 × 14 mm | 4:1 planetary | ~12.9 N (~1.3 kg) | **Recommended.** High-resistance (~18 Ω), low-KV winding runs cool and silent at < 0.8 A on a $4.50 DRV8313 driver with near-zero unpowered cogging. |
| `--motor a2212` | QWinOut A2212 1000KV | Ø27.5 × 26.5 mm | 4:1 planetary | ~24.4 N (~2.5 kg) | Lowest unit cost for 12 blinds ($7.31/ea in 6-packs) and narrowest OD; requires voltage-limited FOC PWM because of low phase resistance (~0.1 Ω). |
| `--motor 5010` | 5010-360KV Pancake | Ø50 × 18 mm | 1:1 direct drive | ~19.6 N (~2.0 kg) | Zero gears, virtually zero manual drag, and ultra-quiet; slightly wider pod (`58 mm`) and higher burst current (~2–4 A). |

## Quick Commands

```bash
# Default CrocSee Micro 3-Phase design (check + mass/torque analysis)
./run-example.sh 13 --headless --check --analyze

# Preview mounted on a reference 2-inch blind headrail, valance, slats & cords
./run-example.sh 13 --headless --showBlinds -o /tmp/13-with-blinds.step

# Try the A2212 1000KV or 5010-360KV direct-drive variants
./run-example.sh 13 --headless --motor a2212 -o /tmp/13-a2212.step
./run-example.sh 13 --headless --motor 5010 -o /tmp/13-5010.step

# Generate full build package (printable STEPs, BOM, exploded view, START-HERE.html)
./run-example.sh 13 --headless --package /tmp/13-home-blinds-package
```
