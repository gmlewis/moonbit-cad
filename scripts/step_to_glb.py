#!/usr/bin/env python3
"""Convert an OCCT-readable STEP assembly (and optional exploded.step) into a
high-quality binary glTF (.glb) plus per-node explode animation metadata.

Unlike MoonBit's flat `to_gltf()` writer (which approximates imported vendor
STEPs as bounding boxes and skips smooth curves), this script reads the real
STEP B-Rep with OpenCASCADE (`OCP.STEPCAFControl`), tessellates every solid at
crisp visual quality, preserves part names and colors, and writes a compact
`.glb` via `OCP.RWGltf.RWGltf_CafWriter`.

When `exploded.step` is also present alongside `assembly.step`, it computes the
exact per-part `(dx, dy, dz)` displacement vector (in glTF metres) and optional
role-coded exploded color for every node, writing `explode.json` so
`START-HERE.html`'s Three.js viewer can smoothly animate between Assembled and
Exploded views without duplicating geometry.

Usage:
    python3 scripts/step_to_glb.py build/02
    python3 scripts/step_to_glb.py assembly.step --exploded exploded.step -o assembly.glb
"""

from __future__ import annotations

import argparse
import json
import math
import os
import shutil
import struct
import subprocess
import sys
from pathlib import Path
from typing import Any

from OCP.Bnd import Bnd_Box
from OCP.BRepBndLib import BRepBndLib
from OCP.BRepGProp import BRepGProp
from OCP.BRepMesh import BRepMesh_IncrementalMesh
from OCP.BRepTools import BRepTools
from OCP.GProp import GProp_GProps
from OCP.IFSelect import IFSelect_RetDone
from OCP.Message import Message_ProgressRange
from OCP.Quantity import Quantity_Color, Quantity_TOC_RGB
from OCP.RWGltf import RWGltf_CafWriter
from OCP.STEPCAFControl import STEPCAFControl_Reader

sys.path.insert(0, str(Path(__file__).resolve().parent))
from explode_offsets import build_plan  # noqa: E402
from OCP.TColStd import TColStd_IndexedDataMapOfStringString
from OCP.TCollection import TCollection_AsciiString, TCollection_ExtendedString
from OCP.TDataStd import TDataStd_Name
from OCP.TDF import TDF_Label, TDF_LabelSequence
from OCP.TDocStd import TDocStd_Document
from OCP.TopLoc import TopLoc_Location
from OCP.XCAFApp import XCAFApp_Application
from OCP.XCAFDoc import XCAFDoc_ColorGen, XCAFDoc_ColorSurf, XCAFDoc_DocumentTool


def _label_name(label: TDF_Label) -> str:
    attr = TDataStd_Name()
    if label.FindAttribute(TDataStd_Name.GetID_s(), attr):
        return attr.Get().ToExtString()
    return ""


def _label_color(color_tool, label: TDF_Label, shape) -> list[float] | None:
    col = Quantity_Color()
    if shape is not None and not shape.IsNull():
        for ctype in (XCAFDoc_ColorSurf, XCAFDoc_ColorGen):
            if color_tool.GetColor(shape, ctype, col):
                return [round(col.Red(), 4), round(col.Green(), 4), round(col.Blue(), 4)]
    return None


def _shape_center_mm(shape) -> tuple[float, float, float] | None:
    """Return a rigid-motion-invariant center for a leaf shape.

    The volume centroid is used when the shape encloses volume. A bounding-box
    center is not reliable here: Bnd_Box includes B-spline poles, so its value
    can change after tessellation even though the geometry only translated.
    Centroid differences therefore recover the exact explode displacement.
    """
    if shape is None or shape.IsNull():
        return None
    props = GProp_GProps()
    BRepGProp.VolumeProperties_s(shape, props)
    if props.Mass() > 1.0e-9:
        center = props.CentreOfMass()
        return (center.X(), center.Y(), center.Z())
    box = Bnd_Box()
    BRepBndLib.Add_s(shape, box)
    if box.IsVoid():
        return None
    xmin, ymin, zmin, xmax, ymax, zmax = box.Get()
    return (0.5 * (xmin + xmax), 0.5 * (ymin + ymax), 0.5 * (zmin + zmax))


