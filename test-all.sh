#!/bin/bash
set -euo pipefail

# `moon.work` is a local, gitignored workspace manifest. When present, a bare
# `moon fmt|info|check|test` here also runs and rewrites the sibling repos.
# This suite tests only this module (as CI does), so hide the manifest for the
# duration of the run. Run `moon test` from the workspace root explicitly when
# you do want cross-repo integration tests.
restore_work_manifest() {
  if [ -f .moon.work.test-all ]; then
    mv .moon.work.test-all moon.work
  fi
}
if [ -f moon.work ]; then
  mv moon.work .moon.work.test-all
  trap restore_work_manifest EXIT
  trap 'restore_work_manifest; exit 130' INT
  trap 'restore_work_manifest; exit 143' TERM
elif [ -f .moon.work.test-all ]; then
  # A previous run was killed hard; put the manifest back before testing.
  mv .moon.work.test-all moon.work
fi

run_quiet() {
  local log
  log="$(mktemp /tmp/test-all-cad-XXXXXX)"
  if ! "$@" >"$log" 2>&1; then
    cat "$log" >&2
    rm -f "$log"
    return 1
  fi
  rm -f "$log"
}

run_quiet moon fmt
run_quiet moon info
test_log="$(mktemp /tmp/test-all-cad-XXXXXX)"
if ! SKIP_CAD_KERNEL=1 moon test -j 12 --deny-warn >"$test_log" 2>&1; then
  cat "$test_log" >&2
  rm -f "$test_log"
  exit 1
fi
grep '^Total tests:' "$test_log" || true
rm -f "$test_log"
run_quiet moon doc

# Fast doc/schema checks. Slow end-to-end contract suites (CLI probes,
# onboarding from the registry, OCCT bake_test.py, SolidCraft mcp-test, and
# build/ artifact checks like check-explode --all) run in CI or build-part.sh.
run_quiet moon run --quiet scripts/check-doc-coverage --all
run_quiet python3 scripts/simulate_test.py
run_quiet moon run --quiet scripts/check-docs
echo "Done."
