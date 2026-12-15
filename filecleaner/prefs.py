"""User preferences stored as JSON.

Replaces the legacy registry key (``HKCU:\\Software\\JunkCleaner``) so the app
never writes to the registry and tests can run against a temporary file.
"""

from __future__ import annotations

import json
import os
import re
import tempfile
from dataclasses import dataclass
from pathlib import Path

from . import safety
from .catalog import get_option
from .i18n import DEFAULT_LANGUAGE, SUPPORTED_LANGUAGES

APP_DIR_NAME = "FileCleaner"
PREFS_FILE_NAME = "prefs.json"
REPORTS_DIR_NAME = "reports"

DEFAULT_THEME = "opencode"
THEMES = ("opencode", "midnight", "nord", "matrix", "light")

PROFILE_NAME_MAX = 40
_CONTROL_CHARS = re.compile(r"[\x00-\x1f\x7f]")


@dataclass(frozen=True)
class SelectionProfile:
    """A named selection of catalog options and custom folders."""

    name: str
    option_ids: tuple[str, ...] = ()
    custom_folders: tuple[str, ...] = ()


@dataclass(frozen=True)
class Preferences:
    language: str = DEFAULT_LANGUAGE
    theme: str = DEFAULT_THEME
    profiles: tuple[SelectionProfile, ...] = ()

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


def validate_profile_name(raw: str) -> str | None:
    """Return the trimmed profile name, or ``None`` when it is invalid."""
    text = raw.strip()
    if not text or len(text) > PROFILE_NAME_MAX:
        return None
    if _CONTROL_CHARS.search(text):
        return None
    return text


def _coerce(raw: object, allowed: tuple[str, ...], default: str, field: str) -> tuple[str, str | None]:
    if isinstance(raw, str) and raw in allowed:
        return raw, None
    if raw is None:
        return default, None
    return default, f"{field}: invalid value {raw!r}, using {default!r}"


def _load_profiles(raw: object) -> tuple[tuple[SelectionProfile, ...], list[str]]:
    warnings: list[str] = []
    if raw is None:
        return (), warnings
    if not isinstance(raw, list):
        warnings.append("profiles: expected a list, ignoring value")
        return (), warnings

    profiles: list[SelectionProfile] = []
    seen: set[str] = set()
    for index, item in enumerate(raw):
        where = f"profiles[{index}]"
        if not isinstance(item, dict):
            warnings.append(f"{where}: expected an object, dropped")
            continue
        raw_name = item.get("name")
        name = (
            validate_profile_name(raw_name)
            if isinstance(raw_name, str)
            else None
        )
        if name is None:
            warnings.append(f"{where}: invalid name, dropped")
            continue
        key = name.casefold()
        if key in seen:
            warnings.append(f"{where}: duplicate profile name {name!r}, dropped")
            continue

        raw_options = item.get("options", [])
        if not isinstance(raw_options, list) or not all(
            isinstance(option_id, str) for option_id in raw_options
        ):
            warnings.append(f"{where}: invalid options, dropped")
            continue
        options: list[str] = []
        for option_id in raw_options:
            try:
                get_option(option_id)
            except KeyError:
                warnings.append(
                    f"{where}: unknown option id {option_id!r}, dropped"
                )
                continue
            if option_id not in options:
                options.append(option_id)

        raw_folders = item.get("folders", [])
        if not isinstance(raw_folders, list) or not all(
            isinstance(folder, str) for folder in raw_folders
        ):
            warnings.append(f"{where}: invalid folders, dropped")
            continue
        folders: list[str] = []
        folder_keys: set[str] = set()
        for folder in raw_folders:
            check = safety.check_custom_folder(folder)
            if not check.ok or check.path is None:
                warnings.append(f"{where}: invalid folder {folder!r}, dropped")
                continue
            folder_key = os.path.normcase(check.path)
            if folder_key in folder_keys:
                continue
            folder_keys.add(folder_key)
            folders.append(check.path)

        if not options and not folders:
            warnings.append(f"{where}: empty profile, dropped")
            continue

        seen.add(key)
        profiles.append(
            SelectionProfile(
                name=name,
                option_ids=tuple(options),
                custom_folders=tuple(folders),
            )
        )
    return tuple(profiles), warnings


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
    profiles, profile_warnings = _load_profiles(data.get("profiles"))
    warnings.extend(profile_warnings)
    return PreferencesLoad(
        Preferences(language=language, theme=theme, profiles=profiles),
        tuple(warnings),
    )


def save_preferences(prefs: Preferences, path: Path | None = None) -> None:
    """Write preferences atomically; raises ``OSError`` when the write fails."""
    target = path or preferences_path()
    target.parent.mkdir(parents=True, exist_ok=True)
    payload: dict[str, object] = {
        "language": prefs.language,
        "theme": prefs.theme,
    }
    if prefs.profiles:
        payload["profiles"] = [
            {
                "name": profile.name,
                "options": list(profile.option_ids),
                "folders": list(profile.custom_folders),
            }
            for profile in prefs.profiles
        ]
    text = json.dumps(payload, indent=2, ensure_ascii=False)
    temporary: Path | None = None
    try:
        with tempfile.NamedTemporaryFile(
            "w",
            encoding="utf-8",
            newline="\n",
            dir=target.parent,
            prefix=target.name + ".",
            suffix=".tmp",
            delete=False,
        ) as handle:
            temporary = Path(handle.name)
            handle.write(text + "\n")
        os.replace(temporary, target)
    finally:
        if temporary is not None:
            temporary.unlink(missing_ok=True)
