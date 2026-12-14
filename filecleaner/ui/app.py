"""Textual application entry point."""

from __future__ import annotations

from pathlib import Path

from textual import events
from textual.app import App
from textual.geometry import Size
from textual.screen import Screen

from ..engine import Environment
from ..i18n import SUPPORTED_LANGUAGES, t
from ..prefs import (
    THEMES,
    Preferences,
    load_preferences,
    reports_dir,
    save_preferences,
)
from ..restore import RestorePointProvider, default_restore_points
from .guard import TooSmallScreen
from .main import MainScreen
from .theme import CUSTOM_THEMES, TEXTUAL_THEMES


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
    ) -> None:
        super().__init__()
        self.prefs_path = prefs_path
        self.report_dir = report_dir or reports_dir()
        self.environment = environment or Environment()
        self.restore_points = restore_points or default_restore_points()
        self.prefs_load = load_preferences(prefs_path)
        self.language = self.prefs_load.prefs.language
        self.theme_name = self.prefs_load.prefs.theme
        self.title = t(self.language, "app_title")
        self.sub_title = t(self.language, "app_version")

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
            if not isinstance(self.screen, TooSmallScreen):
                self.push_screen(TooSmallScreen())
        elif isinstance(self.screen, TooSmallScreen):
            self.pop_screen()

    def preview_theme(self, name: str) -> None:
        if name not in TEXTUAL_THEMES:
            raise ValueError(f"unsupported theme: {name!r}")
        self.theme = TEXTUAL_THEMES[name]

    def revert_theme(self) -> None:
        self.theme = TEXTUAL_THEMES[self.theme_name]

    def commit_theme(self, name: str) -> None:
        if name not in THEMES:
            raise ValueError(f"unsupported theme: {name!r}")
        self.theme_name = name
        self.preview_theme(name)
        self._save_preferences()

    def action_quit(self) -> None:
        if getattr(self.screen, "blocks_exit", False):
            self.notify(
                t(self.language, "exec_wait"), severity="warning"
            )
            return
        self.exit()

    def set_language(self, language: str) -> None:
        if language not in SUPPORTED_LANGUAGES:
            raise ValueError(f"unsupported language: {language!r}")
        if language == self.language:
            return
        self.language = language
        self.title = t(language, "app_title")
        self.sub_title = t(language, "app_version")
        self._save_preferences()

    def _save_preferences(self) -> None:
        try:
            save_preferences(
                Preferences(language=self.language, theme=self.theme_name),
                self.prefs_path,
            )
        except OSError:
            self.notify(
                t(self.language, "prefs_save_failed"),
                severity="warning",
            )
