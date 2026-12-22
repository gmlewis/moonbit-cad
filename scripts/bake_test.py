#!/usr/bin/env python3
"""End-to-end check of the headless ``--bake`` boolean evaluator.

E6.1: a boolean part bakes to a flat, trimmed B-Rep STEP with **no SolidCraft
present** and no DRAW executable on PATH — only Python OCP — and the OCCT
validator accepts the result.

The test builds one example binary, runs it with a restricted environment
(``HOME`` in a temporary directory, ``PATH`` containing only a ``python3``
symlink whose interpreter has ``cadquery-ocp``), and validates the baked STEP
with ``scripts/validate-step --no-mesh``. It also checks that ``--bake``
reports a bad output path through the JSON error contract.

Skips only when the environment lacks a prerequisite (``moon``, OCCT for the
validator, or Python OCP); it fails when baking or validation breaks.
"""

from __future__ import annotations

import json
import os
import shlex
import shutil
import site
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
EXAMPLE = "examples/02-planetary-actuator"
EXE_NAME = "02-planetary-actuator.exe"
BUILD_TIMEOUT_S = 1200
RUN_TIMEOUT_S = 900

# A small exposed actuator: it contains real boolean bodies and bakes quickly.
BAKE_ARGS = [
    "--detail",
    "simplified",
    "--motor",
    "exposed",
    "--preset",
    "5010_360kv",
    "--module",
    "1.0",
    "--planetTeeth",
    "12",
    "--numPlanets",
    "3",
    "--gearType",
    "spur",
    "--gearLength",
    "6",
]


def combined(process: subprocess.CompletedProcess) -> str:
    return (process.stdout or "") + (process.stderr or "")


def find_example_binary() -> Path:
    """The freshly built native example executable, preferring gmlewis/cad."""
    build_root = REPO / "_build" / "native" / "debug" / "build"
    preferred = (
        build_root / "gmlewis" / "cad" / EXAMPLE / EXE_NAME
    )
    if preferred.is_file():
        return preferred
    matches = sorted(
        (
            path
            for path in build_root.rglob(EXE_NAME)
            if ".dSYM" not in path.parts and path.is_file()
        ),
        key=lambda path: path.stat().st_mtime,
        reverse=True,
    )
    if not matches:
        raise AssertionError(f"moon build {EXAMPLE} produced no {EXE_NAME}")
    return matches[0]


def python_has_ocp() -> bool:
    try:
        result = subprocess.run(
            [sys.executable, "-c", "import OCP"],
            capture_output=True,
            text=True,
            timeout=60,
        )
    except (OSError, subprocess.TimeoutExpired):
        return False
    return result.returncode == 0


