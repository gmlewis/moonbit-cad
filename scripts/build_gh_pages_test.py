#!/usr/bin/env python3
"""Unit tests for scripts/build_gh_pages.py two-tier caching and hashing."""

from __future__ import annotations

import json
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

SCRIPTS_DIR = Path(__file__).resolve().parent
if str(SCRIPTS_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPTS_DIR))

import build_gh_pages as bgp  # noqa: E402


STEP_TEMPLATE = """\
ISO-10303-21;
HEADER;
FILE_DESCRIPTION(('MoonBit STEP'),'2;1');
FILE_NAME('assembly.step','{timestamp}',('author'),('org'),'{version}','{cmd}','');
FILE_SCHEMA(('AP214'));
ENDSEC;
DATA;
#1 = CARTESIAN_POINT('',({coords}));
ENDSEC;
END-ISO-10303-21;
"""


def _write(path: Path, text: str) -> Path:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8")
    return path


def _make_fake_workspace(root: Path) -> tuple[Path, Path]:
    """Create a minimal fake moon.work workspace with cad repo + sibling step repo."""
    cad_repo = root / "moonbit-cad"
    step_repo = root / "moonbit-step"

    _write(
        cad_repo / "moon.work",
        'members = [\n  ".",\n  "../moonbit-step",\n]\n',
    )
    _write(
        cad_repo / "moon.mod",
        'name = "gmlewis/cad"\nversion = "0.2.38"\n',
    )
    _write(
        cad_repo / "moon.pkg",
        'import {\n  "gmlewis/step/cad" @step_cad,\n}\n\nimport {\n  "gmlewis/step/testonly",\n} for "test"\n',
    )
    _write(cad_repo / "cad.mbt", "pub fn version() -> Int { 1 }\n")
    _write(cad_repo / "cad_test.mbt", "test { assert_eq(1, 1) }\n")
    _write(cad_repo / "cad_wbtest.mbt", "test { assert_eq(1, 1) }\n")
    _write(cad_repo / "pkg.generated.mbti", "package \"gmlewis/cad\"\n")
    _write(cad_repo / "README.md", "# cad\n")

    _write(
        step_repo / "moon.mod",
        'name = "gmlewis/step"\nversion = "0.2.28"\n',
    )
    _write(step_repo / "cad" / "moon.pkg", "import {\n}\n")
    _write(step_repo / "cad" / "solid.mbt", "pub fn box() -> Int { 42 }\n")
    _write(step_repo / "cad" / "solid_test.mbt", "test { assert_eq(42, 42) }\n")
    _write(step_repo / "testonly" / "moon.pkg", "import {\n}\n")
    _write(step_repo / "testonly" / "helper.mbt", "pub fn unused() -> Int { 0 }\n")

    # Pipeline & template scripts
    _write(cad_repo / "build-part.sh", "#!/usr/bin/env bash\nexit 0\n")
    _write(cad_repo / "examples" / "run-example.sh", "#!/usr/bin/env bash\nexit 0\n")
    _write(cad_repo / "scripts" / "step_to_glb.py", "# step_to_glb\n")
    _write(cad_repo / "scripts" / "render_views.py", "# render_views\n")
    _write(cad_repo / "scripts" / "check_explode.py", "# check_explode\n")
    _write(cad_repo / "scripts" / "explode_plan" / "main.mbt", "fn main { () }\n")
    _write(cad_repo / "scripts" / "explode_plan" / "main_test.mbt", "test { () }\n")
    _write(cad_repo / "scripts" / "md-view.css", "body { margin: 0; }\n")
    _write(cad_repo / "scripts" / "viewer.js", "// viewer\n")
    _write(cad_repo / "scripts" / "build_gh_pages.py", "# build_gh_pages\n")

    # Example 01 (with cmd/ subpackage)
    ex1 = cad_repo / "examples" / "01-demo-wheel"
    _write(
        ex1 / "moon.pkg",
        'import {\n  "gmlewis/cad",\n}\n',
    )
    _write(ex1 / "wheel.mbt", "pub fn build() -> Int { 1 }\n")
    _write(ex1 / "wheel_test.mbt", "test { assert_eq(1, 1) }\n")
    _write(ex1 / "README.md", "# Demo Wheel\n\nA demo wheel assembly.\n")
    _write(
        ex1 / "cmd" / "moon.pkg",
        'import {\n  "gmlewis/cad/examples/01-demo-wheel" @wheel,\n}\n',
    )
    _write(ex1 / "cmd" / "main.mbt", "fn main { ignore(@wheel.build()) }\n")

    return cad_repo, step_repo


