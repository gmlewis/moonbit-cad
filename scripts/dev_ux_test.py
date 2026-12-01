#!/usr/bin/env python3
"""TDD tests for the perfect-dev-ux plan: P3.1, P3.2, P1.4, P1.5.

Each test fails until its plan item is implemented.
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


class DevUxTest(unittest.TestCase):
    def _run_checker(self, plan):
        with tempfile.TemporaryDirectory() as tmp:
            (Path(tmp) / "explode-plan.json").write_text(json.dumps(plan))
            return subprocess.run(
                [sys.executable, str(REPO / "scripts" / "check_explode.py"), tmp],
                capture_output=True,
                text=True,
            )

    # P3.1 ---------------------------------------------------------------
    def test_p3_1_checker_output_names_the_layout(self):
        plan = to_plan(declared([
            {"name": "a", "offset_mm": [0, 0, 0]},
        ]), example="demo")
        self.assertIn("freeform", self._run_checker(plan).stdout)
        plan["layout"] = "coaxial"
        self.assertIn("coaxial", self._run_checker(plan).stdout)

    # P3.2 ---------------------------------------------------------------
    def test_p3_2_markdown_shows_the_full_offset_vector(self):
        plan = to_plan(declared([
            {"name": "a", "offset_mm": [24.0, 3.0, 475.0]},
        ]), example="demo")
        md = _markdown(plan)
        self.assertIn("offset", md.lower())
        self.assertIn("24.0", md)
        self.assertIn("3.0", md)
        self.assertIn("475.0", md)

    # P1.4 ---------------------------------------------------------------
    def test_p1_4_test_all_runs_moon_check_and_moon_doc(self):
        text = (REPO / "test-all.sh").read_text(encoding="utf-8")
        self.assertIn("moon check", text)
        self.assertIn("moon doc", text)

    # P1.5 ---------------------------------------------------------------
    def test_p1_5_doc_coverage_checker_detects_undocumented_declarations(self):
        from check_doc_coverage import problems_in_text

        good = "///|\n/// Does a thing.\npub fn f() -> Int32 { 1 }\n"
        bad = "///|\npub fn g() -> Int32 { 2 }\n"
        self.assertEqual(problems_in_text(good), [])
        self.assertTrue(problems_in_text(bad))

    def test_p1_5_doc_coverage_checker_detects_undocumented_fields(self):
        from check_doc_coverage import problems_in_text

        good = "///|\n/// A value.\npub(all) struct S {\n  /// The x.\n  x : Int32\n}\n"
        bad = "///|\n/// A value.\npub(all) struct S {\n  x : Int32\n}\n"
        self.assertEqual(problems_in_text(good), [])
        self.assertTrue(problems_in_text(bad))

    def test_p1_5_doc_coverage_checker_wired_into_test_all(self):
        text = (REPO / "test-all.sh").read_text(encoding="utf-8")
        self.assertIn("check_doc_coverage.py", text)


if __name__ == "__main__":
    unittest.main(verbosity=2)
