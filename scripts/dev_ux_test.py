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
import tempfile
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

    def _missing_dir_target(self, tmp, name):
        """A path whose parent directory does not exist."""
        return Path(tmp) / "missing" / name

    def test_file_output_into_a_missing_directory_is_one_error_line(self):
        """A bad `-o` path is a coded failure, not a bare `@fs.open()` OSError."""
        with tempfile.TemporaryDirectory() as tmp:
            target = self._missing_dir_target(tmp, "x.step")
            out = self._run("-o", str(target))
            self.assertEqual(out.returncode, 1, out.stderr[-2000:])
            self.assertNotIn("OSError", out.stderr)
            self.assertNotIn("PanicError", out.stderr)
            self.assertNotIn("Traceback", out.stderr)
            errors = [l for l in out.stderr.splitlines() if l.startswith("error: ")]
            self.assertEqual(len(errors), 1, out.stderr)
            self.assertIn(str(target), errors[0])

    def test_file_output_into_a_missing_directory_reports_bad_output_path(self):
        with tempfile.TemporaryDirectory() as tmp:
            target = self._missing_dir_target(tmp, "x.step")
            out = self._run("-o", str(target), "--json-errors")
            self.assertEqual(out.returncode, 1, out.stderr[-2000:])
            self.assertNotIn("OSError", out.stderr)
            lines, records = self._json_records(out.stderr)
            self.assertEqual(len(lines), 1, out.stderr)
            self.assertEqual(records[0]["schema"], ERROR_SCHEMA)
            self.assertEqual(records[0]["code"], "bad_output_path")
            self.assertIn(str(target), records[0]["message"])

    def test_bom_output_into_a_missing_directory_fails_the_same_way(self):
        with tempfile.TemporaryDirectory() as tmp:
            target = self._missing_dir_target(tmp, "bom.csv")
            out = self._run("--bom", str(target))
            self.assertEqual(out.returncode, 1, out.stderr[-2000:])
            self.assertNotIn("OSError", out.stderr)
            self.assertNotIn("PanicError", out.stderr)
            errors = [l for l in out.stderr.splitlines() if l.startswith("error: ")]
            self.assertEqual(len(errors), 1, out.stderr)
            self.assertIn(str(target), errors[0])
            as_json = self._run("--bom", str(target), "--json-errors")
            self.assertEqual(as_json.returncode, 1, as_json.stderr[-2000:])
            lines, records = self._json_records(as_json.stderr)
            self.assertEqual(len(lines), 1, as_json.stderr)
            self.assertEqual(records[0]["code"], "bad_output_path")

    def test_directory_output_that_is_a_regular_file_is_a_coded_failure(self):
        with tempfile.TemporaryDirectory() as tmp:
            blocker = Path(tmp) / "not-a-dir"
            blocker.write_text("x", encoding="utf-8")
            out = self._run("--package", str(blocker))
            self.assertEqual(out.returncode, 1, out.stderr[-2000:])
            self.assertNotIn("OSError", out.stderr)
            self.assertNotIn("PanicError", out.stderr)
            errors = [l for l in out.stderr.splitlines() if l.startswith("error: ")]
            self.assertEqual(len(errors), 1, out.stderr)
            self.assertIn(str(blocker), errors[0])

    def test_bpy_refuses_a_design_with_an_imported_step_solid(self):
        """The Blender exporter aborts on ImportedStep, so the CLI refuses first."""
        with tempfile.TemporaryDirectory() as tmp:
            target = Path(tmp) / "x.py"
            out = self._run("--bpy", str(target))
            self.assertEqual(out.returncode, 1, out.stderr[-2000:])
            self.assertNotIn("PanicError", out.stderr)
            self.assertNotIn("Traceback", out.stderr)
            errors = [l for l in out.stderr.splitlines() if l.startswith("error: ")]
            self.assertEqual(len(errors), 1, out.stderr)
            self.assertIn("imported STEP", errors[0])
            self.assertIn("export the STEP", errors[0])
            self.assertFalse(target.exists(), "no script may be written")

    def test_bpy_refusal_reports_bad_export_as_json(self):
        with tempfile.TemporaryDirectory() as tmp:
            target = Path(tmp) / "x.py"
            out = self._run("--bpy", str(target), "--json-errors")
            self.assertEqual(out.returncode, 1, out.stderr[-2000:])
            lines, records = self._json_records(out.stderr)
            self.assertEqual(len(lines), 1, out.stderr)
            self.assertEqual(records[0]["schema"], ERROR_SCHEMA)
            self.assertEqual(records[0]["code"], "bad_export")
            self.assertIn("imported STEP", records[0]["message"])

    def test_bpy_still_writes_a_design_without_imported_solids(self):
        """Example 02 without its vendor board keeps exporting a Blender script."""
        with tempfile.TemporaryDirectory() as tmp:
            target = Path(tmp) / "exposed.py"
            out = self._run("--motor", "exposed", "--bpy", str(target))
            self.assertEqual(out.returncode, 0, out.stderr[-2000:])
            self.assertTrue(target.is_file(), out.stderr[-2000:])
            self.assertGreater(target.stat().st_size, 0)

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


