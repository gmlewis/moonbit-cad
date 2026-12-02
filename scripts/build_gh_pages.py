#!/usr/bin/env python3
"""Build the static GitHub Pages catalog site for moonbit-cad (`_site/`).

Discovers every runnable example under `examples/<NN>-*`, builds its full
package via `./build-part.sh` (with smart two-tier caching via `--cache-from`,
or `--reuse-build` when `build/<NN>/` already exists), renders each example's
`START-HERE.md` as `_site/examples/<dir>/index.html` (with HTTP-fetched
`assembly.glb`, `explode.json`, `viewer.js`, and `views/*.png` — no base64
bloat), writes `_site/manifest.json`, and writes a responsive catalog landing
page at `_site/index.html`.

The published site also carries `_site/api/`, the `moon doc` output for all
three sibling modules (`api/cad`, `api/step`, `api/urdf`). It is built
separately by `scripts/build_apidocs.sh`, which runs `moon doc` in each repo
and drops the HTML under `_site/api/`; run it before this script if the site
should ship fresh API docs. Existing `_site/api/` (or `<cache-from>/api/`) is
always preserved across builds.
"""

from __future__ import annotations

import argparse
from concurrent.futures import ThreadPoolExecutor, as_completed
import hashlib
import html
import json
import os
import re
import shutil
import subprocess
import sys
import time
from pathlib import Path


MANIFEST_SCHEMA = 1
HEAVY_FALLBACK_ORDER: dict[str, int] = {"09": 4, "12": 3, "03": 2, "04": 1}
SKIP_DIRS = {"_build", ".mooncakes", ".git", "__pycache__"}

CATALOG_CSS = """\
:root {
  --bg: #f6f8fa;
  --surface: #ffffff;
  --fg: #1f2328;
  --muted: #59636e;
  --border: #d0d7de;
  --accent: #0969da;
  --shadow: 0 2px 10px rgba(31, 35, 40, 0.06);
  --shadow-hover: 0 10px 28px rgba(9, 105, 218, 0.14);
}
@media (prefers-color-scheme: dark) {
  :root {
    --bg: #0d1117;
    --surface: #161b22;
    --fg: #e6edf3;
    --muted: #8b949e;
    --border: #30363d;
    --accent: #58a6ff;
    --shadow: 0 2px 12px rgba(0, 0, 0, 0.35);
    --shadow-hover: 0 12px 30px rgba(88, 166, 255, 0.18);
  }
}
* { box-sizing: border-box; }
body {
  margin: 0;
  background: var(--bg);
  color: var(--fg);
  font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Helvetica, Arial, sans-serif;
  line-height: 1.55;
}
header.hero {
  max-width: 1240px;
  margin: 0 auto;
  padding: 2.5rem 1.5rem 1.25rem;
}
.hero-top {
  display: flex;
  flex-wrap: wrap;
  align-items: baseline;
  justify-content: space-between;
  gap: 1rem;
}
.hero h1 {
  margin: 0;
  font-size: 2.1rem;
  font-weight: 700;
  letter-spacing: -0.02em;
}
.hero-links {
  display: flex;
  gap: 0.75rem;
  align-items: center;
}
.pill {
  display: inline-flex;
  align-items: center;
  gap: 0.35rem;
  padding: 0.32rem 0.75rem;
  border: 1px solid var(--border);
  border-radius: 999px;
  background: var(--surface);
  color: var(--fg);
  font-size: 0.85rem;
  font-weight: 550;
  text-decoration: none;
}
.pill:hover {
  border-color: var(--accent);
  color: var(--accent);
}
.hero p.subtitle {
  margin: 0.55rem 0 1.2rem;
  color: var(--muted);
  max-width: 760px;
  font-size: 1.02rem;
}
.search-bar {
  width: 100%;
  max-width: 440px;
  padding: 0.55rem 0.9rem;
  border: 1px solid var(--border);
  border-radius: 9px;
  background: var(--surface);
  color: var(--fg);
  font: inherit;
  font-size: 0.95rem;
}
.search-bar:focus {
  outline: 2px solid var(--accent);
  border-color: var(--accent);
}
main {
  max-width: 1240px;
  margin: 0 auto;
  padding: 0.5rem 1.5rem 4rem;
}
.grid {
  display: grid;
  grid-template-columns: repeat(auto-fill, minmax(290px, 1fr));
  gap: 1.25rem;
}
.card {
  display: flex;
  flex-direction: column;
  border: 1px solid var(--border);
  border-radius: 12px;
  overflow: hidden;
  background: var(--surface);
  color: inherit;
  text-decoration: none;
  box-shadow: var(--shadow);
  transition: transform 0.16s ease, box-shadow 0.16s ease, border-color 0.16s ease;
}
.card:hover {
  transform: translateY(-3px);
  border-color: var(--accent);
  box-shadow: var(--shadow-hover);
}
.thumb-wrap {
  aspect-ratio: 4 / 3;
  background: radial-gradient(circle at 50% 45%, rgba(100, 145, 210, 0.14), transparent 75%);
  display: flex;
  align-items: center;
  justify-content: center;
  overflow: hidden;
  border-bottom: 1px solid var(--border);
}
.thumb-wrap img {
  width: 100%;
  height: 100%;
  object-fit: contain;
  display: block;
}
.thumb-placeholder {
  color: var(--muted);
  font-size: 0.9rem;
}
.card-body {
  padding: 0.95rem 1.05rem 1.1rem;
  display: flex;
  flex-direction: column;
  gap: 0.35rem;
  flex: 1;
}
.card-tag {
  font-family: ui-monospace, SFMono-Regular, Menlo, Monaco, Consolas, monospace;
  font-size: 0.78rem;
  color: var(--accent);
  font-weight: 600;
}
.card-title {
  margin: 0;
  font-size: 1.08rem;
  font-weight: 650;
}
.card-desc {
  margin: 0;
  font-size: 0.88rem;
  color: var(--muted);
  display: -webkit-box;
  -webkit-line-clamp: 3;
  -webkit-box-orient: vertical;
  overflow: hidden;
}
footer {
  max-width: 1240px;
  margin: 0 auto;
  padding: 1.5rem;
  border-top: 1px solid var(--border);
  color: var(--muted);
  font-size: 0.85rem;
  display: flex;
  flex-wrap: wrap;
  justify-content: space-between;
  gap: 0.75rem;
}
footer a { color: var(--accent); text-decoration: none; }
footer a:hover { text-decoration: underline; }
"""

