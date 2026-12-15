#!/usr/bin/env bash
# build-part.sh — build one example's complete build package.
#
# The package lands in build/<example>/ and its START-HERE.html answers exactly
# three questions: what to 3D-print, what to buy, and how to assemble it.
set -euo pipefail

# Resolve the repository root from this script's own location (following
# symlinks) and work from there, so the script runs from any directory and
# build/<example>/ always lands under the repository root.
SOURCE="${BASH_SOURCE[0]}"
while [ -L "$SOURCE" ]; do
  DIR="$(cd -P "$(dirname "$SOURCE")" && pwd)"
  SOURCE="$(readlink "$SOURCE")"
  [[ $SOURCE != /* ]] && SOURCE="$DIR/$SOURCE"
done
SCRIPT_DIR="$(cd -P "$(dirname "$SOURCE")" && pwd)"
if ! cd "$SCRIPT_DIR"; then
  echo "error: cannot change to the repository root: $SCRIPT_DIR" >&2
  exit 2
fi

usage() {
  cat <<'EOF'
build-part.sh — build one example's complete build package.

Usage:
  ./build-part.sh [example] [options]

Runs from any directory; output always goes to <repo>/build/<example>/. For
example, `/path/to/moonbit-19-cad/build-part.sh 02` works from anywhere.

Examples:
  ./build-part.sh 01      # motorized wheel (1-stage 5.33:1 for Galileo X feet)
  ./build-part.sh 02      # planetary actuator (default)
  ./build-part.sh 03      # hip joint actuator (2-stage 28.4:1 A12)
  ./build-part.sh 04      # knee joint actuator (2-stage 28.4:1 A12)
  ./build-part.sh 05      # Galileo quadruped
  ./build-part.sh 06      # assistive scooter
  ./build-part.sh 07      # Roadrunner bipedal wheeled robot
  ./build-part.sh 08      # Ascento-inspired 4-bar wheeled bipedal robot (A12 + 4-elbow)
  ./build-part.sh 09      # FOX_BOT wheeled-quadruped (8x A12 + 4-elbow + TIRE-MOUNT-86.3 + 7in tire)
  ./build-part.sh 12      # RAIWAY large-wheeled bipedal robot (6x A12 + 20in wheels, 1140mm tall)

Options:
  --check-interferences        Run the exact SMLib solid-solid overlap check
  --min-overlap MM3            Ignore overlaps below this volume (default 1.0)
  --exclude-pattern REGEX      Body-name pattern for intentional contacts
  --meshes                     Export printable/*.3mf and printable/*.stl
  --3mf                        Export only printable/*.3mf (implied by --meshes)
  --fast                       With --meshes/--3mf, skip large gear cartridges
  --fea                        Run the opt-in Gmsh + CalculiX structural check
                               when the package defines fea/load-cases.json
  --process PROCESS            Manufacturing process: fdm (default), sls, cnc, nominal
  --fdm | --sls | --cnc | --nominal
                               Shortcuts for --process <value>
  --no-html                    Skip rendering START-HERE.html and NAME-KEY.html
  --generate-only              Run only CAD generation + supplier link check
  --post-only                  Skip CAD generation; run only post-processing steps
  --render-jobs N              Parallel workers for moon run scripts/render-views
  -h, --help                   Show this help and exit

Options that take a value accept it as the next argument or inline after "="
(`--min-overlap 2.5` or `--min-overlap=2.5`); both forms are equivalent.

Every build also renders views/{iso,front,left,top,exploded}.png when
solidcraft-cli is on PATH, and START-HERE.html embeds them.

Everything is written to build/<example>/ under the repository root. Open
START-HERE.html first.

Tip — re-export a single part's .3mf (skipping large gear cartridges):
  moon run scripts/export-printable-meshes -- build/02/printable/ACT-OUTPUT-FLANGE.step --formats 3mf
EOF
}

if [[ ! -d "examples" || ! -f "moon.mod" ]]; then
  echo "error: this does not look like the moonbit-19-cad repository root: $(pwd)" >&2
  exit 2
fi

CHECK_INTERFERENCES=0
MIN_OVERLAP=1.0
EXCLUDE_PATTERN=""
EXPORT_MESHES=0
MESH_FORMATS="3mf,stl"
FAST_MESHES=0
RUN_FEA=0
MFG_PROCESS="fdm"
NO_HTML=0
GENERATE_ONLY=0
POST_ONLY=0
RENDER_JOBS=""
EXAMPLE=""
ARGS=("$@")
i=0
while (( i < ${#ARGS[@]} )); do
  arg="${ARGS[$i]}"
  i=$((i + 1))
  opt="$arg"
  value=""
  inline=0
  if [[ "$arg" == -* && "$arg" == *=* ]]; then
    opt="${arg%%=*}"
    value="${arg#*=}"
    inline=1
  fi
  case "$opt" in
    -h | --help)
      usage
      exit 0
      ;;
    --check-interferences)
      CHECK_INTERFERENCES=1
      ;;
    --min-overlap | --exclude-pattern)
      # The value may follow inline ("--min-overlap=2") or as the next
      # argument ("--min-overlap 2").
      if (( ! inline )); then
        if (( i < ${#ARGS[@]} )) && [[ "${ARGS[$i]}" != -* ]]; then
          value="${ARGS[$i]}"
          i=$((i + 1))
        else
          echo "error: ${opt} needs a value" >&2
          usage >&2
          exit 2
        fi
      fi
      if [[ "${opt}" == "--min-overlap" ]]; then
        MIN_OVERLAP="${value}"
      else
        EXCLUDE_PATTERN="${value}"
      fi
      ;;
    --meshes)
      EXPORT_MESHES=1
      MESH_FORMATS="3mf,stl"
      ;;
    --3mf)
      EXPORT_MESHES=1
      MESH_FORMATS="3mf"
      ;;
    --fast)
      FAST_MESHES=1
      ;;
    --fea)
      RUN_FEA=1
      ;;
    --process)
      if (( ! inline )); then
        if (( i < ${#ARGS[@]} )) && [[ "${ARGS[$i]}" != -* ]]; then
          value="${ARGS[$i]}"
          i=$((i + 1))
        else
          echo "error: ${opt} needs a value (fdm, sls, cnc, or nominal)" >&2
          usage >&2
          exit 2
        fi
      fi
      MFG_PROCESS="${value}"
      ;;
    --fdm)
      MFG_PROCESS="fdm"
      ;;
    --sls)
      MFG_PROCESS="sls"
      ;;
    --cnc)
      MFG_PROCESS="cnc"
      ;;
    --nominal)
      MFG_PROCESS="nominal"
      ;;
    --no-html)
      NO_HTML=1
      ;;
    --generate-only)
      GENERATE_ONLY=1
      ;;
    --post-only)
      POST_ONLY=1
      ;;
    --render-jobs)
      if (( ! inline )); then
        if (( i < ${#ARGS[@]} )) && [[ "${ARGS[$i]}" != -* ]]; then
          value="${ARGS[$i]}"
          i=$((i + 1))
        else
          echo "error: ${opt} needs a value" >&2
          usage >&2
          exit 2
        fi
      fi
      RENDER_JOBS="${value}"
      ;;
    --)
      ;;
    -*)
      echo "error: unknown option: ${arg}" >&2
      usage >&2
      exit 2
      ;;
    *)
      if [[ -n "${EXAMPLE}" ]]; then
        echo "error: only one example may be given (got '${EXAMPLE}' and '${arg}')" >&2
        exit 2
      fi
      EXAMPLE="${arg}"
      ;;
  esac
done
if (( GENERATE_ONLY && POST_ONLY )); then
  echo "error: --generate-only and --post-only cannot be combined" >&2
  usage >&2
  exit 2
fi
EXAMPLE="${EXAMPLE:-02}"

# Discover the example directory the same way run-example.sh does, so a new
# examples/NN-* directory needs no edit here. Accepts a single digit (`8`), a
# two-digit number (`08`), or a full directory name (`08-wbr-biped`).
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
  echo "looked in: examples/${EXAMPLE} and examples/<NN>-*" >&2
  exit 2
fi
EXAMPLE_NAME="$(basename "${EXAMPLE_PATH}")"
# Output directory keeps the numeric prefix (08-wbr-biped -> build/08), or the
# whole name when the directory has no NN- prefix.
DIR="${EXAMPLE_NAME%%[-_]*}"
OUT="build/${DIR}"

if (( ! POST_ONLY )); then
  echo "Building ${EXAMPLE} ..."
  # `detailed` is the buildable level: it includes heat-set inserts, bearings,
  # and the full fastener schedule. Use `--detail simplified` by hand for a
  # lighter mock-up.
  ./run-example.sh "${EXAMPLE}" --headless --release --detail detailed --process "${MFG_PROCESS}" --package "${OUT}"

  # Every purchased part should carry a viable supplier link. This is a warning,
  # not a build failure, so existing examples keep building while their link
  # files are filled in. See .claude/skills/sourcing-parts/SKILL.md.
  if [[ -f scripts/check-supplier-links/main.mbt ]]; then
    if ! moon run scripts/check-supplier-links -- "${OUT}"; then
      echo
      echo "warning: some purchased parts have no supplier link." >&2
      echo "See the checker output above and .claude/skills/sourcing-parts." >&2
    fi
  fi
fi

if (( GENERATE_ONLY )); then
  exit 0
fi

# Optional exact solid-solid interference check. Opt-in because a large
# assembly (hundreds of solids) can take a while; --exclude-pattern suppresses
# intentional fastener-in-hole or print-in-place contacts.
if (( CHECK_INTERFERENCES )); then
  CHECK_ARGS=(
    "${OUT}/assembly.step"
    --min-volume "${MIN_OVERLAP}"
    --json "${OUT}/interference.json"
  )
  if [[ -n "${EXCLUDE_PATTERN}" ]]; then
    CHECK_ARGS+=(--exclude-pattern "${EXCLUDE_PATTERN}")
  fi
  if ! moon run scripts/check-interference -- "${CHECK_ARGS[@]}"; then
    echo "error: interference check found unexpected overlaps." >&2
    echo "See ${OUT}/interference.json and adjust the design or --exclude-pattern." >&2
    exit 1
  fi
fi

# Start multi-angle contact sheet rendering in the background so it overlaps
# with OCCT GLB export and explode-plan derivation/validation.
# moon run scripts/render-views warns and succeeds when solidcraft-cli is unavailable.
# The printable-mesh export only needs this build's own printable/*.step
# files, so it runs alongside the renders instead of after them.
RENDER_VIEWS_PID=""
MESH_PID=""
cleanup_background() {
  if [[ -n "${RENDER_VIEWS_PID}" ]]; then
    kill "${RENDER_VIEWS_PID}" 2>/dev/null || true
    wait "${RENDER_VIEWS_PID}" 2>/dev/null || true
    RENDER_VIEWS_PID=""
  fi
  if [[ -n "${MESH_PID}" ]]; then
    kill "${MESH_PID}" 2>/dev/null || true
    wait "${MESH_PID}" 2>/dev/null || true
    MESH_PID=""
  fi
}
trap cleanup_background EXIT

if [[ -f scripts/render-views/main.mbt && -f "${OUT}/assembly.step" ]]; then
  RENDER_ARGS=("${OUT}")
  if [[ -n "${RENDER_JOBS}" ]]; then
    RENDER_ARGS+=(--jobs "${RENDER_JOBS}")
  fi
  moon run scripts/render-views -- "${RENDER_ARGS[@]}" &
  RENDER_VIEWS_PID=$!
fi

# Optional slicer-ready meshes run in the background as well. Parts are laid
# flat by the CAD exporter; --fast skips the large print-in-place cartridges.
# --3mf narrows the formats to 3MF only, --meshes (the default when
# requested) writes both. Runs alongside the renders and the GLB export.
if (( EXPORT_MESHES )); then
  MESH_ARGS=("${OUT}" --formats "${MESH_FORMATS}")
  if (( FAST_MESHES )); then
    MESH_ARGS+=(--fast)
  fi
  moon run scripts/export-printable-meshes -- "${MESH_ARGS[@]}" &
  MESH_PID=$!
fi

# High-quality OCCT GLB + explode animation metadata for START-HERE.html.
# Fail the build if this fails: silently shipping a stale or animation-less
# assembly.glb / explode.json would publish a broken or flat viewer.
if [[ -f scripts/step_to_glb.py && -f "${OUT}/assembly.step" ]]; then
  if ! python3 scripts/step_to_glb.py "${OUT}"; then
    cleanup_background
    echo "error: OCCT GLB export failed; refusing to package without exploding glTF metadata." >&2
    exit 1
  fi
fi

# Examples exploded from joint ExplodeSpecs have no MoonBit-side stack plan;
# derive one from the declared explode-offsets.json so every package is covered.
if [[ -f scripts/explode-plan/main.mbt && -f "${OUT}/exploded.step" ]]; then
  if ! moon run scripts/explode-plan "${OUT}"; then
    cleanup_background
    echo "error: explode-plan.json derivation failed for ${OUT}." >&2
    exit 1
  fi
fi

# Validate the generated explode plan so a mis-specified layer order fails the
# package build instead of shipping.
if [[ -f scripts/check-explode/main.mbt && -f "${OUT}/explode-plan.json" ]]; then
  if ! moon run scripts/check-explode -- "${OUT}"; then
    cleanup_background
    echo "error: explode-plan.json failed validation." >&2
    exit 1
  fi
fi

# Audit START-HERE title, unique exploded part names, and boolean cutter leaks.
if [[ -f scripts/check-assembly/main.mbt ]]; then
  if ! moon run scripts/check-assembly -- "${OUT}"; then
    cleanup_background
    echo "error: assembly audit failed." >&2
    exit 1
  fi
fi

if [[ -n "${RENDER_VIEWS_PID}" ]]; then
  if ! wait "${RENDER_VIEWS_PID}"; then
    echo "warning: view rendering did not complete." >&2
  fi
  RENDER_VIEWS_PID=""
fi

# Collect the background mesh export started earlier (it ran concurrently
# with the renders and the GLB export).
if [[ -n "${MESH_PID}" ]]; then
  if ! wait "${MESH_PID}"; then
    echo "warning: some mesh exports failed." >&2
  fi
  MESH_PID=""
fi

# Optional structural FEA. Opt-in because Gmsh + CalculiX are not required for
# STEP/URDF/3MF builds and are often absent. Runs only when the package actually
# defines load cases.
if (( RUN_FEA )); then
  if [[ -f "${OUT}/fea/load-cases.json" ]]; then
    if ! moon run scripts/fea-check -- "${OUT}"; then
      echo "warning: FEA check did not pass; see the table above." >&2
    fi
  else
    echo "note: --fea requested, but ${OUT}/fea/load-cases.json does not exist." >&2
    echo "      Attach FeaLoadCases to the example's components to enable it." >&2
  fi
fi

# Render the beginner guide as a self-contained HTML page so it opens with
# proper typography and tables in any browser.
START_HTML="${OUT}/START-HERE.md"
if (( ! NO_HTML )) && command -v pandoc >/dev/null 2>&1; then
  ./scripts/md-view.sh "${OUT}/START-HERE.md" "${OUT}/START-HERE.html" >/dev/null
  ./scripts/md-view.sh "${OUT}/NAME-KEY.md" "${OUT}/NAME-KEY.html" >/dev/null
  START_HTML="${OUT}/START-HERE.html"
fi

if (( EXPORT_MESHES )); then
  MESH_LINE="  6. MESHES   ${OUT}/printable/       (${MESH_FORMATS} files)"
else
  MESH_LINE="  6. MESHES   rerun with --3mf (or --meshes) for slicer-ready files"
fi

cat <<EOF

Done. Everything you need is in: ${OUT}/

  1. PRINT    ${OUT}/printable/       (settings in print-list.csv)
  2. BUY      ${START_HTML}           (section 2)
  3. ASSEMBLE ${START_HTML}           (section 3)
  4. VIEW     ${OUT}/exploded.step    (exploded, color-coded)
  5. VIEWS    ${OUT}/views/           (iso, front, left, top, exploded PNGs)
${MESH_LINE}

Open it now:
  open ${START_HTML}
EOF

if [[ "${START_HTML}" == *.md ]] && (( ! NO_HTML )); then
  echo
  echo "Tip: install pandoc (brew install pandoc) for a rendered HTML page."
fi
