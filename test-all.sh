#!/bin/bash
set -euo pipefail

# By default, sets `MOON_TEST_SHORT=1` (analogous to Go's `go test -short`) so
# local runs stay fast; pass `--full` to run every slow B-Rep test locally
# (CI leaves `MOON_TEST_SHORT` unset and always runs the full suite).
SHORT_MODE=1
for arg in "$@"; do
  case "$arg" in
    --full) SHORT_MODE=0 ;;
    *)
      echo "usage: $0 [--full]" >&2
      exit 2
      ;;
  esac
done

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

# Run Python MuJoCo tests in parallel with `moon test` (they don't touch `_build`).
sim_log="$(mktemp /tmp/test-all-cad-sim-XXXXXX)"
python3 scripts/simulate_test.py >"$sim_log" 2>&1 &
sim_pid=$!

test_log="$(mktemp /tmp/test-all-cad-XXXXXX)"
if ! SKIP_CAD_KERNEL=1 MOON_TEST_SHORT="$SHORT_MODE" moon test -j 12 --deny-warn >"$test_log" 2>&1; then
  cat "$test_log" >&2
  rm -f "$test_log"
  wait "$sim_pid" 2>/dev/null || true
  rm -f "$sim_log"
  exit 1
fi
grep '^Total tests:' "$test_log" || true
rm -f "$test_log"
run_quiet moon doc

# Fast doc/schema checks. Slow end-to-end contract suites (CLI probes,
# onboarding from the registry, OCCT bake_test.py, SolidCraft mcp-test, and
# build/ artifact checks like check-explode --all) run in CI or build-part.sh.
run_quiet moon run --quiet scripts/check-doc-coverage --all
run_quiet moon run --quiet scripts/check-docs
if ! wait "$sim_pid"; then
  cat "$sim_log" >&2
  rm -f "$sim_log"
  exit 1
fi
rm -f "$sim_log"
echo "Done."
