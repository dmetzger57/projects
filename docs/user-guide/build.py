#!/usr/bin/env python3
"""Build a PDF from one of the docs' Markdown files (the user guide by default).

    .venv/bin/python docs/user-guide/build.py                 # -> docs/user-guide/Projbook-User-Guide.pdf
    .venv/bin/python docs/user-guide/build.py docs/tech-notes/storage.md   # a technical note
    .venv/bin/python docs/user-guide/build.py --name "Other"  # the same guide under another product name
    make guide [NAME="Other"]                                  # the user guide and every technical note

Front matter: product, title, subtitle, and optionally kicker (a line above the title on the cover, e.g.
"Technical Note"), requires (the cover's Requires line), version (the cover's and headers' version, default: VERSION) and output (the PDF's file name, next to the source).

The Markdown is the source (it also reads well on GitHub); this script adds a cover page, a contents page,
print styling, running headers and page numbers, then has headless Google Chrome print it. The product name
is written in the text as the front matter's `product:`; --name replaces it everywhere, so the guide can be
rebuilt while the name is still being decided. Needs the `markdown` package (dev extra) and Google Chrome.
"""
from __future__ import annotations

import argparse
import base64
import datetime as dt
import html
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

import markdown

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[1]
ICON = REPO / "ios/App/Assets.xcassets/AppIcon.appiconset/AppIcon.png"
CHROME_CANDIDATES = [
    "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
    "/Applications/Chromium.app/Contents/MacOS/Chromium",
    shutil.which("google-chrome") or "",
    shutil.which("chromium") or "",
]