def _read_step_doc(step_path: Path) -> TDocStd_Document:
    app = XCAFApp_Application.GetApplication_s()
    doc = TDocStd_Document(TCollection_ExtendedString("MDTV-XCAF"))
    app.NewDocument(TCollection_ExtendedString("MDTV-XCAF"), doc)

    reader = STEPCAFControl_Reader()
    reader.SetColorMode(True)
    reader.SetNameMode(True)
    reader.SetLayerMode(True)

    status = reader.ReadFile(str(step_path))
    if status != IFSelect_RetDone:
        raise RuntimeError(f"Failed to read STEP file: {step_path}")
    if not reader.Transfer(doc):
        raise RuntimeError(f"Failed to transfer STEP document: {step_path}")
    return doc


def _collect_leaf_instances(doc: TDocStd_Document) -> list[dict[str, Any]]:
    """Walk the XCAF assembly tree and collect each leaf part's name, world
    bounding-box center (mm), and color in deterministic traversal order.

    A reference label names the *instance* and its referred shape names the
    shared definition. The instance name is kept for the leaf: identical parts
    that share one B-Rep (screws, pins, bearing balls) then keep distinct
    identities, matching both the design-node names and the glTF node names."""
    shape_tool = XCAFDoc_DocumentTool.ShapeTool_s(doc.Main())
    color_tool = XCAFDoc_DocumentTool.ColorTool_s(doc.Main())
    leaves: list[dict[str, Any]] = []

    def visit(label: TDF_Label, loc: TopLoc_Location, inherited_name: str, inherited_color, referred: bool = False):
        own_name = _label_name(label)
        cur_name = own_name or inherited_name

        if shape_tool.IsReference_s(label):
            ref_label = TDF_Label()
            if shape_tool.GetReferredShape_s(label, ref_label):
                inst_loc = loc.Multiplied(shape_tool.GetLocation_s(label))
                ref_shape = shape_tool.GetShape_s(ref_label)
                col = _label_color(color_tool, label, None) or _label_color(color_tool, ref_label, ref_shape) or inherited_color
                visit(ref_label, inst_loc, cur_name, col, referred=True)
            return

        if shape_tool.IsAssembly_s(label):
            comps = TDF_LabelSequence()
            shape_tool.GetComponents_s(label, comps)
            for idx in range(1, comps.Length() + 1):
                visit(comps.Value(idx), loc, cur_name, inherited_color)
            return

        shape = shape_tool.GetShape_s(label)
        if shape is None or shape.IsNull():
            return
        located = shape.Located(loc)
        center = _shape_center_mm(located)
        col = _label_color(color_tool, label, shape) or inherited_color
        name = inherited_name if referred and inherited_name else cur_name
        leaves.append({
            "name": name,
            "center_mm": center,
            "color": col,
        })

    roots = TDF_LabelSequence()
    shape_tool.GetFreeShapes(roots)
    for idx in range(1, roots.Length() + 1):
        visit(roots.Value(idx), TopLoc_Location(), "", None)
    return leaves


def _auto_tessellation(shapes: list) -> tuple[float, float]:
    """Choose scale-aware (lin_deflection_mm, ang_deflection_rad) so small parts
    like bearings and fasteners render silky smooth without bloating huge assemblies."""
    box = Bnd_Box()
    for shape in shapes:
        BRepBndLib.Add_s(shape, box)
    if box.IsVoid():
        return (0.05, 0.15)
    xmin, ymin, zmin, xmax, ymax, zmax = box.Get()
    diag = math.sqrt((xmax - xmin) ** 2 + (ymax - ymin) ** 2 + (zmax - zmin) ** 2)
    lin = max(0.01, min(0.25, diag * 0.0006))
    if diag <= 80.0:
        ang = 0.12  # ~6.9 deg (~52 segments/circle) for bearings, screws, small gears
    elif diag <= 250.0:
        ang = 0.18  # ~10.3 deg (~35 segments/circle) for medium parts & assemblies
    else:
        ang = 0.25  # ~14.3 deg (~25 segments/circle) for large assemblies
    return (lin, ang)


