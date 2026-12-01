#!/usr/bin/env python3
"""Derive `explode-plan.json` / `explode-plan.md` from declared offsets.

Every package writes `explode-offsets.json` (the canonical contract). Stack-
authored plans, which carry labels, hosts and reasons, are kept. No STEP
re-read, reconstruction or tessellation required.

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
    parser.add_argument("--all", action="store_true", help="All build/* dirs with explode-offsets.json")
    args = parser.parse_args(argv)

    if args.all:
        packages = sorted(
            p.parent for p in Path("build").glob("*/explode-offsets.json")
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
        if plan.is_file() and _is_stack_authored(plan):
            print(f"  keep {plan} (stack-authored)")
            continue
        if derive_explode_plan(package):
            embed_explode_plan(package)
            count += 1
            print(f"  wrote {package / 'explode-plan.json'}")
    print(f"wrote {count} explode plan(s)")
    return 0


def _is_stack_authored(plan: Path) -> bool:
    import json

    try:
        return json.loads(plan.read_text(encoding="utf-8")).get("source") == "stack"
    except (OSError, ValueError):
        return False


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
