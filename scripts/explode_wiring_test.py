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

    def test_glb_script_embeds_generated_prose(self):
        text = (REPO / "scripts" / "step_to_glb.py").read_text(encoding="utf-8")
        self.assertIn("explode-plan.md", text)
        self.assertIn("START-HERE.md", text)

    def test_agents_documents_the_rule(self):
        text = (REPO / "AGENTS.md").read_text(encoding="utf-8")
        self.assertIn("explode-plan", text)
        self.assertIn("check_explode.py", text)

    def test_test_all_runs_python_tool_tests(self):
        text = (REPO / "test-all.sh").read_text(encoding="utf-8")
        self.assertIn("check_explode_test.py", text)
        self.assertIn("check_docs.py", text)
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

    def test_glb_script_embedding_works_on_a_temp_package(self):
        """A package with an explode-plan.md gains the generated section."""
        script = REPO / "scripts" / "step_to_glb.py"
        with tempfile.TemporaryDirectory() as tmp:
            pkg = Path(tmp)
            (pkg / "START-HERE.md").write_text("# Start here\n\nExisting text.\n", encoding="utf-8")
            (pkg / "explode-plan.md").write_text(
                "| # | Layer | Final Z (mm) |\n| --- | --- | --- |\n| 0 | motor core | 100.0 |\n",
                encoding="utf-8",
            )
            result = subprocess.run(
                [sys.executable, "-c", f"""
import sys
sys.path.insert(0, {str(script.parent)!r})
import step_to_glb
step_to_glb.embed_explode_plan({str(pkg)!r})
"""],
                capture_output=True,
                text=True,
            )
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            md = (pkg / "START-HERE.md").read_text(encoding="utf-8")
            self.assertIn("Exploded view", md)
            self.assertIn("motor core", md)
            self.assertIn("Existing text.", md)

    def test_glb_script_embedding_is_idempotent(self):
        script = REPO / "scripts" / "step_to_glb.py"
        with tempfile.TemporaryDirectory() as tmp:
            pkg = Path(tmp)
            (pkg / "START-HERE.md").write_text("# Start here\n", encoding="utf-8")
            (pkg / "explode-plan.md").write_text("| 0 | motor core |\n", encoding="utf-8")
            code = f"""
import sys
sys.path.insert(0, {str(script.parent)!r})
import step_to_glb
step_to_glb.embed_explode_plan({str(pkg)!r})
step_to_glb.embed_explode_plan({str(pkg)!r})
"""
            result = subprocess.run(
                [sys.executable, "-c", code], capture_output=True, text=True
            )
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            md = (pkg / "START-HERE.md").read_text(encoding="utf-8")
            self.assertEqual(md.count("## Exploded view"), 1)


if __name__ == "__main__":
    unittest.main(verbosity=2)
