"""Main selection screen for the File Cleaner TUI."""

from __future__ import annotations

import os
from collections.abc import Mapping

from rich.text import Text
from textual.app import ComposeResult
from textual.binding import Binding
from textual.containers import Horizontal, Vertical
from textual.screen import Screen
from textual.widgets import Header, OptionList, Static
from textual.widgets.option_list import Option

from ..catalog import (
    ALL_OPTIONS,
    CATEGORIES,
    PRESETS,
    get_option,
    preset_option_ids,
    safe_option_ids,
)
from ..i18n import category_title, option_text, t
from ..models import OperationKind, RunMode, Safety
from ..models import Option as CatalogOption
from ..prefs import SelectionProfile
from ..report import format_bytes
from ..selection import Selection
from .choice import Choice, ChoiceScreen
from .dialogs import ConfirmScreen, CustomFolderInputScreen
from .help import HelpScreen
from .orphans import OrphansScreen
from .profiles import ProfilesScreen
from .programs import ProgramsScreen
from .run import RunScreen
from .theme_picker import ThemePickerScreen

_ALL_CATEGORY = "all"
_CUSTOM_CATEGORY = "custom"
_CATEGORY_BY_ID = {category.id: category for category in CATEGORIES}
_CATEGORY_IDS = (_ALL_CATEGORY, *(category.id for category in CATEGORIES))
_SIDEBAR_IDS = (*_CATEGORY_IDS, _CUSTOM_CATEGORY)
_SAFETY_STYLES = {
    Safety.VERY_SAFE: "bold green",
    Safety.SAFE: "yellow",
    Safety.ADVANCED: "bold red",
}
_TARGET_PARAM_NAMES = ("Paths", "Patterns", "DeletePaths", "DeleteFiles")


class CleanOptionList(OptionList):
    """Option list where Space toggles the highlighted option."""

    BINDINGS = [
        *OptionList.BINDINGS,
        Binding("space", "select", "Toggle", show=False),
    ]


