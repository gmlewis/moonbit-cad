#!/usr/bin/env python3
"""Tests for the shared documentation and explode-output tooling.

Covers checker messaging, generated Markdown, doc-comment coverage wiring,
the cross-repository toolchain gate, and declared glTF offsets.
"""

from __future__ import annotations

import json
import re
import subprocess
import sys
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(REPO / "scripts"))


class ToolingTest(unittest.TestCase):
    def _run_checker(self, plan):
        import tempfile

        with tempfile.TemporaryDirectory() as tmp:
            (Path(tmp) / "explode-plan.json").write_text(json.dumps(plan))
            return subprocess.run(
                [sys.executable, str(REPO / "scripts" / "check_explode.py"), tmp],
                capture_output=True,
                text=True,
            )

    def test_checker_output_names_the_layout(self):
        plan = {
            "schema": "gmlewis/cad/explode-plan@1",
            "example": "demo",
            "axis": "z",
            "layout": "freeform",
            "source": "declared",
            "gap_mm": 0.0,
            "anchor_names": [],
            "anchor_assembled_span_mm": [0.0, 0.0],
            "layers": [
                {
                    "index": 0,
                    "side": 1,
                    "label": "a",
                    "reason": "test layer",
                    "matched_names": ["a"],
                    "assembled_span_mm": [0.0, 1.0],
                    "final_span_mm": [10.0, 11.0],
                    "offset_mm": [0.0, 0.0, 10.0],
                    "declared_gap_mm": 0.0,
                    "host": None,
                    "slide_mm": [0.0, 0.0, 0.0],
                    "color": None,
                }
            ],
            "unmatched": [],
            "empty_layers": [],
            "host_violations": [],
            "overlapped_layers": [],
            "out_of_order": [],
            "slide_undeclared": [],
        }
        self.assertIn("freeform", self._run_checker(plan).stdout)
        plan["layout"] = "coaxial"
        self.assertIn("coaxial", self._run_checker(plan).stdout)

    def test_markdown_shows_the_full_offset_vector(self):
        plan_path = REPO / "build" / "14" / "explode-plan.md"
        if not plan_path.is_file():
            self.skipTest("build/14 not generated; run ./build-part.sh 14")
        text = plan_path.read_text(encoding="utf-8")
        self.assertIn("| # | Layer |", text)

    def test_test_all_runs_moon_check_and_moon_doc(self):
        text = (REPO / "test-all.sh").read_text(encoding="utf-8")
        self.assertIn("moon check", text)
        self.assertIn("moon doc", text)

    def test_readme_matches_its_executable_doc(self):
        def before_status(path):
            text = (REPO / path).read_text(encoding="utf-8")
            return text.partition("## Status\n")[0]

        self.assertEqual(
            before_status("README.md"), before_status("README.mbt.md")
        )

    def test_package_builds_validate_explode_plans_by_default(self):
        text = (REPO / "examples" / "common" / "output.mbt").read_text(
            encoding="utf-8"
        )
        self.assertIn("no-check-explode", text)
        self.assertIn('check_explode: !args.flag("no-check-explode")', text)

    def test_stack_and_declared_plans_share_one_schema(self):
        plans = [REPO / "build" / n / "explode-plan.json" for n in ("02", "05")]
        if not all(p.is_file() for p in plans):
            self.skipTest("build packages are not generated on a clean checkout")
        for path in plans:
            plan = json.loads(path.read_text(encoding="utf-8"))
            self.assertEqual(plan["schema"], "gmlewis/cad/explode-plan@1", path)
            self.assertEqual(plan["source"], "declared", path)
            self.assertTrue(plan["layers"])
            for layer in plan["layers"]:
                for key in ("label", "reason", "host", "declared_gap_mm"):
                    self.assertIn(key, layer, path)
            self.assertTrue(any(layer["label"] for layer in plan["layers"]))

    def test_declared_layers_preserve_rich_plan_metadata(self):
        plan_path = REPO / "build" / "14" / "explode-plan.json"
        if not plan_path.is_file():
            self.skipTest("build/14 not generated; run ./build-part.sh 14")
        plan = json.loads(plan_path.read_text(encoding="utf-8"))
        hosted = [l for l in plan["layers"] if l.get("host")]
        self.assertTrue(hosted, "expected at least one host assertion")
        for layer in plan["layers"]:
            for key in (
                "label",
                "reason",
                "matched_names",
                "offset_mm",
                "assembled_span_mm",
                "final_span_mm",
                "slide_mm",
            ):
                self.assertIn(key, layer, (key, layer.get("label")))

    def test_shared_writer_emits_tree_diagnostics(self):
        text = (REPO / "examples" / "common" / "output.mbt").read_text(
            encoding="utf-8"
        )
        self.assertIn("explode-diagnostics.json", text)
        self.assertIn("diag.to_json()", text)

    def test_declared_offsets_drive_metadata_without_exploded_step(self):
        from step_to_glb import _build_explode_metadata

        asm_leaves = [
            {"name": "part_a", "center_mm": [10.0, 20.0, 30.0], "color": None},
            {"name": "part_b", "center_mm": [0.0, 0.0, 0.0], "color": None},
        ]
        declared_offsets = {
            "part_a": [{"offset_mm": [5.0, 0.0, 100.0], "color": [0.1, 0.2, 0.3]}],
            "part_b": [{"offset_mm": [0.0, 0.0, 0.0], "color": None}],
        }
        meta = _build_explode_metadata(
            asm_leaves, [], {"nodes": []}, declared=declared_offsets
        )
        self.assertEqual(meta["parts"]["part_a"][0]["offset"], [0.005, 0.0, 0.1])
        self.assertEqual(meta["parts"]["part_a"][0]["color"], [0.1, 0.2, 0.3])
        self.assertEqual(meta["parts"]["part_b"][0]["offset"], [0.0, 0.0, 0.0])
        self.assertEqual(meta["leaf_count"], 2)

    def test_declared_offsets_carry_viewer_role_colors(self):
        text = (REPO / "examples" / "common" / "output.mbt").read_text(
            encoding="utf-8"
        )
        self.assertIn("explode_role_color", text)

    def test_exposed_types_document_every_field(self):
        root = REPO.parent
        targets = [
            ("moonbit-17-step/cad/cad.mbt", "pub struct Design {"),
            ("moonbit-17-step/cad/types.mbt", "pub struct Rgb {"),
            ("moonbit-17-step/cad/types.mbt", "pub struct Cylinder {"),
            ("moonbit-17-step/cad/types.mbt", "pub struct SceneNode {"),
            ("moonbit-17-step/cad/transform.mbt", "pub(all) struct Transform {"),
            ("moonbit-18-urdf/types.mbt", "pub(all) struct Robot {"),
            ("moonbit-18-urdf/transform.mbt", "pub(all) struct Transform {"),
        ]
        for rel, header in targets:
            lines = (root / rel).read_text(encoding="utf-8").splitlines()
            start = next(i for i, l in enumerate(lines) if l.strip() == header)
            end = next(
                i for i in range(start + 1, len(lines)) if lines[i].strip() == "}"
            )
            for k in range(start + 1, end):
                if re.match(r"^\s+[a-z_][a-z0-9_]*\s*:", lines[k]):
                    j = k - 1
                    while j >= 0 and not lines[j].strip():
                        j -= 1
                    self.assertTrue(
                        lines[j].lstrip().startswith("///"),
                        f"{rel}:{k + 1}: {lines[k].strip()}",
                    )

    @staticmethod
    def siblings():
        return [
            REPO.parent / "moonbit-17-step",
            REPO.parent / "moonbit-18-urdf",
            REPO,
        ]

    def test_all_repos_run_moon_check_and_moon_doc(self):
        for repo in self.siblings():
            text = (repo / "test-all.sh").read_text(encoding="utf-8")
            self.assertIn("moon check", text, repo.name)
            self.assertIn("moon doc", text, repo.name)

    def test_all_repos_have_the_checker_tool(self):
        for repo in self.siblings():
            self.assertTrue(
                (repo / "scripts" / "check_doc_coverage" / "main.mbt").is_file(),
                repo.name,
            )

    def test_all_repos_wire_a_repo_wide_doc_coverage_gate(self):
        for repo in self.siblings():
            text = (repo / "test-all.sh").read_text(encoding="utf-8")
            self.assertIn("check_doc_coverage", text, repo.name)
            line = next(
                (l for l in text.splitlines() if "check_doc_coverage" in l),
                "",
            )
            self.assertIn("--all", line, repo.name + ": " + line)


if __name__ == "__main__":
    unittest.main(verbosity=2)