ABORT_CALL_RE = re.compile(r"(?<![\w.])abort\(")

# >>> abort allow-list (internal invariants only; staleness is checked)
# (file, stripped source line) -> why a panic is the right answer here.
ABORT_ALLOWLIST = {
    (
        "examples/14-krc-actuator/main.mbt",
        "abort(",
    ): "asserts that the ISO 4762 screw component has exactly one body; the component name and length are literals in this file",
    (
        "examples/14-krc-actuator/main.mbt",
        'Err(_) => abort("error: invalid cycloidal disk parameters")',
    ): "every cycloidal disk parameter is a literal in this file, so no flag can make the constructor reject them",
    (
        "examples/14-krc-actuator/main.mbt",
        'abort("error: unknown KRC screw group " + name)',
    ): "fastener-schedule typo guard; every screw_group() call passes a literal name from this file",
}
# <<< abort allow-list


class AbortSiteTest(unittest.TestCase):
    """No example CLI panics on a failure a user can reach (E2.4).

    `abort` prints a `PanicError` trace and exits 134, which a script cannot
    tell apart from a crash, so every user-facing failure goes through
    `@common.report_failure` instead. The allow-list above keeps the few
    internal assertions that are cheaper to state as a panic, and an entry that
    no longer matches a live `abort(` fails this test rather than lingering.
    """

    def _abort_sites(self):
        for path in sorted((REPO / "examples").rglob("*.mbt")):
            rel = path.relative_to(REPO).as_posix()
            text = path.read_text(encoding="utf-8")
            for number, line in enumerate(text.splitlines(), 1):
                if ABORT_CALL_RE.search(line):
                    yield rel, number, line.strip()

    def test_example_clis_do_not_abort_outside_the_allow_list(self):
        problems, used = [], set()
        for rel, number, code in self._abort_sites():
            key = (rel, code)
            if key in ABORT_ALLOWLIST:
                used.add(key)
                continue
            problems.append(
                f"{rel}:{number}: {code} is a panic; report it through "
                "@common.report_failure (see AGENTS.md, 'Error and exit-code "
                "contract') or add it to ABORT_ALLOWLIST with a reason"
            )
        for key in sorted(set(ABORT_ALLOWLIST) - used):
            problems.append(
                f"{key[0]}: allow-list entry {key[1]!r} is stale; no such "
                f"abort( is left, so drop it ({ABORT_ALLOWLIST[key]})"
            )
        self.assertEqual(problems, [], "\n".join(problems))


class ConvertedFailureTest(unittest.TestCase):
    """Flag validation that used to panic now reports the documented contract."""

    def _run(self, example, *args):
        return subprocess.run(
            ["moon", "run", example, "--", *args],
            capture_output=True,
            text=True,
            cwd=str(REPO),
        )

    @staticmethod
    def _error_lines(stderr):
        return [line for line in stderr.splitlines() if line.startswith("error: ")]

    def test_unknown_motor_is_one_usage_error_line(self):
        out = self._run(ERROR_EXAMPLE, "--motor", "stepper")
        self.assertEqual(out.returncode, 2, out.stderr[-2000:])
        self.assertNotIn("PanicError", out.stderr)
        errors = self._error_lines(out.stderr)
        self.assertEqual(len(errors), 1, out.stderr)
        self.assertIn("--motor", errors[0])

    def test_unknown_preset_reports_invalid_value_as_json(self):
        out = self._run(
            ERROR_EXAMPLE,
            "--motor",
            "exposed",
            "--preset",
            "no_such_motor",
            "--json-errors",
        )
        self.assertEqual(out.returncode, 2, out.stderr[-2000:])
        self.assertNotIn("PanicError", out.stderr)
        lines = [line for line in out.stderr.splitlines() if line.strip()]
        self.assertEqual(len(lines), 1, out.stderr)
        record = json.loads(lines[0])
        self.assertEqual(record["schema"], ERROR_SCHEMA)
        self.assertEqual(record["code"], "invalid_value")
        self.assertIn("no_such_motor", record["message"])

    def test_gearbox_stage_count_and_type_are_usage_errors(self):
        for args in (
            ("--numStages", "0"),
            ("--stageTypes", "bogus"),
        ):
            out = self._run("examples/01-motorized-wheel/cmd", *args)
            self.assertEqual(out.returncode, 2, (args, out.stderr[-2000:]))
            self.assertNotIn("PanicError", out.stderr)
            self.assertEqual(len(self._error_lines(out.stderr)), 1, out.stderr)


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


