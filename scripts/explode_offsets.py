#!/usr/bin/env python3
"""One canonical explode-offset contract, shared by all three mechanisms.

`explode-offsets.json` is the authored form: any mechanism can emit it
explicitly. `explode.json` (reconstructed from `assembly.step` vs
`exploded.step` by `step_to_glb.py`) is adapted into the same value by
`from_explode_json`, so packages that have not been migrated still flow through
one plan builder and one checker path.

The plan's `layout` field ("coaxial" | "freeform") selects geometric rules.
`derived` is retained only as a deprecated provenance flag for back-compat;
it no longer changes how a plan is validated.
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


def from_explode_json(meta: Any) -> dict[str, Any]:
    """Adapt a reconstructed `explode.json` into the canonical value.

    glTF-frame metres become millimetres. Multiple instances of one part name
    get a `#i` suffix so canonical node names are unique.
    """
    nodes: list[dict[str, Any]] = []
    parts = (meta or {}).get("parts", {}) if isinstance(meta, dict) else {}
    for name, entries in parts.items():
        for i, entry in enumerate(entries):
            off = entry.get("offset") or [0.0, 0.0, 0.0]
            center = entry.get("center") or [0.0, 0.0, 0.0]
            unique = name if len(entries) == 1 else f"{name}#{i}"
            node: dict[str, Any] = {
                "name": unique,
                "offset_mm": [round(float(v) * 1000.0, 1) for v in off[:3]],
                "assembled_center_mm": [
                    round(float(v) * 1000.0, 2) for v in center[:3]
                ],
            }
            if entry.get("color") is not None:
                node["color"] = entry["color"]
            nodes.append(node)
    return {
        "schema": SCHEMA,
        "layout": "freeform",
        "source": "reconstructed",
        "nodes": nodes,
    }


def to_plan(doc: dict[str, Any], example: str = "") -> dict[str, Any]:
    """Build the single `explode-plan.json` schema from canonical offsets."""
    layout = doc.get("layout", "freeform")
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

    layers: list[dict[str, Any]] = []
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
        # Deprecated provenance flag; kept so older tooling keeps working, but
        # only reconstructed plans are genuinely "derived".
        "derived": doc.get("source", "declared") == "reconstructed",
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
        "| # | Layer | Parts | Assembled Z (mm) | Final Z (mm) | Gap (mm) |",
        "| --- | --- | --- | --- | --- | --- |",
    ]
    for k, layer in enumerate(plan["layers"]):
        lines.append(
            f"| {k} | {layer['label']} | {len(layer['matched_names'])} | "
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
    """Write the canonical plan, preferring authored offsets over reconstruction."""
    package = Path(package)
    doc = load(package)
    if doc is None:
        src = package / "explode.json"
        if not src.is_file():
            return False
        try:
            doc = from_explode_json(json.loads(src.read_text(encoding="utf-8")))
        except (OSError, ValueError):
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
