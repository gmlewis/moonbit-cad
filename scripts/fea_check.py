#!/usr/bin/env python3
"""Opt-in linear-elastic structural check for `fea/load-cases.json`.

The MoonBit side authors immutable structural intent (materials, boundary
regions, constraints, loads) and writes it next to the build package. This
script meshes each printed part with Gmsh and solves it with CalculiX (``ccx``).
It is a standalone verification tool: nothing here is required to build STEP,
URDF, or 3MF output, and the normal test suite never invokes Gmsh or CalculiX.

Units are consistent throughout CalculiX:

* length   -- millimeters (mm)
* force    -- newtons (N)
* stress   -- megapascals (MPa == N/mm^2)
* density  -- tonnes per cubic millimeter (1 kg/m^3 == 1e-12 tonne/mm^3)
* torque   -- newton-metres (N*m) in the JSON input, converted to N*mm
              (multiply by 1000) before distributing nodal forces

Usage::

    ./scripts/fea_check.py <package-dir-or-load-cases.json> \\
        [--part PART] [--case CASE] [--mesh-size MM] [--json-out FILE] [--keep-tmp]

Exit codes: 0 when every selected case is PASS or WARN, 1 when any case FAILs
or an error occurs, 2 when Gmsh or CalculiX is missing.
"""

from __future__ import annotations

import argparse
import json
import math
import os
import re
import shutil
import subprocess
import sys
import tempfile

SCHEMA = "gmlewis/cad/fea-load-cases@1"
REPORT_SCHEMA = "gmlewis/cad/fea-report@1"
SOLID_ELEMENT_TYPES = ("C3D10", "C3D4")


class FeaError(RuntimeError):
    """A recoverable FEA pipeline error, reported without a traceback."""


# ---------------------------------------------------------------------------
# Small vector helpers
# ---------------------------------------------------------------------------


def _dot(a, b):
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


def _sub(a, b):
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def _scale(a, s):
    return (a[0] * s, a[1] * s, a[2] * s)


def _cross(a, b):
    return (
        a[1] * b[2] - a[2] * b[1],
        a[2] * b[0] - a[0] * b[2],
        a[0] * b[1] - a[1] * b[0],
    )


def _norm(a):
    return math.sqrt(_dot(a, a))


def _unit(a):
    length = _norm(a)
    if length == 0.0:
        raise ValueError("zero-length vector")
    return (a[0] / length, a[1] / length, a[2] / length)


def _perpendicular_basis(normal):
    normal = _unit(normal)
    helper = (1.0, 0.0, 0.0) if abs(normal[0]) < 0.9 else (0.0, 1.0, 0.0)
    u = _unit(_cross(normal, helper))
    v = _unit(_cross(normal, u))
    return u, v


# ---------------------------------------------------------------------------
# Boundary-region node selection
# ---------------------------------------------------------------------------


