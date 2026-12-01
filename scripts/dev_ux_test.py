#!/usr/bin/env python3
"""Tests for the shared documentation and explode-output tooling.

Covers checker messaging, generated Markdown, doc-comment coverage, the
cross-repository toolchain gate, and declared glTF offsets.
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
