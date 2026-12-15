from __future__ import annotations

import asyncio
from collections.abc import Awaitable, Callable
from pathlib import Path

from rich.text import Text
from textual.pilot import Pilot
from textual.widgets import Checkbox, OptionList, Static

from filecleaner.engine import Environment
from filecleaner.system import (
    AppxEntry,
    AppxScan,
    CommandResult,
    UninstallEntry,
    UninstallScan,
)
from filecleaner.ui.app import FileCleanerApp
from filecleaner.ui.dialogs import ConfirmScreen, RestoreFailedScreen
from filecleaner.ui.programs import ProgramsScreen
from filecleaner.ui.uninstall import UninstallScreen
from tests.support import FakeRestorePoints, FakeServices, FakeSystem

Scenario = Callable[[FileCleanerApp, Pilot], Awaitable[None]]


def _entry(name: str, *, arch: str = "64", **values: object) -> UninstallEntry:
    return UninstallEntry(
        key=(
            r"HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall"
            f"\\{{{name}}}"
        ),
        hive="HKLM",
        arch=arch,
        values={"DisplayName": name, **values},
    )


def _fake_system() -> FakeSystem:
    fake = FakeSystem()
    fake.uninstall_scan = UninstallScan(
        entries=(
            _entry(
                "Alpha App",
                DisplayVersion="1.0",
                Publisher="Alpha Corp",
                UninstallString=r'"C:\Program Files\Alpha\unins000.exe" /S',
            ),
            _entry(
                "Beta Tool",
                DisplayVersion="2.1",
                Publisher="Beta Corp",
                UninstallString=r'"C:\Program Files\Beta\unins000.exe" /S',
            ),
        )
    )
    fake.appx_scan = AppxScan(
        entries=(
            AppxEntry(
                name="Microsoft.Zeta",
                package_full_name="Microsoft.Zeta_1.0_x64__abc",
                version="1.0.0.0",
                publisher="CN=Microsoft",
            ),
        )
    )
    return fake


async def _run_app(
    tmp_path: Path,
    scenario: Scenario,
    fake: FakeSystem,
    restore: FakeRestorePoints,
) -> None:
    app = FileCleanerApp(
        prefs_path=tmp_path / "prefs.json",
        report_dir=tmp_path / "reports",
        environment=Environment(
            services=FakeServices(),
            system=fake,
        ),
        restore_points=restore,
    )
    async with app.run_test(size=(100, 30)) as pilot:
        await pilot.pause()
        await scenario(app, pilot)


def _plain(widget: Static) -> str:
    content = widget.content
    if isinstance(content, Text):
        return content.plain
    return str(content)


async def _settle(app: FileCleanerApp, pilot: Pilot) -> None:
    for _ in range(100):
        if not app.workers:
            await pilot.pause()
            return
        await app.workers.wait_for_complete()
        await pilot.pause()
    raise AssertionError("workers did not finish")


async def _open_programs(
    app: FileCleanerApp, pilot: Pilot
) -> ProgramsScreen:
    await pilot.press("u")
    await pilot.pause()
    screen = app.screen
    assert isinstance(screen, ProgramsScreen)
    await _settle(app, pilot)
    return screen


async def _open_preview(
    app: FileCleanerApp, pilot: Pilot, index: int = 0
) -> UninstallScreen:
    await _open_programs(app, pilot)
    list_view = app.screen.query_one("#programs", OptionList)
    list_view.highlighted = index
    await pilot.pause()
    await pilot.press("enter")
    await pilot.pause()
    screen = app.screen
    assert isinstance(screen, UninstallScreen)
    return screen


async def _confirm_run(pilot: Pilot) -> ConfirmScreen:
    await pilot.click("#uninstall-run")
    await pilot.pause()
    modal = pilot.app.screen
    assert isinstance(modal, ConfirmScreen)
    return modal


async def _run_and_settle(
    app: FileCleanerApp, pilot: Pilot
) -> None:
    await _confirm_run(pilot)
    await pilot.click("#info-ok")
    await pilot.pause()
    await _settle(app, pilot)


def test_uninstall_preview_shows_validated_command_without_running(
    tmp_path: Path,
) -> None:
    fake = _fake_system()
    restore = FakeRestorePoints()

    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        screen = await _open_preview(app, pilot)
        command = _plain(screen.query_one("#uninstall-command", Static))
        status = _plain(screen.query_one("#uninstall-status", Static))

        assert screen.phase == "preview"
        assert "UNINSTALL" in _plain(screen.query_one("#uninstall-title", Static))
        assert "Alpha App" in _plain(screen.query_one("#uninstall-subtitle", Static))
        assert r"C:\Program Files\Alpha\unins000.exe" in command
        assert "/S" in command
        assert "Non-admin" in status
        assert "HKLM" in status
        assert "Restore point" in status
        assert "dry-run" in status
        assert fake.captured_commands == []
        assert fake.commands == []
        assert restore.calls == 0

        await pilot.press("escape")
        await pilot.pause()
        assert isinstance(app.screen, ProgramsScreen)

    asyncio.run(_run_app(tmp_path, scenario, fake, restore))


