"""Confirmation dialogs for real cleanup runs."""

from __future__ import annotations

import os

from rich.text import Text
from textual.app import ComposeResult
from textual.binding import Binding
from textual.containers import Horizontal, Vertical, VerticalScroll
from textual.screen import ModalScreen
from textual.widgets import Button, Checkbox, Input, Static

from ..catalog import get_option
from ..i18n import option_text, t
from ..safety import check_custom_folder, folder_depth


class ActiveConfirmScreen(ModalScreen[bool]):
    """Explicit acknowledgement that a real run is permanent."""

    BINDINGS = [Binding("escape", "cancel", "Cancel", show=False)]

    def __init__(self, language: str) -> None:
        super().__init__()
        self.language = language

    def compose(self) -> ComposeResult:
        language = self.language
        with Vertical(classes="fc-dialog"):
            yield Static(t(language, "run_active_title"), id="confirm-title")
            yield Static(t(language, "run_active_msg"), id="confirm-message")
            yield Checkbox(t(language, "run_ack_active"), id="confirm-ack")
            with Horizontal(classes="fc-actions"):
                yield Button(t(language, "cancel"), id="confirm-cancel")
                yield Button(
                    t(language, "risky_continue"),
                    id="confirm-continue",
                    variant="error",
                    disabled=True,
                )

    def on_mount(self) -> None:
        self.query_one("#confirm-ack", Checkbox).focus()

    def on_checkbox_changed(self, event: Checkbox.Changed) -> None:
        if event.checkbox.id != "confirm-ack":
            return
        button = self.query_one("#confirm-continue", Button)
        button.disabled = not event.value

    def on_button_pressed(self, event: Button.Pressed) -> None:
        if event.button.id == "confirm-continue":
            self.dismiss(True)
        elif event.button.id == "confirm-cancel":
            self.dismiss(False)

    def action_cancel(self) -> None:
        self.dismiss(False)


class AdvancedConsentScreen(ModalScreen[bool]):
    """Typed confirmation for Advanced options in a real run."""

    BINDINGS = [Binding("escape", "cancel", "Cancel", show=False)]

    def __init__(self, language: str, option_ids: tuple[str, ...]) -> None:
        super().__init__()
        self.language = language
        self.option_ids = option_ids
        self.token = t(language, "run_advanced_token")

    def _names(self) -> tuple[str, ...]:
        names: list[str] = []
        for option_id in self.option_ids:
            option = get_option(option_id)
            name, _ = option_text(
                self.language, option.id, option.name, option.description
            )
            names.append(name)
        return tuple(names)

    def compose(self) -> ComposeResult:
        language = self.language
        names = self._names()
        with Vertical(classes="fc-dialog fc-dialog-tall"):
            yield Static(t(language, "risky_title"), id="advanced-title")
            with VerticalScroll(id="advanced-body"):
                yield Static(
                    t(language, "risky_subtitle"), id="advanced-subtitle"
                )
                yield Static(
                    t(language, "risky_list_title"), id="advanced-list-title"
                )
                yield Static(
                    Text("\n".join(f"- {name}" for name in names)),
                    id="advanced-names",
                )
                yield Static(
                    t(language, "run_advanced_prompt_fmt", self.token),
                    id="advanced-prompt",
                )
                yield Input(placeholder=self.token, id="advanced-input")
                yield Static("", id="advanced-error")
                yield Static(
                    t(language, "risky_restore_note"), id="advanced-note"
                )
            with Horizontal(classes="fc-actions"):
                yield Button(t(language, "cancel"), id="advanced-cancel")
                yield Button(
                    t(language, "risky_continue"),
                    id="advanced-continue",
                    variant="error",
                )

    def on_mount(self) -> None:
        self.query_one("#advanced-input", Input).focus()

    def _submit(self) -> None:
        input_widget = self.query_one("#advanced-input", Input)
        if input_widget.value.strip() == self.token:
            self.dismiss(True)
            return
        self.query_one("#advanced-error", Static).update(
            Text(
                t(self.language, "run_advanced_wrong_fmt", self.token),
                style="bold red",
            )
        )
        input_widget.focus()

    def on_input_submitted(self, event: Input.Submitted) -> None:
        if event.input.id == "advanced-input":
            self._submit()

    def on_button_pressed(self, event: Button.Pressed) -> None:
        if event.button.id == "advanced-continue":
            self._submit()
        elif event.button.id == "advanced-cancel":
            self.dismiss(False)

    def action_cancel(self) -> None:
        self.dismiss(False)


class RestoreFailedScreen(ModalScreen[bool]):
    """Ask whether to continue after a failed restore point."""

    BINDINGS = [Binding("escape", "cancel", "Cancel", show=False)]

    def __init__(self, language: str, message: str) -> None:
        super().__init__()
        self.language = language
        self.message = message

    def compose(self) -> ComposeResult:
        language = self.language
        with Vertical(classes="fc-dialog fc-dialog-tall"):
            yield Static(
                t(language, "exec_restore_failed_title"),
                id="restore-title",
            )
            with VerticalScroll(id="restore-body"):
                yield Static(
                    t(language, "exec_restore_fail"), id="restore-message"
                )
                yield Static(
                    Text(self.message, style="dim"), id="restore-detail"
                )
                yield Static(
                    t(language, "exec_restore_continue"),
                    id="restore-question",
                )
                yield Static(
                    t(language, "risky_restore_note"), id="restore-note"
                )
                yield Checkbox(
                    t(language, "exec_restore_cont_ack"), id="restore-ack"
                )
            with Horizontal(classes="fc-actions"):
                yield Button(t(language, "cancel"), id="restore-cancel")
                yield Button(
                    t(language, "risky_continue"),
                    id="restore-continue",
                    variant="error",
                    disabled=True,
                )

    def on_mount(self) -> None:
        self.query_one("#restore-ack", Checkbox).focus()

    def on_checkbox_changed(self, event: Checkbox.Changed) -> None:
        if event.checkbox.id != "restore-ack":
            return
        button = self.query_one("#restore-continue", Button)
        button.disabled = not event.value

    def on_button_pressed(self, event: Button.Pressed) -> None:
        if event.button.id == "restore-continue":
            self.dismiss(True)
        elif event.button.id == "restore-cancel":
            self.dismiss(False)

    def action_cancel(self) -> None:
        self.dismiss(False)


