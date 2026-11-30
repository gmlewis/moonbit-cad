#!/usr/bin/env python3
"""Tests for the opt-in CalculiX FEA runner.

The pure unit tests run everywhere. The end-to-end cantilever test is skipped
unless both ``gmsh`` and ``ccx`` are on ``PATH``.

Run directly::

    ./scripts/fea_check_test.py
"""

import io
import json
import math
import os
import shutil
import subprocess
import tempfile
import unittest
from contextlib import redirect_stderr, redirect_stdout
from unittest import mock

import fea_check


def _nodes_grid():
    """A small synthetic node cloud for region-selection tests."""
    nodes = {}
    nid = 1
    for z in (0.0, 1.0):
        for x in (-2.0, -1.0, 0.0, 1.0, 2.0):
            for y in (-2.0, -1.0, 0.0, 1.0, 2.0):
                nodes[nid] = (x, y, z)
                nid += 1
    return nodes


class SelectNodesTest(unittest.TestCase):
    def test_select_nodes_cylinder_bore(self):
        nodes = {}
        # Shell at radius 10 for z in 0..5, plus an unrelated node.
        nid = 1
        for z in (0.0, 2.5, 5.0):
            for deg in (0, 90, 180, 270):
                a = math.radians(deg)
                nodes[nid] = (10.0 * math.cos(a), 10.0 * math.sin(a), z)
                nid += 1
        nodes[999] = (10.0, 0.0, 6.0)  # outside the Z span
        nodes[1000] = (12.0, 0.0, 2.5)  # outside the radial band
        region = {
            "kind": "cylinder_bore",
            "center_mm": [0.0, 0.0, 0.0],
            "axis": [0.0, 0.0, 1.0],
            "radius_mm": 10.0,
            "z_min_mm": 0.0,
            "z_max_mm": 5.0,
            "tol_mm": 0.5,
        }
        selected = fea_check.select_nodes(nodes, region)
        self.assertEqual(sorted(selected), list(range(1, 13)))

    def test_select_nodes_plane_face(self):
        nodes = _nodes_grid()
        region = {
            "kind": "plane_face",
            "axis": [0.0, 0.0, 1.0],
            "offset_mm": 0.0,
            "tol_mm": 0.05,
        }
        selected = fea_check.select_nodes(nodes, region)
        expected = [nid for nid, (_, _, z) in nodes.items() if abs(z) <= 0.05]
        self.assertEqual(sorted(selected), sorted(expected))
        # Only the z = 0 layer (half of the cloud) is selected.
        self.assertEqual(len(selected), len(nodes) // 2)

    def test_select_nodes_box_region(self):
        nodes = _nodes_grid()
        region = {
            "kind": "box_region",
            "min_mm": [-1.0, -1.0, 0.0],
            "max_mm": [1.0, 1.0, 0.0],
        }
        selected = fea_check.select_nodes(nodes, region)
        expected = [
            nid
            for nid, (x, y, z) in nodes.items()
            if -1.0 <= x <= 1.0 and -1.0 <= y <= 1.0 and 0.0 <= z <= 0.0
        ]
        self.assertEqual(sorted(selected), sorted(expected))
        self.assertEqual(len(selected), 9)

    def test_select_nodes_bolt_circle(self):
        nodes = {}
        nid = 1
        hole_centers = []
        for deg in (45.0, 135.0, 225.0, 315.0):
            a = math.radians(deg)
            cx = 20.0 * math.cos(a)
            cy = 20.0 * math.sin(a)
            hole_centers.append((cx, cy))
            # Four bore-wall nodes around each hole at radius 2.0, z = 1.
            for bore_deg in (0, 90, 180, 270):
                b = math.radians(bore_deg)
                nodes[nid] = (cx + 2.0 * math.cos(b), cy + 2.0 * math.sin(b), 1.0)
                nid += 1
        nodes[900] = (0.0, 0.0, 1.0)  # unrelated center node
        nodes[901] = (50.0, 50.0, 1.0)  # unrelated far node
        region = {
            "kind": "bolt_circle",
            "center_mm": [0.0, 0.0, 0.0],
            "bcd_mm": 40.0,
            "hole_diam_mm": 4.0,
            "count": 4,
            "start_angle_deg": 45.0,
            "z_min_mm": 0.0,
            "z_max_mm": 2.0,
            "tol_mm": 0.3,
        }
        selected = fea_check.select_nodes(nodes, region)
        self.assertEqual(sorted(selected), list(range(1, 17)))
        self.assertNotIn(900, selected)
        self.assertNotIn(901, selected)

    def test_empty_region_raises(self):
        nodes = {1: (0.0, 0.0, 0.0)}
        region = {
            "kind": "box_region",
            "min_mm": [100.0, 100.0, 100.0],
            "max_mm": [101.0, 101.0, 101.0],
        }
        with self.assertRaises(ValueError):
            fea_check.select_nodes(nodes, region)
        with self.assertRaises(ValueError):
            fea_check.select_nodes(
                nodes,
                {
                    "kind": "bogus",
                    "min_mm": [0.0, 0.0, 0.0],
                    "max_mm": [0.0, 0.0, 0.0],
                },
            )


class LoadTest(unittest.TestCase):
    def test_torque_distribution_conservation(self):
        nodes = {}
        radius = 10.0
        count = 12
        for i in range(count):
            a = 2.0 * math.pi * i / count
            nodes[i + 1] = (
                radius * math.cos(a),
                radius * math.sin(a),
                3.0,
            )
        forces = fea_check.torque_forces(
            nodes, list(nodes), (0.0, 0.0, 0.0), (0.0, 0.0, 1.0), 20.0
        )
        net = [0.0, 0.0, 0.0]
        torque_z = 0.0
        for nid, f in forces.items():
            net[0] += f[0]
            net[1] += f[1]
            net[2] += f[2]
            x, y, z = nodes[nid]
            # (r x F)_z = x*Fy - y*Fx
            torque_z += x * f[1] - y * f[0]
        for component in net:
            self.assertAlmostEqual(component, 0.0, delta=1e-9)
        # 20 N*m == 20000 N*mm, within a millionth.
        self.assertAlmostEqual(torque_z, 20000.0, delta=1.0e-6)

    def test_force_distribution_is_uniform(self):
        nodes = {i: (float(i), 0.0, 0.0) for i in range(1, 5)}
        forces = fea_check.distribute_force(list(nodes), (0.0, 0.0, -100.0))
        for f in forces.values():
            self.assertAlmostEqual(f[2], -25.0, delta=1e-12)


class InpTest(unittest.TestCase):
    def test_generate_calculix_inp(self):
        case = {
            "name": "unit",
            "part_number": "PART-1",
            "material": {
                "e_mpa": 205000.0,
                "nu": 0.29,
                "yield_xy_mpa": 250.0,
                "interlayer_z_mpa": 250.0,
                "density_kg_m3": 7850.0,
            },
        }
        nodes = {i: (float(i), 0.0, 0.0) for i in range(1, 11)}
        elements = [("C3D10", tuple(range(1, 11)))]
        fixed = [1, 2, 3]
        forces = {10: (0.0, 0.0, -100.0)}
        text = fea_check.build_inp(case, nodes, elements, fixed, forces)
        for keyword in (
            "*NODE",
            "*ELEMENT",
            "*MATERIAL",
            "*ELASTIC",
            "*SOLID SECTION",
            "*NSET",
            "*BOUNDARY",
            "*STEP",
            "*STATIC",
            "*CLOAD",
            "*NODE FILE",
            "*EL FILE",
            "*END STEP",
        ):
            self.assertIn(keyword, text)
        # Units: E in MPa and density in tonne/mm^3 (7.85e-9 for steel).
        self.assertIn("205000", text)
        self.assertIn("7.85", text)
        self.assertIn("C3D10", text)
        self.assertIn("10, 3, -100", text)


def _frd_field(value):
    """Formats a float into a 12-character CalculiX FRD field."""
    return f"{value:12.5E}"


def _frd_data(node, values):
    return " -1" + str(node).rjust(10) + "".join(_frd_field(v) for v in values)


def _make_frd(disp, stress):
    lines = [
        "    1C",
        " -4  DISP        4    1",
        " -5  D1          1    2    1    0",
        " -5  D2          1    2    2    0",
        " -5  D3          1    2    3    0",
    ]
    for nid, u in disp.items():
        lines.append(_frd_data(nid, u))
    lines.append(" -3")
    lines.append(" -4  STRESS      7    1")
    for name in ("SXX", "SYY", "SZZ", "SXY", "SYZ", "SZX"):
        lines.append(f" -5  {name:<10}1    4    1    0")
    for nid, s in stress.items():
        lines.append(_frd_data(nid, s))
    lines.append(" -3")
    return "\n".join(lines) + "\n"


class FrdTest(unittest.TestCase):
    def test_parse_frd_stress_and_disp(self):
        disp = {
            1: (1.0, 0.0, 0.0),
            2: (0.0, 3.0, 0.0),
            3: (0.0, 0.0, 2.0),
            4: (0.0, 0.0, 0.0),
        }
        stress = {
            1: (60.0, 0.0, 0.0, 0.0, 0.0, 0.0),
            2: (0.0, 0.0, 30.0, 0.0, 0.0, 0.0),
            3: (0.0, 0.0, -40.0, 0.0, 0.0, 0.0),
            4: (0.0, 0.0, 0.0, 10.0, 0.0, 0.0),
        }
        parsed = fea_check.parse_frd(_make_frd(disp, stress))
        self.assertEqual(len(parsed["disp"]), 4)
        self.assertEqual(len(parsed["stress"]), 4)
        self.assertAlmostEqual(parsed["disp"][2][1], 3.0, delta=1e-9)
        self.assertAlmostEqual(parsed["stress"][2][2], 30.0, delta=1e-9)

        max_disp = max(math.sqrt(sum(c * c for c in u)) for u in parsed["disp"].values())
        self.assertAlmostEqual(max_disp, 3.0, delta=1e-9)

        max_vm = max(fea_check.von_mises(s) for s in parsed["stress"].values())
        self.assertAlmostEqual(max_vm, 60.0, delta=1e-9)

        print_axis = (0.0, 0.0, 1.0)
        max_tension = max(
            0.0,
            max(fea_check.project_stress(s, print_axis) for s in parsed["stress"].values()),
        )
        self.assertAlmostEqual(max_tension, 30.0, delta=1e-9)

        material = {
            "e_mpa": 5500.0,
            "nu": 0.35,
            "yield_xy_mpa": 150.0,
            "interlayer_z_mpa": 60.0,
            "density_kg_m3": 1180.0,
        }
        result = fea_check.assess_strength(max_vm, max_tension, material, 2.0)
        self.assertAlmostEqual(result["sf_xy"], 2.5, delta=1e-9)
        self.assertAlmostEqual(result["sf_z"], 2.0, delta=1e-9)
        self.assertEqual(result["status"], "PASS")

        # WARN when the governing margin is below target but above 1.
        warn = fea_check.assess_strength(60.0, 40.0, material, 2.0)
        self.assertEqual(warn["status"], "WARN")
        # FAIL when any margin is below 1.
        fail = fea_check.assess_strength(200.0, 10.0, material, 2.0)
        self.assertEqual(fail["status"], "FAIL")

    def test_von_mises_matches_closed_form(self):
        # Pure shear: sigma_vm = sqrt(3) * tau.
        self.assertAlmostEqual(
            fea_check.von_mises((0.0, 0.0, 0.0, 10.0, 0.0, 0.0)),
            math.sqrt(3.0) * 10.0,
            delta=1e-12,
        )
        # Uniaxial: sigma_vm = |sigma|.
        self.assertAlmostEqual(
            fea_check.von_mises((50.0, 0.0, 0.0, 0.0, 0.0, 0.0)),
            50.0,
            delta=1e-12,
        )


class MainTest(unittest.TestCase):
    def test_missing_binaries_graceful_exit(self):
        with tempfile.TemporaryDirectory() as tmp:
            with mock.patch.object(fea_check.shutil, "which", return_value=None):
                out = io.StringIO()
                err = io.StringIO()
                with redirect_stdout(out), redirect_stderr(err):
                    code = fea_check.main([tmp])
            self.assertEqual(code, 2)
            text = (out.getvalue() + err.getvalue()).lower()
            self.assertIn("gmsh", text)
            self.assertIn("brew", text)
            self.assertIn("apt", text)
            self.assertNotIn("traceback", text)


@unittest.skipUnless(
    shutil.which("gmsh") and shutil.which("ccx"), "requires gmsh and ccx"
)
class CantileverIntegrationTest(unittest.TestCase):
    def test_cantilever_beam_end_to_end(self):
        gmsh = shutil.which("gmsh")
        with tempfile.TemporaryDirectory() as tmp:
            geo = os.path.join(tmp, "beam.geo")
            step = os.path.join(tmp, "beam.step")
            with open(geo, "w", encoding="utf-8") as f:
                f.write(
                    'SetFactory("OpenCASCADE");\n'
                    "Box(1) = {0, 0, 0, 100, 10, 10};\n"
                )
            subprocess.run(
                [gmsh, geo, "-0", "-format", "step", "-o", step],
                check=True,
                capture_output=True,
                text=True,
            )
            package = os.path.join(tmp, "pkg")
            printable = os.path.join(package, "printable")
            fea_dir = os.path.join(package, "fea")
            os.makedirs(printable)
            os.makedirs(fea_dir)
            shutil.copy(step, os.path.join(printable, "BEAM.step"))
            load_case = {
                "name": "tip_load",
                "part_number": "BEAM",
                "material": {
                    "e_mpa": 205000.0,
                    "nu": 0.29,
                    "yield_xy_mpa": 250.0,
                    "interlayer_z_mpa": 250.0,
                    "density_kg_m3": 7850.0,
                },
                "mesh_size_mm": 2.5,
                "print_z_axis": [0.0, 0.0, 1.0],
                "safety_factor_target": 2.0,
                "fixed": [
                    {
                        "kind": "plane_face",
                        "axis": [1.0, 0.0, 0.0],
                        "offset_mm": 0.0,
                        "tol_mm": 0.1,
                    }
                ],
                "loads": [
                    {
                        "kind": "force",
                        "region": {
                            "kind": "plane_face",
                            "axis": [1.0, 0.0, 0.0],
                            "offset_mm": 100.0,
                            "tol_mm": 0.1,
                        },
                        "force_n": [0.0, 0.0, -100.0],
                    }
                ],
            }
            with open(
                os.path.join(fea_dir, "load-cases.json"), "w", encoding="utf-8"
            ) as f:
                json.dump(
                    {
                        "schema": "gmlewis/cad/fea-load-cases@1",
                        "load_cases": [load_case],
                    },
                    f,
                )
            report = os.path.join(tmp, "report.json")
            code = fea_check.main([package, "--json-out", report])
            self.assertEqual(code, 0)
            with open(report, encoding="utf-8") as f:
                data = json.load(f)
            result = data["results"][0]
            # Euler-Bernoulli: F L^3 / (3 E I) = 0.195 mm for 100x10x10 mm.
            self.assertAlmostEqual(result["max_disp_mm"], 0.195, delta=0.195 * 0.15)


if __name__ == "__main__":
    unittest.main()
