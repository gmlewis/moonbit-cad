#!/bin/bash -ex
moon fmt
moon check
moon info
moon test -j 12 --deny-warn
moon doc

# Explode tooling and committed-Markdown lint. Each test file is a standalone
# unittest runner; keep them fast (no OCCT, no SolidCraft, no example rebuilds).
python3 scripts/check_explode_test.py
python3 scripts/explode_wiring_test.py
python3 scripts/plan_files_test.py
python3 scripts/plan_outputs_test.py
python3 scripts/dev_ux_test.py
moon run scripts/check_doc_coverage --all
python3 scripts/lqr_model_test.py
python3 scripts/simulate_test.py
python3 scripts/step_to_3mf_test.py
moon run scripts/check_docs
python3 scripts/check_explode.py --all
