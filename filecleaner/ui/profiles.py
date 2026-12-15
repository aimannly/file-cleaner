"""Selection profile picker: apply, save, and delete named selections."""

from __future__ import annotations

from collections.abc import Callable

from rich.text import Text
from textual.app import ComposeResult
from textual.binding import Binding
from textual.containers import Horizontal, Vertical
from textual.screen import ModalScreen
from textual.widgets import Button, Input, OptionList, Static
from textual.widgets.option_list import Option

from ..i18n import t
from ..prefs import SelectionProfile, validate_profile_name
from .dialogs import ConfirmScreen


class ProfileNameScreen(ModalScreen[str | None]):
    """Ask for a profile name; validates length and control characters."""

    BINDINGS = [Binding("escape", "cancel", "Cancel", show=False)]

    def __init__(self, language: str) -> None:
        super().__init__()
        self.language = language

    def compose(self) -> ComposeResult:
        language = self.language
        with Vertical(classes="fc-dialog"):
            yield Static(t(language, "profile_name_title"), id="profile-name-title")
            yield Static(t(language, "profile_name_prompt"), id="profile-name-prompt")
            yield Input(id="profile-name-input")
            yield Static("", id="profile-name-error")
            with Horizontal(classes="fc-actions"):
                yield Button(t(language, "cancel"), id="profile-name-cancel")
                yield Button(
                    t(language, "hint_save"),
                    id="profile-name-ok",
                    variant="primary",
                )

    def on_mount(self) -> None:
        self.query_one("#profile-name-input", Input).focus()

    def _submit(self) -> None:
        raw = self.query_one("#profile-name-input", Input).value
        name = validate_profile_name(raw)
        if name is None:
            self.query_one("#profile-name-error", Static).update(
                Text(t(self.language, "profile_name_invalid"), style="bold red")
            )
            self.query_one("#profile-name-input", Input).focus()
            return
        self.dismiss(name)

    def on_input_submitted(self, event: Input.Submitted) -> None:
        if event.input.id == "profile-name-input":
            self._submit()

    def on_button_pressed(self, event: Button.Pressed) -> None:
        if event.button.id == "profile-name-ok":
            self._submit()
        elif event.button.id == "profile-name-cancel":
            self.dismiss(None)

    def action_cancel(self) -> None:
        self.dismiss(None)


