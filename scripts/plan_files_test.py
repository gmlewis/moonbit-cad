#!/usr/bin/env python3
"""Tests that a build package emits and consumes the explode plan sidecars.

Usage:
    python3 scripts/plan_files_test.py
"""

from __future__ import annotations

import json
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
PLAN = REPO / "build" / "14" / "explode-plan.json"
MD = REPO / "build" / "14" / "explode-plan.md"

CHECKER = REPO / "scripts" / "check_explode.py"
STRIP = REPO / "scripts" / "explode_strip"

# build/ is generated (gitignored) and absent on a fresh clone. These tests
# verify the emitted artifacts, so they run only after ./build-part.sh 14.
HAS_ARTIFACTS = PLAN.is_file() and MD.is_file()


@unittest.skipUnless(
    HAS_ARTIFACTS,
    "generated build/14 artifacts absent; run ./build-part.sh 14 to exercise these",
)
class PlanFilesTest(unittest.TestCase):
    def test_plan_files_exist(self):
        self.assertTrue(PLAN.is_file(), f"missing {PLAN}")
        self.assertTrue(MD.is_file(), f"missing {MD}")

    def test_plan_schema_and_layers(self):
        plan = json.loads(PLAN.read_text(encoding="utf-8"))
        self.assertEqual(plan["schema"], "gmlewis/cad/explode-plan@1")
        self.assertEqual(plan["example"], "14")
        self.assertEqual(plan["axis"], "z")
        self.assertGreaterEqual(len(plan["layers"]), 20)

    def test_plan_is_clean(self):
        plan = json.loads(PLAN.read_text(encoding="utf-8"))
        for key in (
            "unmatched",
            "empty_layers",
            "host_violations",
            "overlapped_layers",
            "out_of_order",
            "slide_undeclared",
        ):
            self.assertEqual(plan.get(key), [], f"{key} should be empty")

    def test_plan_has_labels_and_reasons(self):
        plan = json.loads(PLAN.read_text(encoding="utf-8"))
        layers = plan["layers"]
        self.assertTrue(all(layer["label"] for layer in layers))
        self.assertTrue(all(layer["reason"] for layer in layers))

    def test_plan_has_host_assertions(self):
        plan = json.loads(PLAN.read_text(encoding="utf-8"))
        self.assertGreaterEqual(
            sum(1 for layer in plan["layers"] if layer["host"]), 6
        )

    def test_plan_records_controller_slide(self):
        plan = json.loads(PLAN.read_text(encoding="utf-8"))
        slides = [l for l in plan["layers"] if any(abs(v) > 1e-9 for v in l["slide_mm"])]
        self.assertEqual(len(slides), 1)
        self.assertEqual(slides[0]["label"], "controller")
        self.assertLess(slides[0]["slide_mm"][1], 0.0)

    def test_generated_markdown_has_layer_table(self):
        md = MD.read_text(encoding="utf-8")
        self.assertIn("Final Z (mm)", md)
        self.assertIn("motor core", md)
        self.assertIn("shaft m3x30 screws", md)

    def test_checker_and_strip_accept_the_real_plan(self):
        import subprocess
        import sys

        result = subprocess.run(
            [sys.executable, str(CHECKER), str(PLAN.parent)],
            capture_output=True,
            text=True,
        )
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        result = subprocess.run(
            ["moon", "run", str(STRIP), str(PLAN.parent)],
            capture_output=True,
            text=True,
        )
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)


if __name__ == "__main__":
    unittest.main(verbosity=2)
