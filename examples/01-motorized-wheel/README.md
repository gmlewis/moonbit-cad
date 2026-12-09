# 01 — Motorized wheel

All examples are theoretical designs; no physical prototype has been built. See the [project status](../../README.md#project-status).

A compact motorized wheel built from the `motorized_gearbox` component and a
purchased wheel, used as the Galileo X wheeled foot.

```bash
./run-example.sh 01 --view
./build-part.sh 1
```

Verify the outputs:

```bash
python3 scripts/validate_step.py --no-mesh build/01/assembly.step
moon run scripts/validate-urdf -- --check-meshes build/01/bundle/urdf/wheel_gearbox_casing.urdf
python3 scripts/check_supplier_links.py build/01
```

`./run-example.sh 01 --help` lists the stage and wheel flags. Parts,
quantities, supplier links and assembly steps are generated in `build/01/`.