def cli_long_flags(example):
    """Every long option the real binary prints in `--help`, parsed not listed.

    Reading the flags from `moon run <example> -- --help` keeps this honest: a
    flag someone adds to `with_output_args` without a test shows up here.
    """
    out = subprocess.run(
        ["moon", "run", example, "--", "--help"],
        capture_output=True,
        text=True,
        cwd=str(REPO),
    )
    if out.returncode != 0:
        raise AssertionError(out.stderr[-3000:])
    return set(LONG_FLAG_RE.findall(out.stdout))


def declared_output_flags():
    """The flags `with_output_args` declares, read from where they live."""
    text = (REPO / "examples" / "common" / "output.mbt").read_text(
        encoding="utf-8"
    )
    start = text.index("pub fn with_output_args")
    end = text.index("\n}\n", start)
    return {"--" + name for name in re.findall(r'spec\.set\(\s*"([^"]+)"',
                                               text[start:end])}


# >>> shared-flag exemptions (not evidence of coverage: this block is removed
# from the corpus before searching, so a flag named only here stays uncovered)
# long option name without the leading "--" -> why no test names it.
SHARED_FLAG_EXEMPTIONS = {
    # Writers and checks that need real geometry, OCCT, or Blender: the
    # example build matrix (./build-part.sh, ./run-example.sh) runs them.
    "bundle": "./build-part.sh writes the ROS 2 bundle; its meshes need OCCT",
    "print-parts": "baking a part needs scripts/csg_eval.py and OCCT, so only ./build-part.sh runs it",
    "posed-parts": "scripts/design-check generates posed parts for its interference pass",
    "eval": "the OCCT boolean evaluation needs python3 + OCP; only the build matrix runs it",
    "blender": "alias of the bpy writer, whose imported-STEP refusal is covered through --bpy",
    "blend": "needs the Blender CLI, which the test environment does not provide",
    "process": "./build-part.sh passes it for the printable package builds",
    "bedSize": "used by the bed-fit check inside a package build, which this harness does not run",
    "threads": "the README pins the override; the threaded writer is covered by MoonBit gear tests",
    "validate-meshes": "needs --bundle plus an OCCT mesh check, which scripts/validate-step owns",
    "check-explode": "every generated package goes through it in ./build-part.sh",
    "no-check-explode": "the default it clears is pinned by test_package_builds_validate_explode_plans_by_default",
    # Design checks: scripts/design-check drives each of them on a component.
    "audit": "run by `moon run scripts/design-check`, the MoonBit front end for the check",
    "audit-filter": "run by `moon run scripts/design-check`, the MoonBit front end for the check",
    "holes": "run by `moon run scripts/design-check`, the MoonBit front end for the check",
    "min-wall": "run by `moon run scripts/design-check`, the MoonBit front end for the check",
    "fit": "run by `moon run scripts/design-check`, which shells out to scripts/check_interferences.py",
    "fit-near": "run by `moon run scripts/design-check`, the MoonBit front end for the check",
    "fit-radius": "run by `moon run scripts/design-check`, the MoonBit front end for the check",
}
# <<< shared-flag exemptions


IGNORED_BUILD_DIRS = {
    "_build",
    "_site",
    "target",
    "node_modules",
    ".git",
    # The dependency cache of a module built in place, e.g. templates/starter:
    # registry sources there are not this repository's tests.
    ".mooncakes",
}


def test_corpus_text(path):
    """A test file's text, minus its own shared-flag exemption block."""
    text = path.read_text(encoding="utf-8")
    begin = text.find("# >>> shared-flag exemptions")
    if begin < 0:
        return text
    end = text.find("# <<< shared-flag exemptions", begin)
    if end < begin:
        raise AssertionError(f"{path}: unterminated shared-flag exemption block")
    return text[:begin] + text[end + len("# <<< shared-flag exemptions"):]


