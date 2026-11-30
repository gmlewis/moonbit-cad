# 14 — KRC actuator

All examples are theoretical designs; no physical prototype has been built. See the [project status](../../README.md#project-status).

A reproduction of the
[KRC Actuator](https://github.com/KoshiroRobot/KRC-Actuator): a compact
outrunner with an integrated cycloidal reducer, magnetic encoder and FOC
driver board.

```bash
./run-example.sh 14 --check
./run-example.sh 14 --package /tmp/krc
./build-part.sh 14
```

The build package writes an exploded, color-coded `exploded.step` and the
animated `assembly.glb`. The exploded layer order is defined by
`krc_explode_stack()` in `main.mbt`; parts, quantities, supplier links and
assembly steps are generated in `build/14/`.

## License and attribution

The KRC Actuator CAD, PCB, firmware and host tools are © Koshiro Robot Creator,
MIT licensed (see `LICENSE`). The vendored `components/vendor/krc-*.step` files
are derived from the upstream assembly and remain under the same license.