def select_nodes(nodes, region):
    """Returns the node ids selected by a JSON boundary region.

    Raises ``ValueError`` when the region kind is unknown or selects no nodes.
    """
    kind = region.get("kind")
    if kind == "cylinder_bore":
        center = tuple(float(c) for c in region["center_mm"])
        axis = _unit(tuple(float(c) for c in region["axis"]))
        radius = float(region["radius_mm"])
        z_min = float(region["z_min_mm"])
        z_max = float(region["z_max_mm"])
        tol = float(region["tol_mm"])
        selected = []
        for nid, point in nodes.items():
            delta = _sub(point, center)
            axial = _dot(delta, axis)
            radial = _sub(delta, _scale(axis, axial))
            if abs(_norm(radial) - radius) <= tol and z_min <= axial <= z_max:
                selected.append(nid)
    elif kind == "plane_face":
        axis = _unit(tuple(float(c) for c in region["axis"]))
        offset = float(region["offset_mm"])
        tol = float(region["tol_mm"])
        selected = [
            nid
            for nid, point in nodes.items()
            if abs(_dot(point, axis) - offset) <= tol
        ]
    elif kind == "box_region":
        lo = tuple(float(c) for c in region["min_mm"])
        hi = tuple(float(c) for c in region["max_mm"])
        selected = [
            nid
            for nid, point in nodes.items()
            if all(lo[i] <= point[i] <= hi[i] for i in range(3))
        ]
    elif kind == "bolt_circle":
        center = tuple(float(c) for c in region["center_mm"])
        bcd = float(region["bcd_mm"])
        hole_radius = float(region["hole_diam_mm"]) / 2.0
        count = int(round(float(region["count"])))
        start = math.radians(float(region["start_angle_deg"]))
        z_min = float(region["z_min_mm"])
        z_max = float(region["z_max_mm"])
        tol = float(region["tol_mm"])
        if count <= 0:
            raise ValueError("bolt_circle count must be positive")
        circle_radius = bcd / 2.0
        hole_centers = []
        for index in range(count):
            angle = start + 2.0 * math.pi * index / count
            hole_centers.append(
                (
                    center[0] + circle_radius * math.cos(angle),
                    center[1] + circle_radius * math.sin(angle),
                )
            )
        selected = []
        # Bolt holes in these parts run parallel to the print Z axis.
        for nid, point in nodes.items():
            if not (z_min <= point[2] <= z_max):
                continue
            for hole_x, hole_y in hole_centers:
                radial = math.hypot(point[0] - hole_x, point[1] - hole_y)
                if abs(radial - hole_radius) <= tol:
                    selected.append(nid)
                    break
    else:
        raise ValueError(f"unknown boundary region kind {kind!r}")

    if not selected:
        raise ValueError(f"boundary region {kind!r} selected 0 nodes")
    return selected


# ---------------------------------------------------------------------------
# Load distribution
# ---------------------------------------------------------------------------


def distribute_force(selected, force_n):
    """Splits a total force evenly across the selected nodes."""
    if not selected:
        raise ValueError("cannot distribute a force over 0 nodes")
    count = len(selected)
    share = (force_n[0] / count, force_n[1] / count, force_n[2] / count)
    return {nid: share for nid in selected}


def torque_forces(nodes, selected, origin, axis, torque_nm):
    """Distributes a pure couple about ``axis`` as tangential nodal forces.

    ``F_i = T / sum(|r_perp|^2) * (axis x r_perp,i)`` with ``T`` in N*mm. The
    resulting nodal forces have zero net translational force for symmetric
    node sets and a total moment of exactly ``T`` about ``axis``.
    """
    if not selected:
        raise ValueError("cannot apply a torque over 0 nodes")
    axis_unit = _unit(tuple(float(c) for c in axis))
    origin = tuple(float(c) for c in origin)
    torque_nmm = float(torque_nm) * 1000.0
    r_perp = {}
    for nid in selected:
        delta = _sub(nodes[nid], origin)
        r_perp[nid] = _sub(delta, _scale(axis_unit, _dot(delta, axis_unit)))
    denominator = sum(_dot(r, r) for r in r_perp.values())
    if denominator == 0.0:
        raise ValueError("torque region lies on the rotation axis")
    coefficient = torque_nmm / denominator
    return {
        nid: _scale(_cross(axis_unit, r), coefficient) for nid, r in r_perp.items()
    }


def pressure_forces(nodes, selected, region, pressure_mpa):
    """Approximates a surface pressure as nodal forces.

    This is a coarse tributary-area approximation, adequate for sanity checks
    on flat faces and cylindrical bores. The force acts inward (opposite the
    outward surface normal). The attached reference load cases use torque
    instead, so this path is a convenience for hand-authored cases.
    """
    if not selected:
        raise ValueError("cannot apply pressure over 0 nodes")
    kind = region.get("kind")
    pressure = float(pressure_mpa)
    count = len(selected)
    if kind == "cylinder_bore":
        center = tuple(float(c) for c in region["center_mm"])
        axis = _unit(tuple(float(c) for c in region["axis"]))
        radius = float(region["radius_mm"])
        height = abs(float(region["z_max_mm"]) - float(region["z_min_mm"]))
        perimeter_area = 2.0 * math.pi * radius * height
        share = pressure * perimeter_area / count
        forces = {}
        for nid in selected:
            delta = _sub(nodes[nid], center)
            axial = _dot(delta, axis)
            radial = _sub(delta, _scale(axis, axial))
            length = _norm(radial)
            if length == 0.0:
                continue
            inward = _scale(radial, -1.0 / length)
            forces[nid] = _scale(inward, share)
        if not forces:
            raise ValueError("pressure region lies on the bore axis")
        return forces
    if kind == "plane_face":
        normal = _unit(tuple(float(c) for c in region["axis"]))
    else:
        normal = (0.0, 0.0, 1.0)
    u, v = _perpendicular_basis(normal)
    us = [_dot(nodes[nid], u) for nid in selected]
    vs = [_dot(nodes[nid], v) for nid in selected]
    area = (max(us) - min(us)) * (max(vs) - min(vs))
    if area <= 0.0:
        area = 1.0
    share = pressure * area / count
    return {nid: _scale(normal, -share) for nid in selected}