class TestHashStepData(unittest.TestCase):
    def test_ignores_header_and_detects_data_change(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            p1 = Path(td) / "a.step"
            p2 = Path(td) / "b.step"
            p3 = Path(td) / "c.step"
            p1.write_text(
                STEP_TEMPLATE.format(
                    timestamp="2026-01-01T00:00:00",
                    version="0.1.0",
                    cmd="MOONBIT_STEP_COMMAND=foo",
                    coords="0.0,0.0,0.0",
                ),
                encoding="utf-8",
            )
            p2.write_text(
                STEP_TEMPLATE.format(
                    timestamp="2026-12-02T12:34:56",
                    version="0.2.38",
                    cmd="MOONBIT_STEP_COMMAND=bar",
                    coords="0.0,0.0,0.0",
                ),
                encoding="utf-8",
            )
            p3.write_text(
                STEP_TEMPLATE.format(
                    timestamp="2026-12-02T12:34:56",
                    version="0.2.38",
                    cmd="MOONBIT_STEP_COMMAND=bar",
                    coords="1.0,2.0,3.0",
                ),
                encoding="utf-8",
            )

            self.assertEqual(bgp.hash_step_data(p1), bgp.hash_step_data(p2))
            self.assertNotEqual(bgp.hash_step_data(p1), bgp.hash_step_data(p3))

    def test_fallback_when_no_data_line(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            p1 = Path(td) / "plain1.step"
            p2 = Path(td) / "plain2.step"
            p1.write_text("no data marker here A\n", encoding="utf-8")
            p2.write_text("no data marker here B\n", encoding="utf-8")
            self.assertNotEqual(bgp.hash_step_data(p1), bgp.hash_step_data(p2))


class TestCollectExampleSourceFiles(unittest.TestCase):
    def test_resolves_transitive_workspace_imports_and_excludes_tests(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            cad_repo, step_repo = _make_fake_workspace(Path(td))
            ex1 = cad_repo / "examples" / "01-demo-wheel"
            files = set(bgp.collect_example_source_files(cad_repo, ex1))

            # Included: example, cmd, cad root, transitive sibling step/cad, moon.mod, pipeline scripts
            self.assertIn((ex1 / "wheel.mbt").resolve(), files)
            self.assertIn((ex1 / "cmd" / "main.mbt").resolve(), files)
            self.assertIn((cad_repo / "cad.mbt").resolve(), files)
            self.assertIn((cad_repo / "moon.mod").resolve(), files)
            self.assertIn((step_repo / "cad" / "solid.mbt").resolve(), files)
            self.assertIn((step_repo / "moon.mod").resolve(), files)
            self.assertIn((cad_repo / "build-part.sh").resolve(), files)
            self.assertIn((cad_repo / "scripts" / "explode_plan" / "main.mbt").resolve(), files)

            # Excluded: *_test.mbt, *_wbtest.mbt, *.md, pkg.generated.mbti, test-only imports
            self.assertNotIn((ex1 / "wheel_test.mbt").resolve(), files)
            self.assertNotIn((cad_repo / "cad_test.mbt").resolve(), files)
            self.assertNotIn((cad_repo / "cad_wbtest.mbt").resolve(), files)
            self.assertNotIn((cad_repo / "pkg.generated.mbti").resolve(), files)
            self.assertNotIn((cad_repo / "README.md").resolve(), files)
            self.assertNotIn((step_repo / "cad" / "solid_test.mbt").resolve(), files)
            self.assertNotIn((step_repo / "testonly" / "helper.mbt").resolve(), files)
            self.assertNotIn((cad_repo / "scripts" / "explode_plan" / "main_test.mbt").resolve(), files)


class TestTwoTierCaching(unittest.TestCase):
    def _make_fake_subprocess(
        self,
        cad_repo: Path,
        step_coords: list[str],
        recorded_cmds: list[list[str]],
    ):
        """Return a mock subprocess.run side_effect that simulates build-part.sh & pandoc."""
        def _fake_run(cmd, cwd=None, check=False, **kwargs):
            recorded_cmds.append(list(cmd))
            if cmd[0] == "moon":
                return mock.Mock(returncode=0)
            if cmd[0] == "./build-part.sh":
                prefix = cmd[1]
                build_dir = cad_repo / "build" / prefix
                build_dir.mkdir(parents=True, exist_ok=True)
                if "--post-only" not in cmd:
                    _write(build_dir / "START-HERE.md", f"# Example {prefix}\n\nGenerated docs.\n")
                    _write(
                        build_dir / "assembly.step",
                        STEP_TEMPLATE.format(
                            timestamp="2026-12-02T00:00:00",
                            version="0.2.38",
                            cmd="test",
                            coords=step_coords[0],
                        ),
                    )
                if "--generate-only" not in cmd:
                    _write(build_dir / "assembly.glb", f"GLB:{step_coords[0]}")
                    _write(build_dir / "explode.json", '{"parts": []}\n')
                    _write(build_dir / "views" / "iso.png", f"PNG:{step_coords[0]}")
                return mock.Mock(returncode=0)
            if cmd[0] == "pandoc":
                out_idx = cmd.index("-o") + 1
                out_html = Path(cmd[out_idx])
                out_html.parent.mkdir(parents=True, exist_ok=True)
                out_html.write_text(
                    "<!doctype html><html><body><h1>Rendered</h1></body></html>",
                    encoding="utf-8",
                )
                return mock.Mock(returncode=0)
            raise AssertionError(f"Unexpected subprocess command: {cmd}")

        return _fake_run

    def test_tier1_tier2_tier3_and_api_preservation(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            root = Path(td)
            cad_repo, _ = _make_fake_workspace(root)
            site_dir = cad_repo / "_site"
            cache_dir = root / "remote-cache"
            tool_versions = {"solidcraft-cli": "1.0.0", "occt": "/usr/bin/DRAWEXE"}

            # Pre-populate cache_dir/api to verify api/ preservation.
            _write(cache_dir / "api" / "cad" / "index.html", "<html>api docs</html>")

            # 1) Cold build (Tier 3) into cache_dir
            cmds: list[list[str]] = []
            coords = ["0.0,0.0,0.0"]
            with (
                mock.patch.object(bgp, "get_repo_root", return_value=cad_repo),
                mock.patch.object(bgp, "get_tool_versions", return_value=tool_versions),
                mock.patch.object(bgp.subprocess, "run", side_effect=self._make_fake_subprocess(cad_repo, coords, cmds)),
            ):
                rc = bgp.main(["--out", str(cache_dir), "--jobs", "1"])
            self.assertEqual(rc, 0)
            self.assertTrue((cache_dir / "manifest.json").is_file())
            self.assertTrue((cache_dir / "examples" / "01-demo-wheel" / "index.html").is_file())
            self.assertTrue((cache_dir / "examples" / "01-demo-wheel" / "assembly.glb").is_file())
            self.assertTrue((cache_dir / "api" / "cad" / "index.html").is_file())
            self.assertTrue(any(c[0] == "moon" for c in cmds))
            self.assertTrue(any(c[0] == "./build-part.sh" and "--no-html" in c for c in cmds))

            # 2) Tier 1 cache hit: nothing changed -> skips moon build & build-part.sh completely!
            cmds.clear()
            with (
                mock.patch.object(bgp, "get_repo_root", return_value=cad_repo),
                mock.patch.object(bgp, "get_tool_versions", return_value=tool_versions),
                mock.patch.object(bgp.subprocess, "run", side_effect=self._make_fake_subprocess(cad_repo, coords, cmds)),
            ):
                rc = bgp.main(["--out", str(site_dir), "--cache-from", str(cache_dir), "--jobs", "1"])
            self.assertEqual(rc, 0)
            self.assertEqual(cmds, [], f"Tier 1 should not run any subprocesses, ran: {cmds}")
            self.assertTrue((site_dir / "examples" / "01-demo-wheel" / "index.html").is_file())
            self.assertEqual(
                (site_dir / "examples" / "01-demo-wheel" / "assembly.glb").read_text(encoding="utf-8"),
                "GLB:0.0,0.0,0.0",
            )
            # api/ was copied from cache_dir into site_dir!
            self.assertTrue((site_dir / "api" / "cad" / "index.html").is_file())

            # Add a stale example directory under site_dir/examples/ to ensure it's cleaned up
            # while site_dir/api/ is preserved.
            _write(site_dir / "examples" / "99-stale" / "index.html", "stale")

            # 3) Tier 2 geometry reuse: edit source code (e.g. comment/doc change), STEP DATA unchanged
            _write(
                cad_repo / "examples" / "01-demo-wheel" / "wheel.mbt",
                "// updated doc comment\npub fn build() -> Int { 1 }\n",
            )
            # Also test same-directory cache (--cache-from site_dir --out site_dir)
            cmds.clear()
            with (
                mock.patch.object(bgp, "get_repo_root", return_value=cad_repo),
                mock.patch.object(bgp, "get_tool_versions", return_value=tool_versions),
                mock.patch.object(bgp.subprocess, "run", side_effect=self._make_fake_subprocess(cad_repo, coords, cmds)),
            ):
                rc = bgp.main(["--out", str(site_dir), "--cache-from", str(site_dir), "--jobs", "1"])
            self.assertEqual(rc, 0)
            # Should have run moon build, ./build-part.sh 01 --generate-only, and pandoc; NOT --post-only!
            self.assertTrue(
                any(
                    c[:3] == ["moon", "build", "--release"]
                    and any(t.startswith("examples/01-demo-wheel") for t in c[3:])
                    for c in cmds
                )
            )
            self.assertTrue(any(c == ["./build-part.sh", "01", "--generate-only"] for c in cmds))
            self.assertFalse(any("--post-only" in c for c in cmds))
            self.assertTrue(any(c[0] == "pandoc" for c in cmds))
            # Stale example removed, api/ preserved!
            self.assertFalse((site_dir / "examples" / "99-stale").exists())
            self.assertTrue((site_dir / "api" / "cad" / "index.html").is_file())

            manifest_after_t2 = json.loads((site_dir / "manifest.json").read_text(encoding="utf-8"))
            old_geom_hash = manifest_after_t2["examples"]["01-demo-wheel"]["geometry_hash"]

            # 4) Tier 3 geometry change: edit source AND change STEP DATA coordinates
            _write(
                cad_repo / "examples" / "01-demo-wheel" / "wheel.mbt",
                "// geometry changed\npub fn build() -> Int { 2 }\n",
            )
            coords[0] = "9.0,8.0,7.0"
            cmds.clear()
            with (
                mock.patch.object(bgp, "get_repo_root", return_value=cad_repo),
                mock.patch.object(bgp, "get_tool_versions", return_value=tool_versions),
                mock.patch.object(bgp.subprocess, "run", side_effect=self._make_fake_subprocess(cad_repo, coords, cmds)),
            ):
                rc = bgp.main(["--out", str(site_dir), "--cache-from", str(site_dir), "--jobs", "1"])
            self.assertEqual(rc, 0)
            self.assertTrue(any(c == ["./build-part.sh", "01", "--generate-only"] for c in cmds))
            self.assertTrue(any(c[0] == "./build-part.sh" and "--post-only" in c and "--no-html" in c for c in cmds))
            self.assertEqual(
                (site_dir / "examples" / "01-demo-wheel" / "assembly.glb").read_text(encoding="utf-8"),
                "GLB:9.0,8.0,7.0",
            )
            manifest_after_t3 = json.loads((site_dir / "manifest.json").read_text(encoding="utf-8"))
            new_geom_hash = manifest_after_t3["examples"]["01-demo-wheel"]["geometry_hash"]
            self.assertNotEqual(old_geom_hash, new_geom_hash)
            self.assertTrue((site_dir / "api" / "cad" / "index.html").is_file())


if __name__ == "__main__":
    unittest.main()
