#!/usr/bin/env python3
"""Tests for scripts/check_docs.py.

Each test builds a tiny fake repository in a temp directory and runs the linter
against it, then inspects the exit status and messages.

Usage:
    python3 scripts/check_docs_test.py
"""

from __future__ import annotations

import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
LINTER = HERE / "check_docs.py"

VERSION_BLOCK = """## Status

The code has been updated to support compiler:

```bash
$ moon version --all
moon 0.1.20261126 (ccd306a 2026-11-26) ~/.moon/bin/moon
moonc v1.0.0-rc1+3c0520448 (2026-11-26) ~/.moon/bin/moonc
moonrun 0.1.20261126 (ccd306a 2026-11-26) ~/.moon/bin/moonrun

```
"""

EXAMPLE_README = """# 02 — Example

All examples are theoretical designs; no physical prototype has been built. See the [project status](../README.md#project-status).

```bash
./build-part.sh 02
```
"""


def make_repo(readme, example_readme=EXAMPLE_README, include_version=True):
    tmp = tempfile.TemporaryDirectory()
    root = Path(tmp.name)
    (root / "examples").mkdir()
    (root / "examples" / "01-demo").mkdir()
    text = "# Repo\n\n## Project status\n\nAll examples are theoretical designs with no physical prototype.\n\n"
    if include_version:
        text += VERSION_BLOCK
    if readme:
        text += "\n" + readme
    (root / "README.md").write_text(text, encoding="utf-8")
    (root / "examples" / "01-demo" / "README.md").write_text(
        example_readme, encoding="utf-8"
    )
    return tmp, root


def run_linter(root, *extra):
    return subprocess.run(
        [sys.executable, str(LINTER), "--root", str(root), *extra],
        capture_output=True,
        text=True,
    )


class CheckDocsTest(unittest.TestCase):
    def test_clean_repo_passes(self):
        tmp, root = make_repo("")
        with tmp:
            result = run_linter(root)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("OK", result.stdout)

    def test_missing_project_status_fails(self):
        tmp, root = make_repo("", include_version=True)
        with tmp:
            (root / "README.md").write_text("# Repo\n" + VERSION_BLOCK, encoding="utf-8")
            result = run_linter(root)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("theoretical", (result.stdout + result.stderr).lower())

    def test_missing_version_block_fails(self):
        tmp, root = make_repo("", include_version=False)
        with tmp:
            result = run_linter(root)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("moon version", (result.stdout + result.stderr).lower())

    def test_version_block_is_not_flagged_as_journaling(self):
        # "has been updated" lives only inside the machine-owned Status block.
        tmp, root = make_repo("")
        with tmp:
            result = run_linter(root)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_headless_in_user_readme_fails(self):
        tmp, root = make_repo("Run `./run-example.sh 02 --headless` to build.\n")
        with tmp:
            result = run_linter(root)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("--headless", result.stdout + result.stderr)

    def test_agent_instruction_fails(self):
        tmp, root = make_repo("Agents must never raise the SolidCraft window.\n")
        with tmp:
            result = run_linter(root)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("agent", (result.stdout + result.stderr).lower())

    def test_grandiose_precision_claim_fails(self):
        tmp, root = make_repo("An exact reproduction of the source within 0.12 mm.\n")
        with tmp:
            result = run_linter(root)
        self.assertNotEqual(result.returncode, 0)

    def test_numeric_statistic_outside_code_fence_fails(self):
        tmp, root = make_repo("The assembly volume is 527196.92 mm3.\n")
        with tmp:
            result = run_linter(root)
        self.assertNotEqual(result.returncode, 0)

    def test_unit_convention_is_allowed(self):
        tmp, root = make_repo("URDF inertia is in kg·m² and angles in radians.\n")
        with tmp:
            result = run_linter(root)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_example_missing_status_pointer_fails(self):
        tmp, root = make_repo("", example_readme="# 01 — Demo\n\nRun it.\n")
        with tmp:
            result = run_linter(root)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("project status", (result.stdout + result.stderr).lower())

    def test_json_output_is_parseable(self):
        import json

        tmp, root = make_repo("")
        with tmp:
            result = run_linter(root, "--json")
        self.assertEqual(result.returncode, 0)
        payload = json.loads(result.stdout)
        self.assertTrue(payload["ok"])


if __name__ == "__main__":
    unittest.main(verbosity=2)
