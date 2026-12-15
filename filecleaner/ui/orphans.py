"""Review and remove orphaned Win32 services and scheduled tasks.

The scan is read-only. Removal requires an explicit acknowledgement, exports
every service key or task XML first, aborts before deleting anything when a
backup fails, and verifies each object afterwards.
"""

from __future__ import annotations

from pathlib import Path
from typing import TYPE_CHECKING

from rich.text import Text
from textual import work
from textual.app import ComposeResult
from textual.binding import Binding
from textual.containers import Horizontal, VerticalScroll
from textual.screen import Screen
from textual.widgets import Button, Header, OptionList, Static
from textual.widgets.option_list import Option

from ..engine import Environment
from ..i18n import t
from ..orphans import (
    OrphanCandidate,
    OrphanOutcome,
    OrphanScan,
    delete_orphans,
    scan_orphans,
)
from .dialogs import ConfirmScreen
from .help import HelpScreen

if TYPE_CHECKING:
    from ..system import SystemApi

_MAX_WARNINGS = 3
_MAX_ERRORS = 2
_WARNING_LINE_LIMIT = 200
_ROW_LINE_LIMIT = 120


class OrphansScreen(Screen[None]):
    """List orphaned services/tasks and delete the selected ones safely."""

    BINDINGS = [
        Binding("space", "toggle", "Toggle", show=False),
        Binding("d", "delete", "Delete", show=False),
        Binding("r", "rescan", "Rescan", show=False),
        Binding("escape", "back", "Back", show=False),
        Binding("?", "help", "Help", show=False),
    ]

    def __init__(self, environment: Environment) -> None:
        super().__init__()
        self.environment = environment
        self.phase = "scanning"
        self.scan: OrphanScan | None = None
        self.selected: set[str] = set()
        self.outcome: OrphanOutcome | None = None

    @property
    def blocks_exit(self) -> bool:
        return self.phase == "deleting"

    def compose(self) -> ComposeResult:
        yield Header(show_clock=True)
        yield Static("", id="orphans-title")
        yield Static("", id="orphans-subtitle")
        yield Static("", id="orphans-notice")
        yield OptionList(id="orphans", compact=True, markup=False)
        with VerticalScroll(id="orphans-log"):
            yield Static("", id="orphans-detail")
            yield Static("", id="orphans-status")
        with Horizontal(id="orphans-actions"):
            yield Button("", id="orphans-back")
            yield Button("", id="orphans-delete", variant="error")
        yield Static("", id="orphans-footer")

    def on_mount(self) -> None:
        language = self.app.language
        self.query_one("#orphans-title", Static).update(
            Text(t(language, "orphans_title"), style="bold")
        )
        self.query_one("#orphans-subtitle", Static).update(
            Text(t(language, "orphans_subtitle"), style="dim")
        )
        self.query_one("#orphans-notice", Static).update(Text(""))
        self._sync_actions()
        self._set_status(t(language, "orphans_scanning"))
        self._scan_worker(self.environment.system_api())

    # -- scanning --------------------------------------------------------

    @work(
        thread=True,
        exclusive=True,
        group="fc-orphans",
        exit_on_error=False,
    )
    def _scan_worker(self, api: SystemApi) -> None:
        """Scan with the API snapshot captured on the main thread."""
        try:
            scan = scan_orphans(api)
        except Exception as exc:  # noqa: BLE001 - surface a broken scan honestly
            self._thread_call(self._scan_failed, str(exc))
            return
        self._thread_call(self._scan_finished, scan)

    def _scan_finished(self, scan: OrphanScan) -> None:
        if not self.is_mounted:
            return
        self.phase = "list"
        self.scan = scan
        self.selected.clear()
        self.outcome = None
        self.query_one("#orphans-title", Static).update(
            Text(t(self.app.language, "orphans_title"), style="bold")
        )
        self._sync_actions()
        self._render_options()
        self._render_summary(scan)
        widget = self.query_one("#orphans", OptionList)
        if widget.option_count:
            widget.focus()
        else:
            self.query_one("#orphans-back", Button).focus()

    def _scan_failed(self, message: str) -> None:
        if not self.is_mounted:
            return
        self.phase = "scan_failed"
        self.query_one("#orphans-title", Static).update(
            Text(t(self.app.language, "orphans_title"), style="bold")
        )
        self._sync_actions()
        self._set_status(
            t(self.app.language, "orphans_scan_failed_fmt", message)
        )
        self.query_one("#orphans-back", Button).focus()

    def _render_summary(self, scan: OrphanScan) -> None:
        language = self.app.language
        text = t(
            language,
            "orphans_summary_fmt",
            len(scan.candidates),
            scan.hidden_system_tasks,
            scan.hidden_drivers,
        )
        if scan.warnings:
            text += "  ·  " + t(
                language, "orphans_warnings_fmt", len(scan.warnings)
            )
        if scan.skipped:
            text += "  ·  " + t(
                language, "orphans_skipped_fmt", len(scan.skipped)
            )
        text += "  ·  " + t(
            language,
            "orphans_admin_ok"
            if scan.elevated
            else "orphans_admin_warning_short",
        )
        self.query_one("#orphans-subtitle", Static).update(
            Text(text, style="dim")
        )

        lines: list[str] = []
        if not scan.elevated:
            lines.append(t(language, "orphans_admin_warning"))
        for warning in scan.warnings[:_MAX_WARNINGS]:
            lines.append(t(language, "orphans_warning_fmt", _clip(warning)))
        remaining = len(scan.warnings) - _MAX_WARNINGS
        if remaining > 0:
            lines.append(t(language, "orphans_warnings_more_fmt", remaining))
        notice = self.query_one("#orphans-notice", Static)
        notice.update(Text("\n".join(lines), style="yellow"))
        notice.display = bool(lines)

        self._set_status(
            t(language, "orphans_summary_fmt", len(scan.candidates),
              scan.hidden_system_tasks, scan.hidden_drivers)
        )

    # -- list ------------------------------------------------------------

    def _render_options(self) -> None:
        scan = self.scan
        if scan is None:
            return
        language = self.app.language
        widget = self.query_one("#orphans", OptionList)
        current = self._highlighted_id()
        widget.clear_options()
        if not scan.candidates:
            self.query_one("#orphans-detail", Static).update(
                Text(t(language, "orphans_empty"), style="dim")
            )
            return
        widget.add_options(
            Option(self._render_row(candidate), id=candidate.id)
            for candidate in scan.candidates
        )
        index = next(
            (
                position
                for position, candidate in enumerate(scan.candidates)
                if candidate.id == current
            ),
            0,
        )
        widget.highlighted = index
        self._show_detail(scan.candidates[index].id)

    def _render_row(self, candidate: OrphanCandidate) -> Text:
        language = self.app.language
        row = Text()
        row.append(
            t(
                language,
                "leftovers_row_selected"
                if candidate.id in self.selected
                else "leftovers_row_unselected",
            ),
            style="bold green" if candidate.id in self.selected else "dim",
        )
        row.append(" ")
        row.append(
            t(
                language,
                "orphans_kind_service"
                if candidate.kind == "service"
                else "orphans_kind_task",
            ),
            style="bold",
        )
        row.append(" ")
        row.append(candidate.name, style="bold")
        if candidate.display_name and candidate.display_name != candidate.name:
            row.append("  ·  ", style="dim")
            row.append(candidate.display_name, style="dim")
        row.append("  ·  ", style="dim")
        row.append(_clip(candidate.target, _ROW_LINE_LIMIT), style="dim")
        return row

    def _show_detail(self, candidate_id: str) -> None:
        scan = self.scan
        if scan is None:
            return
        language = self.app.language
        candidate = next(
            (item for item in scan.candidates if item.id == candidate_id),
            None,
        )
        if candidate is None:
            self.query_one("#orphans-detail", Static).update(Text(""))
            return
        body = Text()
        body.append(candidate.name, style="bold")
        body.append("\n")
        body.append(
            t(
                language,
                "orphans_detail_kind_fmt",
                t(
                    language,
                    "orphans_kind_service"
                    if candidate.kind == "service"
                    else "orphans_kind_task",
                ),
            )
            + "\n"
        )
        body.append(
            t(language, "orphans_detail_target_fmt", candidate.target) + "\n"
        )
        reason_key = {
            "missing_service_dll": "orphans_reason_dll",
            "missing_command": "orphans_reason_command",
        }.get(candidate.reason, "orphans_reason_image")
        body.append(t(language, "orphans_detail_reason_fmt", t(language, reason_key)))
        body.append("\n")
        body.append(t(language, "orphans_detail_backup"), style="dim")
        body.append("\n")
        if not scan.elevated:
            body.append(t(language, "orphans_admin_warning"), style="yellow")
            body.append("\n")
        body.append(t(language, "orphans_detail_hint"), style="dim")
        self.query_one("#orphans-detail", Static).update(body)

    def _highlighted_id(self) -> str | None:
        widget = self.query_one("#orphans", OptionList)
        index = widget.highlighted
        if index is None:
            return None
        try:
            return widget.get_option_at_index(index).id
        except IndexError:
            return None

    # -- selection -------------------------------------------------------

    def action_toggle(self) -> None:
        if self.phase != "list":
            return
        candidate_id = self._highlighted_id()
        if candidate_id is None:
            return
        if candidate_id in self.selected:
            self.selected.remove(candidate_id)
        else:
            self.selected.add(candidate_id)
        self._render_options()
        self._render_scan_summary()
        self._sync_actions()

    def _render_scan_summary(self) -> None:
        if self.scan is not None:
            self._render_summary(self.scan)

    def action_rescan(self) -> None:
        if self.phase not in ("list", "done", "scan_failed"):
            return
        self.phase = "scanning"
        self.scan = None
        self.outcome = None
        self.selected.clear()
        self.query_one("#orphans", OptionList).clear_options()
        self.query_one("#orphans-notice", Static).update(Text(""))
        self._sync_actions()
        self._set_status(t(self.app.language, "orphans_scanning"))
        self._scan_worker(self.environment.system_api())

    # -- deletion --------------------------------------------------------

    def action_delete(self) -> None:
        if self.phase != "list":
            return
        selected = [
            candidate
            for candidate in (self.scan.candidates if self.scan else ())
            if candidate.id in self.selected
        ]
        if not selected:
            self.notify(
                t(self.app.language, "orphans_nothing_selected"),
                severity="warning",
            )
            return
        language = self.app.language
        detail_parts = [
            t(language, "orphans_confirm_backup"),
        ]
        if self.scan is not None and not self.scan.elevated:
            detail_parts.append(t(language, "orphans_admin_warning"))
        self.app.push_screen(
            ConfirmScreen(
                language,
                t(language, "orphans_confirm_title"),
                t(language, "orphans_confirm_msg_fmt", len(selected)),
                t(language, "orphans_delete_button"),
                detail="\n".join(detail_parts),
                ack_label=t(language, "orphans_confirm_ack"),
                danger=True,
            ),
            self._after_confirm,
        )

    def _after_confirm(self, confirmed: bool | None) -> None:
        if not confirmed or self.phase != "list":
            return
        self._begin_delete()

    def _begin_delete(self) -> None:
        self.phase = "deleting"
        self._sync_actions()
        self.query_one("#orphans-title", Static).update(
            Text(t(self.app.language, "orphans_delete_title"), style="bold")
        )
        self._set_status(t(self.app.language, "orphans_delete_status"))
        self._delete_worker(
            self.scan,
            frozenset(self.selected),
            self.environment.system_api(),
            self.app.report_dir / "registry-backups",
        )

    @work(
        thread=True,
        exclusive=True,
        group="fc-orphans",
        exit_on_error=False,
    )
    def _delete_worker(
        self,
        scan: OrphanScan | None,
        selected: frozenset[str],
        api: SystemApi,
        backup_dir: Path,
    ) -> None:
        """Delete using only immutable snapshots captured on the main thread."""
        try:
            if scan is None:
                outcome = OrphanOutcome(aborted="orphan scan is unavailable")
            else:
                outcome = delete_orphans(
                    scan,
                    selected,
                    api,
                    backup_dir=backup_dir,
                )
        except Exception as exc:  # noqa: BLE001 - report a broken cleanup
            outcome = OrphanOutcome(aborted=str(exc) or exc.__class__.__name__)
        self._thread_call(self._delete_finished, outcome)

    def _delete_finished(self, outcome: OrphanOutcome) -> None:
        if not self.is_mounted:
            return
        self.outcome = outcome
        self.phase = "done"
        ok = any(item.outcome == "ok" for item in outcome.results)
        failed = any(item.outcome == "failed" for item in outcome.results)
        if outcome.aborted:
            title_key = "orphans_aborted_title"
            title_style = "bold yellow"
        elif failed:
            title_key = "orphans_failed_title"
            title_style = "bold red"
        elif not ok:
            title_key = "orphans_nothing_done_title"
            title_style = "bold"
        else:
            title_key = "orphans_done_title"
            title_style = "bold green"
        self._sync_actions()
        self.query_one("#orphans-title", Static).update(
            Text(t(self.app.language, title_key), style=title_style)
        )
        self._set_status(self._result_text(outcome))
        self.query_one("#orphans-back", Button).focus()

    def _result_text(self, outcome: OrphanOutcome) -> Text:
        language = self.app.language
        body = Text()
        if outcome.aborted:
            body.append(
                t(language, "orphans_aborted_note") + "\n", style="bold red"
            )
            body.append(outcome.aborted + "\n", style="red")
        for backup in outcome.backups:
            body.append(
                t(language, "orphans_backup_ok_fmt", str(backup.path)) + "\n",
                style="dim",
            )
        for result in outcome.results:
            if result.outcome == "ok":
                body.append(
                    t(
                        language,
                        "orphans_result_ok_fmt",
                        result.name,
                        result.target,
                    )
                    + "\n",
                    style="green",
                )
                continue
            if result.outcome == "skipped":
                body.append(
                    t(language, "orphans_result_skipped_fmt", result.name)
                    + "\n",
                    style="dim",
                )
                if result.message_key is not None:
                    body.append(
                        "  "
                        + t(
                            language,
                            result.message_key,
                            *result.message_args,
                        )
                        + "\n",
                        style="yellow",
                    )
                continue
            body.append(
                t(language, "orphans_result_failed_fmt", result.name) + "\n",
                style="bold red",
            )
            if result.message_key is not None:
                body.append(
                    "  "
                    + t(
                        language,
                        result.message_key,
                        *result.message_args,
                    )
                    + "\n",
                    style="red",
                )
            for error in result.errors[:_MAX_ERRORS]:
                body.append("  " + error + "\n", style="red")
        return body

    # -- shared UI -------------------------------------------------------

    def _set_status(self, text: str | Text) -> None:
        self.query_one("#orphans-status", Static).update(
            text if isinstance(text, Text) else Text(text)
        )

    def _sync_actions(self) -> None:
        language = self.app.language
        back = self.query_one("#orphans-back", Button)
        delete = self.query_one("#orphans-delete", Button)
        widget = self.query_one("#orphans", OptionList)
        detail = self.query_one("#orphans-detail", Static)
        footer = self.query_one("#orphans-footer", Static)

        back.label = t(language, "back")
        delete.label = t(language, "orphans_delete_button")

        if self.phase == "list":
            widget.display = True
            detail.display = True
            back.display = True
            delete.display = True
            delete.disabled = not self.selected
            footer.update(Text(t(language, "orphans_hint"), style="dim"))
            return
        if self.phase in ("scanning", "deleting"):
            widget.display = False
            detail.display = False
            back.display = self.phase == "scanning"
            delete.display = False
            self.set_focus(None)
            footer.update(Text(t(language, "orphans_wait_hint"), style="dim"))
            return
        widget.display = False
        detail.display = False
        back.display = True
        delete.display = False
        footer.update(Text(t(language, "orphans_done_hint"), style="dim"))

    def on_option_list_option_highlighted(
        self, event: OptionList.OptionHighlighted
    ) -> None:
        if event.option_list.id != "orphans" or event.option.id is None:
            return
        self._show_detail(event.option.id)

    def on_option_list_option_selected(
        self, event: OptionList.OptionSelected
    ) -> None:
        if event.option_list.id != "orphans" or event.option.id is None:
            return
        self.action_toggle()

    def on_screen_resume(self) -> None:
        for button in self.query(Button):
            button.remove_class("-active")

    def _thread_call(self, callback, *args) -> None:
        try:
            self.app.call_from_thread(callback, *args)
        except RuntimeError:
            pass

    def on_button_pressed(self, event: Button.Pressed) -> None:
        if event.button.id == "orphans-back":
            self.action_back()
        elif event.button.id == "orphans-delete" and self.phase == "list":
            self.action_delete()

    def action_back(self) -> None:
        if self.phase == "deleting":
            self.notify(
                t(self.app.language, "orphans_wait_hint"),
                severity="warning",
            )
            return
        self.dismiss(None)

    def action_help(self) -> None:
        self.app.push_screen(HelpScreen(self.app.language))


def _clip(text: str, limit: int = _WARNING_LINE_LIMIT) -> str:
    collapsed = " ".join((text or "").split())
    if len(collapsed) <= limit:
        return collapsed
    return collapsed[:limit] + "..."
