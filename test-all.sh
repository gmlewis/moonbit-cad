#!/bin/bash -ex
moon fmt
moon check
moon info
moon test -j 12 --deny-warn
moon doc

# Explode tooling and committed-Markdown lint. Each test file is a standalone
# unittest runner; keep them fast (no OCCT, no SolidCraft, no example rebuilds).
python3 scripts/check_explode_test.py
python3 scripts/explode_strip_test.py
python3 scripts/check_docs_test.py
python3 scripts/explode_wiring_test.py
python3 scripts/plan_files_test.py
python3 scripts/plan_outputs_test.py
python3 scripts/explode_offsets_test.py
python3 scripts/dev_ux_test.py
python3 scripts/check_doc_coverage.py explode-offsets.mbt
python3 scripts/check_docs.py
python3 scripts/check_explode.py --all
