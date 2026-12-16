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
                ["moon", "run", "scripts/check-explode", "--", tmp],
                capture_output=True,
                text=True,
                cwd=str(REPO),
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
                (repo / "scripts" / "check-doc-coverage" / "main.mbt").is_file(),
                repo.name,
            )

    def test_all_repos_wire_a_repo_wide_doc_coverage_gate(self):
        for repo in self.siblings():
            text = (repo / "test-all.sh").read_text(encoding="utf-8")
            self.assertIn("check-doc-coverage", text, repo.name)
            line = next(
                (l for l in text.splitlines() if "check-doc-coverage" in l),
                "",
            )
            self.assertIn("--all", line, repo.name + ": " + line)


class HeadlessContractTest(unittest.TestCase):
    """`--headless` never raises the GUI, and never blocks other outputs."""

    def _run(self, *args):
        return subprocess.run(
            ["bash", str(REPO / "run-example.sh"), *args],
            capture_output=True,
            text=True,
            cwd=str(REPO),
        )

    def test_headless_allows_non_step_outputs(self):
        gltf = Path("/tmp/cad-dev-ux-headless.gltf")
        if gltf.exists():
            gltf.unlink()
        out = self._run("02", "--headless", "-o", str(gltf))
        self.assertEqual(out.returncode, 0, out.stderr[-3000:])
        self.assertTrue(gltf.is_file(), out.stderr[-2000:])

    def test_headless_with_view_is_an_early_error(self):
        out = self._run("02", "--headless", "--view")
        self.assertEqual(out.returncode, 1, out.stderr[-2000:])
        self.assertIn("--headless", out.stderr)
        self.assertIn("--view", out.stderr)
        self.assertNotIn("Opening", out.stderr)
        self.assertNotIn("Generated", out.stdout)


class InspectJsonContractTest(unittest.TestCase):
    """`--inspect-json` is a stdout contract in every output mode."""

    PKG = Path("/tmp/cad-dev-ux-inspect-package")

    def test_inspect_json_prints_alongside_package(self):
        out = subprocess.run(
            [
                "moon",
                "run",
                "examples/02-planetary-actuator",
                "--",
                "--inspect-json",
                "--package",
                str(self.PKG),
            ],
            capture_output=True,
            text=True,
            cwd=str(REPO),
        )
        self.assertEqual(out.returncode, 0, out.stderr[-3000:])
        # Other steps may also talk on stdout (the explode checker), so take
        # the JSON document itself: the last line that starts an object.
        lines = [l for l in out.stdout.splitlines() if l.startswith("{")]
        self.assertTrue(lines, out.stdout[:400])
        doc = json.loads(lines[-1])
        self.assertIn("name", doc)
        self.assertTrue((self.PKG / "inspect.json").is_file())
        self.assertEqual(
            json.loads((self.PKG / "inspect.json").read_text(encoding="utf-8")),
            doc,
        )


class ValidateContractTest(unittest.TestCase):
    """`--validate` must call the MoonBit validator and fail cleanly."""

    STEP = Path("/tmp/cad-dev-ux-validate.step")

    def _run_example(self, *args):
        return subprocess.run(
            ["moon", "run", "examples/02-planetary-actuator", "--", *args],
            capture_output=True,
            text=True,
            cwd=str(REPO),
        )

    def test_validate_flag_runs_the_moonbit_validator_and_exits_zero(self):
        out = self._run_example("--validate", "-o", str(self.STEP))
        self.assertEqual(out.returncode, 0, out.stderr[-4000:])
        self.assertNotIn("PanicError", out.stderr)
        self.assertNotIn("validate_step.py", out.stderr)
        self.assertIn("scripts/validate-step", out.stderr)

    def test_validate_command_rejects_a_corrupt_step_cleanly(self):
        corrupt = Path("/tmp/cad-dev-ux-corrupt.step")
        corrupt.write_text(
            "ISO-10303-21;\nHEADER;\nENDSEC;\nDATA;\n#1=BOGUS(.);\nENDSEC;\n"
            "END-ISO-10303-21;\n",
            encoding="utf-8",
        )
        # The exact command `--validate` shells out to, run on corrupt input.
        out = subprocess.run(
            ["moon", "run", "scripts/validate-step", "--", "--no-mesh",
             str(corrupt)],
            capture_output=True,
            text=True,
            cwd=str(REPO),
        )
        self.assertNotEqual(out.returncode, 0)
        self.assertNotIn("Traceback (most recent call last)", out.stderr)
        self.assertTrue(
            "FAIL" in out.stdout or "error" in (out.stdout + out.stderr),
            out.stdout + out.stderr,
        )

    def test_validate_source_no_longer_shells_out_to_python(self):
        text = (REPO / "examples" / "common" / "output.mbt").read_text(
            encoding="utf-8"
        )
        self.assertNotIn("validate_step.py", text)
        self.assertIn('"run", "scripts/validate-step", "--", "--no-mesh"', text)

    def test_validate_failure_paths_exit_cleanly(self):
        """The STEP branch reports a coded failure; it never panics."""
        text = (REPO / "examples" / "common" / "output.mbt").read_text(
            encoding="utf-8"
        )
        start = text.index("let step_code")
        step_branch = text[start : text.index("let mut temp_urdf", start)]
        self.assertIn('"step_validation_failed"', step_branch)
        self.assertIn("report_failure(", step_branch)
        self.assertNotIn("abort(", step_branch)