# ---------------------------------------------------------------------------
# Gmsh / CalculiX input handling
# ---------------------------------------------------------------------------


def parse_mesh_inp(text):
    """Parses a Gmsh ``.inp`` file into nodes and solid elements.

    Returns ``(nodes, elements)`` where ``nodes`` maps node id to ``(x, y, z)``
    and ``elements`` is a list of ``(type, (node ids...))`` keeping only the
    three-dimensional solid types CalculiX can solve (``C3D10`` and ``C3D4``).
    Lower-dimensional Gmsh artifacts (``T3D3``, ``CPS6``, ...) are discarded so
    CalculiX never sees mixed element types.
    """
    nodes = {}
    elements = []
    lines = text.splitlines()
    index = 0
    while index < len(lines):
        stripped = lines[index].strip()
        upper = stripped.upper()
        if upper.startswith("*NODE"):
            index += 1
            while index < len(lines) and not lines[index].lstrip().startswith("*"):
                fields = [piece for piece in lines[index].split(",") if piece.strip()]
                if len(fields) >= 4:
                    try:
                        nodes[int(fields[0])] = (
                            float(fields[1]),
                            float(fields[2]),
                            float(fields[3]),
                        )
                    except ValueError:
                        pass
                index += 1
            continue
        if upper.startswith("*ELEMENT"):
            element_type = ""
            for piece in stripped.split(","):
                if piece.strip().upper().startswith("TYPE="):
                    element_type = piece.split("=", 1)[1].strip().upper()
            index += 1
            while index < len(lines) and not lines[index].lstrip().startswith("*"):
                fields = [piece.strip() for piece in lines[index].split(",")]
                try:
                    connectivity = tuple(int(piece) for piece in fields[1:] if piece)
                except ValueError:
                    connectivity = ()
                if element_type in SOLID_ELEMENT_TYPES and connectivity:
                    elements.append((element_type, connectivity))
                index += 1
            continue
        index += 1
    return nodes, elements


def parse_frd(text):
    """Parses CalculiX ASCII ``.frd`` ``DISP`` and ``STRESS`` blocks.

    Returns ``{"disp": {node: (ux, uy, uz)}, "stress": {node: (sxx, syy, szz,
    sxy, syz, szx)}}``. Data lines are fixed-width 12-character fields; a
    whitespace fallback keeps hand-written fixtures readable.
    """
    disp = {}
    stress = {}
    current = None
    for line in text.splitlines():
        stripped = line.strip()
        if stripped.startswith("-4"):
            pieces = stripped.split()
            current = pieces[1].upper() if len(pieces) > 1 else None
            continue
        if stripped.startswith("-3"):
            current = None
            continue
        if stripped.startswith("-1") and current in ("DISP", "STRESS"):
            parsed = _parse_frd_data(line)
            if not parsed:
                continue
            node, values = parsed
            if current == "DISP" and len(values) >= 3:
                disp[node] = (values[0], values[1], values[2])
            elif current == "STRESS" and len(values) >= 6:
                stress[node] = (
                    values[0],
                    values[1],
                    values[2],
                    values[3],
                    values[4],
                    values[5],
                )
    return {"disp": disp, "stress": stress}