CSS = """
@page { size: Letter; margin: 0.85in 0.9in 0.9in;
  @top-left { content: "__PRODUCT__ __TITLE__"; font: 500 8.5pt system-ui, -apple-system, sans-serif; color: #7a8a83; }
  @top-right { content: "Version __VERSION__"; font: 500 8.5pt system-ui, -apple-system, sans-serif; color: #7a8a83; }
  @bottom-center { content: counter(page); font: 600 9pt system-ui, -apple-system, sans-serif; color: #1f6f55; } }
@page cover { margin: 0; @top-left { content: none } @top-right { content: none } @bottom-center { content: none } }
@page toc { @bottom-center { content: none } }
:root { --accent: #1f6f55; --accent-2: #2d8a6a; --ink: #18221e; --soft: #55645d; --rule: #d8e1dc; --tint: #eef4f0; }
* { box-sizing: border-box; }
html { -webkit-print-color-adjust: exact; print-color-adjust: exact; }
body { margin: 0; color: var(--ink); font: 10.5pt/1.55 system-ui, -apple-system, "Helvetica Neue", sans-serif;
  font-kerning: normal; hyphens: auto; orphans: 3; widows: 3; }
.cover { page: cover; height: 11in; display: grid; grid-template-rows: 58% 42%; break-after: page; }
.cover .band { background: linear-gradient(155deg, var(--accent-2), var(--accent) 70%); color: #fff;
  padding: 1.1in 0.95in 0.6in; display: flex; flex-direction: column; justify-content: flex-end; }
.cover img { width: 1.25in; height: 1.25in; border-radius: 0.28in; box-shadow: 0 0.08in 0.25in rgb(0 0 0 / .28);
  margin-bottom: 0.45in; }
.cover .kicker { font-size: 11pt; font-weight: 700; letter-spacing: .14em; text-transform: uppercase;
  color: #cfe9dc; margin: 0 0 8pt; }
.cover h1 { font-size: 44pt; line-height: 1.02; letter-spacing: -0.02em; margin: 0; font-weight: 800; }
.cover h1 span { display: block; font-weight: 400; opacity: .92; }
.cover .sub { font-size: 14pt; line-height: 1.4; margin: 0.25in 0 0; max-width: 5.6in; color: #e3f2ea; }
.cover .meta { padding: 0.6in 0.95in; display: flex; flex-direction: column; justify-content: space-between; }
.cover .platforms { display: flex; gap: 0.18in; flex-wrap: wrap; }
.cover .platforms span { border: 1.2pt solid var(--rule); border-radius: 99px; padding: 5pt 13pt;
  font-weight: 600; color: var(--accent); font-size: 10.5pt; }
.cover .facts { display: grid; grid-template-columns: auto 1fr; gap: 4pt 18pt; font-size: 10pt; color: var(--soft); }
.cover .facts b { color: var(--ink); font-weight: 600; }
.toc-page { page: toc; break-after: page; }
.toc-page h2 { margin-top: 0; }
.toc-page + h2 { margin-top: 0; }
.toc ul { list-style: none; margin: 0; padding: 0; }
.toc > ul > li { border-bottom: 0.6pt solid var(--rule); }
.toc > ul > li > a { display: block; padding: 5pt 0 3pt; font-size: 11.5pt; font-weight: 600; color: var(--ink); text-decoration: none; }
.toc > ul > li > ul { padding: 0 0 6pt 16pt; line-height: 1.5; }
.toc > ul > li > ul > li { display: inline; margin: 0; }
.toc > ul > li > ul > li + li::before { content: "  ·  "; color: #9aaaa2; white-space: pre; }
.toc > ul > li > ul a { color: var(--soft); text-decoration: none; font-size: 9.5pt; line-height: 1.55; }
h1, h2, h3, h4 { line-height: 1.15; letter-spacing: -0.01em; break-after: avoid; }
h2 { font-size: 22pt; font-weight: 800; color: var(--accent); margin: 0 0 14pt; padding-bottom: 8pt;
  border-bottom: 2pt solid var(--accent); margin-top: 30pt; }
h2 + h3 { margin-top: 10pt; }
h3 { font-size: 13.5pt; font-weight: 700; margin: 20pt 0 6pt; }
p { margin: 0 0 9pt; }
a { color: var(--accent); }
strong { font-weight: 650; }
ul, ol { margin: 0 0 10pt; padding-left: 20pt; }
li { margin: 2pt 0; }
li > ul { margin: 3pt 0 0; }
li.check { list-style: none; position: relative; }
li.check::before { content: "☐"; position: absolute; left: -1.25em; }
table { width: 100%; border-collapse: collapse; margin: 6pt 0 14pt; font-size: 9.5pt; line-height: 1.45; }
thead { display: table-header-group; }
th { text-align: left; background: var(--tint); color: var(--accent); font-weight: 700; padding: 6pt 8pt;
  border-bottom: 1pt solid var(--accent); }
td { padding: 6pt 8pt; border-bottom: 0.6pt solid var(--rule); vertical-align: top; }
tr { break-inside: avoid; }
table.keep { break-inside: avoid; }
h2 + p, h3 + p { break-before: avoid; }
td:first-child { width: 28%; }
code { font: 9pt/1.4 "SF Mono", Menlo, monospace; background: var(--tint); padding: 0.5pt 3pt; border-radius: 3pt; }
pre { background: #f5f7f6; border: 0.6pt solid var(--rule); border-radius: 6pt; padding: 10pt 12pt;
  margin: 6pt 0 14pt; break-inside: avoid; white-space: pre; overflow: hidden; hyphens: none; }
pre code { background: none; padding: 0; font-size: 8.6pt; line-height: 1.5; }
blockquote { margin: 10pt 0 14pt; padding: 9pt 12pt 9pt 14pt; border-left: 3.5pt solid var(--accent);
  background: var(--tint); border-radius: 0 6pt 6pt 0; break-inside: avoid; }
blockquote p { margin: 0; }
blockquote.tip { border-left-color: #e0a12b; background: #fdf6e7; }
figure { margin: 10pt 0 16pt; break-inside: avoid; }
figure img { width: 100%; border: 0.6pt solid var(--rule); border-radius: 6pt; display: block; }
figcaption { font-size: 9pt; color: var(--soft); margin-top: 5pt; }
"""


def front_matter(text: str) -> tuple[dict[str, str], str]:
    m = re.match(r"---\n(.*?)\n---\n", text, re.S)
    if not m:
        return {}, text
    meta = {}
    for line in m.group(1).splitlines():
        if ":" in line:
            k, v = line.split(":", 1)
            meta[k.strip()] = v.strip()
    return meta, text[m.end():]


def render(md_text: str) -> tuple[str, str]:
    """Body HTML and contents HTML."""
    md = markdown.Markdown(extensions=["toc", "tables", "fenced_code", "sane_lists", "smarty", "attr_list"],
                           extension_configs={"toc": {"toc_depth": "2-3", "permalink": False}})
    body = md.convert(md_text)
    body = re.sub(r'<div class="toc">.*?</div>\s*', "", body, count=1, flags=re.S)     # the contents page has its own
    # A paragraph holding just an image becomes a figure, its alt text the caption.
    body = re.sub(r'<p><img alt="([^"]*)" src="([^"]+)"\s*/?></p>',
                  r'<figure><img src="\2" alt="\1"><figcaption>\1</figcaption></figure>', body)
    # "- ☐ text" items are a checklist: a printed box in place of the bullet.
    body = re.sub(r"<li>☐\s*", '<li class="check">', body)
    body = re.sub(r"<blockquote>\s*<p><strong>Tip:</strong>", '<blockquote class="tip"><p><strong>Tip:</strong>', body)
    # Keep short tables (up to 8 rows) on one page rather than leaving a row or two over the page break.
    body = re.sub(r"<table>(.*?)</table>", lambda m: m.group(0) if m.group(1).count("<tr") > 9
                  else f'<table class="keep">{m.group(1)}</table>', body, flags=re.S)
    return body, md.toc