BREADCRUMB_CSS = """\
<style>
.gh-pages-nav {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 0.75rem;
  margin: -1rem 0 1.4rem;
  padding-bottom: 0.75rem;
  border-bottom: 1px solid var(--border);
  font-size: 0.9rem;
}
.gh-pages-nav a {
  color: var(--accent);
  text-decoration: none;
  font-weight: 600;
}
.gh-pages-nav a:hover { text-decoration: underline; }
</style>
"""


def example_prefix(ex_dir: Path) -> str:
    return re.split(r"[-_]", ex_dir.name, maxsplit=1)[0]


def read_module_info(repo_root: Path) -> tuple[str, str]:
    text = (repo_root / "moon.mod").read_text(encoding="utf-8")
    name_m = re.search(r'(?m)^name\s*=\s*"([^"]+)"', text)
    ver_m = re.search(r'(?m)^version\s*=\s*"([^"]+)"', text)
    return (
        name_m.group(1) if name_m else "gmlewis/cad",
        ver_m.group(1) if ver_m else "0.0.0",
    )


def discover_examples(repo_root: Path) -> list[Path]:
    examples_dir = repo_root / "examples"
    found: list[Path] = []
    for p in sorted(examples_dir.iterdir()):
        if not p.is_dir():
            continue
        if p.name in ("common",):
            continue
        if (p / "moon.pkg").exists() or (p / "main.mbt").exists():
            found.append(p)
    return found


def extract_example_meta(ex_dir: Path) -> tuple[str, str]:
    """Return (pretty_title, short_description) from README.md or main.mbt."""
    slug = ex_dir.name
    pretty = re.sub(r"^\d+[-_]", "", slug).replace("-", " ").replace("_", " ").title()
    desc = ""
    readme = ex_dir / "README.md"
    if readme.exists():
        lines = [ln.strip() for ln in readme.read_text(encoding="utf-8").splitlines()]
        for ln in lines:
            if ln.startswith("# "):
                pretty = ln[2:].strip()
                break
        para: list[str] = []
        for ln in lines:
            if not ln:
                if para:
                    break
                continue
            if ln.startswith(("#", "```", "|", "![", "---")):
                if para:
                    break
                continue
            para.append(ln)
        if para:
            desc = " ".join(para)
    if not desc:
        for mbt in sorted(ex_dir.glob("*.mbt")):
            if mbt.name.endswith("_test.mbt"):
                continue
            para = []
            for ln in mbt.read_text(encoding="utf-8").splitlines()[:40]:
                s = ln.strip()
                if s.startswith("///|"):
                    if para:
                        break
                    continue
                if s.startswith("///"):
                    body = s[3:].strip()
                    if not body:
                        if para:
                            break
                        continue
                    if not para and (body == slug or body.startswith(slug + " ") or body.startswith("#")):
                        continue
                    para.append(body)
                elif para:
                    break
            if para:
                desc = " ".join(para)
                break
    return pretty, desc or f"Interactive CAD build package for {slug}."


def hash_step_data(path: Path) -> str:
    """Stream-hash a STEP file starting at the `DATA;` line (skipping `HEADER;`).

    If no `DATA;` line is found, hash the entire file.
    """
    h_data = hashlib.sha256()
    h_all = hashlib.sha256()
    in_data = False
    with path.open("rb") as f:
        for line in f:
            if not in_data:
                h_all.update(line)
                if line.strip() == b"DATA;":
                    in_data = True
                    h_data.update(line)
            else:
                h_data.update(line)
    return h_data.hexdigest() if in_data else h_all.hexdigest()


def parse_moon_work(repo_root: Path) -> dict[str, Path]:
    """Parse `moon.work` (if present) and map workspace module names to local dirs."""
    modules: dict[str, Path] = {}
    member_dirs: list[Path] = []
    work_file = repo_root / "moon.work"
    if work_file.is_file():
        text = work_file.read_text(encoding="utf-8")
        m = re.search(r"members\s*=\s*\[(.*?)\]", text, flags=re.DOTALL)
        if m:
            for rel in re.findall(r'"([^"]+)"', m.group(1)):
                d = (repo_root / rel).resolve()
                if d.is_dir():
                    member_dirs.append(d)
    if repo_root.resolve() not in member_dirs:
        member_dirs.insert(0, repo_root.resolve())

    for d in member_dirs:
        mod_file = d / "moon.mod"
        if not mod_file.is_file():
            continue
        mod_text = mod_file.read_text(encoding="utf-8")
        name_m = re.search(r'(?m)^name\s*=\s*"([^"]+)"', mod_text)
        if name_m:
            modules[name_m.group(1)] = d
    return modules


