#!/usr/bin/env python3
"""Validate a generated ``explode-plan.json`` against the physical layout rules.

The plan is emitted by ``@cad.ExplodeStack::plan_json`` in millimeters. This
checker verifies classification, layer ordering, collision-free separation and
host assertions without touching the STEP files, so it is fast enough for CI.

Usage:
    python3 scripts/check_explode.py build/14
    python3 scripts/check_explode.py build/14 --json
    python3 scripts/check_explode.py --all
    python3 scripts/check_explode.py --example 14
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

SCHEMA = "gmlewis/cad/explode-plan@1"
TOLERANCE_MM = 1.0e-6
PLAN_NAME = "explode-plan.json"


def check_plan(plan, plan_path):
    """Return a list of human-readable problems found in ``plan``."""
    problems = []

    schema = plan.get("schema")
    if schema != SCHEMA:
        problems.append(f"unexpected schema {schema!r}; expected {SCHEMA!r}")
    if not isinstance(plan.get("layers"), list):
        problems.append("missing 'layers' array")
        return problems

    unmatched = plan.get("unmatched", [])
    if unmatched:
        problems.append("unclassified nodes: " + ", ".join(map(str, unmatched)))
    for entry in plan.get("empty_layers", []):
        label = entry.get("label", entry.get("index", "?"))
        problems.append(f"empty layer: {label}")
    for entry in plan.get("host_violations", []):
        problems.append(
            f"host violation in {entry.get('label', '?')}: "
            f"{entry.get('message', 'host assertion failed')}"
        )
    for pair in plan.get("overlapped_layers", []):
        problems.append(f"overlapping layers {pair[0]}/{pair[1]}")
    for pair in plan.get("out_of_order", []):
        problems.append(f"out-of-order layers {pair[0]}/{pair[1]}")
    for label in plan.get("slide_undeclared", []):
        problems.append(f"slide without a group label: {label}")

    layers = [l for l in plan["layers"] if l.get("matched_names")]

    # One validation path for every plan. `layout` is semantic: a coaxial
    # stack must clear its declared inter-layer gap, while a freeform layout
    # (radial tiers, mate-axis explosions) may legitimately overlap in Z and
    # is checked only for classification, inverted spans and ordering. Plans
    # predating `layout` fall back to the strict coaxial rules.
    layout = plan.get("layout", "coaxial")
    if layout not in ("coaxial", "freeform"):
        problems.append(f"unexpected layout {layout!r}")
        layout = "freeform"
    coaxial = layout == "coaxial"

    previous = None
    for current in layers:
        lo = float(current["final_span_mm"][0])
        hi = float(current["final_span_mm"][1])
        if hi + TOLERANCE_MM < lo:
            problems.append(f"inverted final span in {current.get('label', '?')}")
        if previous is not None:
            prev_hi = float(previous["final_span_mm"][1])
            declared = float(current.get("declared_gap_mm", plan.get("gap_mm", 0.0)))
            gap = lo - prev_hi
            if coaxial and gap < -TOLERANCE_MM:
                problems.append(
                    f"overlap: {previous.get('label', '?')} ends at {prev_hi:.2f} "
                    f"but {current.get('label', '?')} starts at {lo:.2f} mm"
                )
            elif lo + TOLERANCE_MM < float(previous["final_span_mm"][0]):
                problems.append(
                    f"out of order: {current.get('label', '?')} starts below "
                    f"{previous.get('label', '?')}"
                )
            elif coaxial and gap + TOLERANCE_MM < declared:
                problems.append(
                    f"gap too small: {gap:.2f} mm between "
                    f"{previous.get('label', '?')} and {current.get('label', '?')} "
                    f"(declared {declared:.2f} mm)"
                )
        previous = current

    return problems


def check_path(pkg, allow_missing=False):
    """Check one package directory.

    Returns ``(ok, problems, layer_count, skipped)``. In ``--all`` mode an
    example that declares no explode plan is skipped rather than failed; an
    explicit package argument still requires the file.
    """
    plan_path = pkg / PLAN_NAME
    if not plan_path.is_file():
        if allow_missing:
            return True, [], 0, True
        return False, [f"missing {plan_path}"], 0, False
    try:
        plan = json.loads(plan_path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        return False, [f"cannot read {plan_path}: {exc}"], 0, False
    problems = check_plan(plan, plan_path)
    return not problems, problems, len(plan.get("layers", [])), False


def resolve_targets(args):
    if args.all:
        root = Path(args.build_root)
        return sorted(p for p in root.glob("*") if p.is_dir())
    if args.example:
        return [Path(args.build_root) / args.example]
    if args.package_dir:
        return [Path(args.package_dir)]
    return [Path("build/14")]


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("package_dir", nargs="?", help="Package directory holding explode-plan.json")
    parser.add_argument("--all", action="store_true", help="Check every example under --build-root")
    parser.add_argument("--example", help="Check build/<example>")
    parser.add_argument("--build-root", default="build", help="Root for --all/--example (default: build)")
    parser.add_argument("--json", action="store_true", help="Emit a machine-readable JSON summary")
    args = parser.parse_args(argv)

    targets = resolve_targets(args)
    results = []
    failures = 0
    for pkg in targets:
        ok, problems, count, skipped = check_path(pkg, allow_missing=args.all)
        if not ok:
            failures += len(problems)
        layout = "coaxial"
        plan_path = pkg / PLAN_NAME
        if plan_path.is_file():
            try:
                layout = json.loads(
                    plan_path.read_text(encoding="utf-8")
                ).get("layout", "coaxial")
            except (OSError, json.JSONDecodeError):
                pass
        results.append(
            {
                "package": str(pkg),
                "ok": ok,
                "layers": count,
                "problems": problems,
                "skipped": skipped,
                "layout": layout,
            }
        )

    if args.json:
        print(json.dumps({"ok": failures == 0, "results": results}, indent=2))
    else:
        for result in results:
            print(f"=== {result['package']} ===")
            if result["skipped"]:
                print("  SKIP: no explode-plan.json declared")
                continue
            print(f"  layers: {result['layers']}")
            for problem in result["problems"]:
                print(f"  ERROR: {problem}")
            if result["ok"]:
                rule = (
                    "collision-free separation verified"
                    if result.get("layout") == "coaxial"
                    else "freeform gap checks relaxed"
                )
                print(
                    f"  OK: {result.get('layout', 'coaxial')} plan is classified, "
                    f"ordered and {rule}"
                )
        if failures:
            print(f"FAILED: {failures} explode-plan problem(s)", file=sys.stderr)
        else:
            print("OK: all explode plans passed")

    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
