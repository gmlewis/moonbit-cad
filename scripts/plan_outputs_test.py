#!/usr/bin/env python3
"""Tests for plan outputs built from declared explode offsets.

Every package writes `explode-offsets.json`; `build_plan` turns it into a
single-schema plan. No plan is reconstructed from exploded geometry.

Usage:
    python3 scripts/plan_outputs_test.py
"""

from __future__ import annotations

import json
import subprocess
import sys
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent


class PlanOutputsTest(unittest.TestCase):
    def test_step_to_glb_delegates_plan_writing(self):
        text = (REPO / "scripts" / "step_to_glb.py").read_text(encoding="utf-8")
        self.assertIn("build_plan", text)
        self.assertIn("explode-plan.json", text)
        self.assertIn("explode-offsets.json", text)

    def test_shared_writer_emits_the_plan(self):
        text = (REPO / "examples" / "common" / "output.mbt").read_text(encoding="utf-8")
        self.assertIn("derive_explode_plan.py", text)
        self.assertIn("check_explode.py", text)
        self.assertIn("explode-offsets.json", text)

    def test_checker_selects_rules_by_layout(self):
        text = (REPO / "scripts" / "check_explode.py").read_text(encoding="utf-8")
        self.assertIn("layout", text)
        self.assertNotIn("derived", text)

    def test_reconstruction_is_not_used(self):
        text = (REPO / "scripts" / "explode_offsets.py").read_text(encoding="utf-8")
        self.assertNotIn("from_explode_json", text)
        self.assertNotIn('"derived"', text)

    def test_all_examples_with_exploded_step_have_a_plan(self):
        plan_files = sorted((REPO / "build").glob("*/explode-plan.json"))
        exploded = sorted((REPO / "build").glob("*/exploded.step"))
        self.assertEqual(len(plan_files), len(exploded), [str(p) for p in exploded if not (p.parent / "explode-plan.json").exists()])

    def test_all_plans_declare_a_layout_and_pass_the_checker(self):
        for plan in (REPO / "build").glob("*/explode-plan.json"):
            data = json.loads(plan.read_text(encoding="utf-8"))
            self.assertEqual(data["schema"], "gmlewis/cad/explode-plan@1", plan)
            self.assertIn(data.get("layout"), ("coaxial", "freeform"), plan)
            self.assertNotIn("derived", data, plan)
            result = subprocess.run(
                [sys.executable, str(REPO / "scripts" / "check_explode.py"), str(plan.parent)],
                capture_output=True,
                text=True,
            )
            self.assertEqual(result.returncode, 0, plan.name + ": " + result.stdout + result.stderr)


if __name__ == "__main__":
    unittest.main(verbosity=2)