def parse_moon_pkg_imports(pkg_path: Path) -> list[str]:
    """Extract non-test imported package paths from a `moon.pkg` file."""
    if not pkg_path.is_file():
        return []
    text = pkg_path.read_text(encoding="utf-8")
    imports: list[str] = []
    for m in re.finditer(
        r'import\s*\{([^}]*)\}(?:\s*for\s*"([^"]+)")?',
        text,
        flags=re.DOTALL,
    ):
        for_target = m.group(2)
        if for_target in ("test", "wbtest"):
            continue
        body = re.sub(r"//[^\n]*", "", m.group(1))
        for pkg in re.findall(r'"([^"]+)"', body):
            imports.append(pkg)
    return imports


def _is_pkg_source_file(path: Path) -> bool:
    name = path.name
    if name.startswith(".") or name == ".DS_Store":
        return False
    if name.endswith("_test.mbt") or name.endswith("_wbtest.mbt"):
        return False
    if name.endswith(".md") or name == "pkg.generated.mbti":
        return False
    if name in ("moon.pkg", "moon.pkg.json"):
        return True
    return name.endswith((".mbt", ".c", ".h", ".json", ".py"))


def _collect_tree_source_files(root_dir: Path) -> list[Path]:
    """Recursively collect non-test source files under `root_dir`."""
    out: list[Path] = []
    if not root_dir.is_dir():
        return out
    for dirpath, dirnames, filenames in os.walk(root_dir):
        dirnames[:] = sorted(d for d in dirnames if d not in SKIP_DIRS and not d.startswith("."))
        dp = Path(dirpath)
        for fname in sorted(filenames):
            p = dp / fname
            if _is_pkg_source_file(p):
                out.append(p.resolve())
    return out


def _find_owning_member(pkg_dir: Path, workspace_modules: dict[str, Path]) -> Path | None:
    best: Path | None = None
    best_len = -1
    for mod_dir in workspace_modules.values():
        try:
            pkg_dir.relative_to(mod_dir)
        except ValueError:
            continue
        depth = len(mod_dir.parts)
        if depth > best_len:
            best = mod_dir
            best_len = depth
    return best


def _resolve_import_to_dir(imp: str, workspace_modules: dict[str, Path]) -> Path | None:
    best_mod: str | None = None
    for mod_name in workspace_modules:
        if imp == mod_name or imp.startswith(mod_name + "/"):
            if best_mod is None or len(mod_name) > len(best_mod):
                best_mod = mod_name
    if best_mod is None:
        return None
    mod_dir = workspace_modules[best_mod]
    sub = imp[len(best_mod):].lstrip("/")
    target = (mod_dir / sub).resolve() if sub else mod_dir.resolve()
    return target if target.is_dir() else None


def collect_example_source_files(repo_root: Path, ex_dir: Path) -> list[Path]:
    """Collect all transitive local MoonBit source files and pipeline scripts for an example."""
    repo_root_res = repo_root.resolve()
    ex_dir_res = ex_dir.resolve()
    workspace_modules = parse_moon_work(repo_root_res)

    queue: list[Path] = [ex_dir_res]
    cmd_dir = ex_dir_res / "cmd"
    if (cmd_dir / "moon.pkg").is_file():
        queue.append(cmd_dir.resolve())

    visited: set[Path] = set()
    collected: set[Path] = set()
    touched_members: set[Path] = set()

    while queue:
        pkg_dir = queue.pop(0)
        if pkg_dir in visited or not pkg_dir.is_dir():
            continue
        visited.add(pkg_dir)

        owner = _find_owning_member(pkg_dir, workspace_modules)
        if owner is not None:
            touched_members.add(owner)

        for child in sorted(pkg_dir.iterdir()):
            if child.is_file() and _is_pkg_source_file(child):
                collected.add(child.resolve())

        pkg_file = pkg_dir / "moon.pkg"
        for imp in parse_moon_pkg_imports(pkg_file):
            target = _resolve_import_to_dir(imp, workspace_modules)
            if target is not None and target not in visited:
                queue.append(target)

    for member_dir in touched_members:
        mod_file = member_dir / "moon.mod"
        if mod_file.is_file():
            collected.add(mod_file.resolve())

    pipeline_scripts = [
        repo_root_res / "build-part.sh",
        repo_root_res / "examples" / "run-example.sh",
        repo_root_res / "scripts" / "step_to_glb.py",
        repo_root_res / "scripts" / "render_views.py",
        repo_root_res / "scripts" / "check_explode.py",
    ]
    for sp in pipeline_scripts:
        if sp.is_file():
            collected.add(sp.resolve())

    explode_plan_dir = repo_root_res / "scripts" / "explode_plan"
    for p in _collect_tree_source_files(explode_plan_dir):
        collected.add(p)

    return sorted(collected, key=lambda p: str(p))


def get_tool_versions() -> dict[str, str]:
    """Record external CAD/rendering tool versions for cache invalidation."""
    solidcraft_ver = "missing"
    try:
        res = subprocess.run(
            ["solidcraft-cli", "--version"],
            capture_output=True,
            text=True,
            timeout=10,
            check=False,
        )
        if res.returncode == 0:
            out = (res.stdout or res.stderr).strip()
            solidcraft_ver = out or "present"
    except (FileNotFoundError, subprocess.TimeoutExpired, OSError):
        solidcraft_ver = "missing"

    occt_path = shutil.which("occt-draw") or shutil.which("DRAWEXE") or "missing"
    return {
        "solidcraft-cli": solidcraft_ver,
        "occt": occt_path,
    }


