#!/usr/bin/env python3
"""End-to-end check of the README quick start for a fresh external project.

The first thing a new user should be able to do is depend on ``gmlewis/cad``
from their own module and write a STEP file with nothing but the MoonBit
toolchain installed: no Open CASCADE, no Python OCP, no SolidCraft.

This test proves that path end to end:

* it reads the eight-line program out of ``README.md``'s Quick start section
  verbatim, so the documentation cannot drift from code that runs,
* it creates a throwaway module in a temporary directory
  (``name = "audit/onboarding"``, ``preferred_target = "native"``) with that
  program as ``src/main.mbt``,
* it runs ``moon add gmlewis/cad`` and then ``moon run src`` (redirected to
  a file, exactly as the README shows), and
* it asserts the program exits 0 and streams a STEP document that begins with
  ``ISO-10303-21``.

The registry is the only external input, so the module build skips with a
reason when ``MOONBIT_OFFLINE`` is set or the registry cannot be reached;
``./test-all.sh`` therefore stays offline-safe, while
``.github/workflows/step-validation.yml`` runs the test where the network is
available.

The same registry path is walked for ``templates/starter``, the standalone
project a new user copies instead of typing the Quick start program: the test
copies that directory to a temporary directory, builds it, and runs the binary
it produced with ``-o``, ``--inspect-json``, and ``--help``. A separate,
offline-safe test asserts that the template's ``gmlewis/cad@<version>`` pin
equals the latest release in ``CHANGELOG.md``, so a copied template always
builds against a published version and a release cannot leave it stale.

The documentation assertions run unconditionally, so a README that drops the
registry path fails even offline.

Run with ``python3 scripts/onboarding_test.py``.
"""

from __future__ import annotations

import json
import os
import re
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
QUICK_START_HEADING = "## Quick start"
STEP_FILE = "bracket.step"
STEP_START = "ISO-10303-21;"
INSPECT_SCHEMA = "gmlewis/cad/inspect@1"

# The standalone starter project: `cp -r templates/starter <dir>` and build,
# exactly as templates/starter/README.md tells the reader to.
TEMPLATE = REPO / "templates" / "starter"
TEMPLATE_PIN_RE = re.compile(r'"gmlewis/cad@([^"]+)"')
CHANGELOG_HEADING_RE = re.compile(r"^## \[v([^\]]+)\]", re.MULTILINE)

# The module name and manifest the onboarding module is created with.
MODULE_NAME = "audit/onboarding"
MOON_MOD = f"""name = "{MODULE_NAME}"

preferred_target = "native"
"""

# `gmlewis/cad` provides the component builders; the Quick start program needs
# nothing else, so this package declares exactly one import.
MOON_PKG = """import {
  "gmlewis/cad",
}

pkgtype(kind: "executable")
"""

# `moon add` and a first native build of the dependency tree are both slower
# than a unit test; the registry call gets a short leash, the build a long one.
ADD_TIMEOUT_S = 300
BUILD_TIMEOUT_S = 1800

# Substrings that mean "the registry is not reachable from here" rather than
# "this repository's onboarding path is broken".
OFFLINE_MARKERS = (
    "failed to download",
    "failed to fetch",
    "could not resolve",
    "connection refused",
    "connection reset",
    "connect timeout",
    "connection timed out",
    "network is unreachable",
    "no such host",
    "temporary failure in name resolution",
    "certificate",
    "tls handshake",
    "offline",
)

# The Quick start shows its program in a ```moonbit nocheck fence: it is a whole
# module with `fn main`, which the root package cannot compile as a library
# test. This file is what keeps that snippet honest by running it verbatim.
MOONBIT_FENCE_RE = re.compile(
    r"```(?:mbt|moonbit)(?: nocheck)?\n(.*?)```", re.DOTALL
)


def readme_text() -> str:
    return (REPO / "README.md").read_text(encoding="utf-8")


def markdown_section(text: str, heading: str) -> str:
    """Body of the level-two `heading` line, up to the next level-two heading."""
    lines = text.splitlines()
    if heading not in lines:
        return ""
    body = []
    for line in lines[lines.index(heading) + 1 :]:
        if line.startswith("## "):
            break
        body.append(line)
    return "\n".join(body)


def quick_start_section() -> str:
    return markdown_section(readme_text(), QUICK_START_HEADING)


