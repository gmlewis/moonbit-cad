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

import json
import math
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

ACTUATED_BOT_XML = """
<mujoco>
  <option timestep="0.005" gravity="0 0 -9.81"/>
  <worldbody>
    <geom name="floor" type="plane" size="5 5 0.1" condim="3" friction="1.0 0.005 0.0001"/>
    <body name="chassis" pos="0 0 0.08">
      <freejoint name="root"/>
      <geom name="body" type="box" size="0.25 0.18 0.08" mass="6.0"/>
      <body name="leg_left" pos="0 0.22 0.04">
        <joint name="hip_left" type="hinge" axis="0 1 0" range="-1.5 1.5" armature="0.05" damping="0.5"/>
        <geom name="limb_l" type="capsule" fromto="0 0 0 0 0 -0.06" size="0.025" mass="0.5"/>
      </body>
      <body name="leg_right" pos="0 -0.22 0.04">
        <joint name="hip_right" type="hinge" axis="0 1 0" range="-1.5 1.5" armature="0.05" damping="0.5"/>
        <geom name="limb_r" type="capsule" fromto="0 0 0 0 0 -0.06" size="0.025" mass="0.5"/>
      </body>
    </body>
  </worldbody>
  <actuator>
    <position name="hip_left_act" joint="hip_left" kp="10" kv="1" ctrlrange="-1.5 1.5"/>
    <position name="hip_right_act" joint="hip_right" kp="10" kv="1" ctrlrange="-1.5 1.5"/>
  </actuator>
  <keyframe>
    <key name="home" qpos="0 0 0.08 1 0 0 0 0 0"/>
  </keyframe>
</mujoco>
"""

SAMPLE_MOTIONS = {
    "schema": "gmlewis/step/motions@1",
    "component": "test_bot",
    "motions": [
        {
            "name": "walk",
            "label": "Walk",
            "description": "Cyclic alternating hip swing",
            "duration_s": 2.0,
            "fps": 2,
            "sample_count": 5,
            "loop": True,
            "reversible": True,
            "supports_exploded": True,
            "tags": ["locomotion"],
            "tracks": [],
            "joint_tracks": {
                "hip_left": [0.0, 0.4, 0.0, -0.4, 0.0],
                "hip_right": [0.0, -0.4, 0.0, 0.4, 0.0],
            },
        },
        {
            "name": "crouch",
            "label": "Crouch",
            "description": "One-shot crouch pose",
            "duration_s": 1.0,
            "fps": 2,
            "sample_count": 3,
            "loop": False,
            "reversible": True,
            "supports_exploded": False,
            "tags": ["stance"],
            "tracks": [],
            "joint_tracks": {
                "hip_left": [0.0, 0.3, 0.6],
                "hip_right": [0.0, 0.3, 0.6],
            },
        },
    ],
}


def write_synthetic_build_dir(base_dir: Path, include_motions: bool = True) -> Path:
    (base_dir / "robot.xml").write_text(ACTUATED_BOT_XML)
    task = {
        "schema": "gmlewis/cad/rl-task@1",
        "kind": "test_bot",
        "mjcf_path": "robot.xml",
        "control_dt_s": 0.01,
        "episode_len_s": 1.0,
        "target_vel_x_mps": 0.0,
        "target_base_height_m": 0.12,
        "home_qpos": {"hip_left": 0.0, "hip_right": 0.0},
        "actuators": [
            {
                "joint": "hip_left",
                "kind": "position",
                "ctrl_min": -1.5,
                "ctrl_max": 1.5,
                "scale": 1.0,
            },
            {
                "joint": "hip_right",
                "kind": "position",
                "ctrl_min": -1.5,
                "ctrl_max": 1.5,
                "scale": 1.0,
            },
        ],
        "rewards": {
            "forward_vel": 0.5,
            "target_height": 1.0,
            "upright": 1.0,
            "alive": 0.1,
        },
        "termination": {"tilt_deg": 85.0, "min_z_m": 0.02},
    }
    if include_motions:
        task["motions_path"] = "motions.json"
        task["motion_names"] = ["walk", "crouch"]
        (base_dir / "motions.json").write_text(json.dumps(SAMPLE_MOTIONS, indent=2))
    (base_dir / "rl_task.json").write_text(json.dumps(task, indent=2))
    return base_dir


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
        with tempfile.TemporaryDirectory(dir="/tmp") as tmp:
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


