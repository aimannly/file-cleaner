"""Run summary, execution progress, and result screen."""

from __future__ import annotations

import os
from dataclasses import replace
from pathlib import Path

from rich.text import Text
from textual import work
from textual.app import ComposeResult
from textual.binding import Binding
from textual.containers import Horizontal, VerticalScroll
from textual.screen import Screen
from textual.widgets import Button, Header, ProgressBar, Static

from ..catalog import get_option
from ..disk import DiskSpace, drive_label, drive_root, system_drive_root
from ..engine import Environment, ProgressEvent, estimate_plan, run_plan
from ..i18n import option_text, t
from ..models import (
    CUSTOM_FOLDER_ID,
    CleanupPlan,
    Outcome,
    RunMode,
    RunReport,
    Safety,
)
from ..report import describe_disk, format_bytes, format_delta_bytes, write_report
from ..restore import RestorePointProvider, RestorePointResult
from .dialogs import (
    ActiveConfirmScreen,
    AdvancedConsentScreen,
    RestoreFailedScreen,
)
from .help import HelpScreen
from .spinner import Spinner

_MAX_SUMMARY_OPTIONS = 20
_MAX_FAILED_OPTIONS = 5
_MAX_LOG_LINES = 6
_MAX_TOP_ESTIMATES = 5
_REPORT_FORMATS = ("txt", "csv", "json", "html")
_SAFETY_STYLES = {
    Safety.VERY_SAFE: "bold green",
    Safety.SAFE: "yellow",
    Safety.ADVANCED: "bold red",
}


def _with_restore_warning(
    report: RunReport,
    mode: RunMode,
    restore_result: RestorePointResult | None,
    language: str,
) -> RunReport:
    """Append a restore-point warning; pure so workers can call it safely."""
    if mode is not RunMode.REAL or restore_result is None or restore_result.ok:
        return report
    warning = (
        f"{t(language, 'exec_restore_fail')} "
        f"{t(language, 'run_reason_fmt', restore_result.message)}"
    )
    return replace(report, warnings=report.warnings + (warning,))


