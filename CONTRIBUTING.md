# Contributing

## Build and test

`./test-all.sh` is the fast local gate: format, `moon check`, `moon info`, the
MoonBit suite, and the quick documentation/explode checks. CI also runs the
slower end-to-end contract suites (`cli-contract-test`, `onboarding-test`,
`bake_test.py`, `schema-test`) and the script/CLI integration harnesses
separately.

```sh
./test-all.sh                                        # everything
moon test --filter '<one test name>'                 # while iterating
moon run examples/02-planetary-actuator -- --check   # one example
```

`./test-all.sh` hides `moon.work` for its run, so `moon` tests this module alone
even when the sibling `step` and `urdf` checkouts are workspace members. A
geometry change also deserves
`moon run scripts/validate-step -- --no-mesh <file.step>`.

## Tests first

Write the failing test before the fix, and keep the arithmetic readable in the
test rather than hiding it behind a constant.

- `*_test.mbt` beside the package: public behavior.
- `*_wbtest.mbt`: private helpers, golden strings, and offsets.
- `mbt check` fences in `README.mbt.md` and `docs/*.mbt.md`: anything a reader
  copies, compiled by `moon test`.
- `moon run scripts/dev-ux-test`: CLI and output contracts no MoonBit package can see.

## Documentation

`README.md`, `examples/*/README.md`, and `docs/*.md` are user-facing; agent-only
guidance goes in `AGENTS.md`. `moon run scripts/check-docs` enforces that split,
`moon run scripts/check-doc-coverage --all` requires a `///` doc on every public
declaration, and `CHANGELOG.md` needs a line under `## [Unreleased]` for anything
a user would notice. Never restate generated values (masses, sizes, counts):
they come from `build/<n>/` and from the code.

## Conventions that bite

- The library is kernel-free by design: booleans stay nominal and edge features
  are reported, not approximated. Trimming belongs to the engine path (`--bake`,
  `--eval`, `scripts/csg_eval.py`, SolidCraft); read `docs/architecture.md` before
  "fixing" it here.
- Run `moon fmt` and `moon info` before committing; CI fails on either diff.
- No generated artifacts in git (`_build/`, `target/`, `build/`, `_site/`).
  Scratch STEP and PNG files go to `/tmp`; anything SolidCraft must open goes
  under `target/`.
- Never run `./update.sh`: it is the maintainer's dependency refresh, not a
  build step.
- American spelling, `///|` between MoonBit blocks, and a trailing newline in
  every file.
