"""Installed-program browser with a validated uninstall entry point.

The screen lists what the registry and Appx report. Selecting a registry entry
opens a dry-run preview; the uninstaller only runs after explicit confirmation
on :class:`~filecleaner.ui.uninstall.UninstallScreen`. Appx removal is deferred
to a later milestone. This module itself never deletes files or elevates.
"""

from __future__ import annotations

from typing import TYPE_CHECKING

from rich.text import Text
from textual import work
from textual.app import ComposeResult
from textual.binding import Binding
from textual.screen import Screen
from textual.widgets import Header, Input, OptionList, Static
from textual.widgets.option_list import Option

from ..engine import Environment
from ..i18n import t
from ..report import format_bytes
from ..uninstall import (
    CommandParseError,
    InstalledProgram,
    ProgramScan,
    UninstallError,
    enum_programs,
    parse_command,
    plan_uninstall,
)
from .help import HelpScreen
from .uninstall import UninstallScreen

if TYPE_CHECKING:
    from ..system import SystemApi

_MAX_WARNINGS = 3
_WARNING_LINE_LIMIT = 240


class ProgramsScreen(Screen[None]):
    """List installed programs and open validated uninstall previews."""

    BINDINGS = [
        Binding("f", "focus_filter", "Filter", show=False),
        Binding("r", "refresh", "Refresh", show=False),
        Binding("escape", "back", "Back", show=False),
        Binding("?", "help", "Help", show=False),
    ]

    def __init__(self, environment: Environment) -> None:
        super().__init__()
        self.environment = environment
        self.scan: ProgramScan | None = None
        self.loading = False
        self.filter_query = ""
        self._by_id: dict[str, InstalledProgram] = {}

    def compose(self) -> ComposeResult:
        yield Header(show_clock=True)
        yield Static("", id="programs-title")
        yield Static("", id="programs-subtitle")
        yield Static("", id="programs-notice")
        yield Input(
            compact=True,
            placeholder="",
            id="programs-filter",
        )
        yield OptionList(id="programs", compact=True, markup=False)
        yield Static("", id="program-detail")
        yield Static("", id="programs-footer")

    def on_mount(self) -> None:
        language = self.app.language
        self.query_one("#programs-title", Static).update(
            Text(t(language, "programs_title"), style="bold")
        )
        self.query_one("#programs-footer", Static).update(
            Text(t(language, "programs_hint"), style="dim")
        )
        self.query_one("#programs-filter", Input).placeholder = t(
            language, "programs_filter_placeholder"
        )
        self.query_one("#programs", OptionList).focus()
        self.action_refresh()

    def action_refresh(self) -> None:
        if self.loading:
            return
        self.loading = True
        self.scan = None
        self._by_id = {}
        self.query_one("#programs", OptionList).clear_options()
        self.query_one("#program-detail", Static).update(
            Text(t(self.app.language, "programs_loading"))
        )
        self.query_one("#programs-subtitle", Static).update(
            Text(t(self.app.language, "programs_refreshing"), style="dim")
        )
        self.query_one("#programs-notice", Static).update(Text(""))
        self._scan_worker(self.environment.system_api())

    @work(
        thread=True,
        exclusive=True,
        group="fc-programs",
        exit_on_error=False,
    )
    def _scan_worker(self, api: SystemApi) -> None:
        """Enumerate with the API snapshot captured on the main thread."""
        try:
            scan = enum_programs(api)
        except Exception as exc:  # noqa: BLE001 - report a broken scan honestly
            self._thread_call(self._scan_failed, str(exc))
            return
        self._thread_call(self._scan_finished, scan)

    def _thread_call(self, callback, *args) -> None:
        try:
            self.app.call_from_thread(callback, *args)
        except RuntimeError:
            pass

    def _scan_failed(self, message: str) -> None:
        if not self.is_mounted:
            return
        self.loading = False
        self.query_one("#programs-subtitle", Static).update(
            Text(t(self.app.language, "programs_scan_failed_fmt", message), style="red")
        )
        self.query_one("#programs-notice", Static).update(Text(""))
        self.query_one("#program-detail", Static).update(
            Text(t(self.app.language, "programs_empty"), style="dim")
        )

    def _scan_finished(self, scan: ProgramScan) -> None:
        if not self.is_mounted:
            return
        self.loading = False
        self.scan = scan
        self._by_id = {program.id: program for program in scan.programs}
        self._render_options()
        self._render_summary()
        if (
            self.query_one("#programs", OptionList).option_count
            and not self.query_one("#programs-filter", Input).has_focus
        ):
            self.query_one("#programs", OptionList).focus()

    def on_input_changed(self, event: Input.Changed) -> None:
        if event.input.id != "programs-filter":
            return
        self.filter_query = event.value.strip()
        self._render_options()
        self._render_summary()

    def action_focus_filter(self) -> None:
        self.query_one("#programs-filter", Input).focus()

    def _filtered_programs(self) -> tuple[InstalledProgram, ...]:
        if self.scan is None:
            return ()
        query = self.filter_query.casefold()
        if not query:
            return self.scan.programs
        return tuple(
            program
            for program in self.scan.programs
            if query in program.name.casefold()
            or query in program.publisher.casefold()
            or query in program.version.casefold()
        )

    def _render_options(self) -> None:
        language = self.app.language
        programs = self._filtered_programs()
        widget = self.query_one("#programs", OptionList)
        widget.clear_options()
        widget.add_options(
            Option(self._render_row(program), id=program.id) for program in programs
        )
        if programs:
            widget.highlighted = 0
            self._show_detail(programs[0].id)
            return
        empty_key = "programs_filter_empty" if self.filter_query else "programs_empty"
        self.query_one("#program-detail", Static).update(
            Text(t(language, empty_key), style="dim")
        )

    def _render_summary(self) -> None:
        language = self.app.language
        scan = self.scan
        if scan is None:
            return
        if self.filter_query:
            subtitle = t(
                language,
                "programs_filtered_count_fmt",
                len(self._filtered_programs()),
                len(scan.programs),
            )
        else:
            subtitle = t(language, "programs_count_fmt", len(scan.programs))
        if scan.hidden_frameworks:
            subtitle += "  ·  " + t(
                language,
                "programs_hidden_fmt",
                scan.hidden_frameworks,
            )
        subtitle += "  ·  "
        subtitle += t(
            language,
            "programs_admin_ok"
            if scan.elevated
            else "programs_admin_warning_short",
        )
        self.query_one("#programs-subtitle", Static).update(
            Text(subtitle, style="dim")
        )

        lines: list[str] = []
        if not scan.elevated:
            lines.append(t(language, "programs_admin_warning"))
        for warning in scan.warnings[:_MAX_WARNINGS]:
            lines.append(t(language, "programs_warning_fmt", _clip(warning)))
        remaining = len(scan.warnings) - _MAX_WARNINGS
        if remaining > 0:
            lines.append(t(language, "programs_warnings_more_fmt", remaining))
        notice = self.query_one("#programs-notice", Static)
        notice.update(Text("\n".join(lines), style="yellow"))
        notice.display = bool(lines)

    def _render_row(self, program: InstalledProgram) -> Text:
        language = self.app.language
        row = Text()
        row.append(program.name, style="bold")
        if program.publisher:
            row.append("  ·  ", style="dim")
            row.append(program.publisher, style="dim")
        if program.version:
            row.append("  ·  ", style="dim")
            row.append(program.version, style="dim")
        if program.estimated_size_kb:
            row.append("  ·  ", style="dim")
            row.append(format_bytes(program.estimated_size_kb * 1024))
        row.append("  [", style="dim")
        row.append(
            t(
                language,
                "programs_source_appx"
                if program.source == "appx"
                else "programs_source_registry",
            ),
            style="dim",
        )
        if program.source == "registry" and program.arch:
            row.append(f" {program.arch}", style="dim")
        row.append("]", style="dim")
        if program.system_component:
            row.append("  ")
            row.append(
                t(language, "programs_tag_system"), style="bold yellow"
            )
        return row

    def _show_detail(self, program_id: str) -> None:
        language = self.app.language
        program = self._by_id.get(program_id)
        if program is None:
            self.query_one("#program-detail", Static).update(Text(""))
            return

        body = Text()
        body.append(program.name, style="bold")
        body.append("\n")
        source_key = (
            "programs_source_appx"
            if program.source == "appx"
            else "programs_source_registry"
        )
        source = t(language, source_key)
        if program.source == "registry" and program.arch:
            source += " · " + t(
                language, "programs_detail_arch_fmt", program.arch
            )
        body.append(t(language, "programs_detail_source_fmt", source) + "\n")
        body.append(
            f"{t(language, 'programs_detail_publisher')}: "
            f"{program.publisher or t(language, 'programs_detail_missing')}\n"
        )
        body.append(
            f"{t(language, 'programs_detail_version')}: "
            f"{program.version or t(language, 'programs_detail_missing')}\n"
        )
        size = (
            format_bytes(program.estimated_size_kb * 1024)
            if program.estimated_size_kb
            else t(language, "programs_detail_missing")
        )
        body.append(f"{t(language, 'programs_detail_size')}: {size}\n")
        body.append(
            f"{t(language, 'programs_detail_location')}: "
            f"{program.install_location or t(language, 'programs_detail_missing')}\n"
        )
        body.append(
            f"{t(language, 'programs_detail_uninstall')}: "
            f"{program.uninstall_string or t(language, 'programs_detail_missing')}\n"
        )
        body.append(
            f"{t(language, 'programs_detail_quiet')}: "
            f"{program.quiet_uninstall_string or t(language, 'programs_detail_missing')}\n"
        )
        command = program.uninstall_string or program.quiet_uninstall_string
        if command:
            try:
                parse_command(command)
            except CommandParseError as exc:
                body.append(
                    t(language, "programs_invalid_command_fmt", str(exc)) + "\n",
                    style="bold red",
                )
        if program.system_component:
            body.append(
                f"{t(language, 'programs_detail_system')}\n", style="yellow"
            )
        body.append(t(language, "programs_action_note"), style="dim")
        self.query_one("#program-detail", Static).update(body)

    def on_option_list_option_highlighted(
        self, event: OptionList.OptionHighlighted
    ) -> None:
        if event.option_list.id != "programs" or event.option.id is None:
            return
        self._show_detail(event.option.id)

    def on_option_list_option_selected(
        self, event: OptionList.OptionSelected
    ) -> None:
        if event.option_list.id != "programs" or event.option.id is None:
            return
        program = self._by_id.get(event.option.id)
        if program is None:
            return
        language = self.app.language
        if program.source == "appx":
            self.notify(
                t(language, "programs_appx_deferred"), severity="warning"
            )
            return
        try:
            plan = plan_uninstall(program)
        except (UninstallError, CommandParseError) as exc:
            self.notify(
                t(language, "uninstall_unavailable_fmt", str(exc)),
                severity="error",
                timeout=10,
            )
            return
        self.app.push_screen(
            UninstallScreen(
                self.environment,
                plan,
                elevated=bool(self.scan and self.scan.elevated),
                system_component=program.system_component,
                restore_points=self.app.restore_points,
            ),
            self._after_uninstall,
        )

    def _after_uninstall(self, executed: bool | None) -> None:
        if executed:
            self.action_refresh()

    def action_back(self) -> None:
        self.app.pop_screen()

    def action_help(self) -> None:
        self.app.push_screen(HelpScreen(self.app.language))


def _clip(text: str) -> str:
    text = " ".join(text.split())
    if len(text) <= _WARNING_LINE_LIMIT:
        return text
    return text[:_WARNING_LINE_LIMIT] + "..."