def test_uninstall_preview_shows_admin_privileges(
    tmp_path: Path,
) -> None:
    fake = _fake_system()
    fake.elevated = True
    restore = FakeRestorePoints()

    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        screen = await _open_preview(app, pilot)
        status = _plain(screen.query_one("#uninstall-status", Static))

        assert "Administrator" in status
        assert "Non-admin" not in status
        assert "HKLM" not in status

    asyncio.run(_run_app(tmp_path, scenario, fake, restore))


def test_uninstall_confirmation_then_restore_and_execute(
    tmp_path: Path,
) -> None:
    fake = _fake_system()
    restore = FakeRestorePoints()

    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        await _open_preview(app, pilot)
        modal = await _confirm_run(pilot)

        assert "Alpha App" in str(modal.message_text)
        assert fake.captured_commands == []
        assert restore.calls == 0

        await pilot.click("#info-ok")
        await pilot.pause()
        await _settle(app, pilot)

        screen = app.screen
        assert isinstance(screen, UninstallScreen)
        assert restore.calls == 1
        assert fake.captured_commands == [
            (r"C:\Program Files\Alpha\unins000.exe", ("/S",))
        ]
        assert fake.commands == []
        assert "SELESAI" in _plain(
            screen.query_one("#uninstall-title", Static)
        )
        status = _plain(screen.query_one("#uninstall-status", Static))
        assert "Exit code: 0" in status
        assert "sudah hilang" in status

        await pilot.press("escape")
        await pilot.pause()
        await _settle(app, pilot)
        assert isinstance(app.screen, ProgramsScreen)
        assert fake.uninstall_reads == 2

    asyncio.run(_run_app(tmp_path, scenario, fake, restore))


def test_uninstall_system_component_requires_acknowledgement(
    tmp_path: Path,
) -> None:
    fake = FakeSystem()
    fake.uninstall_scan = UninstallScan(
        entries=(
            _entry(
                "Shared Runtime",
                SystemComponent=1,
                UninstallString=r'"C:\Shared\unins000.exe" /S',
            ),
        )
    )
    restore = FakeRestorePoints()

    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        screen = await _open_preview(app, pilot)
        status = _plain(screen.query_one("#uninstall-status", Static))
        assert "sistem" in status.lower()

        modal = await _confirm_run(pilot)
        ok_button = modal.query_one("#info-ok")
        assert ok_button.disabled

        await pilot.click("#info-ack")
        await pilot.pause()
        assert not ok_button.disabled

        await pilot.click("#info-ok")
        await pilot.pause()
        await _settle(app, pilot)
        assert fake.captured_commands == [
            (r"C:\Shared\unins000.exe", ("/S",))
        ]

    asyncio.run(_run_app(tmp_path, scenario, fake, restore))


def test_uninstall_restore_failure_can_cancel_before_running(
    tmp_path: Path,
) -> None:
    fake = _fake_system()
    restore = FakeRestorePoints(fail=True, message="service stopped")

    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        await _open_preview(app, pilot)
        await _confirm_run(pilot)
        await pilot.click("#info-ok")
        await pilot.pause()
        await _settle(app, pilot)

        modal = app.screen
        assert isinstance(modal, RestoreFailedScreen)
        assert "service stopped" in str(modal.message)

        await pilot.click("#restore-cancel")
        await pilot.pause()

        screen = app.screen
        assert isinstance(screen, UninstallScreen)
        assert screen.phase == "cancelled"
        assert "DIBATALKAN" in _plain(
            screen.query_one("#uninstall-title", Static)
        )
        assert fake.captured_commands == []
        assert restore.calls == 1

        await pilot.press("escape")
        await pilot.pause()
        await _settle(app, pilot)
        assert isinstance(app.screen, ProgramsScreen)
        assert fake.uninstall_reads == 1

    asyncio.run(_run_app(tmp_path, scenario, fake, restore))


def test_uninstall_restore_failure_can_continue_after_ack(
    tmp_path: Path,
) -> None:
    fake = _fake_system()
    restore = FakeRestorePoints(fail=True, message="service stopped")

    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        await _open_preview(app, pilot)
        await _confirm_run(pilot)
        await pilot.click("#info-ok")
        await pilot.pause()
        await _settle(app, pilot)

        assert isinstance(app.screen, RestoreFailedScreen)
        await pilot.click("#restore-ack")
        await pilot.pause()
        await pilot.click("#restore-continue")
        await pilot.pause()
        await _settle(app, pilot)

        screen = app.screen
        assert isinstance(screen, UninstallScreen)
        assert restore.calls == 1
        assert fake.captured_commands == [
            (r"C:\Program Files\Alpha\unins000.exe", ("/S",))
        ]
        status = _plain(screen.query_one("#uninstall-status", Static))
        assert "Gagal" in status or "gagal" in status
        assert "service stopped" in status
        assert "Exit code: 0" in status

    asyncio.run(_run_app(tmp_path, scenario, fake, restore))


