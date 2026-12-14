from __future__ import annotations

import runpy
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


def test_python_m_invokes_main(monkeypatch: pytest.MonkeyPatch) -> None:
    calls: list[str] = []

    class FakeApp:
        def run(self) -> None:
            calls.append("run")

    import sys

    monkeypatch.setattr("filecleaner.ui.FileCleanerApp", FakeApp)
    monkeypatch.delitem(sys.modules, "filecleaner.__main__", raising=False)

    runpy.run_module("filecleaner", run_name="__main__")

    assert calls == ["run"]
