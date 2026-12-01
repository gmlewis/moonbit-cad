#!/usr/bin/env python3
"""Unit tests for scripts/simulate_mjcf.py and scripts/simulate.sh.

Builds two tiny inline MJCF models:

* a low, wide table-like slab that stays put under gravity (balance passes),
* a tall, thin broomstick that topples over (balance fails).

Both have a free root body, a couple of child bodies, and a floor plane.
The tests exercise both the Python API and the command-line wrapper, and run
offline in seconds. Skipped entirely when MuJoCo is unavailable.
"""

from __future__ import annotations

import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

try:
    import mujoco  # noqa: F401
    HAS_MUJOCO = True
except ImportError:
    HAS_MUJOCO = False

ROOT = Path(__file__).resolve().parent.parent
if str(ROOT / "scripts") not in sys.path:
    sys.path.insert(0, str(ROOT / "scripts"))

STABLE_XML = """
<mujoco>
  <option timestep="0.004" gravity="0 0 -9.81"/>
  <worldbody>
    <geom name="floor" type="plane" size="5 5 0.1" condim="3" friction="1.0 0.005 0.0001"/>
    <body name="pelvis" pos="0 0 0.09">
      <freejoint name="root"/>
      <geom name="hips" type="box" size="0.30 0.15 0.09" mass="8.0" rgba="0.7 0.3 0.3 1"/>
      <body name="torso" pos="0 0 0.19">
        <geom name="chest" type="box" size="0.12 0.10 0.10" mass="4.0" rgba="0.3 0.3 0.7 1"/>
      </body>
    </body>
  </worldbody>
  <keyframe>
    <key name="home" qpos="0 0 0.09 1 0 0 0"/>
  </keyframe>
</mujoco>
"""

UNSTABLE_XML = """
<mujoco>
  <option timestep="0.004" gravity="0 0 -9.81"/>
  <worldbody>
    <geom name="floor" type="plane" size="5 5 0.1" condim="3" friction="1.0 0.005 0.0001"/>
    <body name="pelvis" pos="0 0 0.55">
      <freejoint name="root"/>
      <geom name="foot" type="box" size="0.015 0.015 0.55" mass="1.0" rgba="0.7 0.3 0.3 1"/>
      <body name="torso" pos="0 0 0.35">
        <geom name="chest" type="box" size="0.04 0.04 0.32" mass="2.0" rgba="0.3 0.3 0.7 1"/>
      </body>
    </body>
  </worldbody>
  <keyframe>
    <key name="home" qpos="0 0 0.55 0.9981 0 0.0611 0"/>
  </keyframe>
</mujoco>
"""


@unittest.skipUnless(HAS_MUJOCO, "mujoco is not installed")
class BalanceCheckTest(unittest.TestCase):
    def test_stable_model_passes(self):
        import simulate_mjcf

        model = mujoco.MjModel.from_xml_string(STABLE_XML)
        data = mujoco.MjData(model)
        results = simulate_mjcf.check_balance(model, data, 250)
        self.assertEqual(len(results), 1)
        self.assertTrue(results[0].ok, f"expected pass, got {results[0]}")
        self.assertGreaterEqual(results[0].min_z, 0.8 * results[0].z0)
        self.assertLessEqual(results[0].max_pitch_deg, 25.0)

    def test_unstable_model_fails(self):
        import simulate_mjcf

        model = mujoco.MjModel.from_xml_string(UNSTABLE_XML)
        data = mujoco.MjData(model)
        results = simulate_mjcf.check_balance(model, data, 250)
        self.assertEqual(len(results), 1)
        self.assertFalse(results[0].ok, f"expected failure, got {results[0]}")
        # It must have toppled past the pitch gate, not merely drifted.
        self.assertGreater(results[0].max_pitch_deg, 25.0)

    def test_cli_exit_codes_and_traj_csv(self):
        with tempfile.TemporaryDirectory() as tmp:
            stable = Path(tmp) / "stable.xml"
            unstable = Path(tmp) / "unstable.xml"
            stable.write_text(STABLE_XML)
            unstable.write_text(UNSTABLE_XML)
            script = ROOT / "scripts" / "simulate_mjcf.py"

            ok = subprocess.run(
                [sys.executable, str(script), str(stable), "--steps", "100"],
                capture_output=True,
                text=True,
            )
            self.assertEqual(ok.returncode, 0, ok.stdout + ok.stderr)
            self.assertIn("PASS", ok.stdout)

            bad = subprocess.run(
                [sys.executable, str(script), str(unstable), "--steps", "250"],
                capture_output=True,
                text=True,
            )
            self.assertEqual(bad.returncode, 1, bad.stdout + bad.stderr)
            self.assertIn("FAIL", bad.stdout)

            lax = subprocess.run(
                [sys.executable, str(script), str(unstable), "--steps", "50",
                 "--no-check-balance"],
                capture_output=True,
                text=True,
            )
            self.assertEqual(lax.returncode, 0, lax.stdout + lax.stderr)

            traj = Path(tmp) / "traj.csv"
            out = subprocess.run(
                [sys.executable, str(script), str(stable), "--steps", "25",
                 "--traj", str(traj)],
                capture_output=True,
                text=True,
            )
            self.assertEqual(out.returncode, 0, out.stdout + out.stderr)
            lines = traj.read_text().strip().splitlines()
            header = lines[0].split(",")
            self.assertEqual(header[:6], ["t", "com_x", "com_y", "com_z", "roll_deg", "pitch_deg"])
            self.assertTrue(header[6].startswith("qpos_"))
            self.assertEqual(len(lines), 26)  # header + 25 steps
            for row in lines[1:]:
                fields = row.split(",")
                for value in fields:
                    float(value)  # must parse as a float


if __name__ == "__main__":
    unittest.main()
