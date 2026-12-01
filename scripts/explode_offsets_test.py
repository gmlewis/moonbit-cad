#!/usr/bin/env python3
"""TDD tests for the canonical explode-offset contract.

All three explode mechanisms declare explicit offsets; one plan builder and one
checker path consume them. Nothing is reconstructed from exploded geometry.
"""

from __future__ import annotations

import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(REPO / "scripts"))

import explode_offsets  # noqa: E402
from explode_offsets import (  # noqa: E402
    SCHEMA,
    build_plan,
    to_plan,
    validate,
)


def declared(nodes, layout="freeform", source="declared"):
    return {"schema": SCHEMA, "layout": layout, "source": source, "nodes": nodes}


class CanonicalOffsetsTest(unittest.TestCase):
    def _check(self, plan):
        with tempfile.TemporaryDirectory() as tmp:
            (Path(tmp) / "explode-plan.json").write_text(json.dumps(plan))
            result = subprocess.run(
                [sys.executable, str(REPO / "scripts" / "check_explode.py"), tmp],
                capture_output=True,
                text=True,
            )
            return result.returncode, result.stdout + result.stderr

    def test_validate_accepts_a_declared_offsets_document(self):
        doc = declared([
            {"name": "base", "offset_mm": [0.0, 0.0, 0.0]},
            {
                "name": "wheel",
                "offset_mm": [0.0, 0.0, 120.0],
                "assembled_center_mm": [0.0, 0.0, 30.0],
                "color": [0.1, 0.2, 0.3],
            },
        ])
        self.assertEqual(validate(doc), [])

    def test_validate_rejects_malformed_documents(self):
        cases = [
            {"schema": "wrong", "nodes": []},
            {"schema": SCHEMA, "nodes": [{"name": "", "offset_mm": [0, 0, 0]}]},
            {"schema": SCHEMA, "nodes": [{"name": "a", "offset_mm": [0, 0]}]},
            {"schema": SCHEMA, "nodes": [
                {"name": "a", "offset_mm": [0, 0, float("inf")]},
            ]},
            {"schema": SCHEMA, "nodes": "not a list"},
        ]
        for doc in cases:
            self.assertTrue(validate(doc), doc)

    def test_validate_allows_instanced_solids_sharing_a_name(self):
        # A real joint-tree package emits several identical standoffs with the
        # same STEP product name. The contract is a list, so that is valid.
        doc = declared([
            {"name": "standoff/body", "offset_mm": [0, 0, 0]},
            {"name": "standoff/body", "offset_mm": [0, 0, 20.0]},
        ])
        self.assertEqual(validate(doc), [])

    def test_to_plan_is_one_schema_with_explicit_layout(self):
        doc = declared([
            {"name": "a", "offset_mm": [0, 0, 0],
             "assembled_center_mm": [0, 0, 10]},
            {"name": "b", "offset_mm": [0, 0, 50],
             "assembled_center_mm": [0, 0, 20],
             "color": [0.5, 0.5, 0.5]},
        ], layout="coaxial")
        plan = to_plan(doc, example="demo")
        self.assertEqual(plan["schema"], "gmlewis/cad/explode-plan@1")
        self.assertEqual(plan["layout"], "coaxial")
        self.assertEqual(plan["source"], "declared")
        self.assertEqual(len(plan["layers"]), 2)
        self.assertEqual(plan["unmatched"], [])
        code, out = self._check(plan)
        self.assertEqual(code, 0, out)

    def test_declared_offsets_take_precedence(self):
        with tempfile.TemporaryDirectory() as tmp:
            pkg = Path(tmp)
            (pkg / "explode-offsets.json").write_text(json.dumps(declared([
                {"name": "a", "offset_mm": [0, 0, 0]},
                {"name": "b", "offset_mm": [0, 0, 77.0]},
            ])))
            (pkg / "explode.json").write_text(json.dumps({"parts": {
                "a": [{"offset": [0, 0, 0], "center": [0, 0, 0]}],
            }}))
            self.assertTrue(build_plan(pkg))
            plan = json.loads((pkg / "explode-plan.json").read_text())
            self.assertEqual(plan["source"], "declared")
            offsets = [l["offset_mm"] for l in plan["layers"]]
            self.assertIn([0.0, 0.0, 77.0], offsets)

    def test_gap_rules_follow_layout_not_provenance(self):
        doc = declared([
            {"name": "a", "offset_mm": [0, 0, 0]},
            {"name": "b", "offset_mm": [0, 0, 5.0]},
        ], layout="freeform")
        plan = to_plan(doc, example="demo")
        code, out = self._check(plan)
        self.assertEqual(code, 0, out)
        plan["layout"] = "coaxial"
        for layer in plan["layers"]:
            layer["declared_gap_mm"] = 999.0
        code, out = self._check(plan)
        self.assertNotEqual(code, 0)
        self.assertIn("gap too small", out)

    def test_a_radial_fixed_tier_layout_flows_through(self):
        doc = declared([
            {"name": "casing", "offset_mm": [0, 0, 0]},
            {"name": "set_screw_1", "offset_mm": [24.0, 0.0, 475.0]},
            {"name": "tire_bolt", "offset_mm": [0, 0, 655.0]},
            {"name": "motor_housing", "offset_mm": [0, 0, -260.0]},
        ])
        plan = to_plan(doc, example="gearbox")
        self.assertEqual(plan["layout"], "freeform")
        code, out = self._check(plan)
        self.assertEqual(code, 0, out)

    # --- (2): reconstruction is gone -------------------------------------

    def test_reconstruction_adapter_is_gone(self):
        self.assertFalse(hasattr(explode_offsets, "from_explode_json"))

    def test_build_plan_requires_declared_offsets(self):
        # A package with only the glTF animation metadata must not produce a
        # plan: offsets are never recovered from exploded geometry any more.
        with tempfile.TemporaryDirectory() as tmp:
            pkg = Path(tmp)
            (pkg / "explode.json").write_text(json.dumps({"parts": {
                "a": [{"offset": [0, 0, 0.01], "center": [0, 0, 0.05]}],
            }}))
            self.assertFalse(build_plan(pkg))
            self.assertFalse((pkg / "explode-plan.json").exists())

    def test_new_plans_have_no_derived_flag(self):
        plan = to_plan(declared([
            {"name": "a", "offset_mm": [0, 0, 0]},
        ]), example="demo")
        self.assertNotIn("derived", plan)
        self.assertEqual(plan["layout"], "freeform")
        self.assertEqual(plan["source"], "declared")

    def test_missing_layout_defaults_to_strict_coaxial_rules(self):
        # A plan that omits `layout` must still be held to the strict rules,
        # so overlapping layers cannot sneak through as "freeform".
        plan = {
            "schema": "gmlewis/cad/explode-plan@1",
            "layers": [
                {"matched_names": ["a"], "final_span_mm": [0.0, 10.0],
                 "declared_gap_mm": 0.0, "label": "a"},
                {"matched_names": ["b"], "final_span_mm": [5.0, 20.0],
                 "declared_gap_mm": 0.0, "label": "b"},
            ],
        }
        code, out = self._check(plan)
        self.assertNotEqual(code, 0)
        self.assertIn("overlap", out)


if __name__ == "__main__":
    unittest.main(verbosity=2)
