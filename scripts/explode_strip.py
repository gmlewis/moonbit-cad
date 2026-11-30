#!/usr/bin/env python3
"""Print an ASCII layer strip from a generated ``explode-plan.json``.

The strip is a compact, colour-free view of the exploded stack for CI logs and
quick terminal review. Rows are sorted by final Z so the physical stack reads
bottom-to-top regardless of declaration order.

Usage:
    python3 scripts/explode_strip.py build/14
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

PLAN_NAME = "explode-plan.json"
HEADER = f"{'idx':>4}  {'label':<28} {'parts':>5}  {'assembled Z':>18}  {'final Z':>18}  {'gap':>6}"


def fmt_span(span):
    lo, hi = float(span[0]), float(span[1])
    return f"{lo:8.1f}..{hi:8.1f}"


def slide_note(layer):
    slide = layer.get("slide_mm") or [0.0, 0.0, 0.0]
    if any(abs(float(v)) > 1.0e-9 for v in slide):
        return "  slide({:.1f},{:.1f},{:.1f})".format(*[float(v) for v in slide])
    return ""


def render(plan):
    """Return the ASCII strip for a parsed plan."""
    example = plan.get("example", "")
    axis = plan.get("axis", "z")
    gap = float(plan.get("gap_mm", 0.0))
    lines = [
        f"explode strip: {example}  axis={axis}  gap={gap:g} mm",
        HEADER,
        "-" * len(HEADER),
    ]
    layers = [l for l in plan.get("layers", []) if l.get("matched_names")]
    layers.sort(key=lambda l: float(l["final_span_mm"][0]))
    for idx, layer in enumerate(layers):
        label = str(layer.get("label") or f"layer {layer.get('index', idx)}")
        parts = len(layer.get("matched_names", []))
        assembled = fmt_span(layer.get("assembled_span_mm", [0.0, 0.0]))
        final = fmt_span(layer.get("final_span_mm", [0.0, 0.0]))
        declared = float(layer.get("declared_gap_mm", gap))
        host = layer.get("host")
        note = slide_note(layer)
        if host:
            note += f"  host={host}"
        lines.append(
            f"{idx:>4}  {label:<28} {parts:>5}  {assembled:>18}  "
            f"{final:>18}  {declared:>6.1f}{note}"
        )
    lines.append("")
    lines.append(f"{len(layers)} layers, {sum(len(l.get('matched_names', [])) for l in layers)} parts")
    return "\n".join(lines) + "\n"


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("package_dir", help="Package directory holding explode-plan.json")
    args = parser.parse_args(argv)
    plan_path = Path(args.package_dir) / PLAN_NAME
    if not plan_path.is_file():
        print(f"error: missing {plan_path}", file=sys.stderr)
        return 2
    try:
        plan = json.loads(plan_path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        print(f"error: cannot read {plan_path}: {exc}", file=sys.stderr)
        return 2
    sys.stdout.write(render(plan))
    return 0


if __name__ == "__main__":
    sys.exit(main())