def _hash_file_into(h: "hashlib._Hash", label: str, path: Path) -> None:
    h.update(label.encode("utf-8"))
    h.update(b"\0")
    with path.open("rb") as f:
        while True:
            chunk = f.read(65536)
            if not chunk:
                break
            h.update(chunk)
    h.update(b"\0")


def _rel_label(repo_root: Path, path: Path) -> str:
    try:
        return os.path.relpath(path.resolve(), repo_root.resolve()).replace(os.sep, "/")
    except ValueError:
        return path.resolve().as_posix()


def compute_source_hash(
    repo_root: Path,
    ex_dir: Path,
    tool_versions: dict[str, str],
) -> str:
    """Compute SHA-256 over all transitive source files, pipeline scripts, and tool versions."""
    h = hashlib.sha256()
    files = collect_example_source_files(repo_root, ex_dir)
    for p in files:
        _hash_file_into(h, _rel_label(repo_root, p), p)
    for k, v in sorted(tool_versions.items()):
        h.update(f"tool:{k}={v}\0".encode("utf-8"))
    return h.hexdigest()


def compute_geometry_hash(
    repo_root: Path,
    build_dir: Path,
    tool_versions: dict[str, str],
) -> str:
    """Compute SHA-256 over STEP DATA sections, explode-offsets.json, post-scripts, and tools."""
    h = hashlib.sha256()
    assembly_step = build_dir / "assembly.step"
    h.update(
        f"assembly.step:{hash_step_data(assembly_step) if assembly_step.is_file() else 'missing'}\0".encode(
            "utf-8"
        )
    )
    exploded_step = build_dir / "exploded.step"
    h.update(
        f"exploded.step:{hash_step_data(exploded_step) if exploded_step.is_file() else 'none'}\0".encode(
            "utf-8"
        )
    )
    offsets_json = build_dir / "explode-offsets.json"
    if offsets_json.is_file():
        _hash_file_into(h, "explode-offsets.json", offsets_json)
    else:
        h.update(b"explode-offsets.json:none\0")

    repo_root_res = repo_root.resolve()
    post_files: list[Path] = []
    for rel in (
        "scripts/step_to_glb.py",
        "scripts/render_views.py",
        "scripts/check_explode.py",
    ):
        p = repo_root_res / rel
        if p.is_file():
            post_files.append(p.resolve())
    post_files.extend(_collect_tree_source_files(repo_root_res / "scripts" / "explode_plan"))
    for p in sorted(set(post_files), key=lambda x: str(x)):
        _hash_file_into(h, _rel_label(repo_root_res, p), p)

    for k, v in sorted(tool_versions.items()):
        h.update(f"tool:{k}={v}\0".encode("utf-8"))
    return h.hexdigest()


def compute_template_hash(repo_root: Path, ex_dir: Path, repo_url: str) -> str:
    """Compute SHA-256 over example README, CSS/JS viewer assets, generator script, and repo URL."""
    h = hashlib.sha256()
    candidates = [
        ("example/README.md", ex_dir / "README.md"),
        ("scripts/md-view.css", repo_root / "scripts" / "md-view.css"),
        ("scripts/viewer.js", repo_root / "scripts" / "viewer.js"),
        ("scripts/build_gh_pages.py", repo_root / "scripts" / "build_gh_pages.py"),
    ]
    for label, p in candidates:
        if p.is_file():
            _hash_file_into(h, label, p)
        else:
            h.update(f"{label}:none\0".encode("utf-8"))
    h.update(f"repo_url:{repo_url}\0".encode("utf-8"))
    return h.hexdigest()


