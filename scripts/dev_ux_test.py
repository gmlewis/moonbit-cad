#!/usr/bin/env python3
"""Tests for the shared documentation and explode-output tooling.

Covers checker messaging, generated Markdown, doc-comment coverage, the
cross-repository toolchain gate, and declared glTF offsets.
"""

from __future__ import annotations

import json
import re
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(REPO / "scripts"))

from explode_offsets import SCHEMA, _markdown, to_plan  # noqa: E402


def declared(nodes, layout="freeform", source="declared"):
    return {"schema": SCHEMA, "layout": layout, "source": source, "nodes": nodes}


class ToolingTest(unittest.TestCase):
    def _run_checker(self, plan):
        with tempfile.TemporaryDirectory() as tmp:
            (Path(tmp) / "explode-plan.json").write_text(json.dumps(plan))
            return subprocess.run(
                [sys.executable, str(REPO / "scripts" / "check_explode.py"), tmp],
                capture_output=True,
                text=True,
            )

    def test_checker_output_names_the_layout(self):
        plan = to_plan(declared([
            {"name": "a", "offset_mm": [0, 0, 0]},
        ]), example="demo")
        self.assertIn("freeform", self._run_checker(plan).stdout)
        plan["layout"] = "coaxial"
        self.assertIn("coaxial", self._run_checker(plan).stdout)

    def test_markdown_shows_the_full_offset_vector(self):
        plan = to_plan(declared([
            {"name": "a", "offset_mm": [24.0, 3.0, 475.0]},
        ]), example="demo")
        md = _markdown(plan)
        self.assertIn("offset", md.lower())
        self.assertIn("24.0", md)
        self.assertIn("3.0", md)
        self.assertIn("475.0", md)

    def test_test_all_runs_moon_check_and_moon_doc(self):
        text = (REPO / "test-all.sh").read_text(encoding="utf-8")
        self.assertIn("moon check", text)
        self.assertIn("moon doc", text)

    def test_doc_coverage_checker_detects_undocumented_declarations(self):
        from check_doc_coverage import problems_in_text

        good = "///|\n/// Does a thing.\npub fn f() -> Int32 { 1 }\n"
        bad = "///|\npub fn g() -> Int32 { 2 }\n"
        self.assertEqual(problems_in_text(good), [])
        self.assertTrue(problems_in_text(bad))

    def test_doc_coverage_checker_detects_undocumented_fields(self):
        from check_doc_coverage import problems_in_text

        good = "///|\n/// A value.\npub(all) struct S {\n  /// The x.\n  x : Int32\n}\n"
        bad = "///|\n/// A value.\npub(all) struct S {\n  x : Int32\n}\n"
        self.assertEqual(problems_in_text(good), [])
        self.assertTrue(problems_in_text(bad))

    def test_doc_coverage_checker_wired_into_test_all(self):
        text = (REPO / "test-all.sh").read_text(encoding="utf-8")
        self.assertIn("check_doc_coverage.py", text)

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
        from explode_offsets import PLAN_SCHEMA

        plans = [REPO / "build" / n / "explode-plan.json" for n in ("02", "05")]
        if not all(p.is_file() for p in plans):
            self.skipTest("build packages are not generated on a clean checkout")
        for path in plans:
            plan = json.loads(path.read_text(encoding="utf-8"))
            self.assertEqual(plan["schema"], PLAN_SCHEMA, path)
            self.assertEqual(plan["source"], "declared", path)
            self.assertTrue(plan["layers"])
            for layer in plan["layers"]:
                for key in ("label", "reason", "host", "declared_gap_mm"):
                    self.assertIn(key, layer, path)
            self.assertTrue(any(layer["label"] for layer in plan["layers"]))

    def test_declared_layers_preserve_rich_plan_metadata(self):
        from explode_offsets import to_plan

        doc = declared([
            {"name": "a", "offset_mm": [0.0, 0.0, 10.0]},
        ])
        doc["layers"] = [{
            "index": 0,
            "side": 1,
            "label": "bearing layer",
            "reason": "lift off the seat",
            "matched_names": ["a"],
            "assembled_span_mm": [7.0, 11.0],
            "final_span_mm": [15.0, 19.0],
            "offset_mm": [0.0, 0.0, 8.0],
            "declared_gap_mm": 10.0,
            "host": "base",
            "slide_mm": [0.0, 0.0, 0.0],
            "color": None,
        }]
        plan = to_plan(doc, example="demo")
        layer = plan["layers"][0]
        self.assertEqual(layer["label"], "bearing layer")
        self.assertEqual(layer["reason"], "lift off the seat")
        self.assertEqual(layer["host"], "base")
        self.assertEqual(layer["declared_gap_mm"], 10.0)
        self.assertEqual(plan["source"], "declared")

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
        # Offsets must come from declarations even with no exploded STEP leaves.
        meta = _build_explode_metadata(
            asm_leaves, [], {"nodes": []}, declared=declared_offsets
        )
        self.assertEqual(meta["parts"]["part_a"][0]["offset"], [0.005, 0.0, 0.1])
        self.assertEqual(meta["parts"]["part_a"][0]["color"], [0.1, 0.2, 0.3])
        self.assertEqual(meta["parts"]["part_b"][0]["offset"], [0.0, 0.0, 0.0])
        self.assertEqual(meta["leaf_count"], 2)

    def test_declared_offsets_carry_viewer_role_colors(self):
        # The viewer reads spec.color from explode.json, so the joint-tree
        # writer must declare colors alongside its offsets.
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

    def test_all_repos_have_the_checker_script(self):
        for repo in self.siblings():
            self.assertTrue(
                (repo / "scripts" / "check_doc_coverage.py").is_file(),
                repo.name,
            )

    def test_all_repos_wire_a_scoped_doc_coverage_gate(self):
        for repo in self.siblings():
            text = (repo / "test-all.sh").read_text(encoding="utf-8")
            self.assertIn("check_doc_coverage.py", text, repo.name)
            # An unscoped gate is rejected, so each repo must pass explicit files.
            line = next(
                (l for l in text.splitlines() if "check_doc_coverage.py" in l),
                "",
            )
            self.assertTrue(line.rstrip().endswith(".mbt"), repo.name + ": " + line)


if __name__ == "__main__":
    unittest.main(verbosity=2)
