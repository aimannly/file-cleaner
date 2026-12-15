"""Uninstall preview, restore point, execution, and honest result reporting.

The screen never elevates. It shows the validated command first, asks for an
explicit confirmation, creates a restore point (unless the provider fails and
the user chooses to continue), runs the argument vector without a shell, and
reports the exit code plus the registry check as they are.
"""

from __future__ import annotations

from typing import TYPE_CHECKING

from rich.text import Text
from textual import work
from textual.app import ComposeResult
from textual.binding import Binding
from textual.containers import Horizontal, VerticalScroll
from textual.screen import Screen
from textual.widgets import Button, Header, Static

from ..engine import Environment
from ..i18n import t
from ..models import SUCCESS_EXIT_CODES
from ..restore import RestorePointProvider, RestorePointResult
from ..uninstall import UninstallPlan
from ..uninstaller import (
    DEFAULT_UNINSTALL_TIMEOUT,
    UninstallOutcome,
    attempt_restore,
    execute_plan,
)
from .dialogs import ConfirmScreen, RestoreFailedScreen
from .help import HelpScreen
from .leftovers import LeftoversScreen

if TYPE_CHECKING:
    from ..system import SystemApi

_OUTPUT_LINES = 8
_OUTPUT_WIDTH = 200


class UninstallScreen(Screen[bool]):
    """Preview, confirm, and run one validated registry uninstall."""

    BINDINGS = [
        Binding("escape", "back", "Back", show=False),
        Binding("l", "scan_leftovers", "Scan leftovers", show=False),
        Binding("?", "help", "Help", show=False),
    ]

    def __init__(
        self,
        environment: Environment,
        plan: UninstallPlan,
        *,
        elevated: bool,
        system_component: bool,
        restore_points: RestorePointProvider,
        timeout: float = DEFAULT_UNINSTALL_TIMEOUT,
    ) -> None:
        super().__init__()
        self.environment = environment
        self.plan = plan
        self.elevated = elevated
        self.system_component = system_component
        self.restore_points = restore_points
        self.timeout = timeout
        self.phase = "preview"
        self.executed = False
        self.restore_result: RestorePointResult | None = None
        self.outcome: UninstallOutcome | None = None

    @property
    def blocks_exit(self) -> bool:
        return self.phase in ("restore", "running")

    def compose(self) -> ComposeResult:
        yield Header(show_clock=True)
        yield Static("", id="uninstall-title")
        yield Static("", id="uninstall-subtitle")
        with VerticalScroll(id="uninstall-body"):
            yield Static("", id="uninstall-command")
            yield Static("", id="uninstall-status")
            yield Static("", id="uninstall-output")
        with Horizontal(id="uninstall-actions"):
            yield Button("", id="uninstall-back")
            yield Button("", id="uninstall-scan")
            yield Button("", id="uninstall-run", variant="primary")
        yield Static("", id="uninstall-footer")

    def on_mount(self) -> None:
        self._sync_actions()
        self._render_preview()
        self.query_one("#uninstall-run", Button).focus()

    # -- preview ---------------------------------------------------------

    def _render_preview(self) -> None:
        language = self.app.language
        self.query_one("#uninstall-title", Static).update(
            Text(t(language, "uninstall_title"), style="bold")
        )
        self.query_one("#uninstall-subtitle", Static).update(
            Text(self.plan.name, style="dim")
        )
        self.query_one("#uninstall-command", Static).update(
            Text(
                t(
                    language,
                    "uninstall_preview_command_fmt",
                    self.plan.command_line,
                ),
                style="bold",
            )
        )

        lines: list[Text] = []
        if self.elevated:
            lines.append(Text(t(language, "uninstall_preview_admin_ok")))
        else:
            lines.append(
                Text(
                    t(language, "uninstall_preview_admin_warning"),
                    style="yellow",
                )
            )
            if self.plan.machine_wide:
                lines.append(
                    Text(t(language, "uninstall_machine_wide"), style="yellow")
                )
        lines.append(Text(t(language, "uninstall_preview_restore"), style="dim"))
        lines.append(
            Text(t(language, "uninstall_preview_restore_fail"), style="dim")
        )
        if self.plan.normalized:
            lines.append(Text(t(language, "uninstall_preview_msi"), style="dim"))
        if self.plan.quiet:
            lines.append(Text(t(language, "uninstall_preview_quiet"), style="dim"))
        if self.system_component:
            lines.append(
                Text(t(language, "uninstall_system_warning"), style="bold yellow")
            )
        lines.append(Text(t(language, "uninstall_preview_dry_run"), style="dim"))
        self._set_status(lines)
        self.query_one("#uninstall-output", Static).display = False

    # -- confirmation ----------------------------------------------------

    def _confirm(self) -> None:
        if self.phase != "preview":
            return
        language = self.app.language
        detail = "\n".join(
            part
            for part in (
                t(
                    language,
                    "uninstall_preview_command_fmt",
                    self.plan.command_line,
                ),
                "" if self.elevated else t(language, "uninstall_preview_admin_warning"),
                t(language, "uninstall_preview_restore"),
                t(language, "uninstall_system_warning")
                if self.system_component
                else "",
            )
            if part
        )
        self.app.push_screen(
            ConfirmScreen(
                language,
                t(language, "uninstall_confirm_title"),
                t(language, "uninstall_confirm_msg_fmt", self.plan.name),
                t(language, "uninstall_run_button"),
                detail=detail,
                ack_label=t(language, "uninstall_system_ack")
                if self.system_component
                else None,
                danger=True,
            ),
            self._after_confirm,
        )

    def _after_confirm(self, confirmed: bool | None) -> None:
        if not confirmed or self.phase != "preview":
            return
        self._begin_restore()

    # -- restore point ---------------------------------------------------

    def _begin_restore(self) -> None:
        self.phase = "restore"
        self._sync_actions()
        self.query_one("#uninstall-title", Static).update(
            Text(t(self.app.language, "uninstall_restore_title"), style="bold")
        )
        self._set_status(
            [Text(t(self.app.language, "uninstall_restore_status"))]
        )
        self._restore_worker()

    @work(
        thread=True,
        exclusive=True,
        group="fc-uninstall",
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
            self._begin_run()
            return
        self.query_one("#uninstall-status", Static).update(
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
            self._show_cancelled()
            return
        self._begin_run()

    # -- execution -------------------------------------------------------

    def _begin_run(self) -> None:
        self.phase = "running"
        self.executed = True
        self._sync_actions()
        self.query_one("#uninstall-title", Static).update(
            Text(t(self.app.language, "uninstall_running_title"), style="bold")
        )
        self._set_status([Text(t(self.app.language, "uninstall_running_status"))])
        self._run_worker(self.plan, self.environment.system_api(), self.timeout)

    @work(
        thread=True,
        exclusive=True,
        group="fc-uninstall",
        exit_on_error=False,
    )
    def _run_worker(
        self, plan: UninstallPlan, api: SystemApi, timeout: float
    ) -> None:
        """Execute with snapshots captured on the main thread."""
        try:
            outcome = execute_plan(plan, api, timeout=timeout)
        except Exception as exc:  # noqa: BLE001 - report a broken run honestly
            outcome = UninstallOutcome(
                ok=False, error=str(exc) or exc.__class__.__name__
            )
        self._thread_call(self._outcome_finished, outcome)

    def _outcome_finished(self, outcome: UninstallOutcome) -> None:
        if not self.is_mounted:
            return
        self.outcome = outcome
        self.phase = "done"
        self._sync_actions()
        if not outcome.ok:
            title_key = "uninstall_failed_title"
            title_style = "bold red"
        elif outcome.reboot_initiated:
            title_key = "uninstall_reboot_initiated_title"
            title_style = "bold yellow"
        elif outcome.reboot_required:
            title_key = "uninstall_reboot_title"
            title_style = "bold yellow"
        else:
            title_key = "uninstall_done_title"
            title_style = "bold"
        self.query_one("#uninstall-title", Static).update(
            Text(t(self.app.language, title_key), style=title_style)
        )
        self._set_status(self._result_lines(outcome))
        self.query_one("#uninstall-output", Static).update(
            self._output_text(outcome)
        )
        self.query_one("#uninstall-output", Static).display = True
        self.query_one("#uninstall-back", Button).focus()

    def _result_lines(self, outcome: UninstallOutcome) -> list[Text]:
        language = self.app.language
        lines: list[Text] = []
        if self.restore_result is not None:
            if self.restore_result.ok:
                lines.append(Text(t(language, "exec_restore_ok"), style="green"))
            else:
                lines.append(
                    Text(
                        t(language, "exec_restore_fail") + ": "
                        + self.restore_result.message,
                        style="bold red",
                    )
                )
        if outcome.error:
            lines.append(
                Text(t(language, "uninstall_error_fmt", outcome.error), style="red")
            )
            if outcome.elevation_required:
                lines.append(
                    Text(
                        t(language, "uninstall_elevation_required"),
                        style="bold yellow",
                    )
                )
            return lines

        if outcome.exit_code is None:
            lines.append(Text(t(language, "uninstall_exit_unknown")))
        else:
            lines.append(
                Text(
                    t(language, "uninstall_exit_fmt", outcome.exit_code),
                    style="bold"
                    if outcome.exit_code not in SUCCESS_EXIT_CODES
                    else "",
                )
            )

        if outcome.reboot_required:
            lines.append(
                Text(
                    t(
                        language,
                        "uninstall_reboot_initiated_note"
                        if outcome.reboot_initiated
                        else "uninstall_reboot_note",
                    ),
                    style="bold yellow",
                )
            )
        elif outcome.exit_code not in SUCCESS_EXIT_CODES:
            lines.append(Text(t(language, "uninstall_exit_note"), style="dim"))

        if outcome.registry_check_error:
            lines.append(
                Text(t(language, "uninstall_registry_unknown"), style="yellow")
            )
            lines.append(
                Text(
                    t(
                        language,
                        "uninstall_registry_check_error_fmt",
                        outcome.registry_check_error,
                    ),
                    style="yellow",
                )
            )
        elif outcome.still_registered is True:
            lines.append(
                Text(t(language, "uninstall_registry_present"), style="bold yellow")
            )
            lines.append(
                Text(
                    t(
                        language,
                        "uninstall_registry_pending_reboot"
                        if outcome.reboot_required
                        else "uninstall_still_registered_note",
                    ),
                    style="yellow",
                )
            )
        elif outcome.still_registered is False:
            lines.append(
                Text(t(language, "uninstall_registry_gone"), style="green")
            )
        else:
            lines.append(Text(t(language, "uninstall_registry_unknown")))
        return lines

    def _output_text(self, outcome: UninstallOutcome) -> Text:
        language = self.app.language
        body = Text()
        if outcome.stderr.strip():
            body.append(t(language, "uninstall_stderr_title") + "\n", style="bold red")
            body.append(_tail(outcome.stderr) + "\n", style="dim")
        if outcome.stdout.strip():
            body.append(t(language, "uninstall_stdout_title") + "\n", style="bold")
            body.append(_tail(outcome.stdout) + "\n", style="dim")
        return body

    def _show_cancelled(self) -> None:
        language = self.app.language
        self.phase = "cancelled"
        self._sync_actions()
        self.query_one("#uninstall-title", Static).update(
            Text(t(language, "uninstall_cancelled_title"), style="bold")
        )
        self._set_status(
            [Text(t(language, "uninstall_restore_cancelled"), style="yellow")]
        )
        self.query_one("#uninstall-output", Static).display = False
        self.query_one("#uninstall-back", Button).focus()

    # -- shared UI -------------------------------------------------------

    def _set_status(self, lines: list[Text]) -> None:
        self.query_one("#uninstall-status", Static).update(
            Text("\n").join(lines)
        )

    def _sync_actions(self) -> None:
        language = self.app.language
        back = self.query_one("#uninstall-back", Button)
        scan = self.query_one("#uninstall-scan", Button)
        run = self.query_one("#uninstall-run", Button)
        footer = self.query_one("#uninstall-footer", Static)

        back.label = t(language, "back")
        scan.label = t(language, "leftovers_scan_button")
        run.label = t(language, "uninstall_run_button")

        if self.phase == "preview":
            back.display = True
            scan.display = False
            run.display = True
            footer.update(
                Text(t(language, "uninstall_preview_hint"), style="dim")
            )
            return
        if self.phase in ("restore", "running"):
            back.display = False
            scan.display = False
            run.display = False
            self.set_focus(None)
            footer.update(Text(t(language, "uninstall_wait_hint"), style="dim"))
            return
        back.display = True
        scan.display = self.executed
        run.display = False
        footer.update(
            Text(
                t(
                    language,
                    "uninstall_done_scan_hint"
                    if self.executed
                    else "uninstall_done_hint",
                ),
                style="dim",
            )
        )

    def _thread_call(self, callback, *args) -> None:
        try:
            self.app.call_from_thread(callback, *args)
        except RuntimeError:
            pass

    def on_button_pressed(self, event: Button.Pressed) -> None:
        if event.button.id == "uninstall-run" and self.phase == "preview":
            self._confirm()
        elif event.button.id == "uninstall-scan":
            self.action_scan_leftovers()
        elif event.button.id == "uninstall-back" and self.phase not in (
            "restore",
            "running",
        ):
            self.action_back()

    def action_scan_leftovers(self) -> None:
        if self.phase != "done" or not self.executed:
            return
        self.app.push_screen(
            LeftoversScreen(
                self.environment,
                self.plan,
                elevated=self.elevated,
                restore_points=self.restore_points,
                backup_dir=self.app.report_dir / "registry-backups",
            )
        )

    def on_screen_resume(self) -> None:
        for button in self.query(Button):
            button.remove_class("-active")

    def action_back(self) -> None:
        if self.phase in ("restore", "running"):
            self.notify(
                t(self.app.language, "uninstall_wait_hint"),
                severity="warning",
            )
            return
        self.dismiss(self.executed)

    def action_help(self) -> None:
        self.app.push_screen(HelpScreen(self.app.language))


def _tail(text: str, limit: int = _OUTPUT_LINES) -> str:
    lines = [" ".join(line.split()) for line in text.splitlines() if line.strip()]
    clipped = [
        line if len(line) <= _OUTPUT_WIDTH else line[:_OUTPUT_WIDTH] + "..."
        for line in lines[-limit:]
    ]
    return "\n".join(clipped)
