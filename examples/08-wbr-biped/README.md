# 08 — WBR biped

All examples are theoretical designs; no physical prototype has been built. See the [project status](../../README.md#project-status).

A 3D-printable wheeled bipedal robot with closed-chain four-bar legs, inspired
by the Ascento/POW EKF+LQR design.

```bash
./build-part.sh 08
./run-example.sh 08 --analyze
moon run scripts/validate_urdf -- --check-meshes --package-root build/08/bundle build/08/bundle/urdf/wbr_biped.urdf
```

`./run-example.sh 08 --help` lists the scale, tolerance and pose flags. Parts,
quantities and assembly steps are generated in `build/08/`.
