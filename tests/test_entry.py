from __future__ import annotations

import runpy
import sys
import tomllib
from pathlib import Path

import pytest

from filecleaner import __version__


def test_entry_point_runs_the_app(monkeypatch: pytest.MonkeyPatch) -> None:
    from filecleaner import __main__ as entry

    calls: list[str] = []

    class FakeApp:
        def run(self) -> None:
            calls.append("run")

    monkeypatch.setattr(entry, "FileCleanerApp", FakeApp)

    entry.main()

    assert calls == ["run"]


def test_root_launcher_delegates_to_package_main(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    import app as launcher
    from filecleaner import __main__ as entry

    assert launcher.main is entry.main
    calls: list[str] = []
    monkeypatch.setattr(launcher, "main", lambda: calls.append("main"))

    launcher.main()

    assert calls == ["main"]


def test_version_matches_pyproject() -> None:
    root = Path(__file__).resolve().parents[1]
    data = tomllib.loads((root / "pyproject.toml").read_text(encoding="utf-8"))
    assert data["project"]["version"] == __version__
    assert data["project"]["scripts"]["file-cleaner"] == (
        "filecleaner.__main__:main"
    )


def test_version_flag_prints_and_skips_the_app(
    monkeypatch: pytest.MonkeyPatch, capsys: pytest.CaptureFixture[str]
) -> None:
    """Packaging smoke-tests the frozen exe with ``--version``."""
    from filecleaner import __main__ as entry

    def fail() -> None:
        raise AssertionError("the TUI must not start for --version")

    monkeypatch.setattr(entry, "FileCleanerApp", fail)
    monkeypatch.setattr(sys, "argv", ["file-cleaner", "--version"])

    entry.main()

    assert capsys.readouterr().out.strip() == f"File Cleaner {__version__}"


def test_python_m_invokes_main(monkeypatch: pytest.MonkeyPatch) -> None:
    calls: list[str] = []

    class FakeApp:
        def run(self) -> None:
            calls.append("run")

    monkeypatch.setattr("filecleaner.ui.FileCleanerApp", FakeApp)
    monkeypatch.delitem(sys.modules, "filecleaner.__main__", raising=False)

    runpy.run_module("filecleaner", run_name="__main__")

    assert calls == ["run"]
