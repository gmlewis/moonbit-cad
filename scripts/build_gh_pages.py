#!/usr/bin/env python3
"""Build the static GitHub Pages catalog site for moonbit-cad (`_site/`).

Discovers every runnable example under `examples/<NN>-*`, builds its full
package via `./build-part.sh` (unless `--reuse-build` is set and `build/<NN>/`
already exists), renders each example's `START-HERE.md` as
`_site/examples/<dir>/index.html` (with HTTP-fetched `assembly.glb`,
`explode.json`, `viewer.js`, and `views/*.png` — no base64 bloat), and writes
a responsive catalog landing page at `_site/index.html`.

The published site also carries `_site/api/`, the `moon doc` output for all
three sibling modules (`api/cad`, `api/step`, `api/urdf`). It is built
separately by `scripts/build_apidocs.sh`, which runs `moon doc` in each repo
and drops the HTML under `_site/api/`; run it before this script if the site
should ship fresh API docs. Nothing here builds or publishes `api/`; both
scripts only write files under `_site/`.
"""

from __future__ import annotations

import argparse
import html
import json
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path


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


def build_example_package(repo_root: Path, ex_dir: Path, reuse_build: bool) -> Path:
    prefix = re.split(r"[-_]", ex_dir.name, maxsplit=1)[0]
    build_dir = repo_root / "build" / prefix
    if reuse_build and (build_dir / "START-HERE.md").exists() and (build_dir / "assembly.glb").exists():
        print(f"==> Reusing existing build package: build/{prefix}/")
        return build_dir
    print(f"==> Building {ex_dir.name} via ./build-part.sh {prefix} ...")
    subprocess.run(
        ["./build-part.sh", prefix],
        cwd=str(repo_root),
        check=True,
    )
    return build_dir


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


def main() -> int:
    parser = argparse.ArgumentParser(description="Build GitHub Pages catalog for moonbit-cad.")
    parser.add_argument("--out", default="_site", help="Output directory (default: _site)")
    parser.add_argument("--only", default="", help="Comma-separated prefixes or slugs to build (e.g. 02,05)")
    parser.add_argument("--reuse-build", action="store_true", help="Reuse existing build/<NN>/ packages when present")
    parser.add_argument("--style-only", action="store_true", help="Refresh HTML/CSS/JS only without rebuilding any models")
    parser.add_argument("--repo-url", default="https://github.com/gmlewis/moonbit-cad", help="GitHub repository URL")
    args = parser.parse_args()

    repo_root = Path(__file__).resolve().parent.parent
    site_dir = Path(args.out)
    if not site_dir.is_absolute():
        site_dir = repo_root / site_dir

    only_tokens = {t.strip().lower() for t in args.only.split(",") if t.strip()}
    examples = discover_examples(repo_root)
    if only_tokens:
        examples = [
            p for p in examples
            if p.name.lower() in only_tokens
            or re.split(r"[-_]", p.name, maxsplit=1)[0].lower() in only_tokens
            or re.split(r"[-_]", p.name, maxsplit=1)[0].lstrip("0") in {t.lstrip("0") for t in only_tokens}
        ]
        if not examples:
            print(f"error: no examples matched --only {args.only}", file=sys.stderr)
            return 2

    if args.style_only:
        if not site_dir.exists():
            print(f"error: --style-only requires an existing {site_dir} directory", file=sys.stderr)
            return 2
    elif site_dir.exists() and not only_tokens:
        shutil.rmtree(site_dir)
    site_dir.mkdir(parents=True, exist_ok=True)

    module_name, version = read_module_info(repo_root)
    cards: list[dict[str, str]] = []
    for ex_dir in examples:
        site_ex_dir = site_dir / "examples" / ex_dir.name
        if args.style_only:
            prefix = re.split(r"[-_]", ex_dir.name, maxsplit=1)[0]
            build_dir = repo_root / "build" / prefix
            if (build_dir / "START-HERE.md").exists() and site_ex_dir.is_dir():
                print(f"==> Refreshing HTML/CSS/JS for examples/{ex_dir.name}/ ...")
                card = render_example_page(repo_root, ex_dir, build_dir, site_ex_dir, args.repo_url)
                cards.append(card)
            elif (site_ex_dir / "index.html").is_file():
                print(f"==> Updating viewer.js for examples/{ex_dir.name}/ ...")
                vjs = repo_root / "scripts" / "viewer.js"
                if vjs.exists():
                    shutil.copy2(vjs, site_ex_dir / "viewer.js")
                title, desc = extract_example_meta(ex_dir)
                thumb_rel = ""
                if (site_ex_dir / "views" / "iso.png").is_file():
                    thumb_rel = f"examples/{ex_dir.name}/views/iso.png"
                cards.append({
                    "slug": ex_dir.name,
                    "title": title,
                    "desc": desc,
                    "href": f"examples/{ex_dir.name}/",
                    "thumb": thumb_rel,
                })
            continue
        build_dir = build_example_package(repo_root, ex_dir, args.reuse_build)
        card = render_example_page(
            repo_root,
            ex_dir,
            build_dir,
            site_ex_dir,
            args.repo_url,
        )
        cards.append(card)

    write_catalog_index(site_dir, module_name, version, args.repo_url, cards)
    print(f"==> Built {len(cards)} example page(s) into {site_dir}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
