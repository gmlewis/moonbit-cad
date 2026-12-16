#!/usr/bin/env python3
"""Guard against dead helper-command references in committed documentation.

Several helper scripts were converted from Python to MoonBit packages, and the
Markdown that quoted them drifted. This test scans the invocations that appear
in Markdown that git tracks or would track (tracked plus untracked, non-ignored
files, so a run before you commit still checks your edits) plus the command
string literals that ``build.mbt`` writes into every generated build package,
and asserts that each referenced helper really exists:

* ``moon run scripts/<pkg>``  -> ``scripts/<pkg>/main.mbt`` or a ``moon.pkg``
* ``scripts/<name>.py``       -> the file exists
* ``./<name>.sh`` / ``scripts/<name>.sh`` -> the file exists (relative paths
  resolve against the Markdown file that quotes them)

Anything genuinely outside this repository must be listed in ``ALLOWED`` with a
reason; an allow-list entry that stops being needed fails the test too, so the
list cannot rot.

Run directly (``python3 scripts/doc_commands_test.py``) or from
``./test-all.sh``.
"""

from __future__ import annotations

import re
import subprocess
import tempfile
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent

# (documentation file, quoted command) pairs that name helpers this repository
# does not ship, with the reason. Keep this list tiny and justified.
ALLOWED = {
    ("compare-golden", "compare-golden.sh"):
        "generic cross-repository skill; its driver lives outside this checkout",
    ("compare-golden", "scripts/compare-golden.sh"):
        "generic cross-repository skill; its driver lives outside this checkout",
    ("compare-golden", "scripts/measure_step_occt.py"):
        "measures golden renders with the sibling step repository's toolchain",
    ("compare-golden", "scripts/measure_step_features.py"):
        "measures golden renders with the sibling step repository's toolchain",
    ("compare-golden", "scripts/golden_matrix.py"):
        "golden-matrix driver shipped with the sibling toolchain, not here",
    ("compare-golden", "scripts/compare_golden.py"):
        "golden-matrix driver shipped with the sibling toolchain, not here",
}

TOKEN_RE = re.compile(
    r"""
      (?P<moon>moon\s+run\s+(?P<pkg>scripts/[A-Za-z0-9][A-Za-z0-9_-]*))
    | (?P<py>(?P<pypath>[A-Za-z0-9_./-]*scripts/[A-Za-z0-9_./-]+\.py))
    | (?P<sh>(?P<shpath>(?:\.{0,2}/)?(?:[A-Za-z0-9_.-]+/)*[A-Za-z0-9_-]+\.sh))
    """,
    re.VERBOSE,
)


def git_paths(pattern: str, cwd: Path | None = None) -> list[str]:
    """Paths git reports for `pattern`: tracked plus untracked, non-ignored.

    Including untracked files means a run before you commit checks the
    documentation you just edited; `--exclude-standard` keeps build output and
    scratch trees out of the scan.
    """
    out = subprocess.run(
        [
            "git",
            "ls-files",
            "--cached",
            "--others",
            "--exclude-standard",
            pattern,
        ],
        cwd=str(cwd or REPO),
        capture_output=True,
        text=True,
        check=True,
    )
    seen: set[str] = set()
    paths: list[str] = []
    for line in out.stdout.splitlines():
        path = line.strip()
        if path and path not in seen:
            seen.add(path)
            paths.append(path)
    return paths


def markdown_files() -> list[str]:
    return git_paths("*.md")


def build_mbt_string_literals() -> list[tuple[str, int, str]]:
    """Every simple string literal in build.mbt, as (file, line, text)."""
    path = "build.mbt"
    literals: list[tuple[str, int, str]] = []
    text = (REPO / path).read_text(encoding="utf-8")
    literal_re = re.compile(r'"((?:[^"\\\n]|\\.)*)"')
    for number, line in enumerate(text.splitlines(), start=1):
        for match in literal_re.finditer(line):
            literals.append((path, number, match.group(1)))
    return literals


def quoted_commands(text: str) -> list[tuple[int, str, str]]:
    """(line number, kind, token) for every helper invocation in `text`."""
    found: list[tuple[int, str, str]] = []
    for number, line in enumerate(text.splitlines(), start=1):
        for match in TOKEN_RE.finditer(line):
            if match.group("moon"):
                found.append((number, "moon", match.group("pkg")))
            elif match.group("py"):
                found.append((number, "file", match.group("pypath")))
            elif match.group("sh"):
                found.append((number, "file", match.group("shpath")))
    return found


def resolves(doc: str, kind: str, token: str) -> bool:
    if kind == "moon":
        package = REPO / token
        return (package / "main.mbt").is_file() or (package / "moon.pkg").is_file()
    candidate = Path(token)
    if candidate.is_absolute():
        return candidate.exists()
    if token.startswith("./"):
        token = token[2:]
    # Repository-relative first (the docs quote commands run from the root),
    # then relative to the Markdown file that quotes them.
    if (REPO / token).exists():
        return True
    return (REPO / doc).parent.joinpath(candidate).resolve().exists()


def key(doc: str, token: str) -> tuple[str, str]:
    """Allow-list key: how the document and the quoted command are identified."""
    parts = Path(doc).parts
    skill = parts[2] if len(parts) > 3 and parts[0] == ".claude" else doc
    return (skill, token[2:] if token.startswith("./") else token)


