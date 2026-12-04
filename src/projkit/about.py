"""Version shown by the CLI and web UI: VERSION plus, when running from the git repo, the commit."""
from __future__ import annotations

import functools
import subprocess
from pathlib import Path

from . import __version__

REPO = Path(__file__).resolve().parents[2]


@functools.lru_cache(maxsize=1)
def commit() -> str | None:
    """Short commit hash of the checkout this code runs from ("+" if it has uncommitted changes)."""
    if not (REPO / ".git").exists():
        return None
    try:
        run = lambda *a: subprocess.run(["git", "-C", str(REPO), *a], capture_output=True, text=True, timeout=5)
        h = run("rev-parse", "--short", "HEAD").stdout.strip()
        if not h:
            return None
        dirty = run("status", "--porcelain", "--untracked-files=no").stdout.strip()
        return h + ("+" if dirty else "")
    except (OSError, subprocess.SubprocessError):
        return None


def version_string() -> str:
    c = commit()
    return f"{__version__} ({c})" if c else __version__


# ---- About: repository, license, third-party licenses (CLI `proj about`, web /about) ----
# The apps show the same repository link and license (ios/App/AboutView.swift).

import importlib.metadata as md
import re
from dataclasses import dataclass

REPO_URL = "https://github.com/dmetzger57/projects"
STATIC = Path(__file__).resolve().parent / "web" / "static"


def license_text() -> str:
    """The project's own LICENSE (repo root in a checkout, else the installed package's copy)."""
    f = REPO / "LICENSE"
    if f.exists():
        return f.read_text()
    try:
        return _dist_license_texts(md.distribution("projkit")) or "MIT License"
    except md.PackageNotFoundError:
        return "MIT License"


@dataclass(frozen=True)
class Component:
    name: str
    version: str
    license: str          # SPDX expression or short name
    text: str             # full license text ("" if the package ships none)


def _dist_license_texts(d: md.Distribution) -> str:
    """Concatenated license files a distribution ships in its .dist-info."""
    texts = []
    for f in d.files or []:
        p = str(f)
        if ".dist-info/" in p and re.search(r"(LICEN[CS]E|COPYING|NOTICE)", p.split(".dist-info/", 1)[1], re.I):
            try:
                texts.append(f.read_text().strip())
            except (OSError, UnicodeDecodeError):
                pass
    return "\n\n".join(t for t in texts if t)


def _dist_license(d: md.Distribution) -> str:
    m = d.metadata
    if m.get("License-Expression"):
        return m["License-Expression"]
    lic = (m.get("License") or "").strip()
    if lic and "\n" not in lic and len(lic) < 60:
        return lic
    names = [c.split("::")[-1].strip() for c in m.get_all("Classifier") or [] if c.startswith("License ::")]
    return ", ".join(names) or "see license text"


def _requires(d: md.Distribution) -> list[str]:
    """Names of the runtime dependencies of a distribution (no extras, no environment markers that exclude us)."""
    out = []
    for r in d.requires or []:
        req, _, marker = r.partition(";")
        if "extra" in marker:
            continue
        if marker.strip():
            try:
                from packaging.markers import Marker
                if not Marker(marker).evaluate():
                    continue
            except Exception:
                pass
        name = re.match(r"\s*([A-Za-z0-9._-]+)", req)
        if name:
            out.append(name.group(1))
    return out


@functools.lru_cache(maxsize=1)
def third_party() -> tuple[Component, ...]:
    """Everything the CLI and web UI depend on at runtime: the installed Python packages (followed
    transitively from projkit's own requirements) plus the vendored htmx. Sorted by name."""
    seen: dict[str, Component] = {}
    try:
        todo = _requires(md.distribution("projkit"))
    except md.PackageNotFoundError:
        todo = []
    while todo:
        name = todo.pop()
        key = re.sub(r"[-_.]+", "-", name).lower()
        if key in seen:
            continue
        try:
            d = md.distribution(name)
        except md.PackageNotFoundError:
            continue
        seen[key] = Component(d.metadata["Name"], d.version, _dist_license(d), _dist_license_texts(d))
        todo.extend(_requires(d))
    htmx = STATIC / "htmx.LICENSE.txt"
    seen["htmx"] = Component("htmx", "2.0.4", "0BSD",
                             htmx.read_text().strip() if htmx.exists() else "")
    return tuple(sorted(seen.values(), key=lambda c: c.name.lower()))