class BakeTest(unittest.TestCase):
    """`--bake` produces a validated flat trimmed B-Rep with Python OCP only."""

    exe: Path

    @classmethod
    def setUpClass(cls):
        if shutil.which("moon") is None:
            raise unittest.SkipTest("moon is not on PATH")
        if shutil.which("occt-draw") is None and shutil.which("DRAWEXE") is None:
            raise unittest.SkipTest(
                "OCCT (occt-draw or DRAWEXE) is not on PATH; the validator needs it"
            )
        if not python_has_ocp():
            raise unittest.SkipTest(
                f"{sys.executable} cannot import OCP (cadquery-ocp is required)"
            )
        build = subprocess.run(
            ["moon", "build", EXAMPLE, "--target", "native"],
            cwd=str(REPO),
            capture_output=True,
            text=True,
            timeout=BUILD_TIMEOUT_S,
        )
        if build.returncode != 0:
            raise AssertionError(
                f"moon build {EXAMPLE} failed:\n{combined(build)[-4000:]}"
            )
        cls.exe = find_example_binary()

    def restricted_env(self, root: Path) -> dict[str, str]:
        home = root / "home"
        home.mkdir()
        bin_dir = root / "bin"
        bin_dir.mkdir()
        wrapper = bin_dir / "python3"
        wrapper.write_text(
            f"#!/bin/sh\nexec {shlex.quote(sys.executable)} \"$@\"\n",
            encoding="utf-8",
        )
        wrapper.chmod(0o755)
        env = dict(os.environ)
        env["HOME"] = str(home)
        env["PATH"] = str(bin_dir)
        env.pop("CSG_EVAL_BACKEND", None)
        # Keep pip --user / virtualenv OCP importable even with the temporary
        # HOME (the child Python still runs the same interpreter).
        user_base = site.getuserbase()
        if user_base:
            env["PYTHONUSERBASE"] = user_base
        user_site = site.getusersitepackages()
        existing_pythonpath = os.environ.get("PYTHONPATH", "")
        pythonpath = [p for p in (user_site, existing_pythonpath) if p]
        if pythonpath:
            env["PYTHONPATH"] = os.pathsep.join(pythonpath)
        # Prove SolidCraft and DRAW are really absent for the bake process.
        self.assertIsNone(shutil.which("solidcraft-cli", path=env["PATH"]))
        self.assertIsNone(shutil.which("DRAWEXE", path=env["PATH"]))
        self.assertIsNone(shutil.which("occt-draw", path=env["PATH"]))
        return env

    def test_bake_writes_flat_trimmed_brep_without_solidcraft(self):
        with tempfile.TemporaryDirectory(prefix="cad-bake-test-", dir="/tmp") as tmp:
            root = Path(tmp)
            env = self.restricted_env(root)
            baked = root / "baked.step"
            out = subprocess.run(
                [str(self.exe), "--bake", str(baked), *BAKE_ARGS, "--json-errors"],
                cwd=str(REPO),
                env=env,
                capture_output=True,
                text=True,
                timeout=RUN_TIMEOUT_S,
            )
            self.assertEqual(out.returncode, 0, combined(out)[-4000:])
            self.assertTrue(baked.is_file(), "`--bake` wrote no STEP file")
            text = baked.read_text(encoding="utf-8", errors="replace")
            self.assertIn("MANIFOLD_SOLID_BREP", text)
            self.assertIn("ADVANCED_BREP_SHAPE_REPRESENTATION", text)
            self.assertNotIn("CSG_SOLID", text)
            self.assertNotIn("BOOLEAN_RESULT", text)

            validated = subprocess.run(
                [
                    "moon",
                    "run",
                    "--quiet",
                    "scripts/validate-step",
                    "--",
                    "--no-mesh",
                    str(baked),
                ],
                cwd=str(REPO),
                capture_output=True,
                text=True,
                timeout=RUN_TIMEOUT_S,
            )
            self.assertEqual(
                validated.returncode,
                0,
                "the baked STEP did not pass the OCCT validator:\n"
                + combined(validated)[-4000:],
            )
            self.assertIn("OK", validated.stdout)
            self.assertIn("[PASS] topology", validated.stdout)

    def test_bake_missing_parent_is_a_coded_failure(self):
        with tempfile.TemporaryDirectory(prefix="cad-bake-path-", dir="/tmp") as tmp:
            root = Path(tmp)
            target = root / "missing" / "baked.step"
            out = subprocess.run(
                [str(self.exe), "--bake", str(target), *BAKE_ARGS, "--json-errors"],
                cwd=str(REPO),
                capture_output=True,
                text=True,
                timeout=RUN_TIMEOUT_S,
            )
            self.assertEqual(out.returncode, 1, combined(out)[-2000:])
            lines = [line for line in out.stderr.splitlines() if line.startswith("{")]
            self.assertEqual(len(lines), 1, out.stderr[-2000:])
            record = json.loads(lines[0])
            self.assertEqual(record["schema"], "gmlewis/cad/error@1")
            self.assertEqual(record["code"], "bad_output_path")
            self.assertIn("--bake", record["message"])

    def test_bake_without_python_is_a_coded_failure(self):
        with tempfile.TemporaryDirectory(prefix="cad-bake-nopy-", dir="/tmp") as tmp:
            root = Path(tmp)
            env = dict(os.environ)
            env["HOME"] = str(root)
            env["PATH"] = str(root)
            target = root / "baked.step"
            out = subprocess.run(
                [str(self.exe), "--bake", str(target), *BAKE_ARGS, "--json-errors"],
                cwd=str(REPO),
                env=env,
                capture_output=True,
                text=True,
                timeout=RUN_TIMEOUT_S,
            )
            self.assertEqual(out.returncode, 1, combined(out)[-2000:])
            lines = [line for line in out.stderr.splitlines() if line.startswith("{")]
            self.assertEqual(len(lines), 1, out.stderr[-2000:])
            record = json.loads(lines[0])
            self.assertEqual(record["code"], "bake_failed")
            self.assertNotIn("PanicError", out.stderr)
            self.assertFalse(target.exists())


if __name__ == "__main__":
    unittest.main(verbosity=2)