def quick_start_program() -> str:
    """The MoonBit program the Quick start tells the reader to write."""
    fences = MOONBIT_FENCE_RE.findall(quick_start_section())
    programs = [block for block in fences if "fn main" in block]
    if not programs:
        raise AssertionError("Quick start has no ```moonbit program fence")
    return programs[0]


def run(cmd: list[str], cwd: Path, timeout: int) -> subprocess.CompletedProcess:
    return subprocess.run(
        cmd,
        cwd=str(cwd),
        capture_output=True,
        text=True,
        timeout=timeout,
        env={**os.environ, "NO_COLOR": "1"},
    )


def combined(out: subprocess.CompletedProcess) -> str:
    return (out.stdout or "") + (out.stderr or "")


def looks_offline(out: subprocess.CompletedProcess) -> bool:
    text = combined(out).lower()
    return any(marker in text for marker in OFFLINE_MARKERS)


class QuickStartDocsTest(unittest.TestCase):
    """The README must document the registry path this test exercises."""

    def test_quick_start_documents_the_registry_path(self):
        body = quick_start_section()
        self.assertTrue(
            body,
            f"README.md has no '{QUICK_START_HEADING}' section",
        )
        self.assertIn(
            "moon add gmlewis/cad",
            body,
            "Quick start must show `moon add gmlewis/cad`",
        )
        self.assertIn(
            "moon run src",
            body,
            "Quick start must show `moon run src`",
        )

    def test_quick_start_program_builds_and_exports_one_body(self):
        program = quick_start_program()
        self.assertIn("Component::new", program)
        self.assertIn("BodyPart::box_mm", program)
        self.assertIn("to_step_file()", program)
        self.assertLessEqual(
            len([line for line in program.splitlines() if line.strip()]),
            12,
            "the Quick start program should stay a short snippet",
        )


class OnboardingModuleTest(unittest.TestCase):
    """`moon add gmlewis/cad` plus the Quick start program produce a STEP file."""

    tmpdir: Path
    add_output: subprocess.CompletedProcess

    @classmethod
    def setUpClass(cls):
        if os.environ.get("MOONBIT_OFFLINE"):
            raise unittest.SkipTest(
                "MOONBIT_OFFLINE is set; the onboarding module needs the "
                "gmlewis/cad registry entry"
            )
        if shutil.which("moon") is None:
            raise unittest.SkipTest("moon is not on PATH")

        cls.tmpdir = Path(tempfile.mkdtemp(prefix="cad-onboarding-"))
        (cls.tmpdir / "moon.mod").write_text(MOON_MOD, encoding="utf-8")
        src = cls.tmpdir / "src"
        src.mkdir()
        (src / "moon.pkg").write_text(MOON_PKG, encoding="utf-8")
        (src / "main.mbt").write_text(quick_start_program(), encoding="utf-8")

        try:
            cls.add_output = run(
                ["moon", "add", "gmlewis/cad"], cls.tmpdir, ADD_TIMEOUT_S
            )
        except subprocess.TimeoutExpired:
            raise unittest.SkipTest(
                f"`moon add gmlewis/cad` did not finish within {ADD_TIMEOUT_S}s; "
                "treating the registry as unreachable"
            )
        if cls.add_output.returncode != 0 and looks_offline(cls.add_output):
            raise unittest.SkipTest(
                "gmlewis/cad registry entry is unreachable: "
                + combined(cls.add_output).strip().splitlines()[-1][:300]
            )

    @classmethod
    def tearDownClass(cls):
        shutil.rmtree(getattr(cls, "tmpdir", None) or "/nonexistent", True)

    def test_moon_add_succeeds(self):
        self.assertEqual(
            self.add_output.returncode,
            0,
            "`moon add gmlewis/cad` failed:\n" + combined(self.add_output)[-3000:],
        )
        manifest = (self.tmpdir / "moon.mod").read_text(encoding="utf-8")
        self.assertIn("gmlewis/cad", manifest)

    def test_quick_start_program_writes_a_step_file(self):
        out = run(["moon", "run", "src"], self.tmpdir, BUILD_TIMEOUT_S)
        self.assertEqual(
            out.returncode,
            0,
            "`moon run src` failed for the Quick start program:\n"
            + combined(out)[-4000:],
        )
        self.assertTrue(
            out.stdout.startswith("ISO-10303-21"),
            "the program must stream a STEP document, got: "
            + repr(out.stdout[:80]),
        )
        # Step 4 of the README is `moon run src > bracket.step`, so the
        # redirect is the only thing between stdout and the file on disk.
        step_path = self.tmpdir / STEP_FILE
        step_path.write_text(out.stdout, encoding="utf-8")
        text = step_path.read_text(encoding="utf-8", errors="replace")
        self.assertTrue(
            text.startswith("ISO-10303-21"),
            "STEP output must begin with ISO-10303-21, got: " + text[:80],
        )
        # The program reports the export size on stderr, so the run proves it
        # exported the document it streamed.
        match = re.search(r"(\d+) bytes", out.stderr)
        self.assertIsNotNone(match, combined(out)[-2000:])
        size = int(match.group(1))
        self.assertLessEqual(
            abs(size - len(text)),
            1,
            f"reported {size} bytes for a {len(text)}-byte document",
        )
        self.assertGreater(size, 1000)


