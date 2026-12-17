#!/bin/bash -ex

# `moon.work` is a local, gitignored workspace manifest. When present, a bare
# `moon fmt|info|check|test` here also runs and rewrites the sibling repos.
# This suite tests only this module (as CI does), so hide the manifest for the
# duration of the run. Run `moon test` from the workspace root explicitly when
# you do want cross-repo integration tests.
if [ -f moon.work ]; then
  mv moon.work .moon.work.test-all
  # Restore on a normal exit and on the signals a terminal or CI sends. SIGKILL
  # cannot be caught, so the next run repairs a leftover first.
  restore_work_manifest() {
    if [ -f .moon.work.test-all ]; then
      mv .moon.work.test-all moon.work
    fi
  }
  trap restore_work_manifest EXIT
  trap 'restore_work_manifest; exit 130' INT
  trap 'restore_work_manifest; exit 143' TERM
elif [ -f .moon.work.test-all ]; then
  # A previous run was killed hard; put the manifest back before testing.
  mv .moon.work.test-all moon.work
fi

moon fmt
moon check
moon info
moon test -j 12 --deny-warn
moon doc

# Fast doc/schema checks. Slow end-to-end contract suites (CLI probes,
# onboarding from the registry, OCCT bake_test.py, SolidCraft mcp-test, and
# explode/Markdown integration packages) run in CI or on demand, not here.
moon run scripts/check-doc-coverage --all
python3 scripts/simulate_test.py
moon run scripts/check-docs
moon run scripts/check-explode -- --all
