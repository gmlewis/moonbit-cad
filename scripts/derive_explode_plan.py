#!/usr/bin/env python3
"""Derive `explode-plan.json` / `explode-plan.md` for packages without a
MoonBit-side `@cad.ExplodeStack` plan.

Prefers an authored `explode-offsets.json` (the canonical contract) and falls
back to adapting the per-part displacements reconstructed into `explode.json`
by `step_to_glb.py`. No STEP re-read or tessellation required.

Usage:
    python3 scripts/derive_explode_plan.py build/05 [build/06 ...]
    python3 scripts/derive_explode_plan.py --all
"""

from __future__ import annotations

import argparse
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from step_to_glb import derive_explode_plan, embed_explode_plan  # noqa: E402


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("packages", nargs="*", help="Build package dirs")
    parser.add_argument("--all", action="store_true", help="All build/* dirs with explode.json")
    args = parser.parse_args(argv)

    if args.all:
        packages = sorted(
            p.parent for p in Path("build").glob("*/explode.json")
        )
    else:
        packages = [Path(p) for p in args.packages]
    if not packages:
        print("error: no packages given", file=sys.stderr)
        return 2

    count = 0
    for package in packages:
        # Stack-authored plans carry labels, hosts and reasons; do not replace.
        plan = package / "explode-plan.json"
        if plan.is_file() and not _is_derived(plan):
            print(f"  keep {plan} (stack-authored)")
            continue
        if derive_explode_plan(package):
            embed_explode_plan(package)
            count += 1
            print(f"  derived {package / 'explode-plan.json'}")
    print(f"derived {count} explode plan(s)")
    return 0


def _is_derived(plan: Path) -> bool:
    import json

    try:
        return bool(json.loads(plan.read_text(encoding="utf-8")).get("derived"))
    except (OSError, ValueError):
        return True


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