def latest_released_version() -> str:
    """The newest release version with a `## [v<version>]` heading."""
    text = (REPO / "CHANGELOG.md").read_text(encoding="utf-8")
    match = CHANGELOG_HEADING_RE.search(text)
    if match is None:
        raise AssertionError("CHANGELOG.md has no '## [v<version>]' release heading")
    return match.group(1)


def template_pin_version() -> str:
    """The `gmlewis/cad@<version>` pin in templates/starter/moon.mod."""
    text = (TEMPLATE / "moon.mod").read_text(encoding="utf-8")
    match = TEMPLATE_PIN_RE.search(text)
    if match is None:
        raise AssertionError(
            "templates/starter/moon.mod must pin gmlewis/cad@<version>"
        )
    return match.group(1)


def copy_template(destination: Path) -> None:
    """Copy the template out of the repository, minus any build output."""
    shutil.copytree(
        TEMPLATE,
        destination,
        ignore=shutil.ignore_patterns(
            "_build", ".mooncakes", "pkg.generated.mbti", "*.step"
        ),
    )


def built_binary(build_dir: Path) -> Path:
    """The native executable `moon build` produced for the template."""
    for pattern in ("src.exe", "*.exe", "src"):
        found = sorted(
            path
            for path in build_dir.rglob(pattern)
            if path.is_file()
            and not any(part.endswith(".dSYM") for part in path.parts)
        )
        if found:
            return found[0]
    raise AssertionError(f"`moon build` left no executable under {build_dir}")


class StarterTemplateSourceTest(unittest.TestCase):
    """The template's own text: its pin, its imports, and its README."""

    def test_pin_tracks_the_latest_release(self):
        released = latest_released_version()
        self.assertEqual(
            template_pin_version(),
            released,
            "templates/starter/moon.mod must pin "
            f'"gmlewis/cad@{released}", the latest release in CHANGELOG.md: a '
            "copied template builds from the registry, so it cannot pin an "
            "unpublished version",
        )

    def test_template_does_not_import_the_example_harness(self):
        """The template is standalone: nothing in it imports examples/common."""
        offenders = []
        for path in sorted(TEMPLATE.rglob("*")):
            relative = path.relative_to(TEMPLATE)
            if any(part in {"_build", ".mooncakes"} for part in relative.parts):
                continue
            if path.is_file() and path.suffix in {".mbt", ".pkg", ".mod"}:
                if "examples/common" in path.read_text(encoding="utf-8"):
                    offenders.append(str(path.relative_to(REPO)))
        self.assertEqual(
            offenders,
            [],
            "the starter template imports this repository's example harness",
        )

    def test_readme_documents_copy_update_and_export(self):
        body = (TEMPLATE / "README.md").read_text(encoding="utf-8")
        for token in (
            "cp -r templates/starter",
            "moon update",
            "moon run . -- -o",
            "moon run . > bracket.step",
            "theoretical design",
        ):
            self.assertIn(
                token, body, f"templates/starter/README.md must show {token!r}"
            )