class RunScreen(Screen[None]):
    """One screen that moves through summary, scan, restore, run, and result."""

    BINDINGS = [
        Binding("escape", "back", "Back", show=False),
        Binding("s", "scan", "Scan size", show=False),
        Binding("o", "open_reports", "Open reports", show=False),
        Binding("?", "help", "Help", show=False),
    ]

    def __init__(
        self,
        plan: CleanupPlan,
        mode: RunMode,
        environment: Environment,
        restore_points: RestorePointProvider,
        report_dir: Path,
        open_folder=None,
        disk_provider=None,
    ) -> None:
        super().__init__()
        self.plan = plan
        self.mode = mode
        self.environment = environment
        self.restore_points = restore_points
        self.report_dir = report_dir
        self.open_folder = open_folder
        self.disk_provider = disk_provider
        self.phase = "summary"
        self.advanced_ids = tuple(
            option_id
            for option_id in plan.option_ids
            if get_option(option_id).safety is Safety.ADVANCED
        )
        self.report: RunReport | None = None
        self.estimate: RunReport | None = None
        self.report_paths: tuple[Path, ...] = ()
        self.report_error: str | None = None
        self.open_error: str | None = None
        self.restore_result: RestorePointResult | None = None
        self.error: str | None = None
        self.disk_before: DiskSpace | None = None
        self.disk_error: str | None = None
        self._drive_spaces: dict[str, DiskSpace] = {}
        self._completed_labels: list[str] = []
        self._total = len(plan.option_ids) + (1 if plan.custom_folders else 0)

    @property
    def blocks_exit(self) -> bool:
        return self.phase in ("scan", "restore", "running")

    @property
    def _is_active(self) -> bool:
        """Mounted and still on the stack, even when hidden behind a modal."""
        return self.is_mounted and self in self.app.screen_stack

    def compose(self) -> ComposeResult:
        yield Header(show_clock=True)
        yield Static("", id="run-title")
        yield Static("", id="run-subtitle")
        with VerticalScroll(id="run-body"):
            yield Static("", id="run-summary")
            with Horizontal(id="run-activity"):
                yield Spinner(id="run-spinner")
                yield Static("", id="run-status")
            yield ProgressBar(total=None, show_eta=False, id="run-progress")
            yield Static("", id="run-log")
        with Horizontal(id="run-actions"):
            yield Button("", id="run-scan", variant="default")
            yield Button("", id="run-start", variant="primary")
            yield Button("", id="run-open", variant="default")
            yield Button("", id="run-close")
        yield Static("", id="run-hint")

    def on_mount(self) -> None:
        self._show_summary()

    def on_screen_resume(self) -> None:
        """Drop stale cosmetic press effects when this screen becomes active.

        Textual's Button ignores a new activation while its ``-active`` flash
        class is still present. Returning here (Esc, closing a dialog) and
        immediately pressing the same button would otherwise be swallowed.
        """
        for button in self.query(Button):
            button.remove_class("-active")

    def _option_name(self, option_id: str) -> str:
        if option_id == CUSTOM_FOLDER_ID:
            return t(self.app.language, "menu_custom")
        option = get_option(option_id)
        name, _ = option_text(
            self.app.language, option.id, option.name, option.description
        )
        return name

    def _refresh_disk(self) -> None:
        """Snapshot the system drive plus every custom-folder drive."""
        self._drive_spaces = {}
        self.disk_before = None
        self.disk_error = None
        provider = self.disk_provider
        if provider is None:
            provider = self.app.disk_provider
        system_root = system_drive_root()
        try:
            self.disk_before = provider(system_root)
        except OSError as exc:
            self.disk_error = str(exc) or exc.__class__.__name__
        roots: list[str] = []
        for folder in self.plan.custom_folders:
            root = drive_root(folder)
            if root is None or os.path.normcase(root) == os.path.normcase(system_root):
                continue
            if root not in roots:
                roots.append(root)
        for root in roots:
            try:
                space = provider(root)
            except OSError as exc:
                self.disk_error = self.disk_error or (
                    str(exc) or exc.__class__.__name__
                )
                continue
            self._drive_spaces[drive_label(root)] = space

    def _disk_lines(self, *, show_delta: bool) -> list[Text]:
        language = self.app.language
        lines: list[Text] = []
        if self.disk_before is not None:
            line = Text()
            line.append(f"{t(language, 'disk_before')}: ", style="bold")
            line.append(describe_disk(self.disk_before, language))
            lines.append(line)
        for label, space in self._drive_spaces.items():
            line = Text()
            line.append(f"{label} ", style="bold")
            line.append(describe_disk(space, language, label))
            lines.append(line)
        if self.disk_error is not None:
            lines.append(
                Text(
                    t(language, "disk_unavailable_fmt", self.disk_error),
                    style="yellow",
                )
            )
        if show_delta and self.report is not None:
            before, after = self.report.disk_before, self.report.disk_after
            if before is not None and after is not None:
                delta = after.free - before.free
                line = Text()
                line.append(f"{t(language, 'disk_delta')}: ", style="bold")
                style = "bold green" if delta > 0 else "bold"
                line.append(format_delta_bytes(delta), style=style)
                line.append(f" ({after.drive})", style="dim")
                lines.append(line)
        return lines

    def _set_phase(self, phase: str) -> None:
        self.phase = phase
        self._sync_actions()

    def _sync_actions(self) -> None:
        language = self.app.language
        scan = self.query_one("#run-scan", Button)
        start = self.query_one("#run-start", Button)
        close = self.query_one("#run-close", Button)
        open_reports = self.query_one("#run-open", Button)
        hint = self.query_one("#run-hint", Static)

        if self.phase == "summary":
            scan.display = True
            scan.disabled = False
            scan.label = t(language, "run_scan")
            start.display = True
            start.disabled = False
            start.label = t(
                language,
                "run_start_dry"
                if self.mode is RunMode.DRY
                else "run_start_active",
            )
            open_reports.display = False
            close.display = True
            close.disabled = False
            close.label = t(language, "cancel")
            hint.update(
                Text(
                    f"{t(language, 'enter_run')}  ·  "
                    f"{t(language, 'esc_cancel')}  ·  "
                    f"S {t(language, 'hint_scan')}",
                    style="dim",
                )
            )
            start.focus()
        elif self.phase in ("restore", "running", "scan"):
            scan.display = False
            start.display = False
            open_reports.display = False
            close.display = False
            hint.update(Text(t(language, "exec_wait"), style="dim"))
            self.set_focus(None)
        else:
            scan.display = False
            start.display = False
            open_reports.display = self.phase == "done"
            open_reports.disabled = False
            open_reports.label = t(language, "run_open")
            close.display = True
            close.disabled = False
            close.label = t(language, "back")
            hint.update(
                Text(
                    f"{t(language, 'enter_continue')}  ·  "
                    f"{t(language, 'esc_back')}"
                    + (
                        f"  ·  O {t(language, 'hint_open_reports')}"
                        if self.phase == "done"
                        else ""
                    ),
                    style="dim",
                )
            )
            close.focus()

    def _hide_run_widgets(self) -> None:
        self.query_one("#run-activity").display = False
        self.query_one("#run-spinner", Spinner).stop()
        self.query_one("#run-progress", ProgressBar).display = False
        self.query_one("#run-log", Static).display = False

    def _show_summary(self) -> None:
        language = self.app.language
        self._set_phase("summary")
        self._refresh_disk()
        self.query_one("#run-title", Static).update(
            Text(t(language, "run_title"), style="bold")
        )
        self.query_one("#run-subtitle", Static).update(
            Text(t(language, "run_subtitle"), style="dim")
        )
        self._hide_run_widgets()
        summary = self.query_one("#run-summary", Static)
        summary.display = True
        summary.update(self._summary_text())

    def _summary_text(self) -> Text:
        language = self.app.language
        body = Text()
        body.append(t(language, "run_mode") + ": ", style="bold")
        mode_key = "header_dry" if self.mode is RunMode.DRY else "header_active"
        mode_style = "bold yellow" if self.mode is RunMode.DRY else "bold red"
        body.append(t(language, mode_key), style=mode_style)
        body.append("\n")
        body.append(t(language, "run_options_fmt", len(self.plan.option_ids)))
        if self.plan.custom_folders:
            body.append("  ·  ")
            body.append(
                t(
                    language,
                    "run_folders_fmt",
                    len(self.plan.custom_folders),
                )
            )
        body.append("\n")
        if self.advanced_ids:
            body.append(
                t(language, "run_risky_warning_fmt", len(self.advanced_ids)),
                style="bold red",
            )
            body.append("\n")
        body.append(t(language, "run_restore") + ": ", style="bold")
        body.append(
            t(
                language,
                "run_restore_dry"
                if self.mode is RunMode.DRY
                else "run_restore_active",
            )
        )
        body.append("\n")
        body.append(
            t(language, "run_report_folder_fmt", str(self.report_dir))
        )
        body.append("\n")
        for line in self._disk_lines(show_delta=False):
            body.append_text(line)
            body.append("\n")
        if self.estimate is not None:
            body.append("\n")
            body.append_text(self._estimate_text())
        body.append("\n\n")
        body.append(t(language, "run_selected_title"), style="bold")
        body.append("\n")

        if not self.plan.option_ids and not self.plan.custom_folders:
            body.append(t(language, "run_none"))
        else:
            if self.plan.option_ids:
                shown = self.plan.option_ids[:_MAX_SUMMARY_OPTIONS]
                for option_id in shown:
                    option = get_option(option_id)
                    name, _ = option_text(
                        language, option.id, option.name, option.description
                    )
                    body.append("  - ", style="dim")
                    body.append(name)
                    body.append(
                        f"  [{t(language, option.safety.label_key)}]",
                        style=_SAFETY_STYLES[option.safety],
                    )
                    body.append("\n")
                remaining = len(self.plan.option_ids) - len(shown)
                if remaining:
                    body.append(
                        t(language, "run_more_fmt", remaining), style="dim"
                    )
                    body.append("\n")
            if self.plan.custom_folders:
                body.append(t(language, "run_folders_title"), style="bold")
                body.append("\n")
                shown_folders = self.plan.custom_folders[
                    :_MAX_SUMMARY_OPTIONS
                ]
                for folder in shown_folders:
                    body.append("  - ", style="dim")
                    body.append(folder)
                    body.append("\n")
                remaining_folders = (
                    len(self.plan.custom_folders) - len(shown_folders)
                )
                if remaining_folders:
                    body.append(
                        t(
                            language,
                            "run_more_folders_fmt",
                            remaining_folders,
                        ),
                        style="dim",
                    )
                    body.append("\n")

        body.append("\n")
        if self.mode is RunMode.DRY:
            body.append(t(language, "run_dry_note"), style="bold yellow")
        else:
            body.append(t(language, "run_active_note"), style="bold red")
        if self.advanced_ids:
            body.append("\n")
            body.append(
                t(language, "run_risky_warning_desc"), style="bold red"
            )
        return body

    def _estimate_text(self) -> Text:
        language = self.app.language
        estimate = self.estimate
        body = Text()
        body.append(t(language, "run_estimate_title"), style="bold")
        body.append("\n")
        if estimate is None:
            return body
        if estimate.bytes == 0 and not estimate.options:
            body.append(t(language, "run_estimate_none"))
            return body
        body.append(
            t(
                language,
                "run_estimate_fmt",
                format_bytes(estimate.bytes),
                estimate.items,
            ),
            style="bold green" if estimate.bytes else "bold",
        )
        body.append("\n")
        ranked = sorted(
            (option for option in estimate.options if option.bytes > 0),
            key=lambda option: option.bytes,
            reverse=True,
        )
        if ranked:
            body.append(t(language, "run_estimate_top") + "\n")
            for option in ranked[:_MAX_TOP_ESTIMATES]:
                body.append("  - ", style="dim")
                body.append(self._option_name(option.option_id))
                body.append(f"  {format_bytes(option.bytes)}")
                if option.failed:
                    body.append(
                        f"  [{t(language, 'exec_fail_fmt', option.failed)}]",
                        style="red",
                    )
                body.append("\n")
        failed = [
            option for option in estimate.options if option.outcome is Outcome.FAILED
        ]
        if failed:
            body.append(
                t(language, "run_estimate_failed_fmt", len(failed)),
                style="bold red",
            )
            body.append("\n")
            for option in failed[:_MAX_FAILED_OPTIONS]:
                label = self._option_name(option.option_id)
                detail = (
                    option.errors[0]
                    if option.errors
                    else option.outcome.value
                )
                body.append(f"  - {label}: {detail}\n", style="red")
        if estimate.bytes == 0 and estimate.items == 0:
            body.append(t(language, "run_estimate_none") + "\n")
        body.append(t(language, "run_estimate_hint"), style="dim")
        return body

    def _prepare_running_ui(self) -> None:
        language = self.app.language
        summary = self.query_one("#run-summary", Static)
        summary.display = False
        status = self.query_one("#run-status", Static)
        activity = self.query_one("#run-activity")
        activity.display = True
        self.query_one("#run-spinner", Spinner).start()
        progress = self.query_one("#run-progress", ProgressBar)
        progress.display = True
        log = self.query_one("#run-log", Static)
        log.display = True
        log.update(Text(""))

        if self.phase == "restore":
            self.query_one("#run-title", Static).update(
                Text(t(language, "exec_restore_title"), style="bold")
            )
            self.query_one("#run-subtitle", Static).update(
                Text(t(language, "exec_wait"), style="dim")
            )
            status.update(Text(t(language, "exec_restore_wait")))
            progress.update(total=None, progress=0)
        elif self.phase == "scan":
            self.query_one("#run-title", Static).update(
                Text(t(language, "exec_scan_title"), style="bold")
            )
            self.query_one("#run-subtitle", Static).update(
                Text(t(language, "exec_wait"), style="dim")
            )
            status.update(Text(t(language, "exec_scan_wait")))
            progress.update(total=None, progress=0)
        else:
            self.query_one("#run-title", Static).update(
                Text(t(language, "exec_title"), style="bold")
            )
            self.query_one("#run-subtitle", Static).update(
                Text(t(language, "exec_wait"), style="dim")
            )
            status.update(
                Text(
                    t(language, "exec_progress_fmt", 0, self._total),
                    style="bold",
                )
            )
            progress.update(total=self._total, progress=0)

    def _request_start(self) -> None:
        if self.phase != "summary":
            return
        language = self.app.language
        if not self.plan.option_ids and not self.plan.custom_folders:
            self.notify(
                t(language, "run_no_selection"), severity="warning"
            )
            return
        if self.mode is RunMode.DRY:
            self._start_cleanup()
            return
        if self.advanced_ids:
            self.app.push_screen(
                AdvancedConsentScreen(language, self.advanced_ids),
                self._after_advanced,
            )
        else:
            self._after_advanced(True)

    def _after_advanced(self, confirmed: bool | None) -> None:
        if not confirmed:
            return
        self.app.push_screen(
            ActiveConfirmScreen(self.app.language), self._after_active
        )

    def _after_active(self, confirmed: bool | None) -> None:
        if not confirmed:
            return
        self._begin_restore()

    def _begin_restore(self) -> None:
        self._set_phase("restore")
        self._prepare_running_ui()
        self._restore_worker(self.restore_points)

    @work(
        thread=True,
        exclusive=True,
        group="fc-run",
        exit_on_error=False,
    )
    def _restore_worker(self, provider: RestorePointProvider) -> None:
        try:
            result = provider.create()
        except Exception as exc:  # noqa: BLE001 - surface provider failures
            result = RestorePointResult(False, str(exc))
        self._thread_call(self._restore_finished, result)

    def _restore_finished(self, result: RestorePointResult) -> None:
        if not self._is_active:
            return
        self.restore_result = result
        if result.ok:
            self._start_cleanup()
            return
        self.query_one("#run-spinner", Spinner).stop()
        self.app.push_screen(
            RestoreFailedScreen(self.app.language, result.message),
            self._after_restore_failure,
        )

    def _after_restore_failure(self, proceed: bool | None) -> None:
        if not proceed:
            self.restore_result = None
            self.report = None
            self._show_summary()
            self.notify(
                t(self.app.language, "exec_restore_failed_stop"),
                severity="warning",
            )
            return
        self._start_cleanup()

    def _start_cleanup(self) -> None:
        self._set_phase("running")
        self._prepare_running_ui()
        self._completed_labels.clear()
        self._cleanup_worker(
            self.plan,
            self.mode,
            self.environment,
            self._disk_provider(),
            self.report_dir,
            self.app.language,
            self.restore_result,
        )

    def _disk_provider(self):
        provider = self.disk_provider
        if provider is None:
            provider = self.app.disk_provider
        return provider

    def _disk_snapshot(self, provider=None) -> DiskSpace | None:
        if provider is None:
            provider = self._disk_provider()
        try:
            return provider(system_drive_root())
        except OSError:
            return None

    def action_scan(self) -> None:
        if self.phase != "summary":
            return
        language = self.app.language
        if not self.plan.option_ids and not self.plan.custom_folders:
            self.notify(t(language, "run_no_selection"), severity="warning")
            return
        self._set_phase("scan")
        self._prepare_running_ui()
        self._completed_labels.clear()
        self._scan_worker(self.plan, self.environment)

    @work(
        thread=True,
        exclusive=True,
        group="fc-run",
        exit_on_error=False,
    )
    def _scan_worker(self, plan: CleanupPlan, environment: Environment) -> None:
        """Estimate with snapshots captured on the main thread."""
        try:
            estimate = estimate_plan(
                plan,
                env=environment,
                on_progress=self._on_progress_thread,
            )
        except Exception as exc:  # noqa: BLE001 - surface scan failures honestly
            self._thread_call(self._scan_failed, str(exc))
            return
        self._thread_call(self._scan_finished, estimate)

    def _scan_finished(self, estimate: RunReport) -> None:
        if not self._is_active:
            return
        self.estimate = estimate
        self._show_summary()

    def _scan_failed(self, message: str) -> None:
        if not self._is_active:
            return
        self.estimate = None
        self._show_summary()
        self.notify(
            t(self.app.language, "run_scan_failed_fmt", message),
            severity="warning",
        )

    def action_open_reports(self) -> None:
        if self.phase != "done":
            return
        language = self.app.language
        open_folder = self.open_folder or self.app.open_folder
        try:
            self.report_dir.mkdir(parents=True, exist_ok=True)
            open_folder(str(self.report_dir))
        except OSError as exc:
            self.open_error = str(exc) or exc.__class__.__name__
            self._render_result()
            self.notify(
                t(language, "run_open_failed_fmt", self.open_error),
                severity="warning",
            )
            return
        self.open_error = None

    def action_help(self) -> None:
        self.app.push_screen(HelpScreen(self.app.language))

    @work(
        thread=True,
        exclusive=True,
        group="fc-run",
        exit_on_error=False,
    )
    def _cleanup_worker(
        self,
        plan: CleanupPlan,
        mode: RunMode,
        environment: Environment,
        disk_provider,
        report_dir: Path,
        language: str,
        restore_result: RestorePointResult | None,
    ) -> None:
        """Run with immutable snapshots captured on the main thread."""
        try:
            disk_before = self._disk_snapshot(disk_provider)
            report = run_plan(
                plan,
                mode,
                env=environment,
                on_progress=self._on_progress_thread,
            )
            disk_after = self._disk_snapshot(disk_provider)
            report = replace(
                report, disk_before=disk_before, disk_after=disk_after
            )
            report = _with_restore_warning(report, mode, restore_result, language)
            paths, error = self._write_reports(report, report_dir, language)
        except Exception as exc:  # noqa: BLE001 - report a broken run honestly
            self._thread_call(self._cleanup_failed, str(exc))
            return
        self._thread_call(self._cleanup_finished, report, paths, error)

    def _write_reports(
        self, report: RunReport, report_dir: Path, language: str
    ) -> tuple[tuple[Path, ...], str | None]:
        try:
            report_dir.mkdir(parents=True, exist_ok=True)
            paths = write_report(
                report,
                report_dir,
                language,
                formats=_REPORT_FORMATS,
            )
        except (OSError, ValueError) as exc:
            return (), str(exc)
        return paths, None

    def _on_progress_thread(self, event: ProgressEvent) -> None:
        try:
            self.app.call_from_thread(self._progress_update, event)
        except RuntimeError:
            pass

    def _thread_call(self, callback, *args) -> None:
        try:
            self.app.call_from_thread(callback, *args)
        except RuntimeError:
            pass

    def _progress_update(self, event: ProgressEvent) -> None:
        if not self._is_active:
            return
        language = self.app.language
        name = self._option_name(event.option_id)
        self._completed_labels.append(name)
        status = self.query_one("#run-status", Static)
        status.update(
            Text(
                f"{t(language, 'exec_progress_fmt', event.completed, event.total)}"
                f"  ·  {t(language, 'exec_task_current_fmt', name)}",
                style="bold",
            )
        )
        progress = self.query_one("#run-progress", ProgressBar)
        progress.update(total=event.total, progress=event.completed)
        log = self.query_one("#run-log", Static)
        recent = self._completed_labels[-_MAX_LOG_LINES:]
        log.update(Text("\n".join(f"✓ {label}" for label in recent), style="dim"))

    def _cleanup_finished(
        self,
        report: RunReport,
        paths: tuple[Path, ...],
        error: str | None,
    ) -> None:
        if not self._is_active:
            return
        self.report = report
        self.report_paths = paths
        self.report_error = error
        self.open_error = None
        if report.disk_before is not None:
            self.disk_before = report.disk_before
        self._set_phase("done")
        self._render_result()

    def _cleanup_failed(self, message: str) -> None:
        if not self._is_active:
            return
        self.error = message
        self.report = None
        self.report_paths = ()
        self.report_error = None
        self._set_phase("error")
        self._render_error()

    def _render_result(self) -> None:
        language = self.app.language
        report = self.report
        if report is None:
            self._render_error()
            return
        title_key = (
            "exec_done_dry_title"
            if self.mode is RunMode.DRY
            else "exec_done_title"
        )
        self.query_one("#run-title", Static).update(
            Text(t(language, title_key), style="bold green")
        )
        self.query_one("#run-subtitle", Static).update(
            Text(t(language, "exec_result_subtitle"), style="dim")
        )
        self._hide_run_widgets()
        summary = self.query_one("#run-summary", Static)
        summary.display = True
        summary.update(self._result_text(report))

    def _result_text(self, report: RunReport) -> Text:
        language = self.app.language
        body = Text()
        body.append(t(language, "exec_total_fmt", len(report.options)))
        body.append("\n")
        body.append(t(language, "exec_ok_fmt", report.count(Outcome.OK)))
        body.append("  ·  ")
        body.append(t(language, "exec_dry_fmt", report.count(Outcome.DRY)))
        body.append("  ·  ")
        body.append(t(language, "exec_skip_fmt", report.count(Outcome.SKIPPED)))
        body.append("  ·  ")
        body.append(t(language, "exec_fail_fmt", report.count(Outcome.FAILED)))
        body.append("\n")
        body.append(
            t(language, "exec_duration_fmt", f"{report.duration_seconds:.1f}")
        )
        body.append("\n")
        body.append(t(language, "run_restore") + ": ", style="bold")
        if self.mode is RunMode.DRY:
            body.append(t(language, "exec_restore_skipped"))
        elif self.restore_result is not None and self.restore_result.ok:
            body.append(t(language, "exec_restore_ok"))
        elif self.restore_result is not None:
            body.append(t(language, "exec_restore_fail"), style="bold red")
            body.append(
                "  "
                + t(
                    language,
                    "run_reason_fmt",
                    self.restore_result.message,
                ),
                style="red",
            )
        else:
            body.append(t(language, "exec_restore_skipped"))
        body.append("\n")
        if self.mode is RunMode.DRY:
            body.append(
                t(language, "run_potential_fmt", format_bytes(report.bytes))
            )
        else:
            body.append(
                t(language, "report_freed_fmt", format_bytes(report.bytes))
            )
        body.append("\n")
        for line in self._disk_lines(show_delta=True):
            body.append_text(line)
            body.append("\n")
        body.append("\n")
        body.append(t(language, "exec_failed_title"), style="bold red")
        body.append("\n")

        failed = [
            option for option in report.options if option.outcome is Outcome.FAILED
        ]
        if not failed:
            body.append(t(language, "exec_no_failed"))
        else:
            for option in failed[:_MAX_FAILED_OPTIONS]:
                label = self._option_name(option.option_id)
                detail = option.errors[0] if option.errors else option.outcome.value
                body.append(f"  - {label}: {detail}\n", style="bold red")
            remaining = len(failed) - _MAX_FAILED_OPTIONS
            if remaining > 0:
                body.append(
                    t(language, "exec_failed_more_fmt", remaining),
                    style="red",
                )
                body.append("\n")

        body.append("\n")
        body.append(t(language, "run_report"), style="bold")
        body.append("\n")
        if self.report_paths:
            for path in self.report_paths:
                body.append(f"  {path}\n")
        else:
            body.append(t(language, "run_report_none"))
            body.append("\n")
        if self.report_error is not None:
            body.append(
                t(language, "run_report_failed_fmt", self.report_error),
                style="bold red",
            )
            body.append("\n")
        if self.open_error is not None:
            body.append(
                t(language, "run_open_failed_fmt", self.open_error),
                style="bold red",
            )
            body.append("\n")
        return body

    def _render_error(self) -> None:
        language = self.app.language
        self.query_one("#run-title", Static).update(
            Text(t(language, "exec_error_title"), style="bold red")
        )
        self.query_one("#run-subtitle", Static).update(
            Text(t(language, "exec_result_subtitle"), style="dim")
        )
        self._hide_run_widgets()
        summary = self.query_one("#run-summary", Static)
        summary.display = True
        body = Text(
            t(language, "msg_exception_fmt", self.error or "unknown error"),
            style="bold red",
        )
        summary.update(body)

    def on_button_pressed(self, event: Button.Pressed) -> None:
        if event.button.id == "run-start":
            self._request_start()
        elif event.button.id == "run-scan":
            self.action_scan()
        elif event.button.id == "run-open":
            self.action_open_reports()
        elif event.button.id == "run-close":
            self.action_back()

    def action_back(self) -> None:
        if self.phase in ("summary", "done", "error"):
            self.app.pop_screen()
            return
        self.notify(
            t(self.app.language, "exec_wait"), severity="warning"
        )
