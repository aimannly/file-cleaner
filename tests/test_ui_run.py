from __future__ import annotations

import asyncio
import json
import threading
from collections.abc import Awaitable, Callable
from datetime import datetime
from pathlib import Path

import pytest
from textual.pilot import Pilot
from textual.screen import ModalScreen
from textual.widgets import Button, Checkbox, Input, Static

from filecleaner.engine import Environment, ProgressEvent
from filecleaner.models import Outcome, RunMode, RunReport
from filecleaner.restore import RestorePointProvider, RestorePointResult
from filecleaner.ui import run as run_module
from filecleaner.ui.app import FileCleanerApp
from filecleaner.ui.dialogs import (
    ActiveConfirmScreen,
    AdvancedConsentScreen,
    RestoreFailedScreen,
)
from filecleaner.ui.guard import TooSmallScreen
from filecleaner.ui.main import MainScreen
from filecleaner.ui.run import RunScreen
from filecleaner.ui.spinner import SPINNER_FRAMES, Spinner
from tests.support import FakeRestorePoints, FakeServices, FakeSystem
from tests.support import plain as _plain
from tests.support import settle as _settle

Scenario = Callable[[FileCleanerApp, Pilot], Awaitable[None]]


class BlockingRestorePoints:
    """Restore provider that waits until the test releases it."""

    def __init__(self) -> None:
        self.started = threading.Event()
        self.release = threading.Event()
        self.calls = 0

    def create(self) -> RestorePointResult:
        self.calls += 1
        self.started.set()
        if not self.release.wait(timeout=5):
            return RestorePointResult(False, "timed out")
        return RestorePointResult(True, "restore point created")


class OpaqueScreen(ModalScreen[None]):
    """Opaque modal used to hide the run screen without unmounting it."""

    DEFAULT_CSS = """
    OpaqueScreen {
        background: $background;
    }
    """


async def _run_app(
    tmp_path: Path,
    scenario: Scenario,
    *,
    restore_points: RestorePointProvider | None = None,
    report_dir: Path | None = None,
) -> None:
    app = FileCleanerApp(
        prefs_path=tmp_path / "prefs.json",
        report_dir=report_dir or tmp_path / "reports",
        environment=Environment(
            services=FakeServices(),
            system=FakeSystem(),
        ),
        restore_points=restore_points or FakeRestorePoints(),
    )
    async with app.run_test(size=(100, 30)) as pilot:
        app.animation_level = "full"
        await pilot.pause()
        await scenario(app, pilot)


def _add_selection(app: FileCleanerApp, *option_ids: str) -> None:
    screen = app.screen
    assert isinstance(screen, MainScreen)
    for option_id in option_ids:
        screen.selection.add(option_id)


async def _open_run(app: FileCleanerApp, pilot: Pilot, key: str) -> RunScreen:
    await pilot.press(key)
    await pilot.pause()
    screen = app.screen
    assert isinstance(screen, RunScreen)
    return screen


async def _start_run(app: FileCleanerApp, pilot: Pilot, key: str) -> RunScreen:
    screen = await _open_run(app, pilot, key)
    await pilot.press("enter")
    await pilot.pause()
    return screen


async def _confirm_active(app: FileCleanerApp, pilot: Pilot) -> None:
    modal = app.screen
    assert isinstance(modal, ActiveConfirmScreen)
    checkbox = modal.query_one("#confirm-ack", Checkbox)
    continue_button = modal.query_one("#confirm-continue", Button)
    assert continue_button.disabled
    checkbox.value = True
    await pilot.pause()
    assert not continue_button.disabled
    await pilot.click("#confirm-continue")
    await pilot.pause()


def test_dry_run_shows_summary_and_writes_reports(tmp_path: Path) -> None:
    restore = FakeRestorePoints()
    report_dir = tmp_path / "reports"

    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        _add_selection(app, "flush_dns")
        run = await _open_run(app, pilot, "d")

        summary = _plain(run.query_one("#run-summary", Static))
        assert "DRY-RUN" in summary
        assert "DNS Resolver Cache" in summary
        assert str(report_dir) in summary
        assert "Belum ada" not in summary

        await pilot.press("enter")
        await pilot.pause()
        await _settle(app, pilot)
        assert run.phase == "done"
        assert run.report is not None
        assert run.report.mode is RunMode.DRY
        assert run.report.count(Outcome.DRY) == 1
        assert restore.calls == 0

        title = _plain(run.query_one("#run-title", Static))
        result = _plain(run.query_one("#run-summary", Static))
        assert title == "SIMULASI SELESAI"
        assert "Disimulasikan: 1" in result
        assert "Potensi ruang" in result
        assert "Restore point dilewati" in result

        files = tuple(report_dir.iterdir())
        assert {path.suffix for path in files} == {".txt", ".json", ".csv", ".html"}
        payload = json.loads(
            next(path for path in files if path.suffix == ".json").read_text(
                encoding="utf-8"
            )
        )
        assert payload["mode"] == "dry"
        assert payload["totals"]["options"] == 1
        assert payload["totals"]["dry"] == 1

    asyncio.run(_run_app(tmp_path, scenario, restore_points=restore))