def _tessellate_doc(
    doc: TDocStd_Document,
    lin_deflection: float | None,
    ang_deflection: float | None,
    clean: bool = False,
) -> tuple[float, float]:
    shape_tool = XCAFDoc_DocumentTool.ShapeTool_s(doc.Main())
    roots = TDF_LabelSequence()
    shape_tool.GetFreeShapes(roots)
    shapes = []
    for idx in range(1, roots.Length() + 1):
        shape = shape_tool.GetShape_s(roots.Value(idx))
        if shape is not None and not shape.IsNull():
            shapes.append(shape)
    if not shapes:
        return (0.05, 0.15)
    auto_lin, auto_ang = _auto_tessellation(shapes)
    lin = auto_lin if lin_deflection is None else lin_deflection
    ang = auto_ang if ang_deflection is None else ang_deflection
    for shape in shapes:
        if clean:
            BRepTools.Clean_s(shape)
        BRepMesh_IncrementalMesh(shape, lin, False, ang, True)
    return (lin, ang)


def _read_glb_json(glb_path: Path) -> dict[str, Any]:
    data = glb_path.read_bytes()
    if len(data) < 20 or data[:4] != b"glTF":
        raise RuntimeError(f"Invalid GLB header in {glb_path}")
    chunk_len, chunk_type = struct.unpack_from("<II", data, 12)
    if chunk_type != 0x4E4F534A:  # JSON
        raise RuntimeError(f"Expected JSON chunk first in {glb_path}")
    return json.loads(data[20 : 20 + chunk_len].decode("utf-8"))


def _read_declared_offsets(path: Path) -> dict[str, list[dict[str, Any]]] | None:
    """Load declared explode offsets (mm) grouped by node name.

    Returns None when the package declares no offsets, so the caller falls back
    to the legacy STEP-centroid path. Entries keep declaration order, which is
    the occurrence order used for duplicate names in assembly.step.
    """
    if not path.is_file():
        return None
    doc = json.loads(path.read_text(encoding="utf-8"))
    if doc.get("schema") != "gmlewis/cad/explode-offsets@1":
        return None
    by_name: dict[str, list[dict[str, Any]]] = {}
    for node in doc.get("nodes", []):
        by_name.setdefault(node["name"], []).append({
            "offset_mm": node["offset_mm"],
            "color": node.get("color"),
        })
    return by_name


