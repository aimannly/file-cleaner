"""Keyboard shortcut help overlay."""

from __future__ import annotations

from textual.app import ComposeResult
from textual.binding import Binding
from textual.containers import Vertical, VerticalScroll
from textual.screen import ModalScreen
from textual.widgets import Static

from ..i18n import t

# (section key, (key label, description key) pairs)
_SECTIONS: tuple[tuple[str, tuple[tuple[str, str], ...]], ...] = (
    (
        "help_section_main",
        (
            ("Up / Down", "help_desc_move"),
            ("Tab", "help_desc_tab"),
            ("Space / Enter", "help_desc_toggle"),
            ("P", "help_desc_preset"),
            ("M", "help_desc_profiles"),
            ("U", "help_desc_programs"),
            ("O", "help_desc_orphans"),
            ("L", "help_desc_language"),
            ("T", "help_desc_theme"),
            ("A", "help_desc_add_custom"),
            ("Del", "help_desc_remove_custom"),
            ("D", "help_desc_dry"),
            ("R", "help_desc_run"),
        ),
    ),
    (
        "help_section_run",
        (
            ("S", "help_desc_scan"),
            ("O", "help_desc_open_reports"),
            ("Enter", "help_desc_enter_run"),
            ("Esc", "help_desc_escape"),
        ),
    ),
    (
        "help_section_general",
        (
            ("?", "help_desc_help"),
            ("Q", "help_desc_quit"),
        ),
    ),
)


class HelpScreen(ModalScreen[None]):
    """Read-only list of key bindings; closes with Esc, ? or Q."""

    BINDINGS = [
        Binding("escape", "close", "Close", show=False),
        Binding("?", "close", "Close", show=False),
        Binding("q", "close", "Close", show=False),
    ]

    def __init__(self, language: str) -> None:
        super().__init__()
        self.language = language

    def compose(self) -> ComposeResult:
        language = self.language
        with Vertical(id="help-dialog"):
            yield Static(t(language, "help_title"), id="help-title")
            yield Static(t(language, "help_subtitle"), id="help-subtitle")
            with VerticalScroll(id="help-body"):
                for section_key, rows in _SECTIONS:
                    yield Static(
                        t(language, section_key), classes="help-section"
                    )
                    for keys, description_key in rows:
                        with Vertical(classes="help-row"):
                            yield Static(keys, classes="help-keys")
                            yield Static(
                                t(language, description_key),
                                classes="help-desc",
                            )
            yield Static(t(language, "help_hint"), id="help-hint")

    def on_mount(self) -> None:
        self.query_one("#help-body", VerticalScroll).focus()

    def action_close(self) -> None:
        self.dismiss(None)
