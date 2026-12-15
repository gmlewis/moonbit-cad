#!/usr/bin/env python3
"""Tests for moon run scripts/check-explode.

Each test writes a tiny ``explode-plan.json`` into a temp package directory and
runs the checker as a subprocess, then inspects its exit status and output.

Usage:
    python3 scripts/check_explode_test.py
"""

from __future__ import annotations

import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
REPO = HERE.parent
CHECKER_CMD = ["moon", "run", "scripts/check-explode", "--"]


def layer(index, label, lo, hi, *, gap=10.0, host=None, slide=None, side=1):
    """One well-formed layer of the plan."""
    return {
        "index": index,
        "side": side,
        "label": label,
        "reason": "test layer",
        "matched_names": [f"part_{index}"],
        "assembled_span_mm": [lo, hi],
        "final_span_mm": [lo, hi],
        "offset_mm": [0.0, 0.0, 0.0],
        "declared_gap_mm": gap,
        "host": host,
        "slide_mm": slide or [0.0, 0.0, 0.0],
        "color": None,
    }


def good_plan():
    return {
        "schema": "gmlewis/cad/explode-plan@1",
        "example": "14-krc-actuator",
        "axis": "z",
        "gap_mm": 10.0,
        "anchor_names": ["base"],
        "anchor_assembled_span_mm": [0.0, 5.0],
        "layers": [
            layer(0, "bearing", 15.0, 25.0, host="base"),
            layer(1, "screws", 35.0, 45.0, host="part_0"),
        ],
        "unmatched": [],
        "empty_layers": [],
        "host_violations": [],
        "overlapped_layers": [],
        "out_of_order": [],
        "slide_undeclared": [],
    }


def run_checker(plan, *extra_args):
    with tempfile.TemporaryDirectory() as tmp:
        pkg = Path(tmp) / "build" / "14"
        pkg.mkdir(parents=True)
        (pkg / "explode-plan.json").write_text(json.dumps(plan), encoding="utf-8")
        return subprocess.run(
            [*CHECKER_CMD, str(pkg), *extra_args],
            capture_output=True,
            text=True,
            cwd=str(REPO),
        )


class CheckExplodeTest(unittest.TestCase):
    def test_good_plan_passes(self):
        result = run_checker(good_plan())
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("OK", result.stdout)

    def test_unmatched_nodes_fail(self):
        plan = good_plan()
        plan["unmatched"] = ["orphan_part"]
        result = run_checker(plan)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("orphan_part", result.stdout + result.stderr)

    def test_empty_layer_fails(self):
        plan = good_plan()
        plan["empty_layers"] = [{"index": 1, "label": "screws"}]
        result = run_checker(plan)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("empty", (result.stdout + result.stderr).lower())

    def test_overlapping_final_spans_fail(self):
        plan = good_plan()
        plan["layers"][1]["final_span_mm"] = [20.0, 45.0]
        result = run_checker(plan)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("overlap", (result.stdout + result.stderr).lower())

    def test_out_of_order_layers_fail(self):
        plan = good_plan()
        plan["out_of_order"] = [[0, 1]]
        result = run_checker(plan)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("order", (result.stdout + result.stderr).lower())

    def test_gap_below_declared_fails(self):
        plan = good_plan()
        # 25 -> 28 is only 3 mm, less than the declared 10 mm gap.
        plan["layers"][1]["final_span_mm"] = [28.0, 45.0]
        result = run_checker(plan)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("gap", (result.stdout + result.stderr).lower())

    def test_host_violation_fails(self):
        plan = good_plan()
        plan["host_violations"] = [
            {
                "layer_index": 1,
                "label": "screws",
                "host": "missing",
                "message": "host 'missing' is not in the design",
            }
        ]
        result = run_checker(plan)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("host", (result.stdout + result.stderr).lower())

    def test_missing_plan_file_fails_cleanly(self):
        with tempfile.TemporaryDirectory() as tmp:
            result = subprocess.run(
                [*CHECKER_CMD, tmp],
                capture_output=True,
                text=True,
                cwd=str(REPO),
            )
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("explode-plan.json", result.stdout + result.stderr)

    def test_json_output_is_parseable(self):
        result = run_checker(good_plan(), "--json")
        self.assertEqual(result.returncode, 0)
        payload = json.loads(result.stdout)
        self.assertTrue(payload["ok"])
        self.assertEqual(payload["results"][0]["layers"], 2)

    def test_all_skips_examples_without_a_plan(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp) / "build"
            (root / "14").mkdir(parents=True)
            (root / "14" / "explode-plan.json").write_text(
                json.dumps(good_plan()), encoding="utf-8"
            )
            (root / "02").mkdir()
            (root / "02" / "assembly.step").write_text("", encoding="utf-8")
            result = subprocess.run(
                [*CHECKER_CMD, "--all", "--build-root", str(root)],
                capture_output=True,
                text=True,
                cwd=str(REPO),
            )
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("02", result.stdout)
        self.assertIn("skip", result.stdout.lower())


if __name__ == "__main__":
    unittest.main(verbosity=2)