def _build_explode_metadata(
    asm_leaves: list[dict[str, Any]],
    exp_leaves: list[dict[str, Any]],
    glb_json: dict[str, Any],
    declared: dict[str, list[dict[str, Any]]] | None = None,
) -> dict[str, Any]:
    """Emit per-node explode vectors (in glTF metres, STEP Z-up frame) plus
    staged animation windows [t0, t1] so outer parts separate first.

    When `declared` is given (name -> per-occurrence entries from
    `explode-offsets.json`), offsets and colors come from those declarations
    and the exploded STEP is never read. Otherwise assembly leaves are matched
    to exploded leaves 1-to-1 by exact name and displacements are recovered
    from centroid differences.

    Raises ValueError on mismatched part counts, unmatched names, or a
    multi-body component whose bodies received different displacements."""
    # Filter out synthetic dashed explode trace-line solids that are only
    # emitted in exploded.step (when trace_lines=true).
    exp_leaves = [
        leaf
        for leaf in exp_leaves
        if not (
            leaf["name"].startswith("trace_")
            or leaf["name"].startswith("explode_trace_")
        )
    ]

    if declared is None and len(asm_leaves) != len(exp_leaves):
        raise ValueError(
            f"assembly.step ({len(asm_leaves)} parts) and exploded.step "
            f"({len(exp_leaves)} parts) do not match — rebuild both with the "
            "same --detail level"
        )

    # Map by exact name occurrence index so duplicate names match 1-to-1.
    exp_by_name: dict[str, list[dict[str, Any]]] = {}
    for leaf in exp_leaves:
        exp_by_name.setdefault(leaf["name"], []).append(leaf)

    name_counts: dict[str, int] = {}
    entries: list[dict[str, Any]] = []
    max_dist = 0.0

    for a_leaf in asm_leaves:
        nm = a_leaf["name"]
        occ = name_counts.get(nm, 0)
        name_counts[nm] = occ + 1

        dx = dy = dz = 0.0
        exp_color = None
        if declared is not None:
            matches = declared.get(nm, [])
            if occ >= len(matches):
                raise ValueError(
                    f"Part {nm!r} (occurrence {occ}) in assembly.step has no "
                    "declared offset in explode-offsets.json"
                )
            entry = matches[occ]
            ox, oy, oz = (float(v) for v in entry["offset_mm"])
            dx, dy, dz = ox / 1000.0, oy / 1000.0, oz / 1000.0
            exp_color = entry.get("color")
        else:
            if nm not in exp_by_name or occ >= len(exp_by_name[nm]):
                raise ValueError(
                    f"Part {nm!r} (occurrence {occ}) in assembly.step has no "
                    "matching part in exploded.step — rebuild both with the same "
                    "--detail level"
                )
            e_leaf = exp_by_name[nm][occ]
            if a_leaf["center_mm"] and e_leaf["center_mm"]:
                ac = a_leaf["center_mm"]
                ec = e_leaf["center_mm"]
                dx = (ec[0] - ac[0]) / 1000.0
                dy = (ec[1] - ac[1]) / 1000.0
                dz = (ec[2] - ac[2]) / 1000.0
                exp_color = e_leaf.get("color")

        dist = math.sqrt(dx * dx + dy * dy + dz * dz)
        if dist > max_dist:
            max_dist = dist

        ac_m = (
            [round(a_leaf["center_mm"][0] / 1000.0, 6), round(a_leaf["center_mm"][1] / 1000.0, 6), round(a_leaf["center_mm"][2] / 1000.0, 6)]
            if a_leaf["center_mm"]
            else [0.0, 0.0, 0.0]
        )
        entries.append({
            "name": nm,
            "occurrence": occ,
            "center_gltf": ac_m,
            # RWGltf_CafWriter preserves the STEP Z-up frame (converted from mm to metres).
            "offset_gltf": [round(dx, 6), round(dy, 6), round(dz, 6)],
            "offset_step_mm": [round(dx * 1000.0, 3), round(dy * 1000.0, 3), round(dz * 1000.0, 3)],
            "dist_m": round(dist, 6),
            "explode_color": exp_color,
        })

    # A component built from several solid layers is one part. Its leaf names
    # share a "<component>/<layer>" prefix; every body in that group must carry
    # the same displacement. Distinct component instances have distinct design
    # names and therefore remain independent.
    component_groups: dict[str, list[tuple[str, list[float]]]] = {}
    for entry in entries:
        nm = entry["name"]
        if "/" in nm:
            prefix = nm.rsplit("/", 1)[0]
            component_groups.setdefault(prefix, []).append(
                (nm, entry["offset_gltf"])
            )
    for prefix, members in component_groups.items():
        ref_nm, ref_off = members[0]
        for mem_nm, mem_off in members[1:]:
            delta = max(abs(a - b) for a, b in zip(ref_off, mem_off))
            if delta > 1e-4:
                raise ValueError(
                    f"Component {prefix!r} received non-rigid explode offsets:"
                    f" {ref_nm} offset={ref_off} vs {mem_nm} offset={mem_off}"
                )

    # Compute staged animation windows [start, end] in [0, 1]:
    # Staged windows in [0, 1]: parts with larger displacements start at 0 and
    # finish near 1.0; inner parts start later (up to t0 = 0.28).
    for entry in entries:
        if max_dist > 1e-6 and entry["dist_m"] > 1e-6:
            frac = entry["dist_m"] / max_dist  # 0 = inner, 1 = outermost
            t0 = round(0.28 * (1.0 - frac), 3)
            t1 = round(min(1.0, t0 + 0.72), 3)
        else:
            t0, t1 = 0.0, 1.0
        entry["window"] = [t0, t1]

    # Build quick lookup by name -> list of entries (with assembled center for exact spatial matching)
    by_name: dict[str, list[dict[str, Any]]] = {}
    for entry in entries:
        by_name.setdefault(entry["name"], []).append({
            "center": entry["center_gltf"],
            "offset": entry["offset_gltf"],
            "window": entry["window"],
            "color": entry["explode_color"],
        })

    return {
        "version": 1,
        "node_count": len(glb_json.get("nodes", [])),
        "leaf_count": len(entries),
        "max_offset_mm": round(max_dist * 1000.0, 2),
        "parts": by_name,
    }


