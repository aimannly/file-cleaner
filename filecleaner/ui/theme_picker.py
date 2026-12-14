"""Theme picker with live preview."""

from __future__ import annotations

from rich.text import Text
from textual.app import ComposeResult
from textual.binding import Binding
from textual.containers import Horizontal, Vertical
from textual.screen import ModalScreen
from textual.widgets import OptionList, Static
from textual.widgets.option_list import Option

from ..i18n import t
from ..prefs import THEMES


class ThemePickerScreen(ModalScreen[str | None]):
    """Choose one of the preference themes; highlight previews it live."""

    BINDINGS = [Binding("escape", "cancel", "Cancel", show=False)]

    def __init__(self, language: str, current: str) -> None:
        super().__init__()
        self.language = language
        self.current = current

    def compose(self) -> ComposeResult:
        language = self.language
        options = []
        for name in THEMES:
            label = t(language, f"theme_{name}")
            if name == self.current:
                label += f" · {t(language, 'theme_active')}"
            options.append(Option(Text(label), id=name))
        with Vertical(id="theme-dialog"):
            yield Static(t(language, "theme_picker_title"), id="theme-title")
            yield Static(t(language, "settings_theme_desc"), id="theme-subtitle")
            yield OptionList(*options, id="theme-choices", compact=True, markup=False)
            with Vertical(id="theme-preview"):
                yield Static(
                    t(language, "theme_preview_title"), id="preview-title"
                )
                yield Static(
                    t(language, "theme_preview_text"),
                    classes="preview-primary",
                )
                yield Static(
                    t(language, "theme_preview_muted"),
                    classes="preview-muted",
                )
                with Horizontal(id="preview-badges"):
                    yield Static(
                        t(language, "theme_preview_success"),
                        classes="preview-success",
                    )
                    yield Static(
                        t(language, "theme_preview_warning"),
                        classes="preview-warning",
                    )
                    yield Static(
                        t(language, "theme_preview_danger"),
                        classes="preview-danger",
                    )
            yield Static(t(language, "theme_picker_hint"), id="theme-hint")

    def on_mount(self) -> None:
        choices = self.query_one("#theme-choices", OptionList)
        choices.highlighted = THEMES.index(self.current)
        choices.focus()

    def on_option_list_option_highlighted(
        self, event: OptionList.OptionHighlighted
    ) -> None:
        if event.option.id is not None:
            self.app.preview_theme(event.option.id)

    def on_option_list_option_selected(
        self, event: OptionList.OptionSelected
    ) -> None:
        if event.option.id is not None:
            self.dismiss(event.option.id)

    def action_cancel(self) -> None:
        self.dismiss(None)
