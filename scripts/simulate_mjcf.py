#!/usr/bin/env python3
"""Balance-check rollout for MJCF models, used by simulate.sh and its test.

Loads an MJCF model, optionally resets to each named keyframe (one "pose" per
keyframe; a model without keyframes gets a single implicit default pose),
steps it under gravity with the actuators holding position where meaningful
(position actuators hold their current target, wheel/velocity actuators are
driven with 0), and reports whether the base body stayed above a fraction of
its initial height and |pitch| stayed below a limit.

Usage:
    simulate_mjcf.py MODEL.xml [--steps N] [--traj FILE] [--no-check-balance]

Exits 0 when every pose passes the balance check (or the check is disabled),
1 when any pose fails, and 2 on usage/model errors.
"""

from __future__ import annotations

import argparse
import math
import sys
from dataclasses import dataclass, field

try:
    import mujoco
    import numpy as np
except ImportError:  # pragma: no cover - exercised only without mujoco installed
    mujoco = None
    np = None


def _require_mujoco():
    if mujoco is None:
        raise SystemExit(
            "MuJoCo for Python is not installed.\n"
            "Install it with:  python3 -m pip install mujoco"
        )


def free_joint_index(model):
    """Returns the index of the first free joint, or None."""
    for j in range(model.njnt):
        if model.jnt_type[j] == mujoco.mjtJoint.mjJNT_FREE:
            return j
    return None


def roll_pitch_deg(qwxyz):
    w, x, y, z = qwxyz
    roll = math.degrees(math.atan2(2.0 * (w * x + y * z), 1.0 - 2.0 * (x * x + y * y)))
    pitch = math.degrees(math.asin(max(-1.0, min(1.0, 2.0 * (w * y - z * x)))))
    return roll, pitch


def body_roll_pitch(model, data):
    joint = free_joint_index(model)
    if joint is None:
        return 0.0, 0.0
    adr = model.jnt_qposadr[joint]
    return roll_pitch_deg(data.qpos[adr + 3 : adr + 7])


def base_height(model, data):
    joint = free_joint_index(model)
    if joint is None:
        # No free joint: use the world-frame z of the first non-world body.
        return float(data.xpos[1][2]) if model.nbody > 1 else 0.0
    return float(data.qpos[model.jnt_qposadr[joint] + 2])


def com_world(model, data):
    return [float(v) for v in data.subtree_com[0]]


def hold_controls(model, data):
    """Hold position actuators at their current joint position; velocity actuators at 0."""
    for i in range(model.nu):
        name = (mujoco.mj_id2name(model, mujoco.mjtObj.mjOBJ_ACTUATOR, i) or "").lower()
        if "wheel" in name:
            data.ctrl[i] = 0.0
            continue
        joint_id = model.actuator_trnid[i, 0]
        data.ctrl[i] = data.qpos[model.jnt_qposadr[joint_id]]


@dataclass
class PoseResult:
    name: str
    ok: bool
    steps: int
    z0: float
    min_z: float
    max_roll_deg: float
    max_pitch_deg: float
    final_com: list = field(default_factory=list)
    traj_rows: int = 0
    traj: list = field(default_factory=list)


def run_pose(model, data, key_id, steps, height_ratio, max_pitch_deg):
    """Resets to keyframe `key_id` (or the model's initial state) and steps."""
    if key_id is not None:
        mujoco.mj_resetDataKeyframe(model, data, key_id)
    else:
        mujoco.mj_resetData(model, data)
    mujoco.mj_forward(model, data)

    base_joint = free_joint_index(model)
    name = "default" if key_id is None else (
        mujoco.mj_id2name(model, mujoco.mjtObj.mjOBJ_KEY, key_id) or f"key_{key_id}"
    )
    z0 = base_height(model, data)
    min_z = z0
    max_roll = 0.0
    max_pitch = 0.0
    rows = []

    for step in range(steps):
        hold_controls(model, data)
        mujoco.mj_step(model, data)
        roll, pitch = body_roll_pitch(model, data)
        z = base_height(model, data)
        com = com_world(model, data)
        max_roll = max(max_roll, abs(roll))
        max_pitch = max(max_pitch, abs(pitch))
        min_z = min(min_z, z)
        qpos = ",".join(f"{float(v):.8g}" for v in data.qpos)
        rows.append(
            (
                (step + 1) * model.opt.timestep,
                com[0], com[1], com[2], roll, pitch, qpos,
            )
        )

    ok = base_joint is not None and min_z >= height_ratio * z0 and max_pitch <= max_pitch_deg
    # Models without a free joint get a pitch-only pass/fail.
    if base_joint is None:
        ok = max_pitch <= max_pitch_deg
    return PoseResult(
        name=name,
        ok=ok,
        steps=steps,
        z0=z0,
        min_z=min_z,
        max_roll_deg=max_roll,
        max_pitch_deg=max_pitch,
        final_com=com_world(model, data),
        traj_rows=len(rows),
        traj=rows,
    )


