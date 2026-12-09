# 10 — Maker Store joint

All examples are theoretical designs; no physical prototype has been built. See the [project status](../../README.md#project-status).

A Maker Store L plate and spacer stack assembled through named `Datum` mates;
it exercises the part wrappers and the BOM/bundle path.

```bash
./run-example.sh 10 --out /tmp/makerstore-joint.step
./run-example.sh 10 --bundle /tmp/makerstore-joint-bundle
./run-example.sh 10 --package /tmp/makerstore-joint-package
moon run scripts/validate-urdf -- /tmp/makerstore-joint-bundle/urdf/l_plate.urdf --check-meshes
```

`./run-example.sh 10 --help` lists the flags. Supplier rows live in
`catalog/suppliers.txt` and `supplier-links.txt`.