def mismatches() -> tuple[list[str], set[tuple[str, str]]]:
    problems: list[str] = []
    used_allowlist: set[tuple[str, str]] = set()
    sources: list[tuple[str, int, str]] = []
    for doc in markdown_files():
        text = (REPO / doc).read_text(encoding="utf-8")
        for number, _, token in quoted_commands(text):
            sources.append((doc, number, token))
    for doc, number, literal in build_mbt_string_literals():
        for _, _, token in quoted_commands(literal):
            sources.append((doc, number, token))
    for doc, number, token in sources:
        if key(doc, token) in ALLOWED:
            used_allowlist.add(key(doc, token))
            continue
        kind = "moon" if token.startswith("scripts/") and not token.endswith(
            (".py", ".sh")
        ) else "file"
        if not resolves(doc, kind, token):
            problems.append(f"{doc}:{number}: '{token}' does not exist")
    unused = sorted(set(ALLOWED) - used_allowlist)
    for doc, token in unused:
        problems.append(
            f"{doc}: allow-list entry '{token}' is stale; it is no longer quoted"
        )
    return problems, used_allowlist


class DocCommandsTest(unittest.TestCase):
    def test_quoted_helper_commands_exist(self):
        problems, _ = mismatches()
        self.assertEqual(problems, [], "\n".join(problems))

    def test_no_python_helper_left_where_a_moonbit_package_exists(self):
        """The converted helpers must be quoted by their package name."""
        converted = [
            "validate_step",
            "check_explode",
            "render_views",
            "build_gh_pages",
            "export_printable_meshes",
            "render_solidcraft",
            "check_supplier_links",
        ]
        packages = {
            "validate_step": "validate-step",
            "check_explode": "check-explode",
            "render_views": "render-views",
            "build_gh_pages": "build-gh-pages",
            "export_printable_meshes": "export-printable-meshes",
            "render_solidcraft": "render-solidcraft",
            "check_supplier_links": "check-supplier-links",
        }
        for name in converted:
            self.assertTrue(
                (REPO / "scripts" / packages[name] / "main.mbt").is_file(),
                f"scripts/{packages[name]} is missing",
            )
            self.assertFalse(
                (REPO / "scripts" / (name + ".py")).exists(),
                f"scripts/{name}.py still exists",
            )

    def test_roadmap_inventory_matches_the_examples_directory(self):
        roadmap = (REPO / "ROADMAP.md").read_text(encoding="utf-8")
        section = roadmap.split("## Example inventory", 1)
        self.assertEqual(len(section), 2, "ROADMAP.md has no example inventory")
        body = section[1].split("\n## ", 1)[0]
        listed = set(re.findall(r"`(\d\d-[a-z0-9-]+)`", body))
        actual = {
            path.name
            for path in (REPO / "examples").iterdir()
            if path.is_dir() and path.name != "common"
        }
        self.assertEqual(sorted(listed), sorted(actual))


PY_TOKEN_RE = re.compile(r"[A-Za-z0-9_./-]*scripts/[A-Za-z0-9_./-]+\.py")


def moonbit_source_py_tokens() -> list[tuple[str, int, str]]:
    """Python helper tokens quoted in MoonBit source: help text and doc comments."""
    found: list[tuple[str, int, str]] = []
    for path in git_paths("*.mbt"):
        if path.startswith("scripts/build-gh-pages/"):
            # Its fixtures fabricate sibling-repository files on purpose.
            continue
        text = (REPO / path).read_text(encoding="utf-8")
        for number, line in enumerate(text.splitlines(), start=1):
            for match in PY_TOKEN_RE.finditer(line):
                token = match.group(0)
                # A concatenated path such as repo_dir + "/scripts/x.py" is
                # repository-relative, not an absolute filesystem path.
                if token.startswith("/"):
                    token = token[1:]
                found.append((path, number, token))
    return found


class MoonbitHelpTextTest(unittest.TestCase):
    def test_moonbit_help_text_quotes_no_deleted_script(self):
        """`--help` and `///` text drift the same way Markdown does."""
        problems = [
            f"{path}:{number}: '{token}' does not exist"
            for path, number, token in moonbit_source_py_tokens()
            if not resolves(path, "file", token)
        ]
        self.assertEqual(problems, [], "\n".join(problems))


class GitPathsTest(unittest.TestCase):
    def test_scan_covers_tracked_files_and_their_neighbors(self):
        markdown = markdown_files()
        self.assertIn("README.md", markdown)
        for path in markdown:
            self.assertFalse(
                path.startswith(("build/", "target/", "_site/", "_build/")),
                f"ignored tree entered the scan: {path}",
            )

    def test_untracked_non_ignored_file_is_scanned(self):
        """A doc edited but not yet committed must be checked too."""
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            subprocess.run(["git", "init", "-q"], cwd=tmp, check=True)
            (root / ".gitignore").write_text("ignored/\n", encoding="utf-8")
            (root / "ignored").mkdir()
            (root / "ignored" / "bad.md").write_text(
                "python3 scripts/gone.py\n", encoding="utf-8"
            )
            (root / "fresh.md").write_text(
                "python3 scripts/gone.py\n", encoding="utf-8"
            )
            paths = git_paths("*.md", cwd=root)
        self.assertIn("fresh.md", paths)
        self.assertNotIn("ignored/bad.md", paths)


if __name__ == "__main__":
    unittest.main(verbosity=2)
