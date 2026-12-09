# 11 — Hiwin guide

All examples are theoretical designs; no physical prototype has been built. See the [project status](../../README.md#project-status).

A Hiwin linear-guideway rail with a carriage seated at a named mate; it
exercises the part wrappers and the BOM/bundle path.

```bash
./run-example.sh 11 --out /tmp/hiwin-guide.step
./run-example.sh 11 --bundle /tmp/hiwin-guide-bundle
./run-example.sh 11 --package /tmp/hiwin-guide-package
moon run scripts/validate_urdf -- /tmp/hiwin-guide-bundle/urdf/rail.urdf --check-meshes
```

`./run-example.sh 11 --help` lists the flags. Supplier rows live in
`catalog/suppliers.txt` and `supplier-links.txt`.