def test_uninstall_reports_entry_that_survived_exit_zero(
    tmp_path: Path,
) -> None:
    fake = _fake_system()
    key = (
        r"HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\{Alpha App}"
    )
    fake.registry[key] = ("DisplayName",)
    restore = FakeRestorePoints()

    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        await _open_preview(app, pilot)
        await _run_and_settle(app, pilot)

        screen = app.screen
        assert isinstance(screen, UninstallScreen)
        assert "GAGAL" in _plain(
            screen.query_one("#uninstall-title", Static)
        )
        status = _plain(screen.query_one("#uninstall-status", Static))
        assert "Exit code: 0" in status
        assert "masih ada" in status
        assert "Exit code 0 tetapi" in status

    asyncio.run(_run_app(tmp_path, scenario, fake, restore))


def test_uninstall_reports_nonzero_exit_and_error_output(
    tmp_path: Path,
) -> None:
    fake = _fake_system()
    fake.capture_results[
        (r"C:\Program Files\Alpha\unins000.exe", ("/S",))
    ] = CommandResult(1603, "started\n", "fatal error during installation\n")
    restore = FakeRestorePoints()

    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        await _open_preview(app, pilot)
        await _run_and_settle(app, pilot)

        screen = app.screen
        assert isinstance(screen, UninstallScreen)
        status = _plain(screen.query_one("#uninstall-status", Static))
        output = _plain(screen.query_one("#uninstall-output", Static))
        assert "Exit code: 1603" in status
        assert "fatal error during installation" in output

    asyncio.run(_run_app(tmp_path, scenario, fake, restore))


def test_uninstall_appx_selection_is_deferred(
    tmp_path: Path,
) -> None:
    fake = _fake_system()
    restore = FakeRestorePoints()

    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        await _open_programs(app, pilot)
        list_view = app.screen.query_one("#programs", OptionList)
        list_view.highlighted = 2
        await pilot.pause()
        await pilot.press("enter")
        await pilot.pause()

        assert isinstance(app.screen, ProgramsScreen)
        assert fake.captured_commands == []

    asyncio.run(_run_app(tmp_path, scenario, fake, restore))


def test_uninstall_invalid_command_is_blocked_before_confirmation(
    tmp_path: Path,
) -> None:
    fake = FakeSystem()
    fake.uninstall_scan = UninstallScan(
        entries=(
            _entry(
                "Shell Host",
                UninstallString=r"cmd.exe /c C:\Alpha\uninstall.bat",
            ),
        )
    )
    restore = FakeRestorePoints()

    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        await _open_programs(app, pilot)
        list_view = app.screen.query_one("#programs", OptionList)
        list_view.highlighted = 0
        await pilot.pause()
        await pilot.press("enter")
        await pilot.pause()

        assert isinstance(app.screen, ProgramsScreen)
        assert fake.captured_commands == []

    asyncio.run(_run_app(tmp_path, scenario, fake, restore))


def test_uninstall_preview_normalizes_msi_command(tmp_path: Path) -> None:
    fake = FakeSystem()
    fake.uninstall_scan = UninstallScan(
        entries=(
            _entry(
                "Msi Program",
                UninstallString=(
                    "msiexec.exe /x {11111111-1111-1111-1111-111111111111}"
                ),
            ),
        )
    )
    restore = FakeRestorePoints()

    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        screen = await _open_preview(app, pilot)
        command = _plain(screen.query_one("#uninstall-command", Static))
        status = _plain(screen.query_one("#uninstall-status", Static))

        assert "msiexec.exe /x {11111111-1111-1111-1111-111111111111}" in command
        assert "MSI" in status

    asyncio.run(_run_app(tmp_path, scenario, fake, restore))

def test_uninstall_3010_reports_success_and_pending_reboot(
    tmp_path: Path,
) -> None:
    fake = _fake_system()
    key = (
        r"HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\{Alpha App}"
    )
    fake.registry[key] = ("DisplayName",)
    fake.capture_results[
        (r"C:\Program Files\Alpha\unins000.exe", ("/S",))
    ] = CommandResult(3010)
    restore = FakeRestorePoints()

    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        await _open_preview(app, pilot)
        await _run_and_settle(app, pilot)

        screen = app.screen
        assert isinstance(screen, UninstallScreen)
        assert screen.outcome is not None
        assert screen.outcome.ok is True
        assert screen.outcome.reboot_required is True
        title = _plain(screen.query_one("#uninstall-title", Static))
        status = _plain(screen.query_one("#uninstall-status", Static))
        assert "RESTART DIPERLUKAN" in title
        assert "GAGAL" not in title
        assert "Exit code: 3010" in status
        assert "restart" in status
        assert "masih ada" in status

    asyncio.run(_run_app(tmp_path, scenario, fake, restore))
