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

# Explode tooling and committed-Markdown lint. Each test is a standalone
# MoonBit package under scripts/ except the Python harnesses that need OCCT or
# MuJoCo. They stay fast (no SolidCraft; bake_test.py builds one example and
# skips without OCCT/OCP). The onboarding test builds a throwaway module from
# the registry and skips itself when the registry is unreachable or
# MOONBIT_OFFLINE is set.
moon run --quiet scripts/check-explode-test
moon run --quiet scripts/explode-wiring-test
moon run --quiet scripts/plan-files-test
moon run --quiet scripts/plan-outputs-test
moon run --quiet scripts/dev-ux-test
moon run --quiet scripts/onboarding-test
moon run scripts/check-doc-coverage --all
python3 scripts/simulate_test.py
moon run --quiet scripts/doc-commands-test
moon run --quiet scripts/schema-test
moon run --quiet scripts/mcp-test
moon run --quiet scripts/cli-contract-test
python3 scripts/bake_test.py
moon run scripts/check-docs
moon run scripts/check-explode -- --all