def test_real_run_requires_active_confirmation(tmp_path: Path) -> None:
    restore = FakeRestorePoints()
    report_dir = tmp_path / "reports"

    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        _add_selection(app, "flush_dns")
        run = await _start_run(app, pilot, "r")

        modal = app.screen
        assert isinstance(modal, ActiveConfirmScreen)
        await pilot.press("escape")
        await pilot.pause()
        assert app.screen is run
        assert run.phase == "summary"
        assert restore.calls == 0
        assert not report_dir.exists()

        await pilot.press("enter")
        await pilot.pause()
        await _confirm_active(app, pilot)
        await _settle(app, pilot)

        assert restore.calls == 1
        assert run.phase == "done"
        assert run.report is not None
        assert run.report.mode is RunMode.REAL
        assert run.report.count(Outcome.OK) == 1
        result = _plain(run.query_one("#run-summary", Static))
        assert "Berhasil: 1" in result
        assert "Ruang dibebaskan" in result
        assert "Restore point berhasil dibuat" in result
        assert report_dir.is_dir()

    asyncio.run(_run_app(tmp_path, scenario, restore_points=restore))


def test_reenter_after_cancel_ignores_stale_button_flash(tmp_path: Path) -> None:
    """Esc then Enter must reopen the dialog even while the flash lingers.

    Textual's Button ignores activation while its cosmetic ``-active`` class is
    still set. A long flash reproduces the race that used to swallow the
    second Enter.
    """

    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        _add_selection(app, "flush_dns")
        run = await _open_run(app, pilot, "r")
        start = run.query_one("#run-start", Button)
        # Keep the cosmetic flash alive across the whole scenario so the stale
        # ``-active`` class is still set when Enter is pressed the second time.
        start.active_effect_duration = 5.0

        await pilot.press("enter")
        await pilot.pause()
        assert isinstance(app.screen, ActiveConfirmScreen)
        await pilot.press("escape")
        await pilot.pause()
        assert app.screen is run
        assert not start.has_class("-active")

        await pilot.press("enter")
        await pilot.pause()
        assert isinstance(app.screen, ActiveConfirmScreen)

    asyncio.run(_run_app(tmp_path, scenario))


def test_advanced_options_require_typed_confirmation(tmp_path: Path) -> None:
    restore = FakeRestorePoints()

    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        _add_selection(app, "recycle_bin")
        run = await _start_run(app, pilot, "r")

        modal = app.screen
        assert isinstance(modal, AdvancedConsentScreen)
        input_widget = modal.query_one("#advanced-input", Input)
        input_widget.value = "WRONG"
        await pilot.press("enter")
        await pilot.pause()
        assert app.screen is modal
        error = _plain(modal.query_one("#advanced-error", Static))
        assert "LANJUT" in error

        input_widget.value = "LANJUT"
        await pilot.press("enter")
        await pilot.pause()
        assert isinstance(app.screen, ActiveConfirmScreen)

        await pilot.press("escape")
        await pilot.pause()
        assert app.screen is run
        assert run.phase == "summary"
        assert restore.calls == 0

    asyncio.run(_run_app(tmp_path, scenario, restore_points=restore))


def test_restore_failure_cancel_blocks_cleanup(tmp_path: Path) -> None:
    restore = FakeRestorePoints(fail=True, message="Access denied")

    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        _add_selection(app, "flush_dns")
        run = await _start_run(app, pilot, "r")
        await _confirm_active(app, pilot)
        await _settle(app, pilot)

        modal = app.screen
        assert isinstance(modal, RestoreFailedScreen)
        detail = _plain(modal.query_one("#restore-detail", Static))
        assert "Access denied" in detail
        continue_button = modal.query_one("#restore-continue", Button)
        assert continue_button.disabled

        await pilot.press("escape")
        await pilot.pause()
        assert app.screen is run
        assert run.phase == "summary"
        assert run.report is None
        assert not (tmp_path / "reports").exists()

    asyncio.run(_run_app(tmp_path, scenario, restore_points=restore))


