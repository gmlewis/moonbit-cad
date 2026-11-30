# 09 — FOX_BOT

All examples are theoretical designs; no physical prototype has been built. See the [project status](../../README.md#project-status).

A wheeled-quadruped active-suspension robot modeled after FOX_BOT (ATTRACLAB),
with closed-chain four-bar suspension legs.

```bash
./build-part.sh 09
./run-example.sh 09 --analyze
./customize.sh 09
```

`./run-example.sh 09 --help` lists the pose, roll, pitch and heave flags. The
simulation-clean MJCF is written under `build/09/bundle/mjcf/`; parts,
quantities and assembly steps are generated in `build/09/`.
