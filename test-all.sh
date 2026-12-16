#!/bin/bash -ex

# `moon.work` is a local, gitignored workspace manifest. When present, a bare
# `moon fmt|info|check|test` here also runs and rewrites the sibling repos.
# This suite tests only this module (as CI does), so hide the manifest for the
# duration of the run. Run `moon test` from the workspace root explicitly when
# you do want cross-repo integration tests.
if [ -f moon.work ]; then
  mv moon.work .moon.work.test-all
  trap 'mv .moon.work.test-all moon.work' EXIT
fi

moon fmt
moon check
moon info
moon test -j 12 --deny-warn
moon doc

# Explode tooling and committed-Markdown lint. Each test file is a standalone
# unittest runner; keep them fast (no OCCT, no SolidCraft, no example rebuilds).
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
moon run scripts/check-docs
moon run scripts/check-explode -- --all
