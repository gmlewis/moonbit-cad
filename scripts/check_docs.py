#!/usr/bin/env python3
"""Lint committed Markdown for values that drift and agent-only instructions.

Checks (per ``EXPLODE-DX-PROPOSAL.md``, tool T4):

* **Preserve**: the top-level ``README.md`` must state the theoretical project
  status and keep the machine-maintained ``## Status`` / ``$ moon version
  --all`` compiler block. That block is never flagged or rewritten; it belongs
  to ``~/tools/bin/update-moonbit-version-readme.go``.
* **Reject**: grandiose precision claims, journaling phrases, numeric physical
  values outside code fences, and agent-directed text in user-facing READMEs.
* **Link**: every example README must point to the root ``## Project status``.

Usage:
    python3 scripts/check_docs.py
    python3 scripts/check_docs.py --root . --json
"""

from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

STATUS_HEADING = "## Project status"
VERSION_MARKER = "$ moon version --all"
STATUS_LINK = "project-status"

# Deliberately phrase-based, not bare words: "exact" is a legitimate technical
# term elsewhere in the repo, but these claims overpromise physical fidelity.
GRANDIOSE = (
    "exact reproduction",
    "exactly reproduces",
    "reproduce the source within",
    "measured geometry",
    "validated against hardware",
    "precision and exactness",
)
JOURNALING = (
    "NOTE that",
    "not been built yet",
    "purely theoretical at this point",
    "has been updated to support",  # allowed only inside the version block
    "still vendored",
    "currently in preview",
    "will support",
    "Vendored:",
)
AGENT_TEXT = (
    "--headless",
    "AGENT-CHEATSHEET",
    "agents must",
    "agent must",
    "raise the SolidCraft window",
    "osascript",
    "open -a SolidCraft",
)
# Numeric physical values outside code fences. Unit conventions such as
# "inertia in kg·m²" carry no leading number and are allowed.
NUMERIC_UNIT = re.compile(
    r"\b\d+(?:\.\d+)?\s*(?:mm3|mm³|mm|kg|N·m|KV|:1)\b", re.IGNORECASE
)


def strip_code_fences(text):
    """Return text with fenced code blocks blanked out, keeping line count."""
    out = []
    inside = False
    for line in text.splitlines():
        if line.lstrip().startswith("```"):
            inside = not inside
            out.append("")
            continue
        out.append("" if inside else line)
    return "\n".join(out)


def version_block_span(text):
    """Return the character span of the machine-owned Status section, if any."""
    idx = text.find(VERSION_MARKER)
    if idx < 0:
        return None
    start = text.rfind("## Status", 0, idx)
    if start < 0:
        start = idx
    # The opening ```bash is before the marker; the next ``` is the closing
    # fence of the version block. Stop there so later prose is still checked.
    fence = text.find("```", idx)
    if fence < 0:
        return start, len(text)
    line_end = text.find("\n", fence)
    end = len(text) if line_end < 0 else line_end
    return start, end


def check_readme(text, role):
    """Return a list of problems for one Markdown file.

    ``role`` is ``root`` for the top-level README, ``example`` for
    ``examples/*/README.md`` (which must link to the root status), or ``other``
    for docs/ and vendored skill READMEs.
    """
    problems = []
    prose = strip_code_fences(text)
    span = version_block_span(text)

    if role == "root":
        if STATUS_HEADING not in text:
            problems.append("missing '## Project status' theoretical-design statement")
        if VERSION_MARKER not in text:
            problems.append("missing '$ moon version --all' compiler-version block")
    elif role == "example" and STATUS_LINK not in text:
        problems.append("missing pointer to the root '## Project status'")

    # Blank the machine-owned Status block before phrase checks. Work by line
    # index: strip_code_fences() changes character offsets, so spans computed
    # on the raw text cannot be sliced against the stripped text.
    lines = prose.splitlines()
    if span is not None:
        start, end = span
        first_line = text[:start].count("\n")
        last_line = text[:end].count("\n")
        for i in range(first_line, min(last_line + 1, len(lines))):
            lines[i] = ""
    checkable = "\n".join(lines)

    lowered = checkable.lower()
    for phrase in GRANDIOSE:
        if phrase in lowered:
            problems.append(f"grandiose precision claim: {phrase!r}")
    for phrase in JOURNALING:
        if phrase.lower() in lowered:
            problems.append(f"journaling phrase: {phrase!r}")
    for phrase in AGENT_TEXT:
        if phrase.lower() in lowered:
            problems.append(f"agent-only instruction in user docs: {phrase!r}")
    for match in NUMERIC_UNIT.finditer(checkable):
        problems.append(f"numeric physical value outside a code fence: {match.group()!r}")

    return problems


def collect(root):
    """Return a list of (relative path, problems) pairs for the repository."""
    targets = [(root / "README.md", "root")]
    targets += [(p, "example") for p in sorted((root / "examples").glob("*/README.md"))]
    targets += [(p, "other") for p in sorted((root / "docs").glob("*.md"))]
    targets += [(p, "other") for p in sorted((root / ".github").glob("**/README.md"))]
    findings = []
    for path, role in targets:
        if not path.is_file():
            continue
        text = path.read_text(encoding="utf-8")
        problems = check_readme(text, role)
        if problems:
            findings.append((str(path.relative_to(root)), problems))
    return findings


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", default=".", help="Repository root (default: .)")
    parser.add_argument("--json", action="store_true", help="Emit machine-readable JSON")
    args = parser.parse_args(argv)

    findings = collect(Path(args.root))
    if args.json:
        print(
            json.dumps(
                {
                    "ok": not findings,
                    "findings": [
                        {"file": f, "problems": p} for f, p in findings
                    ],
                },
                indent=2,
            )
        )
    else:
        for path, problems in findings:
            print(f"=== {path} ===")
            for problem in problems:
                print(f"  ERROR: {problem}")
        if findings:
            count = sum(len(p) for _, p in findings)
            print(f"FAILED: {count} documentation problem(s)", file=sys.stderr)
        else:
            print("OK: committed Markdown is minimal and user-facing")
    return 1 if findings else 0


if __name__ == "__main__":
    sys.exit(main())
