#!/usr/bin/env python3
"""Tests for scripts/step_to_glb.py explode-metadata generation.

Covers leaf matching by name and occurrence, rigid multi-body components,
explode-vector derivation and staged animation windows, using synthetic
assembly/exploded leaf lists.

Usage:
    python3 scripts/step_to_glb_test.py
"""

from __future__ import annotations

import sys
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))

import step_to_glb  # noqa: E402


def leaf(name: str, z: float, x: float = 0.0, y: float = 0.0) -> dict:
    return {"name": name, "center_mm": (x, y, z), "color": None}


class StepToGlbTest(unittest.TestCase):
    def test_rejects_mismatched_leaf_counts(self) -> None:
        asm = [leaf("component/layer-1", 9.0), leaf("component/layer-2", 9.0)]
        exp = [leaf("component/layer-1", 99.0)]
        with self.assertRaisesRegex(ValueError, "do not match"):
            step_to_glb._build_explode_metadata(asm, exp, {"nodes": []})

    def test_rejects_mismatched_part_names(self) -> None:
        asm = [leaf("component/layer-1", 30.0)]
        exp = [leaf("other-component/layer-1", 240.0)]
        with self.assertRaisesRegex(ValueError, "no matching part"):
            step_to_glb._build_explode_metadata(asm, exp, {"nodes": []})

    def test_rejects_non_rigid_component(self) -> None:
        asm = [
            leaf("component/layer-1", 9.0, 22.5),
            leaf("component/layer-2", 9.0, 22.5),
            leaf("component/layer-3", 9.0, 26.5),
        ]
        exp = [
            leaf("component/layer-1", 99.0, 22.5),
            leaf("component/layer-2", 99.0, 22.5),
            leaf("component/layer-3", 99.0, 10.0, 5.0),
        ]
        with self.assertRaisesRegex(ValueError, "non-rigid explode offsets"):
            step_to_glb._build_explode_metadata(asm, exp, {"nodes": []})

    def test_multi_body_component_moves_as_unit(self) -> None:
        names = [f"component/layer-{i}" for i in (1, 2, 3, 4)]
        asm = [leaf(n, 9.0, 20.0 + i) for i, n in enumerate(names)]
        exp = [leaf(n, 105.0, 20.0 + i) for i, n in enumerate(names)]
        meta = step_to_glb._build_explode_metadata(asm, exp, {"nodes": []})
        for name in names:
            self.assertEqual(meta["parts"][name][0]["offset"], [0.0, 0.0, 0.096])

    def test_explode_windows_are_staged(self) -> None:
        asm = [leaf("inner", 10.0), leaf("outer", 10.0)]
        exp = [leaf("inner", 60.0), leaf("outer", 210.0)]
        meta = step_to_glb._build_explode_metadata(asm, exp, {"nodes": []})
        inner = meta["parts"]["inner"][0]
        outer = meta["parts"]["outer"][0]
        self.assertGreater(inner["window"][0], outer["window"][0])
        self.assertGreater(outer["offset"][2], inner["offset"][2])


if __name__ == "__main__":
    unittest.main(verbosity=2)
