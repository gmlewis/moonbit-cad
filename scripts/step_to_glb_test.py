#!/usr/bin/env python3
"""Tests for scripts/step_to_glb.py explode-metadata generation.

Covers leaf matching by name and occurrence, rigid multi-body components,
explode-vector derivation, staged animation windows, and per-occurrence GLB
animation binding, using synthetic assembly/exploded leaf lists.

Usage:
    python3 scripts/step_to_glb_test.py
"""

from __future__ import annotations

import json
import struct
import sys
import tempfile
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))

import step_to_glb  # noqa: E402


def leaf(name: str, z: float, x: float = 0.0, y: float = 0.0) -> dict:
    return {"name": name, "center_mm": (x, y, z), "color": None}


def accessor_values(gltf: dict, binary: bytes, index: int) -> list[list[float]]:
    accessor = gltf["accessors"][index]
    view = gltf["bufferViews"][accessor["bufferView"]]
    width = {"SCALAR": 1, "VEC3": 3}[accessor["type"]]
    count = accessor["count"]
    flat = struct.unpack_from(
        f"<{count * width}f", binary, view.get("byteOffset", 0)
    )
    return [list(flat[i * width : (i + 1) * width]) for i in range(count)]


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

    def test_imported_multi_product_step_uses_declared_node(self) -> None:
        declared = {
            "motor_body": [
                {
                    "offset_mm": [0.0, 0.0, 124.14045406089292],
                    "color": [1.0, 0.0, 0.0],
                }
            ]
        }
        asm = [leaf(f"motor_body_{i}", 50.0 + i) for i in range(1, 6)]
        meta = step_to_glb._build_explode_metadata(
            asm, [], {"nodes": []}, declared=declared
        )
        self.assertEqual(meta["leaf_count"], 5)
        for i in range(1, 6):
            part = meta["parts"][f"motor_body_{i}"][0]
            self.assertEqual(part["offset"], [0.0, 0.0, 0.12414])
            self.assertEqual(part["color"], [1.0, 0.0, 0.0])

    def test_exact_declared_name_wins_over_numbered_product(self) -> None:
        declared = {
            "part": [{"offset_mm": [0.0, 0.0, 10.0], "color": None}],
            "part_1": [{"offset_mm": [0.0, 0.0, 20.0], "color": None}],
        }
        asm = [leaf("part_1", 10.0)]
        meta = step_to_glb._build_explode_metadata(
            asm, [], {"nodes": []}, declared=declared
        )
        self.assertEqual(meta["parts"]["part_1"][0]["offset"], [0.0, 0.0, 0.02])

    def test_imported_product_occurrences_follow_declared_instances(self) -> None:
        declared = {
            "motor_body": [
                {"offset_mm": [0.0, 0.0, 10.0], "color": None},
                {"offset_mm": [0.0, 0.0, 20.0], "color": None},
            ]
        }
        asm = [
            leaf(f"motor_body_{i}", 50.0) for _ in range(2) for i in range(1, 6)
        ]
        meta = step_to_glb._build_explode_metadata(
            asm, [], {"nodes": []}, declared=declared
        )
        for i in range(1, 6):
            offsets = [p["offset"][2] for p in meta["parts"][f"motor_body_{i}"]]
            self.assertEqual(offsets, [0.01, 0.02])

    def test_animation_binds_every_duplicate_part_occurrence(self) -> None:
        gltf = {
            "asset": {"version": "2.0"},
            "nodes": [
                {"name": "bearing"},
                {"name": "bearing"},
                {"name": "stationary"},
                {
                    "name": "matrix_part",
                    "matrix": [1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0,
                               0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0],
                },
            ],
            "buffers": [{"byteLength": 0}],
        }
        explode = {
            "parts": {
                "bearing": [
                    {"offset": [0.0, 0.0, 0.1], "window": [0.0, 1.0]},
                    {"offset": [0.0, 0.0, 0.2], "window": [0.0, 1.0]},
                ],
                "stationary": [
                    {"offset": [0.0, 0.0, 0.0], "window": [0.0, 1.0]}
                ],
                "matrix_part": [
                    {"offset": [0.0, 0.0, 0.3], "window": [0.0, 1.0]}
                ],
            }
        }
        with tempfile.TemporaryDirectory(dir="/tmp") as tmp:
            glb = Path(tmp) / "assembly.glb"
            exp = Path(tmp) / "explode.json"
            step_to_glb._write_glb_chunks(glb, gltf, bytearray())
            exp.write_text(json.dumps(explode), encoding="utf-8")
            count = step_to_glb.embed_explode_animation(glb, exp)
            out, binary = step_to_glb._read_glb_chunks(glb)

        self.assertEqual(count, 2)
        animation = out["animations"][0]
        targets = {
            channel["target"]["node"]: channel["sampler"]
            for channel in animation["channels"]
        }
        self.assertEqual(set(targets), {0, 1})
        for node, expected_z in ((0, 0.1), (1, 0.2)):
            values = accessor_values(
                out, binary, animation["samplers"][targets[node]]["output"]
            )
            self.assertEqual(values[0], [0.0, 0.0, 0.0])
            self.assertAlmostEqual(values[-1][2], expected_z, places=6)


if __name__ == "__main__":
    unittest.main(verbosity=2)
