"""Reusable modal picker for presets, languages, and themes."""

from __future__ import annotations

from dataclasses import dataclass

from rich.text import Text
from textual.app import ComposeResult
from textual.binding import Binding
from textual.containers import Vertical
from textual.screen import ModalScreen
from textual.widgets import OptionList, Static
from textual.widgets.option_list import Option


@dataclass(frozen=True)
class Choice:
    """One selectable row in :class:`ChoiceScreen`."""

    id: str
    label: str
    description: str = ""
    danger: bool = False


class ChoiceScreen(ModalScreen[str | None]):
    """Show a list of choices and return the selected id."""

    BINDINGS = [Binding("escape", "cancel", "Cancel", show=False)]

    def __init__(
        self,
        title: str,
        subtitle: str,
        choices: tuple[Choice, ...],
        hint: str,
    ) -> None:
        super().__init__()
        self.title_text = title
        self.subtitle_text = subtitle
        self.choices = choices
        self.hint_text = hint

    def compose(self) -> ComposeResult:
        with Vertical(id="dialog"):
            yield Static(self.title_text, id="dialog-title")
            yield Static(self.subtitle_text, id="dialog-subtitle")
            yield OptionList(
                *(
                    Option(self._prompt(choice), id=choice.id)
                    for choice in self.choices
                ),
                id="choices",
                compact=True,
                markup=False,
            )
            yield Static("", id="choice-desc")
            yield Static(self.hint_text, id="dialog-hint")

    @staticmethod
    def _prompt(choice: Choice) -> Text:
        return Text(choice.label, style="bold red" if choice.danger else "")

    def on_mount(self) -> None:
        choices = self.query_one("#choices", OptionList)
        if self.choices:
            choices.highlighted = 0
            self._show_description(0)
        choices.focus()

    def _show_description(self, index: int) -> None:
        description = ""
        if 0 <= index < len(self.choices):
            description = self.choices[index].description
        self.query_one("#choice-desc", Static).update(Text(description))

    def on_option_list_option_highlighted(
        self, event: OptionList.OptionHighlighted
    ) -> None:
        choices = self.query_one("#choices", OptionList)
        if event.option_list is choices and event.option.id is not None:
            index = choices.get_option_index(event.option.id)
            self._show_description(index)

    def on_option_list_option_selected(self, event: OptionList.OptionSelected) -> None:
        if event.option.id is not None:
            self.dismiss(event.option.id)

    def action_cancel(self) -> None:
        self.dismiss(None)
