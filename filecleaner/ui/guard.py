"""Overlay shown when the terminal is below the supported size."""

from __future__ import annotations

from textual import events
from textual.app import ComposeResult
from textual.containers import Vertical
from textual.screen import ModalScreen
from textual.widgets import Static

from ..i18n import t


class TooSmallScreen(ModalScreen[None]):
    """Block interaction until the terminal is at least 60x20."""

    def compose(self) -> ComposeResult:
        language = self.app.language
        with Vertical(id="too-small-panel"):
            yield Static(t(language, "too_small_title"), id="too-small-title")
            yield Static(t(language, "too_small_message"), id="too-small-message")

    def on_key(self, event: events.Key) -> None:
        event.stop()
        self.app.enforce_terminal_minimum()
