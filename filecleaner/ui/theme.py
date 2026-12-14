"""Textual themes for the preference names used by File Cleaner."""

from __future__ import annotations

from textual.theme import Theme

CUSTOM_THEMES: tuple[Theme, ...] = (
    Theme(
        name="fc-opencode",
        primary="#e5a04c",
        secondary="#6ba4ff",
        warning="#e5c07b",
        error="#e06c75",
        success="#98c379",
        accent="#c678dd",
        foreground="#d7dae0",
        background="#0f1115",
        surface="#161a21",
        panel="#1f242d",
    ),
    Theme(
        name="fc-midnight",
        primary="#4d9de0",
        secondary="#7f5af0",
        warning="#f2c14e",
        error="#ff6b6b",
        success="#2cb67d",
        accent="#5bc0eb",
        foreground="#d7e3f4",
        background="#0b1220",
        surface="#111a2e",
        panel="#18243d",
    ),
    Theme(
        name="fc-matrix",
        primary="#00ff66",
        secondary="#00b347",
        warning="#d4ff00",
        error="#ff3333",
        success="#00ff66",
        accent="#7cfc00",
        foreground="#c8ffc8",
        background="#000000",
        surface="#071007",
        panel="#0d1a0d",
    ),
)

TEXTUAL_THEMES: dict[str, str] = {
    "opencode": "fc-opencode",
    "midnight": "fc-midnight",
    "nord": "nord",
    "matrix": "fc-matrix",
    "light": "textual-light",
}

DEFAULT_TEXTUAL_THEME = "fc-opencode"
