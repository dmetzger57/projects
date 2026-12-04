import subprocess
import sys
from pathlib import Path

from fastapi.testclient import TestClient

import projkit
from projkit.about import version_string
from projkit.web.app import create_app
from projkit.workspace import Workspace

ROOT = Path(__file__).resolve().parent.parent


def test_version_files_agree():
    r = subprocess.run([sys.executable, str(ROOT / "scripts/version.py"), "check"], capture_output=True, text=True)
    assert r.returncode == 0, r.stdout
    assert projkit.__version__ == (ROOT / "VERSION").read_text().strip()


def test_version_shown_in_cli_and_web(tmp_path):
    from typer.testing import CliRunner
    from projkit.cli import app
    out = CliRunner().invoke(app, ["--version"]).output
    assert out.strip() == f"proj {version_string()}"
    (tmp_path / "Projects").mkdir()
    page = TestClient(create_app(Workspace(tmp_path / "Projects", tmp_path))).get("/").text
    assert f"version {version_string()}" in page


def test_about_in_cli_and_web(tmp_path):
    """Repository link, the MIT license and the third-party list appear in `proj about` and /about."""
    from typer.testing import CliRunner
    from projkit.about import REPO_URL, license_text, third_party
    from projkit.cli import app
    assert license_text().startswith("MIT License")
    names = {c.name.lower() for c in third_party()}
    assert {"fastapi", "typer", "htmx"} <= names
    assert all(c.license for c in third_party())
    out = CliRunner().invoke(app, ["about", "--licenses"]).output
    assert REPO_URL in out and "MIT License" in out and "fastapi" in out
    (tmp_path / "Projects").mkdir()
    client = TestClient(create_app(Workspace(tmp_path / "Projects", tmp_path)))
    assert 'href="/about"' in client.get("/").text
    page = client.get("/about").text
    assert REPO_URL in page and "Permission is hereby granted" in page and "htmx" in page


def test_app_license_copy_matches():
    """The apps bundle a copy of LICENSE (ios/App/LICENSE.txt) for their About screen."""
    assert (ROOT / "ios/App/LICENSE.txt").read_text() == (ROOT / "LICENSE").read_text()
