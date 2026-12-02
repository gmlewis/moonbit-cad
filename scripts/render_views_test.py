#!/usr/bin/env python3
"""Unit tests for scripts/render_views.py."""

from __future__ import annotations

import os
import stat
import subprocess
import tempfile
import textwrap
import time
import unittest
from pathlib import Path

SCRIPT = Path(__file__).resolve().parent / "render_views.py"


def make_fake_solidcraft(
    bin_dir: Path,
    *,
    delay: float = 0.0,
    fail_view: str | None = None,
) -> Path:
    """Write an executable fake solidcraft-cli script into bin_dir."""
    tool = bin_dir / "solidcraft-cli"
    script = textwrap.dedent(
        f"""\
        #!/usr/bin/env python3
        import argparse
        import sys
        import time
        from pathlib import Path

        parser = argparse.ArgumentParser()
        parser.add_argument("subcmd")
        parser.add_argument("--in", dest="inp", required=True)
        parser.add_argument("--out", dest="out", required=True)
        parser.add_argument("--view", required=True)
        parser.add_argument("--no-grid", action="store_true")
        parser.add_argument("--no-axes", action="store_true")
        parser.add_argument("--width", type=int, required=True)
        parser.add_argument("--height", type=int, required=True)
        args = parser.parse_args()

        delay = {delay!r}
        if delay > 0:
            time.sleep(delay)

        fail_view = {fail_view!r}
        if fail_view is not None and args.view == fail_view:
            print(f"simulated failure for {{args.view}}", file=sys.stderr)
            sys.exit(1)

        out = Path(args.out)
        out.parent.mkdir(parents=True, exist_ok=True)
        out.write_bytes(
            f"PNG:{{Path(args.inp).name}}:{{args.view}}:{{args.width}}x{{args.height}}".encode()
        )
        """
    )
    tool.write_text(script, encoding="utf-8")
    tool.chmod(tool.stat().st_mode | stat.S_IXUSR | stat.S_IXGRP | stat.S_IXOTH)
    return tool


class RenderViewsTest(unittest.TestCase):
    def _run_render(
        self,
        build_dir: Path,
        bin_dir: Path | None,
        *extra_args: str,
    ) -> subprocess.CompletedProcess[str]:
        env = os.environ.copy()
        if bin_dir is not None:
            env["PATH"] = f"{bin_dir}{os.pathsep}{env.get('PATH', '')}"
        else:
            env["PATH"] = ""
        return subprocess.run(
            [str(SCRIPT), str(build_dir), *extra_args],
            capture_output=True,
            text=True,
            env=env,
            check=False,
        )

    def test_parallel_five_views(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            bin_dir = root / "bin"
            bin_dir.mkdir()
            make_fake_solidcraft(bin_dir, delay=0.15)

            build_dir = root / "build"
            build_dir.mkdir()
            (build_dir / "assembly.step").write_text("ISO-10303-21;\n", encoding="utf-8")
            (build_dir / "exploded.step").write_text("ISO-10303-21;\n", encoding="utf-8")

            start = time.monotonic()
            proc = self._run_render(build_dir, bin_dir, "--jobs", "5")
            elapsed = time.monotonic() - start

            self.assertEqual(proc.returncode, 0, msg=proc.stderr)
            views_dir = build_dir / "views"
            expected = {
                "iso.png": b"PNG:assembly.step:iso:1024x768",
                "front.png": b"PNG:assembly.step:front:1024x768",
                "left.png": b"PNG:assembly.step:left:1024x768",
                "top.png": b"PNG:assembly.step:top:1024x768",
                "exploded.png": b"PNG:exploded.step:iso:1024x768",
            }
            for filename, content in expected.items():
                path = views_dir / filename
                self.assertTrue(path.is_file(), msg=f"missing {filename}")
                self.assertEqual(path.read_bytes(), content)
            self.assertEqual(list(views_dir.glob("*.tmp")), [])
            # 5 views * 0.15s serially would be >= 0.75s; parallel should be well under.
            self.assertLess(elapsed, 0.70, msg=f"expected parallel speedup, took {elapsed:.2f}s")

    def test_jobs_one(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            bin_dir = root / "bin"
            bin_dir.mkdir()
            make_fake_solidcraft(bin_dir)

            build_dir = root / "build"
            build_dir.mkdir()
            (build_dir / "assembly.step").write_text("ISO-10303-21;\n", encoding="utf-8")
            (build_dir / "exploded.step").write_text("ISO-10303-21;\n", encoding="utf-8")

            proc = self._run_render(build_dir, bin_dir, "--jobs", "1")
            self.assertEqual(proc.returncode, 0, msg=proc.stderr)
            views_dir = build_dir / "views"
            for name in ("iso.png", "front.png", "left.png", "top.png", "exploded.png"):
                self.assertTrue((views_dir / name).is_file(), msg=f"missing {name}")

    def test_skips_exploded_when_absent(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            bin_dir = root / "bin"
            bin_dir.mkdir()
            make_fake_solidcraft(bin_dir)

            build_dir = root / "build"
            build_dir.mkdir()
            (build_dir / "assembly.step").write_text("ISO-10303-21;\n", encoding="utf-8")

            proc = self._run_render(build_dir, bin_dir, "--jobs", "4")
            self.assertEqual(proc.returncode, 0, msg=proc.stderr)
            self.assertIn("skipping the exploded render", proc.stderr)
            views_dir = build_dir / "views"
            for name in ("iso.png", "front.png", "left.png", "top.png"):
                self.assertTrue((views_dir / name).is_file(), msg=f"missing {name}")
            self.assertFalse((views_dir / "exploded.png").exists())

    def test_single_view_failure_graceful(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            bin_dir = root / "bin"
            bin_dir.mkdir()
            make_fake_solidcraft(bin_dir, fail_view="left")

            build_dir = root / "build"
            build_dir.mkdir()
            (build_dir / "assembly.step").write_text("ISO-10303-21;\n", encoding="utf-8")
            (build_dir / "exploded.step").write_text("ISO-10303-21;\n", encoding="utf-8")

            proc = self._run_render(build_dir, bin_dir, "--jobs", "5")
            self.assertEqual(proc.returncode, 0, msg=proc.stderr)
            self.assertIn("warning: left render failed", proc.stderr)
            views_dir = build_dir / "views"
            for name in ("iso.png", "front.png", "top.png", "exploded.png"):
                self.assertTrue((views_dir / name).is_file(), msg=f"missing {name}")
            self.assertFalse((views_dir / "left.png").exists())
            self.assertEqual(list(views_dir.glob("*.tmp")), [])


if __name__ == "__main__":
    unittest.main()