def check_balance(model, data, steps, height_ratio=0.8, max_pitch_deg=25.0, traj_file=None):
    """Runs every keyframe (or the default pose) and returns per-pose results.

    When ``traj_file`` is set, every pose's per-step rows are written to that
    single CSV file; when several poses are rolled out, each pose's rows
    follow the previous block with time restarting at one timestep.
    """
    results = []
    n_keys = model.nkey
    key_ids = [None] if n_keys == 0 else list(range(n_keys))
    for key_id in key_ids:
        results.append(
            run_pose(model, data, key_id, steps, height_ratio, max_pitch_deg)
        )
    if traj_file is not None:
        with open(traj_file, "w", encoding="utf-8") as handle:
            qpos_width = model.nq
            header = "t,com_x,com_y,com_z,roll_deg,pitch_deg," + ",".join(
                f"qpos_{i}" for i in range(qpos_width)
            )
            handle.write(header + "\n")
            for result in results:
                for (t, cx, cy, cz, roll, pitch, qpos) in result.traj:
                    handle.write(
                        f"{t:.6f},{cx:.6f},{cy:.6f},{cz:.6f},"
                        f"{roll:.4f},{pitch:.4f},{qpos}\n"
                    )
    return results


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("model", help="path to the MJCF .xml file")
    parser.add_argument("--steps", type=int, default=500)
    parser.add_argument("--traj", default=None, help="write per-step CSV here")
    parser.add_argument("--check-balance", dest="check", action="store_true", default=True)
    parser.add_argument("--no-check-balance", dest="check", action="store_false")
    parser.add_argument("--height-ratio", type=float, default=0.8)
    parser.add_argument("--max-pitch-deg", type=float, default=25.0)
    args = parser.parse_args(argv)

    _require_mujoco()

    model = mujoco.MjModel.from_xml_path(args.model)
    data = mujoco.MjData(model)

    mass = float(sum(model.body_mass))
    print(f"Model:       {args.model}")
    print(f"Bodies:      {model.nbody}")
    print(f"DOF:         {model.nv}")
    print(f"Total mass:  {mass:.4f} kg")

    results = check_balance(
        model,
        data,
        args.steps,
        height_ratio=args.height_ratio,
        max_pitch_deg=args.max_pitch_deg,
        traj_file=args.traj,
    )
    for result in results:
        status = "PASS" if result.ok else "FAIL"
        print(
            f"balance[{result.name}]: {status} "
            f"(min z {result.min_z:.3f} m vs {args.height_ratio:.0%} of {result.z0:.3f} m, "
            f"max |pitch| {result.max_pitch_deg:.2f} deg, max |roll| {result.max_roll_deg:.2f} deg)"
        )
    last = results[-1]
    print(
        f"summary: max |pitch| {max(r.max_pitch_deg for r in results):.2f} deg, "
        f"min z {min(r.min_z for r in results):.3f} m, "
        f"final CoM ({last.final_com[0]:.3f}, {last.final_com[1]:.3f}, {last.final_com[2]:.3f}) m"
    )
    if args.traj:
        print(f"trajectory: {args.traj}")

    if not args.check:
        return 0
    return 0 if all(result.ok for result in results) else 1


if __name__ == "__main__":
    sys.exit(main())
