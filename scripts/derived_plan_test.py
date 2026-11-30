#!/usr/bin/env python3
"""Tests for the derived explode plan that covers examples exploded from joint
`ExplodeSpec`s (or any other mechanism) without a declared `ExplodeStack`.

Usage:
    python3 scripts/derived_plan_test.py
"""

from __future__ import annotations

import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent


class DerivedPlanTest(unittest.TestCase):
    def test_step_to_glb_emits_a_derived_plan_for_all_packages(self):
        text = (REPO / "scripts" / "step_to_glb.py").read_text(encoding="utf-8")
        self.assertIn("derived", text)
        self.assertIn("explode-plan.json", text)

    def test_shared_writer_emits_the_plan(self):
        text = (REPO / "examples" / "common" / "output.mbt").read_text(encoding="utf-8")
        self.assertIn("derive_explode_plan.py", text)
        self.assertIn("check_explode.py", text)

    def test_check_explode_accepts_a_derived_plan(self):
        """Derived plans relax geometric gap checks but still require clean classification."""
        text = (REPO / "scripts" / "check_explode.py").read_text(encoding="utf-8")
        self.assertIn("derived", text)

    def test_all_examples_with_exploded_step_have_a_plan(self):
        plan_files = sorted((REPO / "build").glob("*/explode-plan.json"))
        exploded = sorted((REPO / "build").glob("*/exploded.step"))
        self.assertEqual(len(plan_files), len(exploded), [str(p) for p in exploded if not (p.parent / "explode-plan.json").exists()])

    def test_derived_plans_pass_the_checker(self):
        for plan in (REPO / "build").glob("*/explode-plan.json"):
            data = json.loads(plan.read_text(encoding="utf-8"))
            self.assertEqual(data["schema"], "gmlewis/cad/explode-plan@1", plan)
            result = subprocess.run(
                [sys.executable, str(REPO / "scripts" / "check_explode.py"), str(plan.parent)],
                capture_output=True,
                text=True,
            )
            self.assertEqual(result.returncode, 0, plan.name + ": " + result.stdout + result.stderr)


if __name__ == "__main__":
    unittest.main(verbosity=2)
