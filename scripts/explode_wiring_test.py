#!/usr/bin/env python3
"""Tests that the explode tooling is wired into the CLI and build scripts.

Usage:
    python3 scripts/explode_wiring_test.py
"""

from __future__ import annotations

import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent


class ExplodeWiringTest(unittest.TestCase):
    def test_shared_cli_declares_check_explode(self):
        text = (REPO / "examples" / "common" / "output.mbt").read_text(encoding="utf-8")
        self.assertIn('"check-explode"', text)
        self.assertIn("check_explode", text)
        self.assertIn("check_explode.py", text)

    def test_build_part_runs_the_checker(self):
        text = (REPO / "build-part.sh").read_text(encoding="utf-8")
        self.assertIn("check_explode.py", text)
        self.assertIn("explode-plan.json", text)

    def test_explode_plan_keeps_generated_prose_out_of_package(self):
        text = (REPO / "examples" / "common" / "output.mbt").read_text(encoding="utf-8")
        self.assertIn("explode-plan.json", text)
        self.assertNotIn("explode-plan.md", text)
        self.assertNotIn("embed_explode_plan_section", text)
        self.assertNotIn("## Exploded view", text)

    def test_agents_documents_the_rule(self):
        text = (REPO / "AGENTS.md").read_text(encoding="utf-8")
        self.assertIn("explode-plan", text)
        self.assertIn("check_explode.py", text)

    def test_test_all_runs_the_tool_tests(self):
        text = (REPO / "test-all.sh").read_text(encoding="utf-8")
        self.assertIn("check_explode_test.py", text)
        self.assertIn("check_docs", text)
        self.assertIn("check_explode.py --all", text)

    def test_generated_artifact_tests_skip_on_clean_checkout(self):
        """A fresh clone has no build/ directory; test-all.sh must stay green."""
        import shutil

        with tempfile.TemporaryDirectory() as tmp:
            t = Path(tmp)
            scripts = t / "scripts"
            scripts.mkdir()
            shutil.copy(REPO / "scripts" / "plan_files_test.py", scripts / "plan_files_test.py")
            result = subprocess.run(
                [sys.executable, str(scripts / "plan_files_test.py")],
                capture_output=True,
                text=True,
                cwd=t,
            )
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("skipped", (result.stdout + result.stderr).lower())


if __name__ == "__main__":
    unittest.main(verbosity=2)