def _write_glb(asm_doc: TDocStd_Document, assembly_step: Path, out_glb: Path) -> int:
    out_glb.parent.mkdir(parents=True, exist_ok=True)
    writer = RWGltf_CafWriter(TCollection_AsciiString(str(out_glb)), True)
    writer.SetMergeFaces(True)
    writer.SetParallel(True)
    writer.SetSplitIndices16(True)
    file_info = TColStd_IndexedDataMapOfStringString()
    ok = writer.Perform(asm_doc, file_info, Message_ProgressRange())
    if not ok or not out_glb.exists():
        raise RuntimeError(f"RWGltf_CafWriter failed for {assembly_step}")
    return out_glb.stat().st_size


def _try_draco_compress(glb_path: Path) -> int:
    """Compress `glb_path` in-place with Draco via `@gltf-transform/cli` when
    available. Preserves all node names/transforms and shrinks merged OCCT
    meshes by ~6-10x. Returns the resulting file size in bytes."""
    orig_size = glb_path.stat().st_size
    if orig_size < 2 * 1024 * 1024:
        return orig_size
    cli = shutil.which("gltf-transform")
    cmd_prefix = [cli] if cli else (["npx", "-y", "@gltf-transform/cli"] if shutil.which("npx") else None)
    if not cmd_prefix:
        return orig_size
    tmp_out = glb_path.with_suffix(".draco.glb")
    try:
        proc = subprocess.run(
            [*cmd_prefix, "draco", str(glb_path), str(tmp_out)],
            capture_output=True,
            text=True,
            timeout=180,
        )
        if proc.returncode == 0 and tmp_out.is_file() and 0 < tmp_out.stat().st_size < orig_size:
            new_size = tmp_out.stat().st_size
            tmp_out.replace(glb_path)
            print(
                f"  draco: {glb_path.name} ({orig_size / (1024 * 1024):.1f} MiB -> "
                f"{new_size / (1024 * 1024):.1f} MiB)",
                file=sys.stderr,
            )
            return new_size
    except Exception:
        pass
    finally:
        if tmp_out.exists():
            tmp_out.unlink()
    return orig_size


