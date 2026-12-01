#!/usr/bin/env python3
"""One canonical explode-offset contract, shared by all three mechanisms.

`explode-offsets.json` is the sole input: every mechanism declares explicit
per-node offsets, and one plan builder consumes them. Nothing is reconstructed
by comparing `assembly.step` against `exploded.step`. (`explode.json` is still
written by `step_to_glb.py`, but only for the glTF animation viewer.)

The plan's `layout` field ("coaxial" | "freeform") selects geometric rules.
"""

from __future__ import annotations

import json
import math
import sys
from pathlib import Path
from typing import Any

SCHEMA = "gmlewis/cad/explode-offsets@1"
PLAN_SCHEMA = "gmlewis/cad/explode-plan@1"
OFFSETS_NAME = "explode-offsets.json"
PLAN_NAME = "explode-plan.json"
LAYOUTS = ("coaxial", "freeform")


def validate(doc: Any) -> list[str]:
    """Return problems with a canonical offsets document (never raises)."""
    if not isinstance(doc, dict):
        return ["offsets document must be an object"]
    problems: list[str] = []
    if doc.get("schema") != SCHEMA:
        problems.append(
            f"unexpected schema {doc.get('schema')!r}; expected {SCHEMA!r}"
        )
    layout = doc.get("layout", "freeform")
    if layout not in LAYOUTS:
        problems.append(f"unexpected layout {layout!r}")
    nodes = doc.get("nodes")
    if not isinstance(nodes, list):
        problems.append("missing 'nodes' array")
        return problems
    for i, node in enumerate(nodes):
        if not isinstance(node, dict):
            problems.append(f"node {i} is not an object")
            continue
        name = node.get("name")
        if not isinstance(name, str) or not name:
            problems.append(f"node {i} has no name")
        # Duplicate names are legitimate: instanced STEP solids share a product
        # name (several identical standoffs, for example), so the canonical
        # contract is a list of entries, not a name-keyed map.
        off = node.get("offset_mm")
        if not (
            isinstance(off, list)
            and len(off) == 3
            and all(
                isinstance(v, (int, float))
                and not isinstance(v, bool)
                and math.isfinite(v)
                for v in off
            )
        ):
            problems.append(f"node {i} has an invalid offset_mm")
        center = node.get("assembled_center_mm")
        if center is not None and not (
            isinstance(center, list) and len(center) == 3
        ):
            problems.append(f"node {i} has an invalid assembled_center_mm")
    return problems


def to_plan(doc: dict[str, Any], example: str = "") -> dict[str, Any]:
    """Build the single `explode-plan.json` schema from canonical offsets.

    A stack-authored offsets document declares its `layers` directly; one that
    omits them gets layers grouped from equal offset vectors. Both paths emit
    the same schema, so this is the only plan builder in the repository.
    """
    layout = doc.get("layout", "freeform")
    declared = doc.get("layers") or []
    if declared:
        layers: list[dict[str, Any]] = [dict(layer) for layer in declared]
    else:
        buckets: dict[tuple[float, float, float], dict[str, Any]] = {}
        for node in doc.get("nodes", []):
            dx, dy, dz = (round(float(v), 1) for v in node["offset_mm"])
            bucket = buckets.setdefault(
                (dx, dy, dz), {"names": [], "centers": [], "colors": []}
            )
            bucket["names"].append(node["name"])
            center = node.get("assembled_center_mm")
            bucket["centers"].append(float(center[2]) if center else 0.0)
            if node.get("color") is not None:
                bucket["colors"].append(node["color"])

        layers = []
        for (dx, dy, dz), info in buckets.items():
            centers = info["centers"]
            final_z = [c + dz for c in centers]
            layers.append({
                "index": len(layers),
                "side": 1 if dz >= 0 else -1,
                "label": f"layer Δz={dz:+.1f} mm",
                "reason": (
                    f"parts displaced by ({dx:+.1f}, {dy:+.1f}, {dz:+.1f}) mm "
                    "from the assembled pose."
                ),
                "matched_names": info["names"],
                "assembled_span_mm": [round(min(centers), 2), round(max(centers), 2)],
                "final_span_mm": [round(min(final_z), 2), round(max(final_z), 2)],
                "offset_mm": [dx, dy, dz],
                "declared_gap_mm": 0.0,
                "host": None,
                "slide_mm": [dx, dy, 0.0],
                "color": info["colors"][0] if info["colors"] else None,
            })
    layers.sort(key=lambda l: l["final_span_mm"][0])

    return {
        "schema": PLAN_SCHEMA,
        "example": example,
        "axis": "z",
        "layout": layout,
        "source": doc.get("source", "declared"),
        "gap_mm": 0.0,
        "anchor_names": [],
        "anchor_assembled_span_mm": [0.0, 0.0],
        "layers": layers,
        "unmatched": [],
        "empty_layers": [],
        "host_violations": [],
        "overlapped_layers": [],
        "out_of_order": [],
        "slide_undeclared": [],
    }


def _markdown(plan: dict[str, Any]) -> str:
    lines = [
        "| # | Layer | Parts | Offset (x,y,z) mm | Assembled Z (mm) | "
        "Final Z (mm) | Gap (mm) |",
        "| --- | --- | --- | --- | --- | --- | --- |",
    ]
    for k, layer in enumerate(plan["layers"]):
        dx, dy, dz = layer["offset_mm"]
        offset = f"{float(dx):.1f}, {float(dy):.1f}, {float(dz):.1f}"
        lines.append(
            f"| {k} | {layer['label']} | {len(layer['matched_names'])} | "
            f"{offset} | "
            f"{layer['assembled_span_mm'][0]:.1f} .. "
            f"{layer['assembled_span_mm'][1]:.1f} | "
            f"{layer['final_span_mm'][0]:.1f} .. "
            f"{layer['final_span_mm'][1]:.1f} | 0.0 |"
        )
    return "\n".join(lines) + "\n"


def load(package: Path | str) -> dict[str, Any] | None:
    """Read an authored `explode-offsets.json`, if present."""
    path = Path(package) / OFFSETS_NAME
    if not path.is_file():
        return None
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return None


def build_plan(package: Path | str) -> bool:
    """Write the canonical plan from declared offsets only.

    There is no fallback to `explode.json`: offsets are never recovered by
    comparing an assembled STEP against an exploded STEP.
    """
    package = Path(package)
    doc = load(package)
    if doc is None:
        return False
    problems = validate(doc)
    if problems:
        print(
            "error: invalid explode offsets: " + "; ".join(problems),
            file=sys.stderr,
        )
        return False
    plan = to_plan(doc, example=package.name)
    (package / PLAN_NAME).write_text(
        json.dumps(plan, indent=2), encoding="utf-8"
    )
    (package / "explode-plan.md").write_text(
        _markdown(plan), encoding="utf-8"
    )
    return True