def test_restore_failure_can_continue_with_acknowledgement(
    tmp_path: Path,
) -> None:
    restore = FakeRestorePoints(fail=True, message="Access denied")

    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        _add_selection(app, "flush_dns")
        run = await _start_run(app, pilot, "r")
        await _confirm_active(app, pilot)
        await _settle(app, pilot)

        modal = app.screen
        assert isinstance(modal, RestoreFailedScreen)
        checkbox = modal.query_one("#restore-ack", Checkbox)
        continue_button = modal.query_one("#restore-continue", Button)
        assert continue_button.disabled
        checkbox.value = True
        await pilot.pause()
        assert not continue_button.disabled
        await pilot.click("#restore-continue")
        await _settle(app, pilot)

        assert restore.calls == 1
        assert run.phase == "done"
        assert run.report is not None
        assert run.report.count(Outcome.OK) == 1
        result = _plain(run.query_one("#run-summary", Static))
        assert "Restore point gagal dibuat" in result
        assert "Access denied" in result

        report_dir = tmp_path / "reports"
        payload_path = next(report_dir.glob("*.json"))
        payload = json.loads(payload_path.read_text(encoding="utf-8"))
        assert payload["warnings"]
        assert "Restore point gagal dibuat" in payload["warnings"][0]

    asyncio.run(_run_app(tmp_path, scenario, restore_points=restore))


def test_report_write_failure_does_not_hide_results(tmp_path: Path) -> None:
    blocked = tmp_path / "reports"
    blocked.write_text("not a directory", encoding="utf-8")

    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        _add_selection(app, "flush_dns")
        run = await _start_run(app, pilot, "d")
        await _settle(app, pilot)

        assert run.phase == "done"
        assert run.report is not None
        assert run.report_error is not None
        result = _plain(run.query_one("#run-summary", Static))
        assert "Laporan gagal ditulis" in result
        assert run.report_paths == ()

    asyncio.run(
        _run_app(tmp_path, scenario, report_dir=blocked)
    )