class MainScreen(Screen[None]):
    """Category sidebar plus the options in the selected category."""

    BINDINGS = [
        Binding("p", "preset", "Preset", show=False),
        Binding("l", "language", "Language", show=False),
        Binding("t", "theme", "Theme", show=False),
        Binding("a", "custom_add", "Add folder", show=False),
        Binding("delete", "custom_remove", "Remove folder", show=False),
        Binding("m", "profiles", "Profiles", show=False),
        Binding("u", "programs", "Programs", show=False),
        Binding("o", "orphans", "Orphans", show=False),
        Binding("d", "dry_run", "Dry-Run", show=False),
        Binding("r", "real_run", "Run", show=False),
        Binding("?", "help", "Help", show=False),
        Binding("q", "quit", "Quit", show=False),
    ]

    def __init__(self) -> None:
        super().__init__()
        self.selection = Selection()
        self.custom_folders: list[str] = []
        self.category_id = "cat-1"
        self.visible_ids: tuple[str, ...] = ()
        self._disk_space = None
        self._disk_error: str | None = None
        self._disk_loaded = False

    def compose(self) -> ComposeResult:
        language = self.app.language
        yield Header(show_clock=True)
        with Horizontal(id="body"):
            with Vertical(id="sidebar"):
                yield Static(t(language, "sidebar_categories"), id="sidebar-title")
                yield OptionList(id="categories", compact=True, markup=False)
                yield Static(t(language, "app_tagline"), id="sidebar-note")
            with Vertical(id="main"):
                yield Static("", id="main-title")
                yield Static("", id="main-subtitle")
                yield Static("", id="notice")
                yield CleanOptionList(id="options", compact=True, markup=False)
                yield Static("", id="detail")
        yield Static("", id="footer")

    def on_mount(self) -> None:
        self._build_categories()
        self._load_category("cat-1", focus_options=False)
        categories = self.query_one("#categories", OptionList)
        if categories.option_count > 1:
            categories.highlighted = 1
        categories.focus()
        self._refresh_disk()
        self._update_footer()

    def _refresh_disk(self) -> None:
        self._disk_space, self._disk_error = self.app.disk_space()
        self._disk_loaded = True

    def _build_categories(self) -> None:
        categories = self.query_one("#categories", OptionList)
        categories.add_options(
            Option(self._render_category(category_id), id=category_id)
            for category_id in _SIDEBAR_IDS
        )

    def _load_category(
        self,
        category_id: str,
        *,
        focus_options: bool,
        highlight_index: int = 0,
    ) -> None:
        self.category_id = category_id
        widget = self.query_one("#options", CleanOptionList)

        if category_id == _CUSTOM_CATEGORY:
            self.visible_ids = ()
            widget.clear_options()
            if self.custom_folders:
                widget.add_options(
                    Option(Text(folder), id=folder)
                    for folder in self.custom_folders
                )
                widget.highlighted = max(
                    0, min(highlight_index, len(self.custom_folders) - 1)
                )
            self._refresh_header()
            self._show_current_detail()
            if focus_options and self.custom_folders:
                widget.focus()
            self._update_footer()
            return

        if category_id == _ALL_CATEGORY:
            options = ALL_OPTIONS
        else:
            options = _CATEGORY_BY_ID[category_id].options
        self.visible_ids = tuple(option.id for option in options)

        widget.clear_options()
        widget.add_options(
            Option(self._render_option(option), id=option.id) for option in options
        )
        if options:
            widget.highlighted = max(0, min(highlight_index, len(options) - 1))
        self._refresh_header()
        self._show_current_detail()
        if focus_options:
            widget.focus()
        self._update_footer()

    def _refresh_header(self) -> None:
        language = self.app.language
        if self.category_id == _CUSTOM_CATEGORY:
            title = t(language, "menu_custom")
            subtitle = t(language, "custom_count_fmt", len(self.custom_folders))
        elif self.category_id == _ALL_CATEGORY:
            title = t(language, "sidebar_all")
            selected = self.selection.count_in(self.visible_ids)
            subtitle = t(
                language,
                "ui_options_selected_fmt",
                selected,
                len(self.visible_ids),
            )
        else:
            category = _CATEGORY_BY_ID[self.category_id]
            title = category_title(language, category.id, category.title)
            selected = self.selection.count_in(self.visible_ids)
            subtitle = t(
                language,
                "ui_options_selected_fmt",
                selected,
                len(self.visible_ids),
            )
        self.query_one("#main-title", Static).update(Text(title, style="bold"))
        self.query_one("#main-subtitle", Static).update(
            Text(subtitle, style="dim")
        )
        notice = ""
        notice_style = "bold red"
        if self.category_id == "cat-8":
            notice = t(language, "options_risky_note")
        elif self.category_id == _CUSTOM_CATEGORY:
            notice = t(language, "custom_subtitle")
            notice_style = "dim"
        self.query_one("#notice", Static).update(
            Text(notice, style=notice_style)
        )

    def _render_option(self, option: CatalogOption) -> Text:
        language = self.app.language
        name, _ = option_text(
            language, option.id, option.name, option.description
        )
        selected = option.id in self.selection
        row = Text()
        row.append(
            "[x]" if selected else "[ ]",
            style="bold green" if selected else "dim",
        )
        row.append(" ")
        row.append(name, style="bold" if selected else "")
        row.append("  ·  ", style="dim")
        row.append(
            f"[{t(language, option.safety.label_key)}]",
            style=_SAFETY_STYLES[option.safety],
        )
        return row

    def _render_category(self, category_id: str) -> Text:
        language = self.app.language
        if category_id == _CUSTOM_CATEGORY:
            row = Text(str(len(self.custom_folders)), style="dim")
            row.append("  ")
            row.append(t(language, "menu_custom"))
            return row
        if category_id == _ALL_CATEGORY:
            title = t(language, "sidebar_all")
            options = ALL_OPTIONS
        else:
            category = _CATEGORY_BY_ID[category_id]
            title = category_title(language, category.id, category.title)
            options = category.options
        selected = self.selection.count_in(option.id for option in options)
        row = Text(f"{selected}/{len(options)}", style="dim")
        row.append("  ")
        if category_id == "cat-8":
            row.append("! ", style="bold red")
        row.append(title)
        return row

    def _show_current_detail(self) -> None:
        widget = self.query_one("#options", CleanOptionList)
        index = widget.highlighted
        if self.category_id == _CUSTOM_CATEGORY:
            path = None
            if (
                index is not None
                and self.custom_folders
                and 0 <= index < len(self.custom_folders)
            ):
                path = self.custom_folders[index]
            self._show_custom_detail(path)
            return
        if index is None or not self.visible_ids:
            self.query_one("#detail", Static).update(Text(""))
            return
        if 0 <= index < len(self.visible_ids):
            self._show_detail(self.visible_ids[index])

    def _show_custom_detail(self, path: str | None) -> None:
        language = self.app.language
        body = Text()
        body.append(t(language, "menu_custom"), style="bold")
        body.append("\n")
        if path is None:
            body.append(t(language, "custom_empty"))
            body.append("\n")
            body.append(t(language, "custom_subtitle"), style="dim")
        else:
            body.append(t(language, "detail_target") + ": ", style="bold")
            body.append(path)
            body.append("\n")
            body.append(t(language, "custom_subtitle"), style="dim")
            body.append("\n")
            body.append(t(language, "custom_list_hint"), style="dim")
        self.query_one("#detail", Static).update(body)

    def _show_detail(self, option_id: str) -> None:
        option = get_option(option_id)
        language = self.app.language
        name, description = option_text(
            language, option.id, option.name, option.description
        )
        safety = t(language, option.safety.label_key)

        body = Text()
        body.append(name, style="bold")
        body.append("  ")
        body.append(f"[{safety}]", style=_SAFETY_STYLES[option.safety])
        body.append("\n")
        body.append(t(language, "detail_target") + ": ", style="bold")
        body.append(self._target_text(option))
        body.append("\n")
        body.append(t(language, "detail_description") + ": ", style="bold")
        body.append(description)
        self.query_one("#detail", Static).update(body)

    def _target_text(self, option: CatalogOption) -> str:
        action = option.action
        kind = action.kind
        language = self.app.language

        if kind is OperationKind.DISM:
            return t(
                language,
                "target_dism_fmt",
                " ".join(action.values("Arguments")),
            )
        if kind is OperationKind.DNS_CACHE:
            return t(language, "target_dns")
        if kind is OperationKind.CLIPBOARD:
            return t(language, "target_clipboard")
        if kind is OperationKind.RECYCLE_BIN:
            return t(language, "target_recycle_bin")
        if kind is OperationKind.TRIM_WORKING_SET:
            return t(language, "target_trim")
        if kind is OperationKind.CATROOT2:
            return t(language, "target_catroot2")
        if kind is OperationKind.CLEANMGR:
            return t(language, "target_cleanmgr")
        if kind is OperationKind.EVENT_LOGS:
            logs = action.values("Logs")
            return " ; ".join(
                t(language, "target_eventlog_fmt", log) for log in logs
            )
        if kind is OperationKind.SCHEDULED_TASK:
            paths = action.values("TaskPath")
            return t(language, "target_scheduled_fmt", paths[0] if paths else "")
        if kind is OperationKind.EXTERNAL_SEQUENCE:
            return self._command_text(action.params.get("Commands", ()))
        if kind is OperationKind.REGISTRY_VALUES:
            return " | ".join(action.values("Paths"))

        paths = tuple(
            value
            for name in _TARGET_PARAM_NAMES
            for value in action.values(name)
        )
        return " | ".join(paths) if paths else t(language, "target_system")

    @staticmethod
    def _command_text(commands: object) -> str:
        if not isinstance(commands, (tuple, list)):
            return ""
        rendered: list[str] = []
        for command in commands:
            if not isinstance(command, Mapping):
                continue
            file = str(command.get("File", "")).strip()
            args = command.get("Args", ())
            if isinstance(args, str):
                args = (args,)
            line = " ".join((file, *(str(arg) for arg in args))).strip()
            if line:
                rendered.append(line)
        return " ; ".join(rendered)

    def on_option_list_option_highlighted(
        self, event: OptionList.OptionHighlighted
    ) -> None:
        if event.option_list.id != "options" or event.option.id is None:
            return
        if self.category_id == _CUSTOM_CATEGORY:
            self._show_custom_detail(event.option.id)
        else:
            self._show_detail(event.option.id)

    def on_option_list_option_selected(self, event: OptionList.OptionSelected) -> None:
        if event.option.id is None:
            return
        if event.option_list.id == "categories":
            self._load_category(event.option.id, focus_options=True)
        elif (
            event.option_list.id == "options"
            and self.category_id != _CUSTOM_CATEGORY
        ):
            self._toggle(event.option.id)

    def _toggle(self, option_id: str) -> None:
        option = get_option(option_id)
        self.selection.toggle(option_id)
        if option_id in self.visible_ids:
            self.query_one("#options", CleanOptionList).replace_option_prompt(
                option_id, self._render_option(option)
            )
        self._refresh_category_prompts()
        self._refresh_header()
        self._update_footer()

    def _refresh_category_prompts(self) -> None:
        categories = self.query_one("#categories", OptionList)
        for category_id in _SIDEBAR_IDS:
            categories.replace_option_prompt(
                category_id, self._render_category(category_id)
            )

    def _refresh_visible_options(self) -> None:
        options = self.query_one("#options", CleanOptionList)
        for option_id in self.visible_ids:
            options.replace_option_prompt(
                option_id, self._render_option(get_option(option_id))
            )

    def _disk_summary(self) -> Text:
        language = self.app.language
        line = Text()
        if self._disk_space is not None:
            line.append(
                t(
                    language,
                    "disk_footer_fmt",
                    self._disk_space.drive,
                    format_bytes(self._disk_space.free),
                ),
                style="dim",
            )
        else:
            line.append(t(language, "disk_footer_unavailable"), style="dim")
            if self._disk_error:
                line.append("  ", style="dim")
                line.append(
                    t(language, "disk_unavailable_fmt", self._disk_error),
                    style="dim red",
                )
        return line

    def _update_footer(self) -> None:
        language = self.app.language
        summary = Text()
        summary.append(
            t(language, "footer_selected_fmt", len(self.selection)),
            style="bold",
        )
        advanced = len(self.selection.advanced_ids)
        if advanced:
            summary.append("  ·  ", style="dim")
            summary.append(
                t(language, "header_risk_fmt", advanced),
                style="bold red",
            )
        if self.custom_folders:
            summary.append("  ·  ", style="dim")
            summary.append(
                t(language, "footer_custom_fmt", len(self.custom_folders)),
                style="bold",
            )
        summary.append("  ·  ", style="dim")
        summary.append_text(self._disk_summary())

        hints = Text()
        hint_pairs = (
            ("Tab", t(language, "ui_focus")),
            ("Space", t(language, "hint_toggle")),
            ("P", t(language, "toolbar_preset")),
            ("M", t(language, "hint_profiles")),
            ("U", t(language, "hint_programs")),
            ("O", t(language, "hint_orphans")),
            ("L", t(language, "language_label")),
            ("T", t(language, "hint_theme")),
            ("A", t(language, "hint_add_custom")),
            ("Del", t(language, "hint_remove_custom")),
            ("D", t(language, "hint_dry_run")),
            ("R", t(language, "hint_run")),
            ("?", t(language, "hint_help")),
            ("Q", t(language, "hint_quit")),
        )
        for index, (key, label) in enumerate(hint_pairs):
            if index:
                hints.append("  ·  ", style="dim")
            hints.append(key, style="bold")
            hints.append(" ")
            hints.append(label, style="dim")

        footer = Text()
        footer.append_text(summary)
        footer.append("\n")
        footer.append_text(hints)
        self.query_one("#footer", Static).update(footer)

    def action_preset(self) -> None:
        language = self.app.language
        self.app.push_screen(
            ChoiceScreen(
                title=t(language, "preset_title"),
                subtitle=t(language, "preset_subtitle"),
                choices=self._preset_choices(),
                hint=f"{t(language, 'esc_cancel')}  ·  {t(language, 'enter_select')}",
            ),
            self._preset_chosen,
        )

    def _preset_choices(self) -> tuple[Choice, ...]:
        language = self.app.language
        choices: list[Choice] = []
        for preset in PRESETS:
            count = len(preset_option_ids(preset.id))
            choices.append(
                Choice(
                    id=preset.id,
                    label=(
                        f"{t(language, preset.name_key)}"
                        f" · {t(language, 'preset_count_fmt', count)}"
                    ),
                    description=t(language, preset.description_key),
                )
            )
        safe_count = len(safe_option_ids())
        choices.append(
            Choice(
                id="safe-all",
                label=(
                    f"{t(language, 'preset_safe_all')}"
                    f" · {t(language, 'preset_count_fmt', safe_count)}"
                ),
                description=t(language, "preset_safe_all_desc", safe_count),
            )
        )
        choices.append(
            Choice(
                id="all",
                label=t(language, "preset_all"),
                description=t(language, "preset_all_desc"),
                danger=True,
            )
        )
        choices.append(
            Choice(
                id="none",
                label=t(language, "preset_none"),
                description=t(language, "preset_none_desc"),
            )
        )
        return tuple(choices)

    def _preset_chosen(self, preset_id: str | None) -> None:
        if preset_id is None:
            return
        if preset_id == "none":
            self.selection.clear()
        elif preset_id == "all":
            self.selection.select_all()
        elif preset_id == "safe-all":
            self.selection.select_safe()
        else:
            self.selection.select_preset(preset_id)

        self._refresh_visible_options()
        self._refresh_category_prompts()
        self._refresh_header()
        self._update_footer()
        language = self.app.language
        if preset_id == "none":
            self.notify(t(language, "preset_cleared"))
        else:
            self.notify(
                t(language, "preset_applied_fmt", len(self.selection))
            )

    def action_language(self) -> None:
        language = self.app.language
        choices = []
        for code in ("id", "en"):
            label = t(language, f"language_{code}")
            if code == language:
                label += f" · {t(language, 'theme_active')}"
            choices.append(
                Choice(
                    id=code,
                    label=label,
                    description=t(language, f"language_{code}_desc"),
                )
            )
        self.app.push_screen(
            ChoiceScreen(
                title=t(language, "language_picker_title"),
                subtitle=t(language, "settings_language_desc"),
                choices=tuple(choices),
                hint=t(language, "language_picker_hint"),
            ),
            self._language_chosen,
        )

    def _language_chosen(self, language: str | None) -> None:
        if language is None or language == self.app.language:
            return
        self.app.set_language(language)
        self.refresh_language()

    def action_theme(self) -> None:
        self.app.push_screen(
            ThemePickerScreen(self.app.language, self.app.theme_name),
            self._theme_chosen,
        )

    def _theme_chosen(self, theme_name: str | None) -> None:
        language = self.app.language
        if theme_name is None:
            self.app.revert_theme()
            return
        self.app.commit_theme(theme_name)
        self.notify(
            t(
                language,
                "theme_saved_fmt",
                t(language, f"theme_{theme_name}"),
            )
        )

    def action_custom_add(self) -> None:
        self.app.push_screen(
            CustomFolderInputScreen(
                self.app.language, tuple(self.custom_folders)
            ),
            self._custom_added,
        )

    def _custom_added(self, path: str | None) -> None:
        if path is None:
            return
        normalized = os.path.normcase(path)
        if any(
            os.path.normcase(folder) == normalized
            for folder in self.custom_folders
        ):
            self.notify(
                t(self.app.language, "custom_duplicate"),
                severity="warning",
            )
            return
        self.custom_folders.append(path)
        self._show_custom_category()
        self.notify(
            t(self.app.language, "custom_added_fmt", path)
        )

    def action_custom_remove(self) -> None:
        if self.category_id != _CUSTOM_CATEGORY:
            self._show_custom_category()
            return
        widget = self.query_one("#options", CleanOptionList)
        index = widget.highlighted
        if index is None or not self.custom_folders:
            self.notify(
                t(self.app.language, "custom_empty"),
                severity="warning",
            )
            return
        path = self.custom_folders[index]
        language = self.app.language
        self.app.push_screen(
            ConfirmScreen(
                language,
                t(language, "custom_delete_title"),
                t(language, "custom_delete_message_fmt", path),
                t(language, "custom_remove_short"),
                detail=path,
                danger=False,
            ),
            lambda confirmed: self._custom_removed(path, confirmed),
        )

    def _custom_removed(self, path: str, confirmed: bool | None) -> None:
        if not confirmed:
            return
        target = os.path.normcase(path)
        self.custom_folders = [
            folder
            for folder in self.custom_folders
            if os.path.normcase(folder) != target
        ]
        self._show_custom_category()
        self.notify(
            t(self.app.language, "custom_removed_fmt", path)
        )

    def _show_custom_category(self) -> None:
        categories = self.query_one("#categories", OptionList)
        categories.highlighted = _SIDEBAR_IDS.index(_CUSTOM_CATEGORY)
        self._refresh_category_prompts()
        self._load_category(
            _CUSTOM_CATEGORY,
            focus_options=True,
            highlight_index=0,
        )

    def refresh_language(self) -> None:
        language = self.app.language
        self.query_one("#sidebar-title", Static).update(
            Text(t(language, "sidebar_categories"))
        )
        self.query_one("#sidebar-note", Static).update(
            Text(t(language, "app_tagline"))
        )
        self._refresh_category_prompts()
        self._refresh_visible_options()
        self._refresh_header()
        self._show_current_detail()
        self._update_footer()

    def action_help(self) -> None:
        self.app.push_screen(HelpScreen(self.app.language))

    def action_programs(self) -> None:
        self.app.push_screen(ProgramsScreen(self.app.environment))

    def action_orphans(self) -> None:
        self.app.push_screen(OrphansScreen(self.app.environment))

    def action_profiles(self) -> None:
        language = self.app.language
        self.app.push_screen(
            ProfilesScreen(
                language=language,
                profiles=self.app.profiles,
                current=self._current_profile(),
                on_save=self._save_profile,
                on_delete=self.app.delete_profile,
            ),
            self._profile_chosen,
        )

    def _current_profile(self) -> SelectionProfile | None:
        if not self.selection and not self.custom_folders:
            return None
        return SelectionProfile(
            name="",
            option_ids=self.selection.selected_ids,
            custom_folders=tuple(self.custom_folders),
        )

    def _save_profile(self, name: str) -> SelectionProfile | None:
        current = self._current_profile()
        if current is None:
            self.notify(
                t(self.app.language, "profile_no_selection"),
                severity="warning",
            )
            return None
        profile = SelectionProfile(
            name=name,
            option_ids=current.option_ids,
            custom_folders=current.custom_folders,
        )
        if not self.app.save_profile(profile):
            return None
        return profile

    def _profile_chosen(self, profile: SelectionProfile | None) -> None:
        if profile is None:
            return
        self.selection.replace(profile.option_ids)
        self.custom_folders = list(profile.custom_folders)
        self._refresh_category_prompts()
        self._refresh_visible_options()
        self._refresh_header()
        self._show_current_detail()
        self._update_footer()
        self.notify(
            t(self.app.language, "profile_applied_fmt", profile.name)
        )

    def action_dry_run(self) -> None:
        self._open_run(RunMode.DRY)

    def action_real_run(self) -> None:
        self._open_run(RunMode.REAL)

    def _open_run(self, mode: RunMode) -> None:
        language = self.app.language
        if not self.selection and not self.custom_folders:
            self.notify(
                t(language, "run_no_selection"), severity="warning"
            )
            return
        self.app.push_screen(
            RunScreen(
                plan=self.selection.plan(self.custom_folders),
                mode=mode,
                environment=self.app.environment,
                restore_points=self.app.restore_points,
                report_dir=self.app.report_dir,
            )
        )

    def action_quit(self) -> None:
        self.app.exit()
