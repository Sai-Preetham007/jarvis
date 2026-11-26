#!/usr/bin/env python3
"""Builds the Jarvis website from website/page.html.

  python3 scripts/build-site.py [ARTIFACT_OUT]

- docs/              GitHub Pages site: a full HTML document, fonts and images served
                     next to it, the two first-screen fonts preloaded. (make site)
- ARTIFACT_OUT       optional: the same page as a fragment with the fonts embedded as
                     data URIs, for the claude.ai preview (it can't load files as fonts).
"""
import base64
import pathlib
import shutil
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
SRC = ROOT / "website"
DOCS = ROOT / "docs"
SITE_URL = "https://sai-preetham007.github.io/jarvis/"

FONTS = [  # (family, weight, file)
    ("Familjen Grotesk", 600, "familjen-grotesk-600.woff2"),
    ("Familjen Grotesk", 700, "familjen-grotesk-700.woff2"),
    ("Instrument Sans", 400, "instrument-sans-400.woff2"),
    ("Instrument Sans", 500, "instrument-sans-500.woff2"),
    ("Instrument Sans", 600, "instrument-sans-600.woff2"),
    ("IBM Plex Mono", 400, "ibm-plex-mono-400.woff2"),
    ("IBM Plex Mono", 500, "ibm-plex-mono-500.woff2"),
]
PRELOAD = ["instrument-sans-400.woff2", "familjen-grotesk-700.woff2"]  # hero text


def font_css(src_for):
    return "\n".join(
        f'@font-face {{ font-family: "{fam}"; font-style: normal; font-weight: {w}; '
        f'font-display: swap; src: url({src_for(f)}) format("woff2"); }}'
        for fam, w, f in FONTS
    )


def main():
    page = (SRC / "page.html").read_text()
    assert "/*FONTS*/" in page

    # --- GitHub Pages: full document -------------------------------------------------
    split = page.index("<nav")
    head_part, body_part = page[:split], page[split:]
    head_part = head_part.replace("/*FONTS*/", font_css(lambda f: f"fonts/{f}"))
    head_part = head_part.replace('<meta name="claude:viewport-fit-sides" content="cover">\n', "")
    desc = ("Free voice dictation for Mac. Talk, and your words appear in any app while you speak. "
            "Private, offline, and it answers only to your voice.")
    preloads = "\n".join(
        f'<link rel="preload" href="fonts/{f}" as="font" type="font/woff2" crossorigin>' for f in PRELOAD)
    doc = f"""<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<meta name="description" content="{desc}">
<meta name="theme-color" content="#0E0D24">
<meta property="og:type" content="website">
<meta property="og:title" content="Jarvis for Mac: Talk. It types.">
<meta property="og:description" content="{desc}">
<meta property="og:url" content="{SITE_URL}">
<meta property="og:image" content="{SITE_URL}img/og.jpg">
<meta name="twitter:card" content="summary_large_image">
<link rel="canonical" href="{SITE_URL}">
<link rel="icon" type="image/png" sizes="32x32" href="img/favicon-32.png">
<link rel="apple-touch-icon" href="img/apple-touch-icon.png">
{preloads}
<style>html{{-webkit-text-size-adjust:100%}} body{{margin:0}} [hidden]{{display:none!important}}</style>
{head_part}</head>
<body>
{body_part}
</body>
</html>
"""
    if DOCS.exists():
        shutil.rmtree(DOCS)
    (DOCS / "img").mkdir(parents=True)
    (DOCS / "fonts").mkdir()
    (DOCS / "index.html").write_text(doc)
    (DOCS / ".nojekyll").write_text("")  # serve files as-is, no Jekyll build step
    for f in (SRC / "img").iterdir():
        shutil.copy(f, DOCS / "img" / f.name)
    for f in (SRC / "fonts").iterdir():
        shutil.copy(f, DOCS / "fonts" / f.name)
    total = sum(p.stat().st_size for p in DOCS.rglob("*") if p.is_file())
    print(f"docs/: {len(list(DOCS.rglob('*.*')))} files, {total / 1024:.0f} KB")

    # --- claude.ai preview: fragment with embedded fonts -------------------------------
    if len(sys.argv) > 1:
        out = pathlib.Path(sys.argv[1])
        def data_uri(f):
            b = base64.b64encode((SRC / "fonts" / f).read_bytes()).decode()
            return f"data:font/woff2;base64,{b}"
        out.parent.mkdir(parents=True, exist_ok=True)
        out.write_text(page.replace("/*FONTS*/", font_css(data_uri)))
        print(f"preview: {out} ({out.stat().st_size / 1024:.0f} KB)")


if __name__ == "__main__":
    main()
