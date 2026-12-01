#!/usr/bin/env python3
"""Builds the Jarvis website from website/page.html.

  python3 scripts/build-site.py [ARTIFACT_OUT]

- docs/              GitHub Pages site: a full HTML document, fonts and images served
                     next to it, the two first-screen fonts preloaded. (make site)
- ARTIFACT_OUT       optional: the same page as a fragment with the fonts embedded as
                     data URIs, for the claude.ai preview (it can't load files as fonts).
"""
import base64
import json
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


def esc(t):
    return (t.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;"))


COMMANDS_CSS = """<style>
.doc-hero { padding-block: clamp(7rem, 12vw, 10rem) clamp(1.5rem, 3vw, 2.5rem); }
.doc-hero h1 { font-size: var(--step-3); max-width: 16ch; }
.doc-hero .lede { margin-top: 1.2rem; }
.doc-meta { margin-top: 1rem; font: 500 0.78rem/1 var(--mono); letter-spacing: 0.08em; color: var(--muted); }
.toc { display: flex; flex-wrap: wrap; gap: .5rem; margin-top: 1.6rem; }
.toc a { text-decoration: none; padding: .45rem .85rem; border-radius: 99px; background: rgba(255,255,255,.06); border: 1px solid var(--edge); font-size: .9rem; color: var(--muted); }
.toc a:hover { color: var(--ink); border-color: var(--lilac); }
.doc-sec { padding-block: clamp(1.2rem, 2.5vw, 2rem); scroll-margin-top: 5.5rem; }
.doc-sec h2 { font-size: clamp(1.5rem, 2.6vw, 2.1rem); margin-bottom: 1rem; }
.doc-card { background: var(--glass); border: 1px solid var(--edge); box-shadow: var(--shine); border-radius: 18px; padding: clamp(1rem, 2.4vw, 1.6rem); }
.doc-card table { width: 100%; border-collapse: collapse; }
.doc-card th { text-align: left; font: 500 0.72rem/1 var(--mono); letter-spacing: .12em; text-transform: uppercase; color: var(--lilac); padding: .4rem .8rem .8rem 0; }
.doc-card td { padding: .75rem .8rem .75rem 0; border-top: 1px solid var(--line); vertical-align: top; }
.doc-card td:first-child { color: var(--ink); font-weight: 500; width: 52%; }
.doc-card td:last-child { color: var(--muted); }
.doc-note { margin-top: 1rem; color: var(--muted); font-size: .98rem; max-width: 72ch; }
.doc-list { margin: 0; padding-left: 1.2rem; display: grid; gap: .7rem; }
.doc-list li::marker { color: var(--lilac); }
.doc-quote { margin: 0 0 .8rem; padding: .9rem 1.1rem; border-left: 3px solid var(--lilac); background: rgba(255,255,255,.04); border-radius: 0 12px 12px 0; font-size: 1.05rem; }
@media (max-width: 720px) {
  .doc-card thead { display: none; }
  .doc-card tr, .doc-card td { display: block; width: 100% !important; }
  .doc-card td { padding: .2rem 0; border: 0; }
  .doc-card tr { padding: .75rem 0; border-top: 1px solid var(--line); }
}
</style>"""


def render_section(sec):
    out = [f'<section class="doc-sec" id="{sec["id"]}"><div class="wrap"><h2>{esc(sec["title"])}</h2>']
    kind = sec["kind"]
    if kind == "table":
        out.append('<div class="doc-card"><table><thead><tr>'
                   + "".join(f"<th>{esc(c)}</th>" for c in sec["cols"]) + "</tr></thead><tbody>")
        for row in sec["rows"]:
            out.append("<tr>" + "".join(f"<td>{esc(c)}</td>" for c in row) + "</tr>")
        out.append("</tbody></table></div>")
    elif kind in ("steps", "bullets"):
        tag = "ol" if kind == "steps" else "ul"
        out.append(f'<div class="doc-card"><{tag} class="doc-list">'
                   + "".join(f"<li>{esc(i)}</li>" for i in sec["items"]) + f"</{tag}></div>")
    elif kind == "quotes":
        out.append("".join(f'<p class="doc-quote">{esc(i)}</p>' for i in sec["items"]))
    if sec.get("note"):
        out.append(f'<p class="doc-note">{esc(sec["note"])}</p>')
    out.append("</div></section>")
    return "".join(out)


def write_commands_page(head_part):
    data = json.loads((SRC / "commands.json").read_text())
    head = head_part.replace("<title>Jarvis for Mac</title>", f"<title>{esc(data['title'])} · Jarvis for Mac</title>", 1)
    toc = "".join(f'<a href="#{s["id"]}">{esc(s["title"])}</a>' for s in data["sections"])
    body = f"""<nav class="nav" aria-label="Main"><div class="wrap">
<a class="brand" href="index.html"><img src="img/icon-64.png" alt="" width="30" height="30">Jarvis</a>
<div class="nav-links"><a href="index.html#how">How it works</a><a href="index.html#voice">Only your voice</a><a href="index.html#privacy">Privacy</a><a href="commands.html">Voice commands</a><a href="index.html#faq">FAQ</a></div>
<a class="btn btn-primary" href="index.html#pricing">Download free</a></div></nav>
<div class="bg" aria-hidden="true"><i class="blob b1"></i><i class="blob b2"></i><i class="blob b3"></i><i class="dots"></i></div>
<main>
<header class="doc-hero"><div class="wrap">
<span class="eyebrow">Guide</span>
<h1>{esc(data['title'])}</h1>
<p class="lede">{esc(data['intro'])}</p>
<p class="doc-meta">GUIDE VERSION {esc(data['guide_version'])} · JARVIS FOR MAC</p>
<nav class="toc" aria-label="On this page">{toc}</nav>
</div></header>
{"".join(render_section(s) for s in data["sections"])}
</main>
<footer><div class="wrap"><a class="brand" href="index.html"><img src="img/icon-64.png" alt="" width="30" height="30">Jarvis</a>
<span>© 2026 Jarvis. Speech recognition by Apple, on-device.</span></div></footer>"""
    desc = "Everything you can say to Jarvis on your Mac: open apps, search, play videos and music, control the volume and more."
    doc = f"""<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<meta name="description" content="{desc}">
<meta name="theme-color" content="#0E0D24">
<link rel="canonical" href="{SITE_URL}commands.html">
<link rel="icon" type="image/png" sizes="32x32" href="img/favicon-32.png">
<style>html{{-webkit-text-size-adjust:100%}} body{{margin:0}} [hidden]{{display:none!important}}</style>
{head}{COMMANDS_CSS}</head>
<body>
{body}
</body>
</html>
"""
    (DOCS / "commands.html").write_text(doc)
    print(f"docs/commands.html: {len(data['sections'])} sections")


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

    # --- Voice commands page (docs/commands.html), generated from website/commands.json -----------
    write_commands_page(head_part)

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