class ProfilesScreen(ModalScreen[SelectionProfile | None]):
    """List saved profiles; Enter applies, S saves the current selection.

    ``on_save`` persists the current selection under a name and returns the
    stored profile (or ``None`` on failure); ``on_delete`` removes a profile.
    Both keep the modal open so the list can refresh in place.
    """

    BINDINGS = [
        Binding("escape", "cancel", "Cancel", show=False),
        Binding("s", "save", "Save", show=False),
        Binding("delete", "delete", "Delete", show=False),
    ]

    def __init__(
        self,
        language: str,
        profiles: tuple[SelectionProfile, ...],
        current: SelectionProfile | None,
        on_save: Callable[[str], SelectionProfile | None],
        on_delete: Callable[[str], None],
    ) -> None:
        super().__init__()
        self.language = language
        self.profiles = profiles
        self.current = current
        self.on_save = on_save
        self.on_delete = on_delete

    def compose(self) -> ComposeResult:
        language = self.language
        with Vertical(id="profiles-dialog"):
            yield Static(t(language, "profiles_title"), id="profiles-title")
            yield Static(t(language, "profiles_subtitle"), id="profiles-subtitle")
            yield OptionList(
                *(self._option(profile) for profile in self.profiles),
                id="profiles-list",
                compact=True,
                markup=False,
            )
            yield Static("", id="profiles-empty")
            with Horizontal(classes="fc-actions"):
                yield Button(t(language, "cancel"), id="profiles-close")
                yield Button(
                    t(language, "profile_save"),
                    id="profiles-save",
                    variant="primary",
                )
            yield Static(t(language, "profiles_hint"), id="profiles-hint")

    def _option(self, profile: SelectionProfile) -> Option:
        return Option(Text(self._row_text(profile)), id=profile.name)

    def _row_text(self, profile: SelectionProfile) -> str:
        return t(
            self.language,
            "profile_row_fmt",
            profile.name,
            len(profile.option_ids),
            len(profile.custom_folders),
        )

    def on_mount(self) -> None:
        self._focus_list()

    def on_screen_resume(self) -> None:
        """Drop stale cosmetic press effects when this modal becomes active."""
        for button in self.query(Button):
            button.remove_class("-active")

    def _focus_list(self) -> None:
        listing = self.query_one("#profiles-list", OptionList)
        empty = self.query_one("#profiles-empty", Static)
        if self.profiles:
            empty.update(Text(""))
            listing.highlighted = max(listing.highlighted or 0, 0)
            listing.focus()
        else:
            empty.update(Text(t(self.language, "profile_empty"), style="dim"))
            self.query_one("#profiles-save", Button).focus()

    def _highlighted_profile(self) -> SelectionProfile | None:
        listing = self.query_one("#profiles-list", OptionList)
        if listing.highlighted is None or not self.profiles:
            return None
        index = min(listing.highlighted, len(self.profiles) - 1)
        return self.profiles[index]

    def _reload(self, profiles: tuple[SelectionProfile, ...], select: str) -> None:
        self.profiles = profiles
        listing = self.query_one("#profiles-list", OptionList)
        listing.clear_options()
        listing.add_options(self._option(profile) for profile in profiles)
        if profiles:
            names = [profile.name for profile in profiles]
            listing.highlighted = names.index(select) if select in names else 0
        self._focus_list()

    def on_option_list_option_selected(
        self, event: OptionList.OptionSelected
    ) -> None:
        if event.option_list.id != "profiles-list":
            return
        profile = next(
            (
                item
                for item in self.profiles
                if item.name == event.option.id
            ),
            None,
        )
        if profile is not None:
            self.dismiss(profile)

    def action_save(self) -> None:
        if self.current is None:
            self.notify(
                t(self.language, "profile_no_selection"), severity="warning"
            )
            return
        self.app.push_screen(ProfileNameScreen(self.language), self._after_name)

    def _after_name(self, name: str | None) -> None:
        if name is None:
            return
        existing = next(
            (
                profile
                for profile in self.profiles
                if profile.name.casefold() == name.casefold()
            ),
            None,
        )
        if existing is None:
            self._commit_save(name)
            return
        self.app.push_screen(
            ConfirmScreen(
                self.language,
                t(self.language, "profile_overwrite_title"),
                t(self.language, "profile_overwrite_msg"),
                t(self.language, "hint_save"),
                detail=existing.name,
                danger=False,
            ),
            lambda confirmed: self._after_overwrite(confirmed, name),
        )

    def _after_overwrite(self, confirmed: bool | None, name: str) -> None:
        if confirmed:
            self._commit_save(name)

    def _commit_save(self, name: str) -> None:
        profile = self.on_save(name)
        if profile is None:
            return
        updated = [
            item
            for item in self.profiles
            if item.name.casefold() != profile.name.casefold()
        ]
        updated.append(profile)
        updated.sort(key=lambda item: item.name.casefold())
        self._reload(tuple(updated), profile.name)
        self.notify(t(self.language, "profile_saved_fmt", profile.name))

    def action_delete(self) -> None:
        profile = self._highlighted_profile()
        if profile is None:
            return
        self.app.push_screen(
            ConfirmScreen(
                self.language,
                t(self.language, "profile_delete_title"),
                t(self.language, "profile_delete_msg"),
                t(self.language, "profile_delete_confirm"),
                detail=profile.name,
            ),
            lambda confirmed: self._after_delete(confirmed, profile),
        )

    def _after_delete(
        self, confirmed: bool | None, profile: SelectionProfile
    ) -> None:
        if not confirmed:
            return
        self.on_delete(profile.name)
        updated = tuple(
            item
            for item in self.profiles
            if item.name.casefold() != profile.name.casefold()
        )
        self._reload(updated, "")
        self.notify(t(self.language, "profile_deleted_fmt", profile.name))

    def on_button_pressed(self, event: Button.Pressed) -> None:
        if event.button.id == "profiles-save":
            self.action_save()
        elif event.button.id == "profiles-close":
            self.action_cancel()

    def action_cancel(self) -> None:
        self.dismiss(None)
