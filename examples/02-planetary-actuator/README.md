# 02 — Planetary actuator

All examples are theoretical designs; no physical prototype has been built. See the [project status](../../README.md#project-status).

A brushless outrunner or a common NEMA stepper driving a print-in-place
planetary gearbox, either housed with an output cartridge and sensor or
exposed as a bench stage. Select a motor with `--preset nema8` … `nema42` (or
`--motor nema17`) in addition to the low-KV BLDC presets.

```bash
./run-example.sh 02 --check
./run-example.sh 02 --package /tmp/ex02
./build-part.sh 2
```

The build package also writes an exploded, color-coded `exploded.step`.
`./run-example.sh 02 --help` lists the motor, sensor and gearbox flags. Parts,
quantities and supplier links are generated in `build/02/`; purchase links
live in `supplier-links.txt`.

## Third-party assets

`components/vendor/20240305-moteus-c1-r1_2.step` is the moteus C1 controller
board from the [moteus project](https://github.com/mjbots/moteus), © mjbots and
the moteus contributors, licensed Apache-2.0. Keep the attribution and the
upstream notice if the asset is redistributed or modified.