def _parse_frd_data(line):
    try:
        node = int(line[3:13])
        values = []
        rest = line[13:]
        for start in range(0, len(rest), 12):
            field = rest[start : start + 12].strip()
            if field:
                values.append(float(field))
        if values:
            return node, values
    except ValueError:
        pass
    pieces = line.split()
    try:
        return int(pieces[1]), [float(piece) for piece in pieces[2:]]
    except (ValueError, IndexError):
        return None


def von_mises(stress):
    """von Mises equivalent stress from ``(sxx, syy, szz, sxy, syz, szx)``."""
    sxx, syy, szz, sxy, syz, szx = stress
    return math.sqrt(
        max(
            0.0,
            0.5
            * (
                (sxx - syy) ** 2
                + (syy - szz) ** 2
                + (szz - sxx) ** 2
                + 6.0 * (sxy**2 + syz**2 + szx**2)
            ),
        )
    )


def project_stress(stress, axis):
    """Normal stress along ``axis``: ``n . sigma . n``."""
    n = _unit(tuple(float(c) for c in axis))
    sxx, syy, szz, sxy, syz, szx = stress
    sigma_n = (
        sxx * n[0] * n[0]
        + syy * n[1] * n[1]
        + szz * n[2] * n[2]
        + 2.0 * sxy * n[0] * n[1]
        + 2.0 * syz * n[1] * n[2]
        + 2.0 * szx * n[2] * n[0]
    )
    return sigma_n


def assess_strength(max_vm, max_szz_tension, material, target):
    """Computes safety factors and a PASS/WARN/FAIL verdict."""
    yield_xy = float(material["yield_xy_mpa"])
    interlayer = float(material["interlayer_z_mpa"])
    sf_xy = math.inf if max_vm <= 0.0 else yield_xy / max_vm
    sf_z = math.inf if max_szz_tension <= 0.0 else interlayer / max_szz_tension
    governing = min(sf_xy, sf_z)
    if governing >= target:
        status = "PASS"
    elif governing >= 1.0:
        status = "WARN"
    else:
        status = "FAIL"
    return {
        "max_von_mises_mpa": max_vm,
        "max_interlayer_tension_mpa": max_szz_tension,
        "sf_xy": sf_xy,
        "sf_z": sf_z,
        "min_safety_factor": governing,
        "status": status,
    }


def build_inp(case, nodes, elements, fixed_nodes, nodal_forces):
    """Serializes a complete CalculiX ``.inp`` deck.

    ``elements`` is a list of ``(type, connectivity)``; ``fixed_nodes`` and
    ``nodal_forces`` reference the same node ids as ``nodes``.
    """
    material = case["material"]
    lines = [
        "*HEADING",
        f"FEA check: {case.get('name', '')} part {case.get('part_number', '')}",
        "*NODE",
    ]
    for nid in sorted(nodes):
        x, y, z = nodes[nid]
        lines.append(f"{nid}, {x:.9g}, {y:.9g}, {z:.9g}")

    by_type = {}
    for element_type, connectivity in elements:
        by_type.setdefault(element_type, []).append(connectivity)
    for element_type, connectivity_list in by_type.items():
        lines.append(f"*ELEMENT, TYPE={element_type}, ELSET={element_type}_SET")
        for element_index, connectivity in enumerate(connectivity_list, start=1):
            joined = ", ".join(str(nid) for nid in connectivity)
            lines.append(f"{element_index}, {joined}")

    lines.append("*NSET, NSET=FIXED")
    lines.append(", ".join(str(nid) for nid in sorted(fixed_nodes)))
    if nodal_forces:
        lines.append("*NSET, NSET=LOADED")
        lines.append(", ".join(str(nid) for nid in sorted(nodal_forces)))

    lines.append("*BOUNDARY")
    lines.append("FIXED, 1, 3, 0.0")

    density_tonne_per_mm3 = float(material["density_kg_m3"]) * 1.0e-12
    lines.extend(
        [
            "*MATERIAL, NAME=MATERIAL",
            "*ELASTIC",
            f"{float(material['e_mpa']):.9g}, {float(material['nu']):.9g}",
            "*DENSITY",
            f"{density_tonne_per_mm3:.9g}",
        ]
    )
    for element_type in by_type:
        lines.append(
            f"*SOLID SECTION, ELSET={element_type}_SET, MATERIAL=MATERIAL"
        )

    lines.extend(["*STEP", "*STATIC"])
    if nodal_forces:
        lines.append("*CLOAD")
        for nid in sorted(nodal_forces):
            force = nodal_forces[nid]
            for dof, value in ((1, force[0]), (2, force[1]), (3, force[2])):
                if value != 0.0:
                    lines.append(f"{nid}, {dof}, {value:.9g}")
    lines.extend(["*NODE FILE", "U", "*EL FILE", "S", "*END STEP"])
    return "\n".join(lines) + "\n"


