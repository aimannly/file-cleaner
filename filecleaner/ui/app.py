"""Textual application entry point."""

from __future__ import annotations

import os
from pathlib import Path
from typing import Callable

from textual import events
from textual.app import App
from textual.geometry import Size
from textual.screen import Screen

from ..disk import DiskSpace, read_disk_space, system_drive_root
from ..engine import Environment
from ..i18n import SUPPORTED_LANGUAGES, t
from ..prefs import (
    THEMES,
    Preferences,
    SelectionProfile,
    load_preferences,
    reports_dir,
    save_preferences,
)
from ..restore import RestorePointProvider, default_restore_points
from .guard import TooSmallScreen
from .main import MainScreen
from .theme import CUSTOM_THEMES, TEXTUAL_THEMES

DiskProvider = Callable[[str], DiskSpace]
OpenFolder = Callable[[str], None]


class FileCleanerApp(App[None]):
    """File Cleaner TUI, loading language and theme from preferences."""

    CSS_PATH = "app.tcss"

    MIN_WIDTH = 60
    MIN_HEIGHT = 20

    HORIZONTAL_BREAKPOINTS = [(80, "-wide"), (60, "-medium")]
    VERTICAL_BREAKPOINTS = [(24, "-tall"), (20, "-normal")]

    def __init__(
        self,
        prefs_path: Path | None = None,
        report_dir: Path | None = None,
        environment: Environment | None = None,
        restore_points: RestorePointProvider | None = None,
        disk_provider: DiskProvider | None = None,
        open_folder: OpenFolder | None = None,
    ) -> None:
        super().__init__()
        self.prefs_path = prefs_path
        self.report_dir = report_dir or reports_dir()
        self.environment = environment or Environment()
        self.restore_points = restore_points or default_restore_points()
        self.disk_provider = disk_provider or read_disk_space
        self.open_folder = open_folder or _startfile
        self.prefs_load = load_preferences(prefs_path)
        self.language = self.prefs_load.prefs.language
        self.theme_name = self.prefs_load.prefs.theme
        self.profiles: tuple[SelectionProfile, ...] = self.prefs_load.prefs.profiles
        self.title = t(self.language, "app_title")
        self.sub_title = t(self.language, "app_version")

    def disk_space(self) -> tuple[DiskSpace | None, str | None]:
        """Read-only disk snapshot; ``(space, error)`` with exactly one set."""
        try:
            return self.disk_provider(system_drive_root()), None
        except OSError as exc:
            return None, str(exc) or exc.__class__.__name__

    def get_default_screen(self) -> Screen[None]:
        return MainScreen()

    def on_mount(self) -> None:
        for theme in CUSTOM_THEMES:
            self.register_theme(theme)
        self.theme = TEXTUAL_THEMES[self.theme_name]
        for warning in self.prefs_load.warnings:
            self.notify(warning, severity="warning", timeout=8)
        self.call_after_refresh(self.enforce_terminal_minimum)

    def on_resize(self, event: events.Resize) -> None:
        self.enforce_terminal_minimum(event.size)

    def enforce_terminal_minimum(self, size: Size | None = None) -> None:
        """Show or remove the small-terminal overlay after a resize."""
        if not self.screen_stack:
            return
        width, height = size or self.size
        too_small = width < self.MIN_WIDTH or height < self.MIN_HEIGHT
        if too_small:
            if not any(
                isinstance(screen, TooSmallScreen)
                for screen in self.screen_stack
            ):
                self.push_screen(TooSmallScreen())
        else:
            self._remove_small_terminal_overlays()

    def _remove_small_terminal_overlays(self) -> None:
        overlays = [
            screen
            for screen in self.screen_stack
            if isinstance(screen, TooSmallScreen)
        ]
        for overlay in reversed(overlays):
            if overlay is self.screen:
                self.pop_screen()
                continue
            # Textual has no public API to drop a screen below the top one.
            self._screen_stack.remove(overlay)

            async def drop(screen: Screen[None] = overlay) -> None:
                await screen.remove()

            self.call_later(drop)

    def preview_theme(self, name: str) -> None:
        if name not in TEXTUAL_THEMES:
            raise ValueError(f"unsupported theme: {name!r}")
        self.theme = TEXTUAL_THEMES[name]

    def revert_theme(self) -> None:
        self.theme = TEXTUAL_THEMES[self.theme_name]

    def commit_theme(self, name: str) -> bool:
        """Persist *name*; revert the live theme when saving fails."""
        if name not in THEMES:
            raise ValueError(f"unsupported theme: {name!r}")
        previous = self.theme_name
        self.theme_name = name
        self.preview_theme(name)
        if not self._save_preferences():
            self.theme_name = previous
            self.revert_theme()
            return False
        return True

    def action_quit(self) -> None:
        if any(
            getattr(screen, "blocks_exit", False)
            for screen in self.screen_stack
        ):
            self.notify(
                t(self.language, "exec_wait"), severity="warning"
            )
            return
        self.exit()

    def set_language(self, language: str) -> bool:
        """Persist *language*; revert UI text when saving fails."""
        if language not in SUPPORTED_LANGUAGES:
            raise ValueError(f"unsupported language: {language!r}")
        if language == self.language:
            return True
        previous = self.language
        self.language = language
        self.title = t(language, "app_title")
        self.sub_title = t(language, "app_version")
        if not self._save_preferences():
            self.language = previous
            self.title = t(previous, "app_title")
            self.sub_title = t(previous, "app_version")
            return False
        return True

    def save_profile(self, profile: SelectionProfile) -> bool:
        """Insert or replace *profile* by case-insensitive name and persist."""
        updated = [
            item
            for item in self.profiles
            if item.name.casefold() != profile.name.casefold()
        ]
        updated.append(profile)
        updated.sort(key=lambda item: item.name.casefold())
        return self._commit_profiles(tuple(updated))

    def delete_profile(self, name: str) -> bool:
        """Drop the profile named *name* (case-insensitive) and persist."""
        key = name.casefold()
        updated = tuple(
            item for item in self.profiles if item.name.casefold() != key
        )
        return self._commit_profiles(updated)

    def _commit_profiles(self, profiles: tuple[SelectionProfile, ...]) -> bool:
        previous = self.profiles
        self.profiles = profiles
        if not self._save_preferences():
            self.profiles = previous
            return False
        return True

    def _save_preferences(self) -> bool:
        """Persist preferences; returns ``False`` (and notifies) on failure."""
        try:
            save_preferences(
                Preferences(
                    language=self.language,
                    theme=self.theme_name,
                    profiles=self.profiles,
                ),
                self.prefs_path,
            )
        except OSError:
            self.notify(
                t(self.language, "prefs_save_failed"),
                severity="warning",
            )
            return False
        return True


def _startfile(path: str) -> None:
    """Open a folder with the Windows shell; raises ``OSError`` on failure."""
    os.startfile(path)  # type: ignore[attr-defined]  # noqa: S606
