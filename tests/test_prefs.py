from __future__ import annotations

import json
from pathlib import Path

import pytest

from filecleaner.prefs import (
    DEFAULT_THEME,
    THEMES,
    Preferences,
    load_preferences,
    preferences_path,
    reports_dir,
    save_preferences,
)


def test_missing_file_returns_defaults_without_warnings(tmp_path: Path) -> None:
    result = load_preferences(tmp_path / "prefs.json")
    assert result.prefs == Preferences(language="id", theme=DEFAULT_THEME)
    assert result.warnings == ()


def test_valid_file_round_trips(tmp_path: Path) -> None:
    path = tmp_path / "nested" / "prefs.json"
    save_preferences(Preferences(language="en", theme="nord"), path)

    result = load_preferences(path)
    assert result.prefs == Preferences(language="en", theme="nord")
    assert result.warnings == ()
    assert not list(path.parent.glob("*.tmp"))


def test_corrupt_json_falls_back_to_defaults_and_warns(tmp_path: Path) -> None:
    path = tmp_path / "prefs.json"
    path.write_text("{not json", encoding="utf-8")

    result = load_preferences(path)
    assert result.prefs == Preferences()
    assert len(result.warnings) == 1
    assert "invalid JSON" in result.warnings[0]


def test_non_object_json_falls_back_to_defaults_and_warns(tmp_path: Path) -> None:
    path = tmp_path / "prefs.json"
    path.write_text(json.dumps(["id", "nord"]), encoding="utf-8")

    result = load_preferences(path)
    assert result.prefs == Preferences()
    assert len(result.warnings) == 1


def test_invalid_values_are_replaced_with_warnings(tmp_path: Path) -> None:
    path = tmp_path / "prefs.json"
    path.write_text(json.dumps({"language": "fr", "theme": 42}), encoding="utf-8")

    result = load_preferences(path)
    assert result.prefs == Preferences()
    assert len(result.warnings) == 2
    assert any("language" in w for w in result.warnings)
    assert any("theme" in w for w in result.warnings)


def test_partial_file_keeps_valid_entry_and_defaults_the_rest(tmp_path: Path) -> None:
    path = tmp_path / "prefs.json"
    path.write_text(json.dumps({"theme": "matrix"}), encoding="utf-8")

    result = load_preferences(path)
    assert result.prefs == Preferences(language="id", theme="matrix")
    assert result.warnings == ()


def test_missing_keys_are_not_warnings(tmp_path: Path) -> None:
    path = tmp_path / "prefs.json"
    path.write_text("{}", encoding="utf-8")

    result = load_preferences(path)
    assert result.prefs == Preferences()
    assert result.warnings == ()


def test_unknown_keys_are_ignored_without_warnings(tmp_path: Path) -> None:
    path = tmp_path / "prefs.json"
    path.write_text(json.dumps({"language": "en", "future_option": True}), encoding="utf-8")

    result = load_preferences(path)
    assert result.prefs == Preferences(language="en", theme=DEFAULT_THEME)
    assert result.warnings == ()


def test_preferences_rejects_unsupported_values() -> None:
    with pytest.raises(ValueError):
        Preferences(language="fr")
    with pytest.raises(ValueError):
        Preferences(theme="neon")


def test_every_advertised_theme_is_accepted() -> None:
    for theme in THEMES:
        assert Preferences(theme=theme).theme == theme
    assert len(set(THEMES)) == len(THEMES)


def test_save_replaces_existing_file_atomically(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    path = tmp_path / "prefs.json"
    save_preferences(Preferences(language="en", theme="light"), path)
    save_preferences(Preferences(language="id", theme="opencode"), path)

    stored = json.loads(path.read_text(encoding="utf-8"))
    assert stored == {"language": "id", "theme": "opencode"}

    calls: list[tuple[str, str]] = []
    real_replace = __import__("os").replace

    def tracking_replace(src: object, dst: object) -> None:
        calls.append((str(src), str(dst)))
        real_replace(src, dst)

    monkeypatch.setattr("filecleaner.prefs.os.replace", tracking_replace)
    save_preferences(Preferences(language="en", theme="nord"), path)
    assert calls and calls[0][1] == str(path)


def test_failed_write_leaves_no_temporary_file(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    path = tmp_path / "prefs.json"

    def boom(src: object, dst: object) -> None:
        raise PermissionError("locked")

    monkeypatch.setattr("filecleaner.prefs.os.replace", boom)
    with pytest.raises(PermissionError):
        save_preferences(Preferences(), path)

    assert not (tmp_path / "prefs.json").exists()
    assert not (tmp_path / "prefs.json.tmp").exists()


def test_default_path_uses_localappdata(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setenv("LOCALAPPDATA", str(tmp_path))
    assert preferences_path() == tmp_path / "FileCleaner" / "prefs.json"
    assert reports_dir() == tmp_path / "FileCleaner" / "reports"