def build(src_path: Path, name: str | None, out: Path | None) -> Path:
    src_path = src_path.resolve()
    meta, text = front_matter(src_path.read_text())
    product = meta.get("product", "Projbook")
    old = product
    if name and name != product:
        text = re.sub(rf"\b{re.escape(product)}\b", name, text)
        product = name
    text = re.sub(r"^# .*\n", "", text, count=1, flags=re.M)        # the cover carries the title
    body, toc = render(text)
    version = meta.get("version") or (REPO / "VERSION").read_text().strip()
    title = meta.get("title", "User Guide")
    icon = base64.b64encode(ICON.read_bytes()).decode() if ICON.exists() else ""
    e = html.escape
    page = f"""<!DOCTYPE html>
<html lang="en"><head><meta charset="utf-8">
<base href="{src_path.parent.as_uri()}/">
<title>{e(product)} {e(title)}</title>
<style>{CSS.replace("__PRODUCT__", product.replace('"', '')).replace("__TITLE__", title).replace("__VERSION__", version)}</style></head>
<body>
<section class="cover">
  <div class="band">
    {f'<img src="data:image/png;base64,{icon}" alt="">' if icon else ''}
    {f'<p class="kicker">{e(meta["kicker"])}</p>' if meta.get("kicker") else ''}
    <h1>{e(product)}<span>{e(title)}</span></h1>
    <p class="sub">{e(meta.get("subtitle", ""))}</p>
  </div>
  <div class="meta">
    <div class="platforms"><span>iPhone</span><span>iPad</span><span>Mac</span></div>
    <div class="facts">
      <b>Version</b><span>{e(version)}</span>
      <b>Updated</b><span>{dt.date.today().strftime("%B %Y")}</span>
      <b>Requires</b><span>{e(meta.get("requires", "iOS / iPadOS 17 or later · macOS 15 or later · iCloud Drive"))}</span>
      <b>License</b><span>Free, open-source software (MIT License)</span>
    </div>
  </div>
</section>
<section class="toc-page"><h2 id="contents">Contents</h2><nav class="toc">{toc_list(toc)}</nav></section>
{body}
</body></html>"""
    slug = re.sub(r'[^A-Za-z0-9]+', '-', product).strip('-')
    default = meta["output"].replace(re.sub(r'[^A-Za-z0-9]+', '-', old).strip('-'), slug) if meta.get("output") \
        else f"{slug}-User-Guide.pdf"
    out = out or src_path.parent / default
    chrome = next((c for c in CHROME_CANDIDATES if c and Path(c).exists()), None)
    if not chrome:
        sys.exit("Google Chrome (or Chromium) is needed to print the PDF.")
    with tempfile.TemporaryDirectory() as tmp:
        page_file = Path(tmp) / "guide.html"
        page_file.write_text(page)
        subprocess.run([chrome, "--headless=new", "--disable-gpu", "--no-pdf-header-footer",
                        "--generate-pdf-document-outline", "--allow-file-access-from-files",
                        "--virtual-time-budget=8000", f"--user-data-dir={tmp}/profile",
                        f"--print-to-pdf={out}", page_file.as_uri()],
                       check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    return out


def toc_list(toc: str) -> str:
    """The toc extension's list without its wrapper div, and without the guide's own H1."""
    m = re.search(r"<ul>.*</ul>", toc, re.S)
    return m.group(0) if m else ""


if __name__ == "__main__":
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("src", nargs="?", type=Path, default=HERE / "user-guide.md", help="Markdown source")
    ap.add_argument("--name", help="product name to use in place of the front matter's `product:`")
    ap.add_argument("--out", type=Path, help="output PDF (default: the front matter's output, or <Name>-User-Guide.pdf, next to the source)")
    a = ap.parse_args()
    print(f"built {build(a.src, a.name, a.out)}")
