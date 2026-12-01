#!/usr/bin/env python3
"""Unit tests for the print-settings (`maker=...`) handling in scripts/step_to_3mf.py.

Uses an inline STEP fixture (no OCCT needed) and a synthetic one-triangle
binary STL to exercise the full pipeline: header parse -> build_provenance ->
binary_stl_to_3mf -> postprocess_3mf -> 3MF zip inspection.
"""

import contextlib
import io
import json
import struct
import sys
import tempfile
import unittest
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
if str(ROOT / "scripts") not in sys.path:
    sys.path.insert(0, str(ROOT / "scripts"))

import step_to_3mf  # noqa: E402
import export_printable_meshes  # noqa: E402

SETTINGS_LINE = (
    "maker=test bracket; layer_height_mm=0.20; infill_pct=20;"
    " support=tree; nozzle_mm=0.4"
)
EXPECTED_SETTINGS = {
    "maker": "test bracket",
    "layer_height_mm": "0.20",
    "infill_pct": "20",
    "support": "tree",
    "nozzle_mm": "0.4",
}


def step_fixture(with_settings: bool) -> str:
    comment = f"/* {SETTINGS_LINE} */\n" if with_settings else ""
    return (
        "ISO-10303-21;\n"
        "HEADER;\n"
        + comment
        + "FILE_DESCRIPTION(('unit test'), '2;1');\n"
        "FILE_NAME('part.step', '2026-12-01T00:00:00', (''), (''), 'gmlewis/cad', '', '');\n"
        "FILE_SCHEMA(('AUTOMOTIVE_DESIGN { 1 0 10303 214 1 1 1 1 }'));\n"
        "ENDSEC;\n"
        "DATA;\n"
        "ENDSEC;\n"
        "END-ISO-10303-21;\n"
    )


def write_triangle_stl(path: Path) -> None:
    tri = struct.pack("<12fH", 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 10.0, 0.0, 0.0, 0.0, 10.0, 0.0, 0)
    path.write_bytes(b"\0" * 80 + struct.pack("<I", 1) + tri)


def build_3mf(tmp: Path, with_settings: bool) -> tuple[Path, Path, Path]:
    step = tmp / "part.step"
    step.write_text(step_fixture(with_settings), encoding="utf-8")
    stl = tmp / "part.stl"
    write_triangle_stl(stl)
    three_mf = tmp / "part.3mf"
    step_to_3mf.binary_stl_to_3mf(stl, three_mf, "part")
    prov = step_to_3mf.build_provenance(
        step,
        tool_name="occt (unit test)",
        quality="unit-test",
        lay_flat=False,
        repo_dir=tmp,
    )
    step_to_3mf.postprocess_3mf(three_mf, prov)
    return step, three_mf, tmp / "inspect-out.json"


class PrintSettingsParseTest(unittest.TestCase):
    def test_parse_step_header_extracts_settings(self):
        with tempfile.TemporaryDirectory() as tmp:
            step = Path(tmp) / "part.step"
            step.write_text(step_fixture(True), encoding="utf-8")
            meta = step_to_3mf.parse_step_header(step)
        self.assertEqual(meta.get("print_settings"), EXPECTED_SETTINGS)
        # The same values are folded into parameters so --inspect shows them too.
        self.assertEqual(meta["parameters"]["layer_height_mm"], "0.20")
        self.assertEqual(meta["parameters"]["maker"], "test bracket")

    def test_parse_step_header_without_settings(self):
        with tempfile.TemporaryDirectory() as tmp:
            step = Path(tmp) / "part.step"
            step.write_text(step_fixture(False), encoding="utf-8")
            meta = step_to_3mf.parse_step_header(step)
        self.assertNotIn("print_settings", meta)
        params = meta.get("parameters", {})
        self.assertNotIn("layer_height_mm", params)


class PrintSettingsThreeMfTest(unittest.TestCase):
    def test_metadata_and_provenance_round_trip(self):
        with tempfile.TemporaryDirectory() as tmp_str:
            tmp = Path(tmp_str)
            _, three_mf, _ = build_3mf(tmp, with_settings=True)
            with zipfile.ZipFile(three_mf) as zf:
                names = zf.namelist()
                model_name = next(
                    n for n in names if n.lower().endswith("3dmodel.model")
                )
                model_xml = zf.read(model_name).decode("utf-8")
                self.assertIn('<metadata name="CadMaker">test bracket</metadata>', model_xml)
                self.assertIn('<metadata name="CadLayerHeightMm">0.20</metadata>', model_xml)
                self.assertIn('<metadata name="CadInfillPct">20</metadata>', model_xml)
                self.assertIn('<metadata name="CadSupport">tree</metadata>', model_xml)
                self.assertIn('<metadata name="CadNozzleMm">0.4</metadata>', model_xml)
                prov = json.loads(zf.read("Metadata/provenance.json"))
        self.assertEqual(prov["print_settings"], EXPECTED_SETTINGS)
        self.assertEqual(prov["parameters"]["infill_pct"], "20")

    def test_missing_settings_omit_metadata(self):
        with tempfile.TemporaryDirectory() as tmp_str:
            tmp = Path(tmp_str)
            _, three_mf, _ = build_3mf(tmp, with_settings=False)
            with zipfile.ZipFile(three_mf) as zf:
                names = zf.namelist()
                model_name = next(
                    n for n in names if n.lower().endswith("3dmodel.model")
                )
                model_xml = zf.read(model_name).decode("utf-8")
                self.assertNotIn("CadLayerHeightMm", model_xml)
                self.assertNotIn("CadMaker", model_xml)
                prov = json.loads(zf.read("Metadata/provenance.json"))
        self.assertNotIn("print_settings", prov)

    def test_inspect_prints_print_settings(self):
        with tempfile.TemporaryDirectory() as tmp_str:
            tmp = Path(tmp_str)
            _, three_mf, _ = build_3mf(tmp, with_settings=True)
            buf = io.StringIO()
            with contextlib.redirect_stdout(buf):
                rc = step_to_3mf.inspect_3mf(three_mf)
            self.assertEqual(rc, 0)
            out = buf.getvalue()
            self.assertIn('"print_settings"', out)
            self.assertIn('"layer_height_mm": "0.20"', out)


class ExportMeshesPathTest(unittest.TestCase):
    """The --3mf path (scripts/export_printable_meshes.py) sees the same header."""

    def test_parse_step_header_extracts_settings(self):
        with tempfile.TemporaryDirectory() as tmp:
            step = Path(tmp) / "part.step"
            step.write_text(step_fixture(True), encoding="utf-8")
            meta = export_printable_meshes._parse_step_header(step)
        self.assertEqual(meta.get("print_settings"), EXPECTED_SETTINGS)
        self.assertEqual(meta["parameters"]["infill_pct"], "20")

    def test_build_provenance_surfaces_print_settings(self):
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            step = tmp_path / "part.step"
            step.write_text(step_fixture(True), encoding="utf-8")
            prov = export_printable_meshes.build_provenance(
                step, quality="fine", build_dir=tmp_path
            )
        self.assertEqual(prov.get("print_settings"), EXPECTED_SETTINGS)
        self.assertEqual(prov["parameters"]["nozzle_mm"], "0.4")


if __name__ == "__main__":
    unittest.main()
