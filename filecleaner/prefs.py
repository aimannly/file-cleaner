"""User preferences stored as JSON.

Replaces the legacy registry key (``HKCU:\\Software\\JunkCleaner``) so the app
never writes to the registry and tests can run against a temporary file.
"""

from __future__ import annotations

import json
import os
from dataclasses import dataclass
from pathlib import Path

from .i18n import DEFAULT_LANGUAGE, SUPPORTED_LANGUAGES

APP_DIR_NAME = "FileCleaner"
PREFS_FILE_NAME = "prefs.json"
REPORTS_DIR_NAME = "reports"

DEFAULT_THEME = "opencode"
THEMES = ("opencode", "midnight", "nord", "matrix", "light")


@dataclass(frozen=True)
class Preferences:
    language: str = DEFAULT_LANGUAGE
    theme: str = DEFAULT_THEME

    def __post_init__(self) -> None:
        if self.language not in SUPPORTED_LANGUAGES:
            raise ValueError(f"unsupported language: {self.language!r}")
        if self.theme not in THEMES:
            raise ValueError(f"unsupported theme: {self.theme!r}")


@dataclass(frozen=True)
class PreferencesLoad:
    """Loaded preferences plus non-fatal problems worth showing the user."""

    prefs: Preferences
    warnings: tuple[str, ...] = ()


def app_data_dir() -> Path:
    base = os.environ.get("LOCALAPPDATA")
    root = Path(base) if base else Path.home() / "AppData" / "Local"
    return root / APP_DIR_NAME


def preferences_path() -> Path:
    return app_data_dir() / PREFS_FILE_NAME


def reports_dir() -> Path:
    return app_data_dir() / REPORTS_DIR_NAME


def _coerce(raw: object, allowed: tuple[str, ...], default: str, field: str) -> tuple[str, str | None]:
    if isinstance(raw, str) and raw in allowed:
        return raw, None
    if raw is None:
        return default, None
    return default, f"{field}: invalid value {raw!r}, using {default!r}"


def load_preferences(path: Path | None = None) -> PreferencesLoad:
    """Read preferences, falling back to defaults for any invalid entry."""
    target = path or preferences_path()
    warnings: list[str] = []
    try:
        raw_text = target.read_text(encoding="utf-8")
    except FileNotFoundError:
        return PreferencesLoad(Preferences())
    except OSError as exc:
        warnings.append(f"prefs: cannot read {target}: {exc}")
        return PreferencesLoad(Preferences(), tuple(warnings))

    try:
        data = json.loads(raw_text)
    except json.JSONDecodeError as exc:
        warnings.append(f"prefs: invalid JSON in {target}: {exc}")
        return PreferencesLoad(Preferences(), tuple(warnings))

    if not isinstance(data, dict):
        warnings.append(f"prefs: expected an object in {target}")
        return PreferencesLoad(Preferences(), tuple(warnings))

    language, language_warning = _coerce(
        data.get("language"), SUPPORTED_LANGUAGES, DEFAULT_LANGUAGE, "language"
    )
    theme, theme_warning = _coerce(data.get("theme"), THEMES, DEFAULT_THEME, "theme")
    warnings.extend(w for w in (language_warning, theme_warning) if w)
    return PreferencesLoad(Preferences(language=language, theme=theme), tuple(warnings))


def save_preferences(prefs: Preferences, path: Path | None = None) -> None:
    """Write preferences atomically; raises ``OSError`` when the write fails."""
    target = path or preferences_path()
    target.parent.mkdir(parents=True, exist_ok=True)
    payload = json.dumps(
        {"language": prefs.language, "theme": prefs.theme},
        indent=2,
        ensure_ascii=False,
    )
    temporary = target.with_name(target.name + ".tmp")
    try:
        temporary.write_text(payload + "\n", encoding="utf-8", newline="\n")
        os.replace(temporary, target)
    finally:
        if temporary.exists():
            temporary.unlink(missing_ok=True)
