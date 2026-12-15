"""Leftover review and cleanup screen.

Scanning is read-only. Deletion requires an explicit acknowledgement, creates a
restore point first, aborts if any registry backup fails, and reports every
item as OK, skipped, or failed. Shredding is opt-in per path item.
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
from ..leftovers import (
    CleanupOutcome,
    LeftoverCandidate,
    LeftoverScan,
    ScheduleOutcome,
    delete_leftovers,
    scan_leftovers,
    schedule_leftovers,
)
from ..report import format_bytes
from ..restore import RestorePointProvider, RestorePointResult
from ..uninstall import UninstallPlan
from ..uninstaller import DEFAULT_UNINSTALL_TIMEOUT, attempt_restore
from .dialogs import ConfirmScreen, RestoreFailedScreen
from .help import HelpScreen

if TYPE_CHECKING:
    from ..system import SystemApi

_MAX_ERRORS = 2


class LeftoversScreen(Screen[None]):
    """Review, select, shred, and delete leftovers from one uninstall."""

    BINDINGS = [
        Binding("space", "toggle", "Toggle", show=False),
        Binding("x", "shred", "Shred", show=False),
        Binding("b", "schedule_reboot", "Schedule reboot", show=False),
        Binding("d", "delete", "Delete", show=False),
        Binding("r", "rescan", "Rescan", show=False),
        Binding("escape", "back", "Back", show=False),
        Binding("?", "help", "Help", show=False),
    ]

    def __init__(
        self,
        environment: Environment,
        plan: UninstallPlan,
        *,
        elevated: bool,
        restore_points: RestorePointProvider,
        backup_dir: Path,
        timeout: float = DEFAULT_UNINSTALL_TIMEOUT,
    ) -> None:
        super().__init__()
        self.environment = environment
        self.plan = plan
        self.elevated = elevated
        self.restore_points = restore_points
        self.backup_dir = backup_dir
        self.timeout = timeout
        self.phase = "scanning"
        self.scan: LeftoverScan | None = None
        self.selected: set[str] = set()
        self.shred: set[str] = set()
        self.scheduled: set[str] = set()
        self.restore_result: RestorePointResult | None = None
        self.cleanup: CleanupOutcome | None = None
        self.schedule: ScheduleOutcome | None = None

    @property
    def blocks_exit(self) -> bool:
        return self.phase in ("restore", "deleting", "scheduling")

    def compose(self) -> ComposeResult:
        yield Header(show_clock=True)
        yield Static("", id="leftovers-title")
        yield Static("", id="leftovers-subtitle")
        yield OptionList(id="leftovers", compact=True, markup=False)
        with VerticalScroll(id="leftovers-log"):
            yield Static("", id="leftovers-detail")
            yield Static("", id="leftovers-status")
        with Horizontal(id="leftovers-actions"):
            yield Button("", id="leftovers-back")
            yield Button("", id="leftovers-schedule")
            yield Button("", id="leftovers-delete", variant="error")
        yield Static("", id="leftovers-footer")

    def on_mount(self) -> None:
        language = self.app.language
        self.query_one("#leftovers-title", Static).update(
            Text(t(language, "leftovers_title"), style="bold")
        )
        self.query_one("#leftovers-subtitle", Static).update(
            Text(
                t(language, "leftovers_subtitle_fmt", self.plan.name),
                style="dim",
            )
        )
        self._sync_actions()
        self._set_status(t(language, "leftovers_scanning"))
        self._scan_worker(self.plan, self.environment.system_api())

    @work(
        thread=True,
        exclusive=True,
        group="fc-leftovers",
        exit_on_error=False,
    )
    def _scan_worker(self, plan: UninstallPlan, api: SystemApi) -> None:
        """Scan using only main-thread snapshots passed in as arguments."""
        try:
            scan = scan_leftovers(plan, api)
        except Exception as exc:  # noqa: BLE001 - surface a broken scan honestly
            self._thread_call(self._scan_failed, str(exc))
            return
        self._thread_call(self._scan_finished, scan)

    def _scan_finished(self, scan: LeftoverScan) -> None:
        if not self.is_mounted:
            return
        self.phase = "list"
        self.scan = scan
        self.selected.clear()
        self.shred.clear()
        self.query_one("#leftovers-title", Static).update(
            Text(t(self.app.language, "leftovers_title"), style="bold")
        )
        self._sync_actions()
        self._render_options()
        self._set_status(self._scan_status(scan))
        self.query_one("#leftovers", OptionList).focus()

    def _scan_failed(self, message: str) -> None:
        if not self.is_mounted:
            return
        self.phase = "scan_failed"
        self.query_one("#leftovers-title", Static).update(
            Text(t(self.app.language, "leftovers_title"), style="bold")
        )
        self._sync_actions()
        self._set_status(t(self.app.language, "leftovers_scan_failed_fmt", message))
        self.query_one("#leftovers-back", Button).focus()

    def _scan_status(self, scan: LeftoverScan) -> str:
        language = self.app.language
        text = t(
            language,
            "leftovers_summary_fmt",
            len(scan.candidates),
            len(self.selected),
        )
        if scan.warnings:
            text += "  ·  " + t(
                language, "leftovers_warnings_fmt", len(scan.warnings)
            )
        if scan.skipped:
            text += "  ·  " + t(
                language, "leftovers_skipped_fmt", len(scan.skipped)
            )
        return text

    def _render_summary(self) -> None:
        scan = self.scan
        if scan is None:
            return
        self._set_status(self._scan_status(scan))

    def _render_options(self) -> None:
        scan = self.scan
        if scan is None:
            return
        language = self.app.language
        widget = self.query_one("#leftovers", OptionList)
        current = self._highlighted_id()
        widget.clear_options()
        if not scan.candidates:
            self.query_one("#leftovers-detail", Static).update(
                Text(t(language, "leftovers_empty"), style="dim")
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

    def _render_row(self, candidate: LeftoverCandidate) -> Text:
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
        if candidate.is_registry:
            row.append(
                t(language, "leftovers_registry_label_fmt", candidate.target),
                style="bold",
            )
        else:
            row.append(
                t(language, "leftovers_path_label_fmt", candidate.target)
            )
            if candidate.items:
                row.append("  ·  ", style="dim")
                row.append(
                    t(
                        language,
                        "leftovers_detail_fmt",
                        candidate.items,
                        format_bytes(candidate.bytes),
                    ),
                    style="dim",
                )
        if candidate.id in self.shred:
            row.append("  ")
            row.append(
                t(language, "leftovers_row_shred"), style="bold yellow"
            )
        if candidate.id in self.scheduled:
            row.append("  ")
            row.append(
                t(language, "leftovers_row_scheduled"), style="bold yellow"
            )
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
            self.query_one("#leftovers-detail", Static).update(Text(""))
            return
        body = Text()
        body.append(candidate.target, style="bold")
        body.append("\n")
        if candidate.is_registry:
            body.append(t(language, "leftovers_registry_backup_note"))
        else:
            body.append(
                t(
                    language,
                    "leftovers_detail_fmt",
                    candidate.items,
                    format_bytes(candidate.bytes),
                )
            )
        if candidate.id in self.shred:
            body.append("\n")
            body.append(t(language, "leftovers_shred_active"), style="yellow")
        if candidate.id in self.scheduled:
            body.append("\n")
            body.append(t(language, "leftovers_scheduled_active"), style="yellow")
        self.query_one("#leftovers-detail", Static).update(body)

    def _highlighted_id(self) -> str | None:
        widget = self.query_one("#leftovers", OptionList)
        index = widget.highlighted
        if index is None:
            return None
        try:
            return widget.get_option_at_index(index).id
        except IndexError:
            return None

    def _selected_candidates(self) -> tuple[LeftoverCandidate, ...]:
        scan = self.scan
        if scan is None:
            return ()
        return tuple(
            candidate
            for candidate in scan.candidates
            if candidate.id in self.selected
        )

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
        self._render_summary()
        self._sync_actions()

    def action_shred(self) -> None:
        if self.phase != "list":
            return
        candidate_id = self._highlighted_id()
        if candidate_id is None:
            return
        candidate = next(
            (
                item
                for item in (self.scan.candidates if self.scan else ())
                if item.id == candidate_id
            ),
            None,
        )
        if candidate is None:
            return
        if candidate.is_registry:
            self.notify(
                t(self.app.language, "leftovers_shred_path_only"),
                severity="warning",
            )
            return
        if candidate_id in self.shred:
            self.shred.remove(candidate_id)
        else:
            self.shred.add(candidate_id)
        self._render_options()
        self._sync_actions()

    def action_schedule_reboot(self) -> None:
        if self.phase != "list":
            return
        selected = [
            candidate
            for candidate in self._selected_candidates()
            if not candidate.is_registry and candidate.id not in self.scheduled
        ]
        if not selected:
            self.notify(
                t(self.app.language, "leftovers_schedule_nothing"),
                severity="warning",
            )
            return
        language = self.app.language
        detail_parts = [
            t(language, "leftovers_schedule_confirm_note"),
            t(language, "leftovers_schedule_confirm_restore"),
        ]
        if not self.elevated:
            detail_parts.append(t(language, "uninstall_preview_admin_warning"))
        self.app.push_screen(
            ConfirmScreen(
                language,
                t(language, "leftovers_schedule_confirm_title"),
                t(language, "leftovers_schedule_confirm_msg_fmt", len(selected)),
                t(language, "leftovers_schedule_button"),
                detail="\n".join(detail_parts),
                ack_label=t(language, "leftovers_schedule_confirm_ack"),
                danger=True,
            ),
            self._after_schedule_confirm,
        )

    def _after_schedule_confirm(self, confirmed: bool | None) -> None:
        if not confirmed or self.phase != "list":
            return
        self._begin_schedule()

    def _begin_schedule(self) -> None:
        self.phase = "scheduling"
        self._sync_actions()
        self.query_one("#leftovers-title", Static).update(
            Text(
                t(self.app.language, "leftovers_schedule_title"),
                style="bold",
            )
        )
        self._set_status(
            t(self.app.language, "leftovers_schedule_status")
        )
        self._schedule_worker(
            self.scan,
            frozenset(self.selected),
            self.environment.system_api(),
        )

    @work(
        thread=True,
        exclusive=True,
        group="fc-leftovers",
        exit_on_error=False,
    )
    def _schedule_worker(
        self,
        scan: LeftoverScan | None,
        selected: frozenset[str],
        api: SystemApi,
    ) -> None:
        """Schedule using immutable snapshots captured on the main thread."""
        try:
            if scan is None:
                outcome = ScheduleOutcome(aborted="leftover scan is unavailable")
            else:
                outcome = schedule_leftovers(scan, selected, api)
        except Exception as exc:  # noqa: BLE001 - report a broken schedule
            outcome = ScheduleOutcome(aborted=str(exc) or exc.__class__.__name__)
        self._thread_call(self._schedule_finished, outcome)

    def _schedule_finished(self, outcome: ScheduleOutcome) -> None:
        if not self.is_mounted:
            return
        self.schedule = outcome
        self.phase = "scheduled"
        for result in outcome.results:
            if result.outcome in ("scheduled", "partial") and result.items:
                self.scheduled.add(result.candidate_id)
        self.selected.clear()
        self._sync_actions()
        has_partial = any(
            result.outcome == "partial" for result in outcome.results
        )
        has_scheduled = any(
            result.outcome == "scheduled" for result in outcome.results
        )
        has_failed = any(
            result.outcome == "failed" for result in outcome.results
        )
        if outcome.aborted:
            title_key = "leftovers_schedule_aborted_title"
            style = "bold red"
        elif has_partial or (has_scheduled and has_failed):
            title_key = "leftovers_schedule_partial_title"
            style = "bold yellow"
        elif has_scheduled:
            title_key = "leftovers_schedule_done_title"
            style = "bold yellow"
        elif has_failed:
            title_key = "leftovers_schedule_failed_title"
            style = "bold red"
        else:
            title_key = "leftovers_schedule_empty_title"
            style = "bold"
        self.query_one("#leftovers-title", Static).update(
            Text(t(self.app.language, title_key), style=style)
        )
        self._set_status(self._schedule_result_text(outcome))
        self.query_one("#leftovers-back", Button).focus()

    def _schedule_result_text(self, outcome: ScheduleOutcome) -> Text:
        language = self.app.language
        body = Text()
        if outcome.aborted:
            body.append(
                t(language, "leftovers_schedule_aborted_note") + "\n",
                style="bold red",
            )
            body.append(outcome.aborted + "\n", style="red")
            return body
        for result in outcome.results:
            if result.outcome == "scheduled":
                body.append(
                    t(
                        language,
                        "leftovers_schedule_result_fmt",
                        result.target,
                        result.items,
                    )
                    + "\n",
                    style="green",
                )
                continue
            if result.outcome == "partial":
                body.append(
                    t(
                        language,
                        "leftovers_schedule_partial_fmt",
                        result.target,
                        result.items,
                        result.failed,
                    )
                    + "\n",
                    style="yellow",
                )
                for error in result.errors[:_MAX_ERRORS]:
                    body.append("  " + error + "\n", style="red")
                continue
            if result.outcome == "skipped":
                body.append(
                    t(language, "leftovers_schedule_skipped_fmt", result.target)
                    + "\n",
                    style="dim",
                )
                continue
            if result.outcome == "unsupported":
                body.append(
                    t(language, "leftovers_schedule_unsupported_fmt", result.target)
                    + "\n",
                    style="yellow",
                )
                continue
            body.append(
                t(language, "leftovers_schedule_failed_fmt", result.target)
                + "\n",
                style="bold red",
            )
            if result.message_key is not None:
                body.append(
                    "  "
                    + t(language, result.message_key, *result.message_args)
                    + "\n",
                    style="red",
                )
            for error in result.errors[:_MAX_ERRORS]:
                body.append("  " + error + "\n", style="red")
        return body

    def action_rescan(self) -> None:
        if self.phase not in ("list", "done", "cancelled", "scan_failed", "scheduled"):
            return
        self.phase = "scanning"
        self.scan = None
        self.cleanup = None
        self.schedule = None
        self.restore_result = None
        self.selected.clear()
        self.shred.clear()
        self.query_one("#leftovers", OptionList).clear_options()
        self._sync_actions()
        self._set_status(t(self.app.language, "leftovers_scanning"))
        self._scan_worker(self.plan, self.environment.system_api())

    def action_delete(self) -> None:
        if self.phase != "list":
            return
        selected = self._selected_candidates()
        if not selected:
            self.notify(
                t(self.app.language, "leftovers_nothing_selected"),
                severity="warning",
            )
            return
        language = self.app.language
        registry_count = sum(1 for item in selected if item.is_registry)
        shred_count = sum(
            1 for item in selected if item.id in self.shred and not item.is_registry
        )
        detail_parts = []
        if registry_count:
            detail_parts.append(t(language, "leftovers_confirm_registry"))
        if shred_count:
            detail_parts.append(
                t(language, "leftovers_confirm_shred_fmt", shred_count)
            )
        detail_parts.append(t(language, "leftovers_confirm_restore"))
        if not self.elevated:
            detail_parts.append(t(language, "uninstall_preview_admin_warning"))
        self.app.push_screen(
            ConfirmScreen(
                language,
                t(language, "leftovers_confirm_title"),
                t(language, "leftovers_confirm_msg_fmt", len(selected)),
                t(language, "leftovers_delete_button"),
                detail="\n".join(detail_parts),
                ack_label=t(language, "leftovers_confirm_ack"),
                danger=True,
            ),
            self._after_confirm,
        )

    def _after_confirm(self, confirmed: bool | None) -> None:
        if not confirmed or self.phase != "list":
            return
        self._begin_restore()

    def _begin_restore(self) -> None:
        self.phase = "restore"
        self._sync_actions()
        self.query_one("#leftovers-title", Static).update(
            Text(t(self.app.language, "leftovers_restore_title"), style="bold")
        )
        self._set_status(t(self.app.language, "leftovers_restore_status"))
        self._restore_worker()

    @work(
        thread=True,
        exclusive=True,
        group="fc-leftovers",
        exit_on_error=False,
    )
    def _restore_worker(self) -> None:
        result = attempt_restore(self.restore_points)
        self._thread_call(self._restore_finished, result)

    def _restore_finished(self, result: RestorePointResult) -> None:
        if not self.is_mounted:
            return
        self.restore_result = result
        if result.ok:
            self._begin_delete()
            return
        self.query_one("#leftovers-status", Static).update(
            Text(t(self.app.language, "exec_restore_fail"), style="bold red")
        )
        self.app.push_screen(
            RestoreFailedScreen(self.app.language, result.message),
            self._after_restore_failure,
        )

    def _after_restore_failure(self, proceed: bool | None) -> None:
        if self.phase != "restore":
            return
        if not proceed:
            self.phase = "cancelled"
            self._sync_actions()
            self.query_one("#leftovers-title", Static).update(
                Text(
                    t(self.app.language, "leftovers_aborted_title"),
                    style="bold yellow",
                )
            )
            self._set_status(
                t(self.app.language, "leftovers_restore_cancelled")
            )
            self.query_one("#leftovers-back", Button).focus()
            return
        self._begin_delete()

    def _begin_delete(self) -> None:
        self.phase = "deleting"
        self._sync_actions()
        self.query_one("#leftovers-title", Static).update(
            Text(t(self.app.language, "leftovers_delete_title"), style="bold")
        )
        self._set_status(t(self.app.language, "leftovers_delete_status"))
        self._delete_worker(
            self.scan,
            frozenset(self.selected),
            frozenset(self.shred),
            self.environment.system_api(),
            self.backup_dir,
        )

    @work(
        thread=True,
        exclusive=True,
        group="fc-leftovers",
        exit_on_error=False,
    )
    def _delete_worker(
        self,
        scan: LeftoverScan | None,
        selected: frozenset[str],
        shred: frozenset[str],
        api: SystemApi,
        backup_dir: Path,
    ) -> None:
        """Delete using only immutable snapshots captured on the main thread."""
        try:
            if scan is None:
                outcome = CleanupOutcome(aborted="leftover scan is unavailable")
            else:
                outcome = delete_leftovers(
                    scan,
                    selected,
                    shred,
                    api,
                    backup_dir=backup_dir,
                    passes=3,
                )
        except Exception as exc:  # noqa: BLE001 - report a broken cleanup
            outcome = CleanupOutcome(aborted=str(exc) or exc.__class__.__name__)
        self._thread_call(self._cleanup_finished, outcome)

    def _cleanup_finished(self, outcome: CleanupOutcome) -> None:
        if not self.is_mounted:
            return
        self.cleanup = outcome
        self.phase = "done"
        failed = any(item.outcome == "failed" for item in outcome.results)
        if outcome.aborted:
            title_key = "leftovers_aborted_title"
            title_style = "bold yellow"
        elif failed:
            title_key = "leftovers_failed_title"
            title_style = "bold red"
        else:
            title_key = "leftovers_done_title"
            title_style = "bold green"
        self._sync_actions()
        self.query_one("#leftovers-title", Static).update(
            Text(t(self.app.language, title_key), style=title_style)
        )
        self._set_status(self._result_text(outcome))
        self.query_one("#leftovers-back", Button).focus()

    def _result_text(self, outcome: CleanupOutcome) -> Text:
        language = self.app.language
        body = Text()
        if self.restore_result is not None:
            if self.restore_result.ok:
                body.append(t(language, "exec_restore_ok") + "\n", style="green")
            else:
                body.append(
                    t(language, "exec_restore_fail")
                    + ": "
                    + self.restore_result.message
                    + "\n",
                    style="bold red",
                )
        if outcome.aborted:
            body.append(
                t(language, "leftovers_aborted_note") + "\n", style="bold red"
            )
            body.append(outcome.aborted + "\n", style="red")
            return body
        for backup in outcome.backups:
            body.append(
                t(language, "leftovers_backup_ok_fmt", str(backup.path)) + "\n",
                style="dim",
            )
        for result in outcome.results:
            if result.outcome == "ok":
                key = (
                    "leftovers_result_shred_fmt"
                    if result.shredded
                    else "leftovers_result_ok_fmt"
                )
                line = t(
                    language,
                    key,
                    result.target,
                    result.items,
                    format_bytes(result.bytes),
                )
                body.append(line + "\n", style="green")
                continue
            if result.outcome == "skipped":
                body.append(
                    t(language, "leftovers_result_skipped_fmt", result.target)
                    + "\n",
                    style="dim",
                )
                continue
            body.append(
                t(language, "leftovers_result_failed_fmt", result.target)
                + "\n",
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

    def _set_status(self, text: str | Text) -> None:
        self.query_one("#leftovers-status", Static).update(
            text if isinstance(text, Text) else Text(text)
        )

    def _sync_actions(self) -> None:
        language = self.app.language
        back = self.query_one("#leftovers-back", Button)
        schedule = self.query_one("#leftovers-schedule", Button)
        delete = self.query_one("#leftovers-delete", Button)
        widget = self.query_one("#leftovers", OptionList)
        detail = self.query_one("#leftovers-detail", Static)
        footer = self.query_one("#leftovers-footer", Static)

        back.label = t(language, "back")
        schedule.label = t(language, "leftovers_schedule_button")
        delete.label = t(language, "leftovers_delete_button")
        schedulable = any(
            not candidate.is_registry and candidate.id not in self.scheduled
            for candidate in self._selected_candidates()
        )

        if self.phase == "list":
            widget.display = True
            detail.display = True
            back.display = True
            schedule.display = True
            schedule.disabled = not schedulable
            delete.display = True
            delete.disabled = not self.selected
            footer.update(Text(t(language, "leftovers_hint"), style="dim"))
            return
        if self.phase in ("restore", "deleting", "scheduling", "scanning"):
            widget.display = False
            detail.display = False
            back.display = self.phase == "scanning"
            schedule.display = False
            delete.display = False
            self.set_focus(None)
            footer.update(Text(t(language, "leftovers_wait_hint"), style="dim"))
            return
        widget.display = False
        detail.display = False
        back.display = True
        schedule.display = False
        delete.display = False
        footer.update(Text(t(language, "leftovers_done_hint"), style="dim"))
        if self.phase == "scan_failed":
            footer.update(Text(t(language, "leftovers_done_hint"), style="dim"))

    def on_option_list_option_highlighted(
        self, event: OptionList.OptionHighlighted
    ) -> None:
        if event.option_list.id != "leftovers" or event.option.id is None:
            return
        self._show_detail(event.option.id)

    def on_option_list_option_selected(
        self, event: OptionList.OptionSelected
    ) -> None:
        if event.option_list.id != "leftovers" or event.option.id is None:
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
        if event.button.id == "leftovers-back":
            self.action_back()
        elif event.button.id == "leftovers-schedule" and self.phase == "list":
            self.action_schedule_reboot()
        elif event.button.id == "leftovers-delete" and self.phase == "list":
            self.action_delete()

    def action_back(self) -> None:
        if self.phase in ("restore", "deleting", "scheduling"):
            self.notify(
                t(self.app.language, "leftovers_wait_hint"),
                severity="warning",
            )
            return
        self.dismiss(None)

    def action_help(self) -> None:
        self.app.push_screen(HelpScreen(self.app.language))
