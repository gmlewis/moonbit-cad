#!/usr/bin/env python3
"""Tests for scripts/explode_strip.py.

Usage:
    python3 scripts/explode_strip_test.py
"""

from __future__ import annotations

import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
STRIP = HERE / "explode_strip.py"

PLAN = {
    "schema": "gmlewis/cad/explode-plan@1",
    "example": "14-krc-actuator",
    "axis": "z",
    "gap_mm": 10.0,
    "anchor_names": ["base"],
    "anchor_assembled_span_mm": [0.0, 5.0],
    "layers": [
        {
            "index": 0,
            "side": -1,
            "label": "bottom plate",
            "reason": "anchor-side part",
            "matched_names": ["p0"],
            "assembled_span_mm": [-20.0, -15.0],
            "final_span_mm": [-30.0, -25.0],
            "offset_mm": [0.0, 0.0, -10.0],
            "declared_gap_mm": 10.0,
            "host": None,
            "slide_mm": [0.0, 0.0, 0.0],
            "color": None,
        },
        {
            "index": 1,
            "side": 1,
            "label": "bearing",
            "reason": "lift off seat",
            "matched_names": ["p1", "p2"],
            "assembled_span_mm": [7.0, 11.0],
            "final_span_mm": [25.0, 29.0],
            "offset_mm": [0.0, 0.0, 18.0],
            "declared_gap_mm": 10.0,
            "host": "base",
            "slide_mm": [0.0, 0.0, 0.0],
            "color": None,
        },
    ],
    "unmatched": [],
    "empty_layers": [],
    "host_violations": [],
    "overlapped_layers": [],
    "out_of_order": [],
    "slide_undeclared": [],
}


def run_strip(plan, *extra):
    with tempfile.TemporaryDirectory() as tmp:
        pkg = Path(tmp)
        (pkg / "explode-plan.json").write_text(json.dumps(plan), encoding="utf-8")
        return subprocess.run(
            [sys.executable, str(STRIP), str(pkg), *extra],
            capture_output=True,
            text=True,
        )


class ExplodeStripTest(unittest.TestCase):
    def test_header_and_labels_present(self):
        result = run_strip(PLAN)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        for text in ("idx", "label", "parts", "assembled Z", "final Z", "gap",
                     "bottom plate", "bearing", "14-krc-actuator"):
            self.assertIn(text, result.stdout)

    def test_rows_are_sorted_by_final_z(self):
        result = run_strip(PLAN)
        lines = [l for l in result.stdout.splitlines() if l.strip().startswith("0 ") or l.strip().startswith("1 ")]
        self.assertEqual(len(lines), 2)
        self.assertIn("bottom plate", lines[0])
        self.assertIn("bearing", lines[1])

    def test_part_counts_and_spans_render(self):
        result = run_strip(PLAN)
        self.assertIn("2", result.stdout)  # bearing has two parts
        self.assertIn("25.0", result.stdout)

    def test_slide_is_marked(self):
        plan = json.loads(json.dumps(PLAN))
        plan["layers"][1]["slide_mm"] = [0.0, -135.0, 0.0]
        result = run_strip(plan)
        self.assertEqual(result.returncode, 0)
        self.assertIn("slide", result.stdout.lower())

    def test_missing_plan_fails_cleanly(self):
        with tempfile.TemporaryDirectory() as tmp:
            result = subprocess.run(
                [sys.executable, str(STRIP), tmp],
                capture_output=True,
                text=True,
            )
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("explode-plan.json", result.stdout + result.stderr)


if __name__ == "__main__":
    unittest.main(verbosity=2)
