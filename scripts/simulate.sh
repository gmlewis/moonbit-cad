#!/usr/bin/env bash
# simulate.sh — step an example's generated MuJoCo MJCF model under gravity,
# with an optional balance check and trajectory dump.
#
# Usage:
#   ./scripts/simulate.sh <example> [--steps N] [--traj FILE.csv]
#                                 [--check-balance | --no-check-balance] [--headless]
#
# Requires Python MuJoCo (`python3 -m pip install mujoco`). The build package
# must already exist (`./build-part.sh <example>`).
set -euo pipefail

usage() {
  cat <<'EOF'
simulate.sh — load and step a build package's MuJoCo MJCF model.

Usage:
  ./scripts/simulate.sh <example> [--steps N] [--traj FILE.csv]
                                  [--check-balance | --no-check-balance]
                                  [--headless]

Options:
  --steps N           Steps to simulate (default: 500).
  --traj FILE.csv     Write a per-step trajectory CSV (t, com_x, com_y,
                      com_z, roll_deg, pitch_deg, qpos_0..N). With several
                      keyframes the poses are rolled out in order and each
                      pose restarts t at one timestep.
  --check-balance     Fail (exit 1) unless every pose keeps the base body
                      above 80% of its initial height and |pitch| <= 25 deg
                      for the whole rollout. This is the default.
  --no-check-balance  Only report; always exit 0 unless the model cannot be
                      loaded or stepped.
  --headless          Accepted for symmetry with the other scripts; no
                      window is ever opened.
  -h, --help          Show this help.

Examples:
  ./scripts/simulate.sh 08
  ./scripts/simulate.sh 08 --steps 300 --traj /tmp/08-traj.csv

The model is read from build/<example>/bundle/mjcf/*.xml. The balance check
holds the model at its keyframe(s) (position actuators track their current
joint target, wheel/velocity actuators are driven with 0), mirroring
scripts/verify_mjcf_test.py — it verifies the model stands under gravity, not
that a controller works. Exit code is 1 when the balance check fails.
Requires Python MuJoCo:  python3 -m pip install mujoco
EOF
}

if [[ $# -lt 1 ]]; then
  usage >&2
  exit 2
fi

EXAMPLE="$1"
shift

STEPS=500
TRAJ=""
CHECK=1
while [[ $# -gt 0 ]]; do
  case "$1" in
    --steps)
      if [[ $# -lt 2 ]]; then
        echo "error: --steps needs a value" >&2
        exit 2
      fi
      STEPS="$2"
      shift 2
      ;;
    --steps=*)
      STEPS="${1#*=}"
      shift
      ;;
    --traj)
      if [[ $# -lt 2 ]]; then
        echo "error: --traj needs a value" >&2
        exit 2
      fi
      TRAJ="$2"
      shift 2
      ;;
    --traj=*)
      TRAJ="${1#*=}"
      shift
      ;;
    --check-balance)
      CHECK=1
      shift
      ;;
    --no-check-balance)
      CHECK=0
      shift
      ;;
    --headless)
      shift
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    *)
      echo "error: unknown option: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

if [[ ! -d examples ]]; then
  echo "error: run this from the repository root." >&2
  exit 2
fi

resolve_example_dir() {
  local arg="$1" num match
  if [[ "$arg" =~ ^[0-9]+$ ]]; then
    num="$(printf "%02d" $((10#$arg)))"
    match="$(compgen -G "examples/${num}-*" | sort | head -n 1 || true)"
    if [[ -z "$match" ]]; then
      match="$(compgen -G "examples/${num}_*" | sort | head -n 1 || true)"
    fi
    if [[ -n "$match" ]]; then
      printf '%s\n' "$match"
      return 0
    fi
    return 1
  fi
  if [[ -d "examples/${arg}" ]]; then
    printf '%s\n' "examples/${arg}"
    return 0
  fi
  return 1
}

if ! EXAMPLE_PATH="$(resolve_example_dir "${EXAMPLE}")"; then
  echo "error: example not found: ${EXAMPLE}" >&2
  exit 2
fi
EXAMPLE_NAME="$(basename "${EXAMPLE_PATH}")"
DIR="${EXAMPLE_NAME%%[-_]*}"
MJCF_DIR="build/${DIR}/bundle/mjcf"
XML="$(ls "${MJCF_DIR}"/*.xml 2>/dev/null | sort | head -n 1 || true)"
if [[ -z "${XML}" ]]; then
  echo "error: no MJCF model in ${MJCF_DIR}" >&2
  echo "build the package first:  ./build-part.sh ${EXAMPLE}" >&2
  exit 2
fi

if ! command -v python3 >/dev/null 2>&1; then
  echo "error: python3 is required to run MuJoCo." >&2
  exit 2
fi

if ! python3 -c 'import mujoco' >/dev/null 2>&1; then
  cat >&2 <<'EOF'
MuJoCo for Python is not installed.

Install it with:
  python3 -m pip install mujoco

Then re-run this script. The generated MJCF is still valid and can be opened
in the MuJoCo viewer or loaded by any MuJoCo binding.
EOF
  exit 0
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if [[ "${CHECK}" -eq 1 ]]; then
  CHECK_ARG="--check-balance"
else
  CHECK_ARG="--no-check-balance"
fi

if [[ -n "${TRAJ}" ]]; then
  python3 "${SCRIPT_DIR}/simulate_mjcf.py" "${XML}" --steps "${STEPS}" --traj "${TRAJ}" "${CHECK_ARG}"
else
  python3 "${SCRIPT_DIR}/simulate_mjcf.py" "${XML}" --steps "${STEPS}" "${CHECK_ARG}"
fi
