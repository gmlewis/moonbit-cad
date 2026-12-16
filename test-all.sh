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

# Explode tooling and committed-Markdown lint. Each test file is a standalone
# unittest runner; keep them fast (no SolidCraft, no example rebuilds except
# bake_test.py, which builds one example and skips without OCCT/OCP).
# onboarding_test.py builds a throwaway module from the registry and skips
# itself when the registry is unreachable or MOONBIT_OFFLINE is set.
python3 scripts/check_explode_test.py
python3 scripts/explode_wiring_test.py
python3 scripts/plan_files_test.py
python3 scripts/plan_outputs_test.py
python3 scripts/dev_ux_test.py
python3 scripts/onboarding_test.py
moon run scripts/check-doc-coverage --all
python3 scripts/lqr_model_test.py
python3 scripts/simulate_test.py
python3 scripts/doc_commands_test.py
python3 scripts/schema_test.py
python3 scripts/mcp_test.py
python3 scripts/bake_test.py
moon run scripts/check-docs
moon run scripts/check-explode -- --all