# ---------------------------------------------------------------------------
# CLI pipeline
# ---------------------------------------------------------------------------


def _resolve_inputs(path):
    absolute = os.path.abspath(path)
    if os.path.isdir(absolute):
        package_dir = absolute
        load_cases_path = os.path.join(package_dir, "fea", "load-cases.json")
    else:
        load_cases_path = absolute
        parent = os.path.dirname(absolute)
        if os.path.basename(parent) == "fea":
            package_dir = os.path.dirname(parent)
        else:
            package_dir = parent
    return package_dir, load_cases_path


def _load_cases(path):
    if not os.path.exists(path):
        raise FeaError(f"load-cases file not found: {path}")
    try:
        with open(path, encoding="utf-8") as handle:
            data = json.load(handle)
    except (OSError, json.JSONDecodeError) as exc:
        raise FeaError(f"cannot read {path}: {exc}") from exc
    if isinstance(data, list):
        return data
    if isinstance(data, dict) and isinstance(data.get("load_cases"), list):
        return list(data["load_cases"])
    raise FeaError(
        f"{path} is not a load-cases document (expected a 'load_cases' array)"
    )


def _filter_cases(cases, part, case_name):
    selected = []
    for case in cases:
        if part is not None and case.get("part_number") != part:
            continue
        if case_name is not None and case.get("name") != case_name:
            continue
        selected.append(case)
    return selected


def _sanitize_part_number(part_number):
    return re.sub(r"[^A-Za-z0-9._-]+", "-", str(part_number))


def _step_path(package_dir, part_number):
    printable = os.path.join(package_dir, "printable")
    candidate = os.path.join(printable, _sanitize_part_number(part_number) + ".step")
    if os.path.exists(candidate):
        return candidate
    fallback = os.path.join(printable, str(part_number) + ".step")
    if os.path.exists(fallback):
        return fallback
    raise FeaError(f"STEP file not found for part {part_number!r} in {printable}")


def _mesh_step(step_path, mesh_size_mm, workdir):
    gmsh = shutil.which("gmsh")
    if gmsh is None:
        raise FeaError("gmsh is not on PATH")
    mesh_inp = os.path.join(workdir, "mesh.inp")
    last_error = ""
    for order in (2, 1):
        if os.path.exists(mesh_inp):
            os.remove(mesh_inp)
        command = [
            gmsh,
            step_path,
            "-3",
            "-order",
            str(order),
            "-clmax",
            f"{mesh_size_mm:.6g}",
            "-format",
            "inp",
            "-o",
            mesh_inp,
        ]
        result = subprocess.run(command, capture_output=True, text=True)
        if not os.path.exists(mesh_inp):
            last_error = (result.stderr or result.stdout).strip()
            continue
        with open(mesh_inp, encoding="utf-8", errors="replace") as handle:
            nodes, elements = parse_mesh_inp(handle.read())
        if elements:
            return nodes, elements
        last_error = "gmsh produced no three-dimensional solid elements"
    raise FeaError(
        "gmsh could not mesh "
        f"{os.path.basename(step_path)} into 3D solids ({last_error or 'unknown error'}). "
        "The STEP may not be a closed manifold solid; evaluate it with "
        "Component::to_step_evaluated() (OCCT) or export a watertight STEP."
    )


def _run_ccx(workdir):
    ccx = shutil.which("ccx")
    if ccx is None:
        raise FeaError("ccx is not on PATH")
    result = subprocess.run(
        [ccx, "-i", "job"], cwd=workdir, capture_output=True, text=True
    )
    frd_path = os.path.join(workdir, "job.frd")
    if result.returncode != 0 or not os.path.exists(frd_path):
        detail = (result.stderr or result.stdout).strip().splitlines()
        tail = detail[-3:] if detail else ["no solver output"]
        raise FeaError("CalculiX failed: " + " | ".join(tail))
    return frd_path