class ConfirmScreen(ModalScreen[bool]):
    """Generic yes/no confirmation, optionally gated by an acknowledgement."""

    BINDINGS = [Binding("escape", "cancel", "Cancel", show=False)]

    def __init__(
        self,
        language: str,
        title: str,
        message: str,
        ok_label: str,
        *,
        detail: str = "",
        ack_label: str | None = None,
        danger: bool = True,
    ) -> None:
        super().__init__()
        self.language = language
        self.title_text = title
        self.message_text = message
        self.ok_label = ok_label
        self.detail = detail
        self.ack_label = ack_label
        self.danger = danger

    def compose(self) -> ComposeResult:
        language = self.language
        with Vertical(classes="fc-dialog"):
            yield Static(self.title_text, id="info-title")
            with VerticalScroll(id="info-body"):
                yield Static(self.message_text, id="info-message")
                if self.detail:
                    yield Static(
                        Text(self.detail, style="dim"), id="info-detail"
                    )
            if self.ack_label is not None:
                yield Checkbox(self.ack_label, id="info-ack")
            with Horizontal(classes="fc-actions"):
                yield Button(t(language, "cancel"), id="info-cancel")
                yield Button(
                    self.ok_label,
                    id="info-ok",
                    variant="error" if self.danger else "primary",
                    disabled=self.ack_label is not None,
                )

    def on_mount(self) -> None:
        if self.ack_label is not None:
            self.query_one("#info-ack", Checkbox).focus()
        elif self.danger:
            # Destructive confirms without an acknowledgement must not delete
            # anything on a stray Enter; focus the safe (cancel) button instead.
            self.query_one("#info-cancel", Button).focus()
        else:
            self.query_one("#info-ok", Button).focus()

    def on_checkbox_changed(self, event: Checkbox.Changed) -> None:
        if event.checkbox.id != "info-ack":
            return
        self.query_one("#info-ok", Button).disabled = not event.value

    def on_button_pressed(self, event: Button.Pressed) -> None:
        if event.button.id == "info-ok":
            self.dismiss(True)
        elif event.button.id == "info-cancel":
            self.dismiss(False)

    def action_cancel(self) -> None:
        self.dismiss(False)


class CustomFolderInputScreen(ModalScreen[str | None]):
    """Validate a typed folder and return its normalized path."""

    BINDINGS = [Binding("escape", "cancel", "Cancel", show=False)]

    def __init__(self, language: str, existing: tuple[str, ...]) -> None:
        super().__init__()
        self.language = language
        self.existing = existing

    def compose(self) -> ComposeResult:
        language = self.language
        with Vertical(classes="fc-dialog"):
            yield Static(t(language, "custom_input_title"), id="custom-title")
            yield Static(t(language, "custom_subtitle"), id="custom-subtitle")
            yield Static(t(language, "custom_input_prompt"), id="custom-prompt")
            yield Input(placeholder="D:\\Temp", id="custom-input")
            yield Static("", id="custom-error")
            with Horizontal(classes="fc-actions"):
                yield Button(t(language, "cancel"), id="custom-cancel")
                yield Button(
                    t(language, "custom_add_button"),
                    id="custom-submit",
                    variant="primary",
                )

    def on_mount(self) -> None:
        self.query_one("#custom-input", Input).focus()

    def _show_error(self, message: str) -> None:
        self.query_one("#custom-error", Static).update(
            Text(message, style="bold red")
        )
        self.query_one("#custom-input", Input).focus()

    def _submit(self) -> None:
        language = self.language
        raw = self.query_one("#custom-input", Input).value
        check = check_custom_folder(raw)
        if not check.ok:
            key = check.error_key or "err_path_invalid_fmt"
            self._show_error(t(language, key, *check.error_args))
            return

        path = check.path
        assert path is not None
        normalized = os.path.normcase(path)
        if any(os.path.normcase(folder) == normalized for folder in self.existing):
            self._show_error(t(language, "custom_duplicate"))
            return

        if folder_depth(path) <= 1:
            self.app.push_screen(
                ConfirmScreen(
                    language,
                    t(language, "custom_depth_title"),
                    t(language, "custom_depth_warning"),
                    t(language, "custom_add_button"),
                    detail=path,
                    ack_label=t(language, "custom_depth_ack"),
                    danger=True,
                ),
                lambda confirmed: self._after_depth(path, confirmed),
            )
            return
        self.dismiss(path)

    def _after_depth(self, path: str, confirmed: bool | None) -> None:
        if confirmed:
            self.dismiss(path)
            return
        self.query_one("#custom-input", Input).focus()

    def on_input_submitted(self, event: Input.Submitted) -> None:
        if event.input.id == "custom-input":
            self._submit()

    def on_button_pressed(self, event: Button.Pressed) -> None:
        if event.button.id == "custom-submit":
            self._submit()
        elif event.button.id == "custom-cancel":
            self.dismiss(None)

    def action_cancel(self) -> None:
        self.dismiss(None)