ERROR_SCHEMA = "gmlewis/cad/error@1"
ERROR_EXAMPLE = "examples/02-planetary-actuator"


class ErrorContractTest(unittest.TestCase):
    """Every failure is a documented exit code, never a panic (E2.3).

    The contract: exit 0 on success, 1 on a design/validation/IO failure, 2 on
    a usage error; one `error: <message>` line per detail on stderr, or exactly
    one `gmlewis/cad/error@1` line with `--json-errors`.
    """

    def _run(self, *args):
        return subprocess.run(
            ["moon", "run", ERROR_EXAMPLE, "--", *args],
            capture_output=True,
            text=True,
            cwd=str(REPO),
        )

    @staticmethod
    def _json_records(stderr):
        lines = [line for line in stderr.splitlines() if line.strip()]
        return lines, [json.loads(line) for line in lines]

    def test_unknown_flag_is_a_usage_error(self):
        out = self._run("--no-such-flag")
        self.assertEqual(out.returncode, 2, out.stderr[-2000:])
        self.assertNotIn("PanicError", out.stderr)
        self.assertNotIn("Traceback", out.stderr)
        errors = [l for l in out.stderr.splitlines() if l.startswith("error: ")]
        self.assertEqual(len(errors), 1, out.stderr)
        self.assertIn("--no-such-flag", errors[0])

    def test_bad_flag_value_is_a_usage_error(self):
        out = self._run("--detail", "chunky")
        self.assertEqual(out.returncode, 2, out.stderr[-2000:])
        self.assertNotIn("PanicError", out.stderr)
        errors = [l for l in out.stderr.splitlines() if l.startswith("error: ")]
        self.assertEqual(len(errors), 1, out.stderr)

    def test_failure_is_one_error_line_and_exit_one(self):
        # Example 02 declares no RlTaskSpec, so --rl-task is a plain failure
        # that needs no geometry: fast and deterministic.
        out = self._run("--rl-task")
        self.assertEqual(out.returncode, 1, out.stderr[-2000:])
        self.assertNotIn("PanicError", out.stderr)
        self.assertNotIn("Traceback", out.stderr)
        errors = [l for l in out.stderr.splitlines() if l.startswith("error: ")]
        self.assertEqual(len(errors), 1, out.stderr)

    def test_json_errors_emits_one_machine_readable_line(self):
        out = self._run("--rl-task", "--json-errors")
        self.assertEqual(out.returncode, 1, out.stderr[-2000:])
        lines, records = self._json_records(out.stderr)
        self.assertEqual(len(lines), 1, out.stderr)
        self.assertEqual(records[0]["schema"], ERROR_SCHEMA)
        self.assertEqual(records[0]["code"], "no_rl_task")
        self.assertTrue(records[0]["message"])
        self.assertNotIn("\n", records[0]["message"])

    def test_json_errors_covers_usage_errors(self):
        out = self._run("--no-such-flag", "--json-errors")
        self.assertEqual(out.returncode, 2, out.stderr[-2000:])
        lines, records = self._json_records(out.stderr)
        self.assertEqual(len(lines), 1, out.stderr)
        self.assertEqual(records[0]["schema"], ERROR_SCHEMA)
        self.assertEqual(records[0]["code"], "unknown_flag")

    def test_validate_still_rejects_a_corrupt_step(self):
        """`--validate`'s validator run keeps failing a corrupt STEP."""
        corrupt = Path("/tmp/cad-error-contract-corrupt.step")
        corrupt.write_text(
            "ISO-10303-21;\nHEADER;\nENDSEC;\nDATA;\n#1=BOGUS(.);\nENDSEC;\n"
            "END-ISO-10303-21;\n",
            encoding="utf-8",
        )
        # `--validate` writes the STEP it then validates, so a corrupt file
        # cannot be fed through the example itself; this is the exact command
        # the example shells out to.
        out = subprocess.run(
            ["moon", "run", "scripts/validate-step", "--", "--no-mesh",
             str(corrupt)],
            capture_output=True,
            text=True,
            cwd=str(REPO),
        )
        self.assertNotEqual(out.returncode, 0, out.stdout[-2000:])
        self.assertNotIn("PanicError", out.stderr)
        self.assertNotIn("Traceback (most recent call last)", out.stderr)

    def test_every_abort_site_in_the_shared_cli_is_gone(self):
        text = (REPO / "examples" / "common" / "output.mbt").read_text(
            encoding="utf-8"
        )
        self.assertNotIn("abort(", text)
        self.assertIn('"design_check_failed"', text)
        self.assertIn('"step_validation_failed"', text)
        self.assertIn('"no_rl_task"', text)
        self.assertIn('"bad_output_path"', text)


