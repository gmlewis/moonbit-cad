# 05 — Galileo quadruped

All examples are theoretical designs; no physical prototype has been built. See the [project status](../../README.md#project-status).

An adaptive wheel-legged quadruped with articulated legs and a monocoque
chassis.

```bash
./run-example.sh 05 --check
./build-part.sh 5
```

`./run-example.sh 05 --help` lists the pose, mode and foot flags. The build
package includes a ROS 2 bundle; parts, quantities and assembly steps are
generated in `build/05/`.