class StarterTemplateBuildTest(unittest.TestCase):
    """Copying the template out and building it produces a working CLI."""

    tmpdir: Path
    project: Path
    update_output: subprocess.CompletedProcess
    build_output: subprocess.CompletedProcess

    @classmethod
    def setUpClass(cls):
        if os.environ.get("MOONBIT_OFFLINE"):
            raise unittest.SkipTest(
                "MOONBIT_OFFLINE is set; building the starter template needs "
                "the gmlewis/cad registry entry"
            )
        if shutil.which("moon") is None:
            raise unittest.SkipTest("moon is not on PATH")

        cls.tmpdir = Path(tempfile.mkdtemp(prefix="cad-starter-"))
        cls.project = cls.tmpdir / "cad-starter"
        copy_template(cls.project)
        try:
            cls.update_output = run(["moon", "update"], cls.project, BUILD_TIMEOUT_S)
        except subprocess.TimeoutExpired:
            raise unittest.SkipTest(
                f"`moon update` did not finish within {BUILD_TIMEOUT_S}s; "
                "treating the registry as unreachable"
            )
        if cls.update_output.returncode != 0 and looks_offline(cls.update_output):
            raise unittest.SkipTest(
                "gmlewis/cad registry entry is unreachable: "
                + combined(cls.update_output).strip().splitlines()[-1][:300]
            )
        try:
            cls.build_output = run(["moon", "build"], cls.project, BUILD_TIMEOUT_S)
        except subprocess.TimeoutExpired:
            raise unittest.SkipTest(
                f"`moon build` did not finish within {BUILD_TIMEOUT_S}s; "
                "treating the registry as unreachable"
            )
        if cls.build_output.returncode != 0 and looks_offline(cls.build_output):
            raise unittest.SkipTest(
                "gmlewis/cad registry entry is unreachable: "
                + combined(cls.build_output).strip().splitlines()[-1][:300]
            )

    @classmethod
    def tearDownClass(cls):
        shutil.rmtree(getattr(cls, "tmpdir", None) or "/nonexistent", True)

    def binary(self) -> Path:
        self.assertEqual(
            self.build_output.returncode,
            0,
            "`moon build` failed in the copied template:\n"
            + combined(self.build_output)[-4000:],
        )
        return built_binary(self.project / "_build")

    def run_binary(self, *arguments: str) -> subprocess.CompletedProcess:
        return run([str(self.binary()), *arguments], self.project, BUILD_TIMEOUT_S)

    def test_moon_build_succeeds(self):
        self.binary()  # asserts the exit code, with the build log attached

    def test_binary_streams_a_step_document_to_stdout(self):
        out = self.run_binary()
        self.assertEqual(out.returncode, 0, combined(out)[-4000:])
        self.assertTrue(
            out.stdout.startswith(STEP_START),
            "the template must stream a STEP document, got: "
            + repr(out.stdout[:80]),
        )
        self.assertIn("END-ISO-10303-21;", out.stdout)

    def test_binary_writes_a_step_file_with_out(self):
        step_path = self.tmpdir / "starter.step"
        out = self.run_binary("-o", str(step_path))
        self.assertEqual(out.returncode, 0, combined(out)[-4000:])
        text = step_path.read_text(encoding="utf-8", errors="replace")
        self.assertTrue(
            text.startswith(STEP_START),
            "STEP output must begin with ISO-10303-21;, got: " + text[:80],
        )
        self.assertIn("END-ISO-10303-21;", text)
        self.assertGreater(len(text), 1000)
        match = re.search(r"(\d+) bytes", out.stderr)
        self.assertIsNotNone(match, combined(out)[-2000:])
        self.assertEqual(int(match.group(1)), len(text))

    def test_inspect_json_reports_the_schema_and_the_name(self):
        out = self.run_binary("--name", "starter-test", "--inspect-json")
        self.assertEqual(out.returncode, 0, combined(out)[-4000:])
        self.assertTrue(out.stdout.startswith("{"), out.stdout[:200])
        document = json.loads(out.stdout)
        self.assertEqual(document["schema"], INSPECT_SCHEMA)
        self.assertEqual(document["name"], "starter-test")
        self.assertEqual(
            [link["name"] for link in document["links"]],
            ["starter-test", "spacer"],
        )
        self.assertEqual(
            [(joint["name"], joint["type"]) for joint in document["joints"]],
            [("spacer_seat", "fixed")],
        )

    def test_help_lists_every_option(self):
        out = self.run_binary("--help")
        self.assertEqual(out.returncode, 0, combined(out)[-4000:])
        for option in ("--name", "-o", "--inspect-json", "--help"):
            self.assertIn(option, out.stdout)

    def test_unknown_option_is_a_usage_error(self):
        out = self.run_binary("--not-an-option")
        self.assertEqual(out.returncode, 2, combined(out)[-2000:])
        self.assertIn("--not-an-option", out.stderr)


if __name__ == "__main__":
    unittest.main(verbosity=2)