def export_step_to_glb(
    assembly_step: Path,
    out_glb: Path,
    exploded_step: Path | None = None,
    explode_json: Path | None = None,
    lin_deflection: float | None = None,
    ang_deflection: float | None = None,
    max_mb: float = 30.0,
) -> tuple[int, int]:
    """Export `assembly_step` to `out_glb` (and optional `explode_json`).
    Uses OCCT merged-face export + Draco compression (when available), and if
    still above `max_mb` under auto tessellation, re-tessellates slightly
    coarser so every GLB stays well below GitHub's 50 MB warning.
    Returns (glb_bytes, part_count)."""
    asm_doc = _read_step_doc(assembly_step)
    base_lin, base_ang = _tessellate_doc(asm_doc, lin_deflection, ang_deflection)
    _write_glb(asm_doc, assembly_step, out_glb)
    size = _try_draco_compress(out_glb)

    max_bytes = int(max_mb * 1024 * 1024) if max_mb > 0 else 0
    if max_bytes and lin_deflection is None and ang_deflection is None and size > max_bytes:
        orig_mb = size / (1024 * 1024)
        for lin_mult, ang_mult in ((2.2, 1.6), (4.5, 2.4), (8.0, 3.2)):
            lin = base_lin * lin_mult
            ang = min(0.85, base_ang * ang_mult)
            _tessellate_doc(asm_doc, lin, ang, clean=True)
            _write_glb(asm_doc, assembly_step, out_glb)
            size = _try_draco_compress(out_glb)
            if size <= max_bytes:
                break
        print(
            f"  note: re-tessellated {out_glb.name} to stay under {max_mb:.0f} MiB "
            f"({orig_mb:.1f} MiB -> {size / (1024 * 1024):.1f} MiB)",
            file=sys.stderr,
        )

    part_count = 0
    if exploded_step is not None and exploded_step.exists() and explode_json is not None:
        asm_leaves = _collect_leaf_instances(asm_doc)
        declared = _read_declared_offsets(
            explode_json.parent / "explode-offsets.json"
        )
        if declared is None:
            exp_doc = _read_step_doc(exploded_step)
            exp_leaves = _collect_leaf_instances(exp_doc)
        else:
            # Declared offsets are exact; the exploded STEP is never re-read.
            exp_leaves = []
        glb_json = _read_glb_json(out_glb)
        meta = _build_explode_metadata(
            asm_leaves, exp_leaves, glb_json, declared=declared
        )
        part_count = meta["leaf_count"]
        explode_json.write_text(json.dumps(meta, separators=(",", ":")), encoding="utf-8")

    return out_glb.stat().st_size, part_count


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(description="Convert STEP assembly to high-quality GLB + explode metadata.")
    parser.add_argument("input", help="Build package directory (containing assembly.step) or a .step file")
    parser.add_argument("-o", "--out", help="Output .glb path (default: <dir>/assembly.glb)")
    parser.add_argument("--exploded", help="Optional exploded.step path (default: <dir>/exploded.step if present)")
    parser.add_argument("--explode-json", help="Output explode.json path (default: <dir>/explode.json)")
    parser.add_argument("--lin-deflection", type=float, default=None, help="Linear tessellation deflection in mm (default: auto by part size)")
    parser.add_argument("--ang-deflection", type=float, default=None, help="Angular tessellation deflection in radians (default: auto by part size)")
    parser.add_argument("--max-mb", type=float, default=30.0, help="Target max GLB size in MiB for auto tessellation (0 disables; default: 30)")
    args = parser.parse_args(argv)

    inp = Path(args.input)
    if inp.is_dir():
        asm_path = inp / "assembly.step"
        out_glb = Path(args.out) if args.out else (inp / "assembly.glb")
        exp_path = Path(args.exploded) if args.exploded else (inp / "exploded.step")
        exp_json = Path(args.explode_json) if args.explode_json else (inp / "explode.json")
    else:
        asm_path = inp
        out_glb = Path(args.out) if args.out else inp.with_suffix(".glb")
        exp_path = Path(args.exploded) if args.exploded else None
        exp_json = Path(args.explode_json) if args.explode_json else (out_glb.parent / "explode.json")

    if not asm_path.exists():
        print(f"error: assembly STEP not found: {asm_path}", file=sys.stderr)
        return 1

    size, parts = export_step_to_glb(
        asm_path,
        out_glb,
        exploded_step=exp_path if (exp_path and exp_path.exists()) else None,
        explode_json=exp_json,
        lin_deflection=args.lin_deflection,
        ang_deflection=args.ang_deflection,
        max_mb=args.max_mb,
    )
    print(f"  {out_glb} ({size / 1024:.1f} KiB, {parts} animated parts)")
    if inp.is_dir():
        existing = inp / "explode-plan.json"
        if not existing.is_file():
            derive_explode_plan(inp)
        embed_explode_plan(inp)
    return 0


def derive_explode_plan(package: Path | str) -> bool:
    """Write the canonical `explode-plan.json` and `explode-plan.md`.

    Delegates to `explode_offsets.build_plan`, which reads the declared
    `explode-offsets.json`. `explode.json` remains a derived glTF-animation
    artifact only; nothing is reconstructed from it for the plan. All three
    explode mechanisms feed one plan builder, and `layout` tells
    `check_explode.py` which geometric rules apply.

    Returns True when a plan was written.
    """
    return build_plan(package)


def embed_explode_plan(package: Path | str) -> bool:
    """Append the generated explode plan to START-HERE.md, once.

    `explode-plan.md` is written by `@cad.ExplodeStack::describe` into the
    build package. Committed Markdown stays minimal; the generated prose
    belongs here so the guide always matches the actual layer order. Returns
    True when the section was added (or was already present).
    """
    package = Path(package)
    plan = package / "explode-plan.md"
    guide = package / "START-HERE.md"
    if not plan.is_file() or not guide.is_file():
        return False
    text = guide.read_text(encoding="utf-8")
    if "## Exploded view" in text:
        return True
    body = plan.read_text(encoding="utf-8").strip()
    section = (
        "\n\n## Exploded view\n\n"
        "Generated from `@cad.ExplodeStack::describe`; do not edit by hand.\n\n"
        + body
        + "\n"
    )
    guide.write_text(text.rstrip() + section, encoding="utf-8")
    return True


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