class MotionLibraryTest(unittest.TestCase):
    def test_loading_interpolation_loop_and_reverse(self):
        from rl_env import MotionLibrary

        with tempfile.TemporaryDirectory(dir="/tmp") as tmp:
            build_dir = write_synthetic_build_dir(Path(tmp), include_motions=True)
            lib = MotionLibrary.from_build_dir(build_dir)
            self.assertEqual(lib.names, ["walk", "crouch"])
            self.assertEqual(lib.get("walk")["label"], "Walk")
            with self.assertRaises(ValueError) as ctx:
                lib.get("nonexistent")
            self.assertIn("walk", str(ctx.exception))

            # Midpoint of first interval [0.0, 0.5s]: 0.0 -> 0.4, slope +0.8 rad/s
            q, qd, phase = lib.sample_joints("walk", 0.25, reverse=False)
            self.assertAlmostEqual(q["hip_left"], 0.2, places=6)
            self.assertAlmostEqual(q["hip_right"], -0.2, places=6)
            self.assertAlmostEqual(qd["hip_left"], 0.8, places=6)
            self.assertAlmostEqual(qd["hip_right"], -0.8, places=6)
            self.assertAlmostEqual(phase, 0.125, places=6)

            # Looping wraparound: t=2.25s wraps to 0.25s
            q_loop, qd_loop, phase_loop = lib.sample_joints("walk", 2.25, reverse=False)
            self.assertAlmostEqual(q_loop["hip_left"], q["hip_left"], places=6)
            self.assertAlmostEqual(qd_loop["hip_left"], qd["hip_left"], places=6)
            self.assertAlmostEqual(phase_loop, phase, places=6)

            # Reverse playback of non-looping crouch at t=0.25s => t_eff=0.75s
            # Track is [0.0, 0.3, 0.6] over 1.0s => slope +0.6 forward, -0.6 reverse
            q_rev, qd_rev, phase_rev = lib.sample_joints("crouch", 0.25, reverse=True)
            self.assertAlmostEqual(q_rev["hip_left"], 0.45, places=6)
            self.assertAlmostEqual(qd_rev["hip_left"], -0.6, places=6)
            self.assertAlmostEqual(phase_rev, 0.25, places=6)

            # Clamping past end of non-looping motion gives zero velocity
            q_end, qd_end, phase_end = lib.sample_joints("crouch", 2.5, reverse=False)
            self.assertAlmostEqual(q_end["hip_left"], 0.6, places=6)
            self.assertAlmostEqual(qd_end["hip_left"], 0.0, places=6)
            self.assertAlmostEqual(phase_end, 1.0, places=6)

    def test_missing_motions_file_fallback(self):
        from rl_env import MotionLibrary

        with tempfile.TemporaryDirectory(dir="/tmp") as tmp:
            lib = MotionLibrary(Path(tmp), fallback_names=["fallback_walk"])
            self.assertEqual(lib.names, ["fallback_walk"])
            with self.assertRaises(ValueError):
                lib.get("fallback_walk")