def test_worker_failure_is_reported_honestly(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    def boom(*args: object, **kwargs: object) -> None:
        raise RuntimeError("boom")

    monkeypatch.setattr("filecleaner.ui.run.run_plan", boom)

    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        _add_selection(app, "flush_dns")
        run = await _start_run(app, pilot, "d")
        await _settle(app, pilot)

        assert run.phase == "error"
        assert run.report is None
        title = _plain(run.query_one("#run-title", Static))
        body = _plain(run.query_one("#run-summary", Static))
        assert title == "EKSEKUSI GAGAL"
        assert "boom" in body

    asyncio.run(_run_app(tmp_path, scenario))


def test_escape_from_summary_returns_to_main(tmp_path: Path) -> None:
    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        _add_selection(app, "flush_dns")
        await pilot.press("d")
        await pilot.pause()
        assert isinstance(app.screen, RunScreen)
        await pilot.press("escape")
        await pilot.pause()
        assert isinstance(app.screen, MainScreen)

    asyncio.run(_run_app(tmp_path, scenario))


def test_quit_is_blocked_when_a_modal_covers_a_running_screen(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        _add_selection(app, "flush_dns")
        run = await _open_run(app, pilot, "d")
        run.phase = "running"
        app.push_screen(OpaqueScreen())
        await pilot.pause()
        assert isinstance(app.screen, OpaqueScreen)

        exits: list[object] = []
        monkeypatch.setattr(
            app, "exit", lambda *args, **kwargs: exits.append(args)
        )
        app.action_quit()
        await pilot.pause()

        assert exits == []

    asyncio.run(_run_app(tmp_path, scenario))


def test_small_terminal_overlay_does_not_drop_run_result(
    tmp_path: Path,
) -> None:
    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        _add_selection(app, "flush_dns")
        run = await _open_run(app, pilot, "d")

        app.push_screen(OpaqueScreen())
        await pilot.pause()
        await pilot.resize_terminal(50, 16)
        await pilot.pause()
        assert isinstance(app.screen, TooSmallScreen)
        assert run.is_mounted
        assert not run.is_current

        now = datetime.now()
        report = RunReport(
            mode=RunMode.DRY,
            started_at=now,
            finished_at=now,
            options=(),
        )
        run._cleanup_finished(report, (), None)

        assert run.phase == "done"
        assert run.report is report

        await pilot.resize_terminal(100, 30)
        await pilot.pause()
        assert isinstance(app.screen, OpaqueScreen)
        app.pop_screen()
        await pilot.pause()
        assert isinstance(app.screen, RunScreen)
        assert "SIMULASI SELESAI" in _plain(
            run.query_one("#run-title", Static)
        )

    asyncio.run(_run_app(tmp_path, scenario))


def test_unmounted_run_screen_ignores_late_worker_callbacks(tmp_path: Path) -> None:
    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        _add_selection(app, "flush_dns")
        run = await _open_run(app, pilot, "d")
        await pilot.press("escape")
        await pilot.pause()
        assert isinstance(app.screen, MainScreen)
        assert not run.is_current

        def fail(*args: object, **kwargs: object) -> None:
            raise AssertionError("unmounted screen was touched")

        run.query_one = fail
        run._render_error = fail
        run._progress_update(ProgressEvent(1, 2, "user_temp"))
        run._cleanup_failed("late failure")

    asyncio.run(_run_app(tmp_path, scenario))


def test_real_run_without_selection_stays_on_main(tmp_path: Path) -> None:
    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        await pilot.press("r")
        await pilot.pause()
        assert isinstance(app.screen, MainScreen)

    asyncio.run(_run_app(tmp_path, scenario))


def test_loading_indicator_hidden_on_summary(tmp_path: Path) -> None:
    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        _add_selection(app, "flush_dns")
        run = await _open_run(app, pilot, "d")
        spinner = run.query_one("#run-spinner", Spinner)
        assert not run.query_one("#run-activity").display
        assert not spinner.running
        assert _plain(spinner) == SPINNER_FRAMES[0]

    asyncio.run(_run_app(tmp_path, scenario))


def test_loading_indicator_shown_during_restore(tmp_path: Path) -> None:
    restore = BlockingRestorePoints()

    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        _add_selection(app, "flush_dns")
        run = await _start_run(app, pilot, "r")
        await _confirm_active(app, pilot)
        for _ in range(200):
            if restore.started.is_set():
                break
            await pilot.pause()
            await asyncio.sleep(0.01)
        assert restore.started.is_set()
        assert run.phase == "restore"
        activity = run.query_one("#run-activity")
        spinner = run.query_one("#run-spinner", Spinner)
        assert activity.display
        assert spinner.running
        for _ in range(30):
            if _plain(spinner) != SPINNER_FRAMES[0]:
                break
            await pilot.pause()
            await asyncio.sleep(0.01)
        assert _plain(spinner) in SPINNER_FRAMES[1:]
        restore.release.set()
        for _ in range(300):
            if run.phase == "done":
                break
            await pilot.pause()
            await asyncio.sleep(0.01)
        assert run.phase == "done"
        await pilot.pause()
        assert not activity.display
        assert not spinner.running
        assert _plain(spinner) == SPINNER_FRAMES[0]

    asyncio.run(_run_app(tmp_path, scenario, restore_points=restore))


def test_loading_indicator_shown_during_cleanup(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    started = threading.Event()
    release = threading.Event()
    real_run_plan = run_module.run_plan

    def blocking_run_plan(*args: object, **kwargs: object):
        started.set()
        if not release.wait(timeout=5):
            raise RuntimeError("timed out")
        return real_run_plan(*args, **kwargs)

    monkeypatch.setattr("filecleaner.ui.run.run_plan", blocking_run_plan)

    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        _add_selection(app, "flush_dns")
        run = await _start_run(app, pilot, "d")
        for _ in range(200):
            if started.is_set():
                break
            await pilot.pause()
            await asyncio.sleep(0.01)
        assert started.is_set()
        assert run.phase == "running"
        activity = run.query_one("#run-activity")
        spinner = run.query_one("#run-spinner", Spinner)
        assert activity.display
        assert spinner.running
        for _ in range(30):
            if _plain(spinner) != SPINNER_FRAMES[0]:
                break
            await pilot.pause()
            await asyncio.sleep(0.01)
        assert _plain(spinner) in SPINNER_FRAMES[1:]
        release.set()
        await _settle(app, pilot)
        assert run.phase == "done"
        assert not activity.display
        assert not spinner.running

    asyncio.run(_run_app(tmp_path, scenario))


def test_spinner_stops_while_restore_failure_modal_is_open(tmp_path: Path) -> None:
    restore = FakeRestorePoints(fail=True, message="Access denied")

    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        _add_selection(app, "flush_dns")
        run = await _start_run(app, pilot, "r")
        await _confirm_active(app, pilot)
        await _settle(app, pilot)

        assert isinstance(app.screen, RestoreFailedScreen)
        spinner = run.query_one("#run-spinner", Spinner)
        assert not spinner.running
        await asyncio.sleep(0.35)
        await pilot.pause()
        assert _plain(spinner) == SPINNER_FRAMES[0]

        await pilot.press("escape")
        await pilot.pause()
        assert app.screen is run
        assert run.phase == "summary"
        assert not run.query_one("#run-activity").display
        assert not spinner.running

    asyncio.run(_run_app(tmp_path, scenario, restore_points=restore))
