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


def shell_files() -> list[str]:
    """Tracked shell scripts quote helpers the same way Markdown does."""
    return [path for path in git_paths("*.sh") if not (REPO / path).is_symlink()]


SHELL_VAR_PREFIX = re.compile(r"^[A-Z_][A-Z0-9_]*/")


def normalize_shell_token(token: str) -> str | None:
    """Strip the shell variable a script prefixes to a path.

    `"$ROOT/scripts/x.py"` scans as `ROOT/scripts/x.py`; the variable is not a
    directory, so drop it before resolving. Documentation-style placeholders
    such as `/path/to/repo/build.sh` are not references at all and are skipped.
    """
    if token.startswith("/path/to/"):
        return None
    while SHELL_VAR_PREFIX.match(token):
        token = SHELL_VAR_PREFIX.sub("", token, count=1)
    return token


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
    for script in shell_files():
        text = (REPO / script).read_text(encoding="utf-8")
        for number, _, token in quoted_commands(text):
            normalized = normalize_shell_token(token)
            if normalized is not None:
                sources.append((script, number, normalized))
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


LINK_RE = re.compile(r"!?\[[^\]]*\]\(\s*([^)\s]+)(?:\s+\"[^\"]*\")?\s*\)")

LINK_SCHEMES = ("http://", "https://", "mailto:", "tel:", "ftp://")


def markdown_links(text: str) -> list[tuple[int, str]]:
    """(line number, target) for every inline Markdown link and image."""
    found: list[tuple[int, str]] = []
    for number, line in enumerate(text.splitlines(), start=1):
        for match in LINK_RE.finditer(line):
            found.append((number, match.group(1)))
    return found


def link_resolves(doc: Path, target: str) -> bool:
    """True when a Markdown link target names a file or directory on disk.

    Anchors and absolute URLs are somebody else's problem. A relative target
    resolves against the Markdown file that quotes it, which is what a reader's
    renderer does; a leading slash resolves against the repository root.
    """
    if target.startswith(LINK_SCHEMES) or target.startswith("#"):
        return True
    path = target.split("#", 1)[0].split("?", 1)[0]
    if not path:
        return True
    if path.startswith("/"):
        return (REPO / path.lstrip("/")).exists()
    return (doc.parent / path).resolve().exists()


class MarkdownLinkTest(unittest.TestCase):
    def test_relative_markdown_links_resolve(self):
        """A dead link in a tutorial is the same defect class as a dead command."""
        problems: list[str] = []
        for doc in markdown_files():
            path = REPO / doc
            text = path.read_text(encoding="utf-8")
            for number, target in markdown_links(text):
                if not link_resolves(path, target):
                    problems.append(f"{doc}:{number}: '{target}' does not resolve")
        self.assertEqual(problems, [], "\n".join(problems))

    def test_link_resolution_uses_the_document_directory(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "README.md").write_text("x\n", encoding="utf-8")
            doc = root / "a" / "b.md"
            doc.parent.mkdir()
            doc.write_text(
                "[ok](../README.md) [dead](../missing.md) [web](https://x/y)\n",
                encoding="utf-8",
            )
            results = [
                link_resolves(doc, target) for _, target in markdown_links(doc.read_text())
            ]
        self.assertEqual(results, [True, False, True])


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


class ChangelogTest(unittest.TestCase):
    """`CHANGELOG.md` cannot silently fall behind the release tags.

    Release notes are the one repository document a machine can check cheaply:
    every `v0.2.*` tag from the oldest entry the file documents onward must have
    a release heading. Older tags predate the file and are ignored, so the test
    does not demand a backfilled history; a new tag with no entry fails.
    """

    CHANGELOG = "CHANGELOG.md"
    TAG_RE = re.compile(r"^## \[?(v[0-9]+\.[0-9]+\.[0-9]+)\]?", re.MULTILINE)
    VERSION_RE = r"v(?:0|[1-9][0-9]*)\.(?:0|[1-9][0-9]*)\.(?:0|[1-9][0-9]*)"

    def version_key(self, tag: str) -> tuple[int, int, int]:
        major, minor, patch = tag.lstrip("v").split(".")
        return (int(major), int(minor), int(patch))

    def changelog(self) -> str:
        path = REPO / self.CHANGELOG
        self.assertTrue(path.is_file(), f"{self.CHANGELOG} is missing")
        return path.read_text(encoding="utf-8")

    def test_changelog_has_an_unreleased_heading(self):
        """`publish-mbt-and-tag` renames this heading, and fails when it is absent."""
        self.assertEqual(
            self.changelog().count("## [Unreleased]"),
            1,
            "CHANGELOG.md must contain exactly one '## [Unreleased]' heading",
        )

    def headings(self) -> list[str]:
        return self.TAG_RE.findall(self.changelog())

    def tags(self) -> list[str]:
        try:
            out = subprocess.run(
                ["git", "tag", "--list", "v0.2.*"],
                cwd=str(REPO),
                capture_output=True,
                text=True,
                check=True,
            )
        except (OSError, subprocess.CalledProcessError) as err:
            self.skipTest(f"git is unavailable: {err}")
        tags = [t.strip() for t in out.stdout.split() if re.fullmatch(
            self.VERSION_RE, t.strip()
        )]
        return sorted(tags, key=self.version_key)

    def test_every_covered_tag_has_a_heading(self):
        tags = self.tags()
        if not tags:
            self.skipTest("this clone has no v0.2.* tags")
        headings = self.headings()
        self.assertTrue(
            headings,
            f"{self.CHANGELOG} documents no release: no '## [vX.Y.Z]' heading",
        )
        oldest = min(headings, key=self.version_key)
        covered = [tag for tag in tags if self.version_key(tag) >= self.version_key(oldest)]
        missing = [tag for tag in covered if tag not in headings]
        self.assertEqual(
            missing,
            [],
            f"{self.CHANGELOG} has no heading for {', '.join(missing)} "
            f"(it documents {oldest} onward)",
        )

    def test_unreleased_section_comes_first(self):
        text = self.changelog()
        self.assertTrue(text.startswith("# Changelog"), "missing the '# Changelog' title")
        self.assertIn("\n## [Unreleased]\n", text, "missing the '## [Unreleased]' section")
        self.assertLess(
            text.index("## [Unreleased]"),
            min(
                (text.index(f"## [{tag}]") for tag in self.headings()),
                default=len(text),
            ),
            "'## [Unreleased]' must come before the release sections",
        )


class ShellTokenTest(unittest.TestCase):
    def test_shell_variable_prefixes_are_stripped(self):
        self.assertEqual(normalize_shell_token("ROOT/scripts/x.py"), "scripts/x.py")
        self.assertEqual(
            normalize_shell_token("SCRIPT_DIR/scripts/y.sh"), "scripts/y.sh"
        )
        self.assertEqual(normalize_shell_token("scripts/z.py"), "scripts/z.py")
        self.assertIsNone(normalize_shell_token("/path/to/repo/build.sh"))


if __name__ == "__main__":
    unittest.main(verbosity=2)