@unittest.skipUnless(HAS_MUJOCO, "mujoco is not installed")
class MotionRlEnvTest(unittest.TestCase):
    def test_env_without_motion_is_unchanged(self):
        import numpy as np
        from rl_env import CadRlEnv

        with tempfile.TemporaryDirectory(dir="/tmp") as tmp:
            build_dir = write_synthetic_build_dir(Path(tmp), include_motions=False)
            env = CadRlEnv(build_dir, seed=0, randomize=False, episode_steps=20)
            self.assertEqual(env.obs_dim, 10 + 3 * 2)
            self.assertEqual(env.motion_names, [])
            obs, info = env.reset(seed=0)
            self.assertEqual(obs.shape, (16,))
            self.assertNotIn("motion", info)
            obs, reward, _term, _trunc, info = env.step(np.zeros(env.act_dim))
            self.assertEqual(obs.shape, (16,))
            self.assertTrue(math.isfinite(reward))
            self.assertNotIn("motion", info)

    def test_env_with_motion_phase_obs_and_tracking_reward(self):
        import numpy as np
        from rl_env import CadRlEnv

        with tempfile.TemporaryDirectory(dir="/tmp") as tmp:
            build_dir = write_synthetic_build_dir(Path(tmp), include_motions=True)
            env = CadRlEnv(
                build_dir,
                seed=0,
                randomize=False,
                episode_steps=20,
                motion="walk",
                motion_reward_weight=2.0,
            )
            self.assertEqual(env.motion_names, ["walk", "crouch"])
            self.assertEqual(env.obs_dim, 10 + 3 * 2 + 2)
            obs, info = env.reset(seed=0)
            self.assertEqual(obs.shape, (18,))
            self.assertEqual(info["motion"], "walk")
            # At t=0, phase=0 => sin(0)=0, cos(0)=1
            self.assertAlmostEqual(float(obs[-2]), 0.0, places=5)
            self.assertAlmostEqual(float(obs[-1]), 1.0, places=5)

            obs, reward, _term, _trunc, info = env.step(np.zeros(env.act_dim))
            self.assertEqual(obs.shape, (18,))
            self.assertTrue(math.isfinite(reward))
            self.assertEqual(info["motion"], "walk")
            self.assertGreater(info["motion_phase"], 0.0)
            self.assertGreater(info["motion_reward"], 0.0)
            self.assertGreaterEqual(info["motion_pos_err"], 0.0)

            with self.assertRaises(ValueError):
                CadRlEnv(build_dir, motion="does_not_exist")

    def test_cli_list_motions_kinematic_and_train_autodetect(self):
        with tempfile.TemporaryDirectory(dir="/tmp") as tmp:
            build_dir = write_synthetic_build_dir(Path(tmp), include_motions=True)
            train_script = ROOT / "scripts" / "train_rl.py"
            watch_script = ROOT / "scripts" / "watch_rl.py"

            # --list-motions on both scripts
            for script in (train_script, watch_script):
                res = subprocess.run(
                    [sys.executable, str(script), "--build-dir", str(build_dir), "--list-motions"],
                    capture_output=True,
                    text=True,
                )
                self.assertEqual(res.returncode, 0, res.stdout + res.stderr)
                self.assertIn("walk", res.stdout)
                self.assertIn("crouch", res.stdout)

            # --motion-kinematic headless smoke test
            kin = subprocess.run(
                [
                    sys.executable,
                    str(watch_script),
                    "--build-dir",
                    str(build_dir),
                    "--motion",
                    "walk",
                    "--motion-kinematic",
                    "--headless",
                    "--episode-steps",
                    "20",
                ],
                capture_output=True,
                text=True,
            )
            self.assertEqual(kin.returncode, 0, kin.stdout + kin.stderr)
            kin_data = json.loads(kin.stdout)
            self.assertTrue(kin_data["finite"])
            self.assertEqual(kin_data["motion"], "walk")
            self.assertEqual(kin_data["steps"], 20)
            self.assertIn("kinematic", kin_data["policy"])

            # Short motion training -> policy.json records motion -> watch_rl auto-detects it
            tr = subprocess.run(
                [
                    sys.executable,
                    str(train_script),
                    "--build-dir",
                    str(build_dir),
                    "--motion",
                    "walk",
                    "--iterations",
                    "1",
                    "--directions",
                    "2",
                    "--top-k",
                    "1",
                    "--episode-steps",
                    "10",
                    "--eval-episodes",
                    "1",
                ],
                capture_output=True,
                text=True,
            )
            self.assertEqual(tr.returncode, 0, tr.stdout + tr.stderr)
            policy_path = build_dir / "rl" / "policy.json"
            self.assertTrue(policy_path.is_file())
            policy = json.loads(policy_path.read_text())
            self.assertEqual(policy["motion"], "walk")
            self.assertEqual(policy["obs_dim"], 18)

            watch_auto = subprocess.run(
                [
                    sys.executable,
                    str(watch_script),
                    "--build-dir",
                    str(build_dir),
                    "--headless",
                    "--episode-steps",
                    "10",
                ],
                capture_output=True,
                text=True,
            )
            self.assertEqual(watch_auto.returncode, 0, watch_auto.stdout + watch_auto.stderr)
            auto_data = json.loads(watch_auto.stdout)
            self.assertTrue(auto_data["finite"])
            self.assertEqual(auto_data["motion"], "walk")


if __name__ == "__main__":
    unittest.main()