def run_case(case, package_dir, mesh_size_override=None, keep_tmp=False):
    """Meshes, solves, and assesses one load case. Returns a result dict."""
    part_number = case.get("part_number", "")
    step_path = _step_path(package_dir, part_number)
    mesh_size = (
        float(mesh_size_override)
        if mesh_size_override is not None
        else float(case.get("mesh_size_mm", 3.0))
    )
    if mesh_size <= 0.0:
        raise FeaError(f"case {case.get('name')!r} has a non-positive node size")
    workdir = tempfile.mkdtemp(prefix="fea_check_")
    try:
        nodes, elements = _mesh_step(step_path, mesh_size, workdir)
        used = set()
        for _, connectivity in elements:
            used.update(connectivity)
        nodes = {nid: nodes[nid] for nid in used if nid in nodes}
        if not nodes:
            raise FeaError("mesh has no nodes referenced by solid elements")

        fixed_nodes = set()
        for region in case.get("fixed", []):
            try:
                fixed_nodes.update(select_nodes(nodes, region))
            except ValueError as exc:
                raise FeaError(f"fixed region error: {exc}") from exc
        if not fixed_nodes:
            raise FeaError(f"case {case.get('name')!r} has no fixed nodes")

        nodal_forces = {}
        for load in case.get("loads", []):
            try:
                selected = select_nodes(nodes, load["region"])
                kind = load.get("kind")
                if kind == "force":
                    distributed = distribute_force(selected, load["force_n"])
                elif kind == "torque":
                    distributed = torque_forces(
                        nodes,
                        selected,
                        load["origin_mm"],
                        load["axis"],
                        float(load["torque_nm"]),
                    )
                elif kind == "pressure":
                    distributed = pressure_forces(
                        nodes, selected, load["region"], float(load["pressure_mpa"])
                    )
                else:
                    raise FeaError(f"unknown load kind {kind!r}")
            except ValueError as exc:
                raise FeaError(f"load region error: {exc}") from exc
            for nid, force in distributed.items():
                previous = nodal_forces.get(nid, (0.0, 0.0, 0.0))
                nodal_forces[nid] = (
                    previous[0] + force[0],
                    previous[1] + force[1],
                    previous[2] + force[2],
                )
        if not nodal_forces:
            raise FeaError(f"case {case.get('name')!r} has no loads")

        deck = build_inp(case, nodes, elements, fixed_nodes, nodal_forces)
        with open(os.path.join(workdir, "job.inp"), "w", encoding="utf-8") as handle:
            handle.write(deck)
        frd_path = _run_ccx(workdir)
        with open(frd_path, encoding="utf-8", errors="replace") as handle:
            parsed = parse_frd(handle.read())
        if not parsed["stress"] or not parsed["disp"]:
            raise FeaError("CalculiX output is missing DISP or STRESS results")

        max_disp = 0.0
        for displacement in parsed["disp"].values():
            magnitude = math.sqrt(
                displacement[0] ** 2
                + displacement[1] ** 2
                + displacement[2] ** 2
            )
            if magnitude > max_disp:
                max_disp = magnitude
        print_axis = case.get("print_z_axis", [0.0, 0.0, 1.0])
        max_vm = 0.0
        max_tension = 0.0
        for stress in parsed["stress"].values():
            equivalent = von_mises(stress)
            if equivalent > max_vm:
                max_vm = equivalent
            normal = project_stress(stress, print_axis)
            if normal > max_tension:
                max_tension = normal

        result = assess_strength(
            max_vm,
            max_tension,
            case.get("material", {}),
            float(case.get("safety_factor_target", 2.0)),
        )
        result.update(
            {
                "name": case.get("name", ""),
                "part_number": part_number,
                "max_disp_mm": max_disp,
                "safety_factor_target": float(case.get("safety_factor_target", 2.0)),
                "node_count": len(nodes),
                "element_count": len(elements),
                "fixed_node_count": len(fixed_nodes),
                "mesh_size_mm": mesh_size,
            }
        )
        return result
    finally:
        if keep_tmp:
            print(f"kept temporary files in {workdir}")
        else:
            shutil.rmtree(workdir, ignore_errors=True)