def test_files():
    """Every file a test gate runs: the Python harnesses and MoonBit tests.

    A MoonBit `*_test.mbt` is a test just as much as a Python `*_test.py` is,
    and `./test-all.sh` runs both. Build caches are skipped so a stale copy of
    a source file cannot count as evidence that a flag is exercised.
    """
    files = []
    for pattern in ("*_test.py", "*_test.mbt", "*_wbtest.mbt"):
        for path in REPO.rglob(pattern):
            if IGNORED_BUILD_DIRS & set(path.relative_to(REPO).parts):
                continue
            files.append(path)
    return sorted(files)


class SharedFlagCoverageTest(unittest.TestCase):
    """Every shared flag is named by a test, or exempted with a reason.

    `SharedFlagInventoryTest` checks doc to CLI. This is the other direction,
    which is the one that rots quietly: a flag stays in `--help` and in the
    README while nothing exercises it. The shared flags come from
    `with_output_args` rather than a list here, and are cross-checked against
    what `--help` really prints.
    """

    EXAMPLE = "examples/02-planetary-actuator"

    def test_every_shared_flag_is_exercised_or_exempted(self):
        shared = declared_output_flags()
        self.assertGreaterEqual(len(shared), 30, sorted(shared))
        available = cli_long_flags(self.EXAMPLE)
        self.assertEqual(
            sorted(shared - available),
            [],
            "declared by with_output_args but missing from `moon run "
            f"{self.EXAMPLE} -- --help`",
        )
        corpus = "\n".join(test_corpus_text(path) for path in test_files())
        exercised, exempted, uncovered = [], [], []
        for flag in sorted(shared):
            if re.search(rf"(?<![\w-]){re.escape(flag)}(?![\w-])", corpus):
                exercised.append(flag)
            elif SHARED_FLAG_EXEMPTIONS.get(flag[2:]):
                exempted.append(flag)
            else:
                uncovered.append(flag)
        stale = sorted(
            set(SHARED_FLAG_EXEMPTIONS) - {flag[2:] for flag in exempted}
        )
        problems = []
        if uncovered:
            problems.append(
                "shared flags no test names; add a test that exercises the "
                "flag, or an entry in SHARED_FLAG_EXEMPTIONS with a one-line "
                "reason:\n" + "\n".join(f"  {flag}" for flag in uncovered)
            )
        if stale:
            problems.append(
                "stale SHARED_FLAG_EXEMPTIONS entries: a test now names the "
                "flag, or it is no longer shared, so drop the entry:\n"
                + "\n".join(
                    f"  --{name}: {SHARED_FLAG_EXEMPTIONS[name]}"
                    for name in stale
                )
            )
        self.assertEqual(
            problems,
            [],
            "\n".join(problems)
            + f"\n({len(exercised)} exercised, {len(exempted)} exempted of "
            f"{len(shared)} shared flags)",
        )


class SharedWriterFlagTest(unittest.TestCase):
    """Each writer flag writes the file it promises, from one build.

    This is the cheap end of the shared-flag inventory, and it keeps those
    flags named by a test instead of by an exemption. One invocation, because
    building example 02 again per flag would be wasteful.
    """

    DIR = Path("/tmp/cad-dev-ux-writers")

    def test_writer_flags_write_their_files(self):
        import shutil

        if self.DIR.exists():
            shutil.rmtree(self.DIR)
        self.DIR.mkdir(parents=True)
        targets = {
            "--assembly": "assembly.step",
            "--assembly-instanced": "assembly-instanced.step",
            "--bom": "bom.csv",
            "--control": "control.yaml",
            "--gltf": "assembly.gltf",
            "--pins": "pins.csv",
            "--plan": "plan.csv",
            "--report": "report.txt",
            "--urdf": "robot.urdf",
        }
        args = ["--analyze", "--collisions"]
        for flag, name in targets.items():
            args += [flag, str(self.DIR / name)]
        out = subprocess.run(
            ["moon", "run", ERROR_EXAMPLE, "--", *args],
            capture_output=True,
            text=True,
            cwd=str(REPO),
        )
        self.assertEqual(out.returncode, 0, out.stderr[-4000:])
        self.assertIn("Robot analysis:", out.stdout)
        missing = [
            name for name in targets.values() if not (self.DIR / name).is_file()
        ]
        self.assertEqual(
            missing, [], f"exit 0 but these flags wrote nothing: {missing}"
        )


class SharedFlagInventoryTest(unittest.TestCase):
    """The flags the docs promise must exist in the real example CLI."""

    EXAMPLE = "examples/02-planetary-actuator"

    def _cli_flags(self):
        flags = cli_long_flags(self.EXAMPLE)
        self.assertGreater(len(flags), 20, sorted(flags))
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