def load_manifest(cache_dir: Path | None) -> dict[str, dict[str, str]]:
    if cache_dir is None:
        return {}
    mpath = cache_dir / "manifest.json"
    if not mpath.is_file():
        return {}
    try:
        data = json.loads(mpath.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        return {}
    if not isinstance(data, dict) or data.get("schema") != MANIFEST_SCHEMA:
        return {}
    examples = data.get("examples")
    if not isinstance(examples, dict):
        return {}
    out: dict[str, dict[str, str]] = {}
    for slug, entry in examples.items():
        if isinstance(slug, str) and isinstance(entry, dict):
            out[slug] = {str(k): str(v) for k, v in entry.items()}
    return out


def save_manifest(site_dir: Path, entries: dict[str, dict[str, str]]) -> None:
    payload = {
        "schema": MANIFEST_SCHEMA,
        "examples": {k: entries[k] for k in sorted(entries)},
    }
    (site_dir / "manifest.json").write_text(
        json.dumps(payload, indent=2, sort_keys=True) + "\n",
        encoding="utf-8",
    )


def precompile_moonbit(repo_root: Path, example_dirs: list[Path] | None = None) -> None:
    """Pre-compile only the needed MoonBit targets once before parallel fan-out."""
    targets: list[str] = []
    if example_dirs:
        for ex_dir in example_dirs:
            run_dir = ex_dir / "cmd" if (ex_dir / "cmd").is_dir() else ex_dir
            try:
                targets.append(run_dir.relative_to(repo_root).as_posix())
            except ValueError:
                targets.append(str(run_dir))
        explode_plan_dir = repo_root / "scripts" / "explode_plan"
        if (explode_plan_dir / "main.mbt").is_file():
            targets.append("scripts/explode_plan")
    cmd = ["moon", "build", "--release", *targets]
    print(f"==> Pre-compiling MoonBit targets ({len(targets) if targets else 'all'}) ...", flush=True)
    subprocess.run(
        cmd,
        cwd=str(repo_root),
        check=True,
    )


def build_example_package(
    repo_root: Path,
    ex_dir: Path,
    reuse_build: bool,
    render_jobs: int = 1,
) -> Path:
    prefix = example_prefix(ex_dir)
    build_dir = repo_root / "build" / prefix
    if reuse_build and (build_dir / "START-HERE.md").exists() and (build_dir / "assembly.glb").exists():
        print(f"==> Reusing existing build package: build/{prefix}/")
        return build_dir
    print(f"==> Building {ex_dir.name} via ./build-part.sh {prefix} --no-html --render-jobs {render_jobs} ...")
    subprocess.run(
        ["./build-part.sh", prefix, "--no-html", "--render-jobs", str(render_jobs)],
        cwd=str(repo_root),
        check=True,
    )
    return build_dir


def make_card_from_site(ex_dir: Path, site_ex_dir: Path) -> dict[str, str]:
    title, desc = extract_example_meta(ex_dir)
    thumb_rel = ""
    views_dst = site_ex_dir / "views"
    if (views_dst / "iso.png").is_file():
        thumb_rel = f"examples/{ex_dir.name}/views/iso.png"
    elif views_dst.is_dir():
        pngs = sorted(views_dst.glob("*.png"))
        if pngs:
            thumb_rel = f"examples/{ex_dir.name}/views/{pngs[0].name}"
    return {
        "slug": ex_dir.name,
        "title": title,
        "desc": desc,
        "href": f"examples/{ex_dir.name}/",
        "thumb": thumb_rel,
    }


def render_example_page(
    repo_root: Path,
    ex_dir: Path,
    build_dir: Path,
    site_ex_dir: Path,
    repo_url: str,
) -> dict[str, str]:
    site_ex_dir.mkdir(parents=True, exist_ok=True)
    start_md = build_dir / "START-HERE.md"
    out_html = site_ex_dir / "index.html"
    css_path = repo_root / "scripts" / "md-view.css"

    # Render START-HERE.md -> index.html using pandoc (with HTTP-fetched GLB,
    # NOT base64-embedded, so GitHub Pages loads fast and stays compact).
    title, desc = extract_example_meta(ex_dir)
    subprocess.run(
        [
            "pandoc",
            str(start_md),
            "-o",
            str(out_html),
            "--standalone",
            "--css",
            str(css_path),
            "--embed-resources",
            "--resource-path",
            str(build_dir),
            "--metadata",
            f"title={ex_dir.name} — {title}",
            "--metadata",
            "lang=en",
        ],
        cwd=str(repo_root),
        check=True,
    )

    # Copy interactive 3D viewer assets & views gallery alongside index.html.
    for fname in ("assembly.glb", "assembly.gltf", "explode.json"):
        src = build_dir / fname
        if src.exists():
            shutil.copy2(src, site_ex_dir / fname)
    # Always copy the latest viewer.js from scripts/viewer.js so JS edits take effect.
    vjs = repo_root / "scripts" / "viewer.js"
    if vjs.exists():
        shutil.copy2(vjs, site_ex_dir / "viewer.js")
    elif (build_dir / "viewer.js").exists():
        shutil.copy2(build_dir / "viewer.js", site_ex_dir / "viewer.js")

    views_src = build_dir / "views"
    views_dst = site_ex_dir / "views"
    thumb_rel = ""
    if views_src.is_dir():
        views_dst.mkdir(parents=True, exist_ok=True)
        for img in sorted(views_src.glob("*.png")):
            shutil.copy2(img, views_dst / img.name)
        if (views_dst / "iso.png").exists():
            thumb_rel = f"examples/{ex_dir.name}/views/iso.png"
        else:
            pngs = sorted(views_dst.glob("*.png"))
            if pngs:
                thumb_rel = f"examples/{ex_dir.name}/views/{pngs[0].name}"

    # Inject breadcrumb navigation back to catalog and GitHub source link.
    page_html = out_html.read_text(encoding="utf-8")
    nav = (
        BREADCRUMB_CSS
        + '<nav class="gh-pages-nav">'
        + '<a href="../../">← All Examples</a>'
        + f'<a href="{html.escape(repo_url)}/tree/master/examples/{html.escape(ex_dir.name)}" target="_blank" rel="noopener">View Source on GitHub ↗</a>'
        + "</nav>\n"
    )
    if "<body>" in page_html:
        page_html = page_html.replace("<body>", "<body>\n" + nav, 1)
    # Remove any base64-embedded GLB/GLTF blobs if present (HTTP fetch is used).
    page_html = re.sub(
        r'<script id="embedded-assembly-(?:glb|gltf)"[^>]*>.*?</script>\s*',
        "",
        page_html,
        flags=re.DOTALL,
    )
    out_html.write_text(page_html, encoding="utf-8")

    return {
        "slug": ex_dir.name,
        "title": title,
        "desc": desc,
        "href": f"examples/{ex_dir.name}/",
        "thumb": thumb_rel,
    }


def write_catalog_index(
    site_dir: Path,
    module_name: str,
    version: str,
    repo_url: str,
    cards: list[dict[str, str]],
) -> None:
    card_html: list[str] = []
    for c in cards:
        thumb = (
            f'<img src="{html.escape(c["thumb"])}" alt="{html.escape(c["title"])}" loading="lazy">'
            if c["thumb"]
            else '<span class="thumb-placeholder">Interactive 3D Assembly</span>'
        )
        search_text = html.escape(f'{c["slug"]} {c["title"]} {c["desc"]}'.lower())
        card_html.append(
            f'<a class="card" href="{html.escape(c["href"])}" data-search="{search_text}">\n'
            f'  <div class="thumb-wrap">{thumb}</div>\n'
            f'  <div class="card-body">\n'
            f'    <div class="card-tag">examples/{html.escape(c["slug"])}</div>\n'
            f'    <h2 class="card-title">{html.escape(c["title"])}</h2>\n'
            f'    <p class="card-desc">{html.escape(c["desc"])}</p>\n'
            f'  </div>\n'
            f'</a>'
        )

    doc = f"""<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>{html.escape(module_name)} — Interactive CAD Catalog</title>
  <style>{CATALOG_CSS}</style>
</head>
<body>
  <header class="hero">
    <div class="hero-top">
      <h1>{html.escape(module_name)}</h1>
      <div class="hero-links">
        <span class="pill">v{html.escape(version)}</span>
        <a class="pill" href="{html.escape(repo_url)}" target="_blank" rel="noopener">GitHub Repo ↗</a>
      </div>
    </div>
    <p class="subtitle">
      Interactive 3D assembly catalog generated from MoonBit CAD source code.
      Click any build below for its interactive exploding 3D viewer, bill of materials,
      3D-printing guide, and step-by-step assembly procedure.
    </p>
    <input type="search" id="filter" class="search-bar" placeholder="Filter {len(cards)} examples…" aria-label="Filter examples">
  </header>
  <main>
    <div class="grid" id="catalog-grid">
      {"".join(card_html)}
    </div>
  </main>
  <footer>
    <span>Generated locally by <code>./publish-gh-pages.sh</code> ({len(cards)} examples)</span>
    <a href="{html.escape(repo_url)}" target="_blank" rel="noopener">{html.escape(repo_url)}</a>
  </footer>
  <script>
    const input = document.getElementById("filter");
    const cards = Array.from(document.querySelectorAll("#catalog-grid .card"));
    input.addEventListener("input", () => {{
      const q = input.value.trim().toLowerCase();
      for (const c of cards) {{
        const hay = c.getAttribute("data-search") || "";
        c.style.display = !q || hay.includes(q) ? "" : "none";
      }}
    }});
  </script>
</body>
</html>
"""
    (site_dir / "index.html").write_text(doc, encoding="utf-8")
    (site_dir / ".nojekyll").write_text("", encoding="utf-8")


def _schedule_key(repo_root: Path, ex_dir: Path) -> tuple[int, int, str]:
    """Order heaviest examples first (by existing STEP size, or known heavy prefixes)."""
    prefix = example_prefix(ex_dir)
    step_path = repo_root / "build" / prefix / "assembly.step"
    if step_path.is_file():
        return (0, -step_path.stat().st_size, ex_dir.name)
    rank = HEAVY_FALLBACK_ORDER.get(prefix, 0)
    return (1, -rank, ex_dir.name)


def _copy_cached_geometry_to_build(cached_ex_dir: Path, build_dir: Path) -> None:
    """Copy cached GLB/GLTF/explode/views from cache into `build/<prefix>/`."""
    build_dir.mkdir(parents=True, exist_ok=True)
    for fname in ("assembly.glb", "assembly.gltf", "explode.json"):
        src = cached_ex_dir / fname
        if src.is_file():
            shutil.copy2(src, build_dir / fname)
    views_src = cached_ex_dir / "views"
    if views_src.is_dir():
        views_dst = build_dir / "views"
        views_dst.mkdir(parents=True, exist_ok=True)
        for img in sorted(views_src.glob("*.png")):
            shutil.copy2(img, views_dst / img.name)


def _process_example_worker(
    repo_root: Path,
    ex_dir: Path,
    site_dir: Path,
    cache_dir: Path | None,
    cached_entry: dict[str, str],
    source_hash: str,
    template_hash: str,
    tool_versions: dict[str, str],
    repo_url: str,
    reuse_build: bool,
    no_cache: bool,
    render_jobs: int,
) -> tuple[str, dict[str, str], dict[str, str], str]:
    """Build or Tier-2-reuse a single example. Returns (slug, card, manifest_entry, tier)."""
    slug = ex_dir.name
    prefix = example_prefix(ex_dir)
    build_dir = repo_root / "build" / prefix
    site_ex_dir = site_dir / "examples" / slug

    if reuse_build:
        build_example_package(repo_root, ex_dir, reuse_build=True, render_jobs=render_jobs)
        geometry_hash = compute_geometry_hash(repo_root, build_dir, tool_versions)
        card = render_example_page(repo_root, ex_dir, build_dir, site_ex_dir, repo_url)
        entry = {
            "source_hash": source_hash,
            "geometry_hash": geometry_hash,
            "template_hash": template_hash,
        }
        return slug, card, entry, "tier3"

    cached_ex_dir = (cache_dir / "examples" / slug) if cache_dir is not None else None
    has_cached_geom = (
        not no_cache
        and cached_ex_dir is not None
        and (cached_ex_dir / "assembly.glb").is_file()
        and bool(cached_entry.get("geometry_hash"))
    )

    if has_cached_geom and cached_ex_dir is not None:
        print(f"==> [Tier 2 check] Generating STEP for {slug} via ./build-part.sh {prefix} --generate-only ...")
        subprocess.run(
            ["./build-part.sh", prefix, "--generate-only"],
            cwd=str(repo_root),
            check=True,
        )
        geometry_hash = compute_geometry_hash(repo_root, build_dir, tool_versions)
        if geometry_hash == cached_entry["geometry_hash"]:
            print(f"==> [Tier 2 HIT] Geometry unchanged for {slug}; reusing cached GLB & views")
            _copy_cached_geometry_to_build(cached_ex_dir, build_dir)
            card = render_example_page(repo_root, ex_dir, build_dir, site_ex_dir, repo_url)
            entry = {
                "source_hash": source_hash,
                "geometry_hash": geometry_hash,
                "template_hash": template_hash,
            }
            return slug, card, entry, "tier2"

        print(
            f"==> [Tier 3] Geometry changed for {slug}; running ./build-part.sh {prefix} "
            f"--post-only --no-html --render-jobs {render_jobs} ..."
        )
        subprocess.run(
            ["./build-part.sh", prefix, "--post-only", "--no-html", "--render-jobs", str(render_jobs)],
            cwd=str(repo_root),
            check=True,
        )
        card = render_example_page(repo_root, ex_dir, build_dir, site_ex_dir, repo_url)
        entry = {
            "source_hash": source_hash,
            "geometry_hash": geometry_hash,
            "template_hash": template_hash,
        }
        return slug, card, entry, "tier3"

    # Cold miss / --no-cache -> Tier 3 full build
    print(f"==> [Tier 3] Building {slug} via ./build-part.sh {prefix} --no-html --render-jobs {render_jobs} ...")
    subprocess.run(
        ["./build-part.sh", prefix, "--no-html", "--render-jobs", str(render_jobs)],
        cwd=str(repo_root),
        check=True,
    )
    geometry_hash = compute_geometry_hash(repo_root, build_dir, tool_versions)
    card = render_example_page(repo_root, ex_dir, build_dir, site_ex_dir, repo_url)
    entry = {
        "source_hash": source_hash,
        "geometry_hash": geometry_hash,
        "template_hash": template_hash,
    }
    return slug, card, entry, "tier3"


def get_repo_root() -> Path:
    return Path(__file__).resolve().parent.parent


def main(argv: list[str] | None = None) -> int:
    start_time = time.monotonic()
    default_jobs = min(4, os.cpu_count() or 1)
    parser = argparse.ArgumentParser(description="Build GitHub Pages catalog for moonbit-cad.")
    parser.add_argument("--out", default="_site", help="Output directory (default: _site)")
    parser.add_argument("--only", default="", help="Comma-separated prefixes or slugs to build (e.g. 02,05)")
    parser.add_argument("--reuse-build", action="store_true", help="Reuse existing build/<NN>/ packages when present")
    parser.add_argument("--style-only", action="store_true", help="Refresh HTML/CSS/JS only without rebuilding any models")
    parser.add_argument("--cache-from", default="", help="Existing site dir (with manifest.json & examples/) to reuse")
    parser.add_argument(
        "--no-cache",
        "--force",
        dest="no_cache",
        action="store_true",
        help="Ignore cache and rebuild all selected examples",
    )
    parser.add_argument(
        "--jobs",
        type=int,
        default=default_jobs,
        help=f"Number of examples to build in parallel (default: {default_jobs})",
    )
    parser.add_argument("--repo-url", default="https://github.com/gmlewis/moonbit-cad", help="GitHub repository URL")
    args = parser.parse_args(argv)

    jobs = max(1, args.jobs)
    repo_root = get_repo_root()
    site_dir = Path(args.out)
    if not site_dir.is_absolute():
        site_dir = repo_root / site_dir

    cache_dir: Path | None = None
    if args.cache_from and not args.no_cache:
        cd = Path(args.cache_from)
        if not cd.is_absolute():
            cd = repo_root / cd
        if cd.is_dir():
            cache_dir = cd

    only_tokens = {t.strip().lower() for t in args.only.split(",") if t.strip()}
    all_examples = discover_examples(repo_root)
    examples = all_examples
    if only_tokens:
        examples = [
            p for p in all_examples
            if p.name.lower() in only_tokens
            or example_prefix(p).lower() in only_tokens
            or example_prefix(p).lstrip("0") in {t.lstrip("0") for t in only_tokens}
        ]
        if not examples:
            print(f"error: no examples matched --only {args.only}", file=sys.stderr)
            return 2

    if args.style_only:
        if not site_dir.exists():
            print(f"error: --style-only requires an existing {site_dir} directory", file=sys.stderr)
            return 2

    site_dir.mkdir(parents=True, exist_ok=True)
    (site_dir / "examples").mkdir(parents=True, exist_ok=True)

    # Preserve api/ from cache if site_dir/api does not already exist.
    if cache_dir is not None and (cache_dir / "api").is_dir() and not (site_dir / "api").exists():
        shutil.copytree(cache_dir / "api", site_dir / "api")

    module_name, version = read_module_info(repo_root)

    if args.style_only:
        cards: list[dict[str, str]] = []
        for ex_dir in examples:
            site_ex_dir = site_dir / "examples" / ex_dir.name
            prefix = example_prefix(ex_dir)
            build_dir = repo_root / "build" / prefix
            if (build_dir / "START-HERE.md").exists() and site_ex_dir.is_dir():
                print(f"==> Refreshing HTML/CSS/JS for examples/{ex_dir.name}/ ...")
                cards.append(render_example_page(repo_root, ex_dir, build_dir, site_ex_dir, args.repo_url))
            elif (site_ex_dir / "index.html").is_file():
                print(f"==> Updating viewer.js for examples/{ex_dir.name}/ ...")
                vjs = repo_root / "scripts" / "viewer.js"
                if vjs.exists():
                    shutil.copy2(vjs, site_ex_dir / "viewer.js")
                cards.append(make_card_from_site(ex_dir, site_ex_dir))
        write_catalog_index(site_dir, module_name, version, args.repo_url, cards)
        elapsed = time.monotonic() - start_time
        print(f"==> Built {len(cards)} example page(s) into {site_dir} in {elapsed:.1f}s")
        return 0

    tool_versions = get_tool_versions()
    cached_manifest = load_manifest(cache_dir) if (cache_dir is not None and not args.no_cache) else {}
    existing_site_manifest = load_manifest(site_dir) if only_tokens else {}

    cards_by_slug: dict[str, dict[str, str]] = {}
    manifest_entries: dict[str, dict[str, str]] = dict(existing_site_manifest)
    tier_counts = {"tier1": 0, "tier2": 0, "tier3": 0}

    # Phase 1: classify examples into Tier 1 hits vs builds needing execution.
    pending_work: list[tuple[Path, str, str, dict[str, str]]] = []
    use_cache = cache_dir is not None and not args.no_cache and not args.reuse_build

    for ex_dir in examples:
        slug = ex_dir.name
        source_hash = compute_source_hash(repo_root, ex_dir, tool_versions)
        template_hash = compute_template_hash(repo_root, ex_dir, args.repo_url)
        cached_entry = cached_manifest.get(slug, {})
        cached_ex_dir = (cache_dir / "examples" / slug) if cache_dir is not None else None
        site_ex_dir = site_dir / "examples" / slug

        if (
            use_cache
            and cached_ex_dir is not None
            and (cached_ex_dir / "index.html").is_file()
            and (cached_ex_dir / "assembly.glb").is_file()
            and cached_entry.get("source_hash") == source_hash
            and cached_entry.get("template_hash") == template_hash
        ):
            print(f"==> [Tier 1 HIT] Reusing cached examples/{slug}/ verbatim")
            if cached_ex_dir.resolve() != site_ex_dir.resolve():
                if site_ex_dir.exists():
                    shutil.rmtree(site_ex_dir)
                shutil.copytree(cached_ex_dir, site_ex_dir)
            cards_by_slug[slug] = make_card_from_site(ex_dir, site_ex_dir)
            manifest_entries[slug] = {
                "source_hash": source_hash,
                "geometry_hash": cached_entry.get("geometry_hash", ""),
                "template_hash": template_hash,
            }
            tier_counts["tier1"] += 1
        else:
            pending_work.append((ex_dir, source_hash, template_hash, cached_entry))

    # Phase 2: pre-compile MoonBit once before parallel fan-out if any example needs MoonBit.
    needs_moonbit = False
    if pending_work:
        if args.reuse_build:
            for ex_dir, _, _, _ in pending_work:
                bdir = repo_root / "build" / example_prefix(ex_dir)
                if not ((bdir / "START-HERE.md").exists() and (bdir / "assembly.glb").exists()):
                    needs_moonbit = True
                    break
        else:
            needs_moonbit = True

    if needs_moonbit:
        precompile_moonbit(repo_root, [item[0] for item in pending_work])

    # Phase 3: schedule heaviest examples first and run in parallel.
    if pending_work:
        pending_work.sort(key=lambda item: _schedule_key(repo_root, item[0]))
        effective_jobs = min(jobs, len(pending_work))
        render_jobs = max(1, (os.cpu_count() or 1) // max(1, effective_jobs))

        with ThreadPoolExecutor(max_workers=effective_jobs) as pool:
            futures = [
                pool.submit(
                    _process_example_worker,
                    repo_root,
                    ex_dir,
                    site_dir,
                    cache_dir,
                    cached_entry,
                    source_hash,
                    template_hash,
                    tool_versions,
                    args.repo_url,
                    args.reuse_build,
                    args.no_cache,
                    render_jobs,
                )
                for ex_dir, source_hash, template_hash, cached_entry in pending_work
            ]
            for fut in as_completed(futures):
                slug, card, entry, tier = fut.result()
                cards_by_slug[slug] = card
                manifest_entries[slug] = entry
                tier_counts[tier] += 1

    # Remove stale example subdirectories on full builds (preserving site_dir/api/).
    if not only_tokens:
        valid_slugs = {p.name for p in all_examples}
        examples_out_dir = site_dir / "examples"
        if examples_out_dir.is_dir():
            for child in list(examples_out_dir.iterdir()):
                if child.is_dir() and child.name not in valid_slugs:
                    shutil.rmtree(child)
        manifest_entries = {k: v for k, v in manifest_entries.items() if k in valid_slugs}

    # Emit cards and manifest in canonical example slug order.
    ordered_cards = [cards_by_slug[p.name] for p in examples if p.name in cards_by_slug]
    write_catalog_index(site_dir, module_name, version, args.repo_url, ordered_cards)
    save_manifest(site_dir, manifest_entries)

    elapsed = time.monotonic() - start_time
    print(f"==> Built {len(ordered_cards)} example page(s) into {site_dir}")
    print(
        f"==> Summary: {tier_counts['tier1']} reused (Tier 1), "
        f"{tier_counts['tier2']} geometry-reused (Tier 2), "
        f"{tier_counts['tier3']} rebuilt (Tier 3) in {elapsed:.1f}s"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