def _finite(value):
    if value is None:
        return None
    if isinstance(value, float) and (math.isinf(value) or math.isnan(value)):
        return None
    return value


def _print_summary(results):
    header = (
        f"{'case':20} {'part':16} {'nodes':>7} {'max_vm':>10} "
        f"{'max_szz':>10} {'max_disp':>10} {'sf_xy':>7} {'sf_z':>7} status"
    )
    print(header)
    print("-" * len(header))
    for result in results:
        sf_xy = result["sf_xy"]
        sf_z = result["sf_z"]
        sf_xy_text = "inf" if math.isinf(sf_xy) else f"{sf_xy:.2f}"
        sf_z_text = "inf" if math.isinf(sf_z) else f"{sf_z:.2f}"
        print(
            f"{result['name'][:20]:20} {result['part_number'][:16]:16} "
            f"{result['node_count']:>7} {result['max_von_mises_mpa']:>10.3f} "
            f"{result['max_interlayer_tension_mpa']:>10.3f} "
            f"{result['max_disp_mm']:>10.4f} {sf_xy_text:>7} {sf_z_text:>7} "
            f"{result['status']}"
        )


def _write_report(path, results):
    document = {
        "schema": REPORT_SCHEMA,
        "units": {
            "length": "mm",
            "force": "N",
            "stress": "MPa",
            "torque": "N*m",
        },
        "results": [
            {
                key: (_finite(value) if isinstance(value, float) else value)
                for key, value in result.items()
            }
            for result in results
        ],
    }
    with open(path, "w", encoding="utf-8") as handle:
        json.dump(document, handle, indent=2)
        handle.write("\n")


def _print_install_hints(missing):
    print(
        "error: required FEA tool(s) not found on PATH: " + ", ".join(missing),
        file=sys.stderr,
    )
    print("Install them and retry:", file=sys.stderr)
    for tool in missing:
        if tool == "gmsh":
            print(
                "  gmsh  macOS:  brew install gmsh\n"
                "        Ubuntu: sudo apt-get install gmsh",
                file=sys.stderr,
            )
        elif tool == "ccx":
            print(
                "  ccx   macOS:  brew install calculix-ccx\n"
                "        Ubuntu: sudo apt-get install calculix-ccx",
                file=sys.stderr,
            )
    print(
        "The FEA check is optional; normal STEP/URDF/3MF builds do not need it.",
        file=sys.stderr,
    )


def main(argv=None):
    parser = argparse.ArgumentParser(
        description=(
            "Opt-in structural FEA check for a build package's "
            "fea/load-cases.json using Gmsh and CalculiX."
        )
    )
    parser.add_argument(
        "input",
        help="build package directory, or a load-cases.json file",
    )
    parser.add_argument("--part", default=None, help="only run this part number")
    parser.add_argument("--case", dest="case_name", default=None, help="only run this case name")
    parser.add_argument(
        "--mesh-size",
        type=float,
        default=None,
        help="override the case mesh size in millimeters",
    )
    parser.add_argument("--json-out", default=None, help="write a JSON report here")
    parser.add_argument(
        "--keep-tmp",
        action="store_true",
        help="keep the temporary mesh, .inp, and .frd files",
    )
    args = parser.parse_args(argv)

    missing = [tool for tool in ("gmsh", "ccx") if shutil.which(tool) is None]
    if missing:
        _print_install_hints(missing)
        return 2

    try:
        package_dir, load_cases_path = _resolve_inputs(args.input)
        cases = _load_cases(load_cases_path)
        selected = _filter_cases(cases, args.part, args.case_name)
        if not selected:
            raise FeaError("no load cases matched the requested --part/--case filter")
        results = [
            run_case(case, package_dir, args.mesh_size, args.keep_tmp)
            for case in selected
        ]
        _print_summary(results)
        if args.json_out:
            _write_report(args.json_out, results)
        return 1 if any(result["status"] == "FAIL" for result in results) else 0
    except FeaError as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