def markdown_section(text, heading):
    """Body of a level-two `heading` line, up to the next level-two heading."""
    lines = text.splitlines()
    if heading not in lines:
        return ""
    body = []
    for line in lines[lines.index(heading) + 1 :]:
        if line.startswith("## "):
            break
        body.append(line)
    return "\n".join(body)


LONG_FLAG_RE = re.compile(r"--[A-Za-z][A-Za-z0-9_-]*")


def documented_shared_flags():
    """Shared example flags named by the README and the agent cheatsheet.

    README's "Shared output flags" section is prose plus a bullet list, so
    every long flag in it counts. The cheatsheet's "Outputs and CLI" section
    also carries shell transcripts of other tools, so only its table rows are
    read: they are the flag inventory it promises.
    """
    readme = (REPO / "README.md").read_text(encoding="utf-8")
    readme_flags = set(
        LONG_FLAG_RE.findall(markdown_section(readme, "## Shared output flags"))
    )
    cheatsheet = (REPO / "AGENT-CHEATSHEET.md").read_text(encoding="utf-8")
    table = "\n".join(
        line
        for line in markdown_section(cheatsheet, "## Outputs and CLI").splitlines()
        if line.lstrip().startswith("|")
    )
    return readme_flags | set(LONG_FLAG_RE.findall(table))


class SharedFlagInventoryTest(unittest.TestCase):
    """The flags the docs promise must exist in the real example CLI."""

    EXAMPLE = "examples/02-planetary-actuator"

    def _cli_flags(self):
        out = subprocess.run(
            ["moon", "run", self.EXAMPLE, "--", "--help"],
            capture_output=True,
            text=True,
            cwd=str(REPO),
        )
        self.assertEqual(out.returncode, 0, out.stderr[-3000:])
        flags = set(LONG_FLAG_RE.findall(out.stdout))
        self.assertGreater(len(flags), 20, out.stdout[:2000])
        return flags

    def test_docs_and_cli_agree_on_the_shared_flags(self):
        documented = documented_shared_flags()
        self.assertGreaterEqual(
            len(documented),
            15,
            "the documented shared-flag sections were not found: "
            + repr(sorted(documented)),
        )
        available = self._cli_flags()
        self.assertEqual(
            sorted(documented - available),
            [],
            "documented but missing from `moon run "
            f"{self.EXAMPLE} -- --help`",
        )


class PlatformsStatementTest(unittest.TestCase):
    """The README states where the repository actually works."""

    def test_readme_states_platform_support(self):
        text = (REPO / "README.md").read_text(encoding="utf-8")
        self.assertIn("## Platforms", text)
        section = markdown_section(text, "## Platforms").lower()
        self.assertIn("moonbit native target", section)
        self.assertIn("linux or macos", section)
        self.assertIn("bash", section)
        self.assertNotIn(
            "windows",
            section,
            "the repository does not claim Windows support",
        )


if __name__ == "__main__":
    unittest.main(verbosity=2)
