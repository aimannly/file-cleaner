from __future__ import annotations

import asyncio
from collections.abc import Awaitable, Callable
from dataclasses import replace
from pathlib import Path

from textual.pilot import Pilot
from textual.widgets import OptionList, Static

from filecleaner.engine import Environment
from filecleaner.system import UninstallEntry, UninstallScan
from filecleaner.ui.app import FileCleanerApp
from filecleaner.ui.dialogs import ConfirmScreen, RestoreFailedScreen
from filecleaner.ui.leftovers import LeftoversScreen
from filecleaner.ui.uninstall import UninstallScreen
from filecleaner.uninstall import UninstallPlan
from tests.support import FakeRestorePoints, FakeServices, FakeSystem
from tests.support import ack_confirm as _ack_confirm
from tests.support import plain as _plain
from tests.support import settle as _settle

Scenario = Callable[[FileCleanerApp, Pilot], Awaitable[None]]

HKLM = r"HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall"


def _plan(install: Path, key: str = "") -> UninstallPlan:
    return UninstallPlan(
        program_id="alpha-app",
        name="Alpha App",
        file=str(install / "unins000.exe"),
        args=("/S",),
        registry_key=key,
        install_location=str(install),
    )


async def _run_app(
    tmp_path: Path,
    scenario: Scenario,
    fake: FakeSystem,
    restore: FakeRestorePoints,
) -> None:
    app = FileCleanerApp(
        prefs_path=tmp_path / "prefs.json",
        report_dir=tmp_path / "reports",
        environment=Environment(services=FakeServices(), system=fake),
        restore_points=restore,
    )
    async with app.run_test(size=(100, 34)) as pilot:
        await pilot.pause()
        await scenario(app, pilot)


async def _open_leftovers(
    app: FileCleanerApp,
    pilot: Pilot,
    fake: FakeSystem,
    restore: FakeRestorePoints,
    plan: UninstallPlan,
) -> LeftoversScreen:
    screen = LeftoversScreen(
        app.environment,
        plan,
        elevated=fake.elevated,
        restore_points=restore,
        backup_dir=app.report_dir / "registry-backups",
    )
    app.push_screen(screen)
    await pilot.pause()
    await _settle(app, pilot)
    return screen


def _leftover_copy(install: Path, key: str = "") -> tuple[Path, str]:
    install.mkdir(parents=True)
    (install / "app.exe").write_bytes(b"x" * 64)
    (install / "cache").mkdir()
    (install / "cache" / "data.bin").write_bytes(b"y" * 16)
    return install, key

async def _delete_settle(app: FileCleanerApp, pilot: Pilot) -> None:
    await pilot.press("d")
    await pilot.pause()
    await _ack_confirm(pilot)
    await _settle(app, pilot)


def test_leftover_scan_is_read_only_and_lists_items(tmp_path: Path) -> None:
    fake = FakeSystem()
    key = HKLM + r"\{Alpha App}"
    fake.registry[key] = ("DisplayName",)
    restore = FakeRestorePoints()
    install = tmp_path / "Vendor" / "Alpha"
    _leftover_copy(install, key)

    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        screen = await _open_leftovers(
            app, pilot, fake, restore, _plan(install, key)
        )

        assert screen.phase == "list"
        assert screen.scan is not None
        assert len(screen.scan.candidates) == 2
        kinds = {candidate.kind for candidate in screen.scan.candidates}
        assert kinds == {"path", "registry"}
        list_view = screen.query_one("#leftovers", OptionList)
        assert list_view.option_count == 2
        assert fake.registry_exports == []
        assert fake.registry_key_deletes == []
        assert install.exists()
        assert key in fake.registry

    asyncio.run(_run_app(tmp_path, scenario, fake, restore))


def test_leftover_toggle_and_shred_are_per_item(tmp_path: Path) -> None:
    fake = FakeSystem()
    restore = FakeRestorePoints()
    install = tmp_path / "Vendor" / "Alpha"
    _leftover_copy(install)

    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        screen = await _open_leftovers(
            app, pilot, fake, restore, _plan(install)
        )
        list_view = screen.query_one("#leftovers", OptionList)
        assert list_view.option_count == 1
        candidate_id = screen.scan.candidates[0].id

        await pilot.press("space")
        await pilot.pause()
        assert screen.selected == {candidate_id}

        await pilot.press("x")
        await pilot.pause()
        assert screen.shred == {candidate_id}
        row = str(list_view.get_option_at_index(0).prompt)
        assert "SHRED" in row

        await pilot.press("x")
        await pilot.pause()
        assert screen.shred == set()

        await pilot.press("space")
        await pilot.pause()
        assert screen.selected == set()
        assert screen.query_one("#leftovers-delete").disabled

    asyncio.run(_run_app(tmp_path, scenario, fake, restore))


def test_leftover_delete_requires_ack_then_restores_and_backs_up_registry(
    tmp_path: Path,
) -> None:
    fake = FakeSystem()
    key = HKLM + r"\{Alpha App}"
    fake.registry[key] = ("DisplayName",)
    restore = FakeRestorePoints()
    install = tmp_path / "Vendor" / "Alpha"
    _leftover_copy(install, key)

    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        screen = await _open_leftovers(
            app, pilot, fake, restore, _plan(install, key)
        )
        list_view = screen.query_one("#leftovers", OptionList)
        list_view.highlighted = 0
        await pilot.press("space")
        await pilot.pause()
        list_view.highlighted = 1
        await pilot.press("space")
        await pilot.pause()

        await pilot.press("d")
        await pilot.pause()
        modal = app.screen
        assert isinstance(modal, ConfirmScreen)
        assert modal.query_one("#info-ok").disabled
        assert fake.registry_exports == []
        assert install.exists()

        await pilot.click("#info-ack")
        await pilot.pause()
        await pilot.click("#info-ok")
        await pilot.pause()
        await _settle(app, pilot)

        assert restore.calls == 1
        assert not install.exists()
        assert key not in fake.registry
        assert fake.registry_key_deletes == [key]
        assert len(fake.registry_exports) == 1
        backup = Path(fake.registry_exports[0][1])
        assert backup.is_file()
        assert backup.parent == app.report_dir / "registry-backups"

        screen = app.screen
        assert isinstance(screen, LeftoversScreen)
        assert screen.phase == "done"
        assert "DIBERSIHKAN" in _plain(
            screen.query_one("#leftovers-title", Static)
        )
        status = _plain(screen.query_one("#leftovers-status", Static))
        assert "Backup:" in status
        assert str(install) in status

        await pilot.press("r")
        await pilot.pause()
        await _settle(app, pilot)

        screen = app.screen
        assert isinstance(screen, LeftoversScreen)
        assert screen.phase == "list"
        assert _plain(screen.query_one("#leftovers-title", Static)) == "SISA PROGRAM"
        assert not install.exists()

    asyncio.run(_run_app(tmp_path, scenario, fake, restore))


def test_leftover_backup_failure_aborts_before_any_delete(
    tmp_path: Path,
) -> None:
    fake = FakeSystem()
    key = HKLM + r"\{Alpha App}"
    fake.registry[key] = ("DisplayName",)
    fake.registry_export_errors[key] = RuntimeError("disk full")
    restore = FakeRestorePoints()
    install = tmp_path / "Vendor" / "Alpha"
    _leftover_copy(install, key)

    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        screen = await _open_leftovers(
            app, pilot, fake, restore, _plan(install, key)
        )
        list_view = screen.query_one("#leftovers", OptionList)
        list_view.highlighted = 0
        await pilot.press("space")
        await pilot.pause()
        list_view.highlighted = 1
        await pilot.press("space")
        await pilot.pause()

        await _delete_settle(app, pilot)

        screen = app.screen
        assert isinstance(screen, LeftoversScreen)
        assert screen.phase == "done"
        assert screen.cleanup is not None
        assert "disk full" in screen.cleanup.aborted
        assert install.exists()
        assert (install / "app.exe").exists()
        assert key in fake.registry
        assert fake.registry_key_deletes == []
        assert "DIBATALKAN" in _plain(
            screen.query_one("#leftovers-title", Static)
        )

    asyncio.run(_run_app(tmp_path, scenario, fake, restore))


def test_leftover_restore_failure_can_cancel_before_delete(
    tmp_path: Path,
) -> None:
    fake = FakeSystem()
    restore = FakeRestorePoints(fail=True, message="service stopped")
    install = tmp_path / "Vendor" / "Alpha"
    _leftover_copy(install)

    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        screen = await _open_leftovers(
            app, pilot, fake, restore, _plan(install)
        )
        await pilot.press("space")
        await pilot.pause()
        await pilot.press("d")
        await pilot.pause()
        await _ack_confirm(pilot)
        await _settle(app, pilot)

        modal = app.screen
        assert isinstance(modal, RestoreFailedScreen)
        assert "service stopped" in str(modal.message)
        await pilot.click("#restore-cancel")
        await pilot.pause()

        screen = app.screen
        assert isinstance(screen, LeftoversScreen)
        assert screen.phase == "cancelled"
        assert restore.calls == 1
        assert install.exists()
        assert "DIBATALKAN" in _plain(
            screen.query_one("#leftovers-title", Static)
        )

    asyncio.run(_run_app(tmp_path, scenario, fake, restore))


def test_leftover_shred_is_reported_as_best_effort(tmp_path: Path) -> None:
    fake = FakeSystem()
    restore = FakeRestorePoints()
    install = tmp_path / "Vendor" / "Alpha"
    _leftover_copy(install)

    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        screen = await _open_leftovers(
            app, pilot, fake, restore, _plan(install)
        )
        await pilot.press("space")
        await pilot.pause()
        await pilot.press("x")
        await pilot.pause()

        await _delete_settle(app, pilot)

        screen = app.screen
        assert isinstance(screen, LeftoversScreen)
        assert not install.exists()
        assert screen.cleanup is not None
        assert screen.cleanup.results[0].shredded is True
        status = _plain(screen.query_one("#leftovers-status", Static))
        assert "shred" in status.lower()

    asyncio.run(_run_app(tmp_path, scenario, fake, restore))


def test_leftover_shred_is_rejected_for_registry_items(tmp_path: Path) -> None:
    fake = FakeSystem()
    key = HKLM + r"\{Alpha App}"
    fake.registry[key] = ("DisplayName",)
    restore = FakeRestorePoints()

    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        screen = await _open_leftovers(
            app, pilot, fake, restore, _plan(tmp_path / "missing", key)
        )
        list_view = screen.query_one("#leftovers", OptionList)
        list_view.highlighted = 0
        await pilot.pause()
        await pilot.press("x")
        await pilot.pause()

        assert screen.shred == set()
        assert len(app._notifications) == 1

    asyncio.run(_run_app(tmp_path, scenario, fake, restore))


def test_uninstall_done_screen_opens_leftover_scan(tmp_path: Path) -> None:
    fake = FakeSystem()
    install = tmp_path / "Program Files" / "Alpha"
    _leftover_copy(install)
    key = HKLM + r"\{Alpha App}"
    fake.uninstall_scan = UninstallScan(
        entries=(
            UninstallEntry(
                key=key,
                hive="HKLM",
                arch="64",
                values={
                    "DisplayName": "Alpha App",
                    "DisplayVersion": "1.0",
                    "InstallLocation": str(install),
                    "UninstallString": f'"{install / "unins000.exe"}" /S',
                },
            ),
        )
    )
    restore = FakeRestorePoints()

    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        await pilot.press("u")
        await pilot.pause()
        await _settle(app, pilot)
        await pilot.press("enter")
        await pilot.pause()
        preview = app.screen
        assert isinstance(preview, UninstallScreen)
        assert preview.plan.install_location == str(install)

        await pilot.click("#uninstall-run")
        await pilot.pause()
        await pilot.click("#info-ok")
        await pilot.pause()
        await _settle(app, pilot)
        assert isinstance(app.screen, UninstallScreen)

        await pilot.press("l")
        await pilot.pause()
        await _settle(app, pilot)

        screen = app.screen
        assert isinstance(screen, LeftoversScreen)
        assert screen.scan is not None
        assert [candidate.kind for candidate in screen.scan.candidates] == ["path"]
        assert fake.registry_exports == []

    asyncio.run(_run_app(tmp_path, scenario, fake, restore))

def test_leftover_schedule_reboot_queues_files_without_deleting(
    tmp_path: Path,
) -> None:
    fake = FakeSystem()
    fake.elevated = True
    restore = FakeRestorePoints()
    install = tmp_path / "Vendor" / "Alpha"
    _leftover_copy(install)

    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        screen = await _open_leftovers(
            app, pilot, fake, restore, _plan(install)
        )
        candidate_id = screen.scan.candidates[0].id
        schedule_button = screen.query_one("#leftovers-schedule")
        assert schedule_button.disabled

        await pilot.press("space")
        await pilot.pause()
        assert not schedule_button.disabled

        await pilot.press("b")
        await pilot.pause()
        await _ack_confirm(pilot)
        await _settle(app, pilot)

        assert screen.phase == "scheduled"
        assert screen.schedule is not None
        assert set(fake.scheduled_deletes) == {
            str(install / "app.exe"),
            str(install / "cache" / "data.bin"),
        }
        assert install.exists()
        assert candidate_id in screen.scheduled
        assert screen.selected == set()
        assert "DIJADWALKAN" in _plain(
            screen.query_one("#leftovers-title", Static)
        )

    asyncio.run(_run_app(tmp_path, scenario, fake, restore))


def test_leftover_schedule_mixed_success_and_failure_is_partial(
    tmp_path: Path,
) -> None:
    fake = FakeSystem()
    fake.elevated = True
    restore = FakeRestorePoints()
    install = tmp_path / "Vendor" / "Alpha"
    other = tmp_path / "Vendor" / "Beta"
    _leftover_copy(install)
    _leftover_copy(other)
    plan = replace(_plan(install), file=str(other / "unins000.exe"))
    fake.schedule_errors[str(other / "app.exe")] = RuntimeError("denied")
    fake.schedule_errors[str(other / "cache" / "data.bin")] = RuntimeError(
        "denied"
    )

    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        screen = await _open_leftovers(app, pilot, fake, restore, plan)
        assert screen.scan is not None
        assert len(screen.scan.candidates) == 2

        await pilot.press("space")
        await pilot.pause()
        await pilot.press("down")
        await pilot.pause()
        await pilot.press("space")
        await pilot.pause()
        await pilot.press("b")
        await pilot.pause()
        await _ack_confirm(pilot)
        await _settle(app, pilot)

        assert screen.phase == "scheduled"
        assert set(fake.scheduled_deletes) == {
            str(install / "app.exe"),
            str(install / "cache" / "data.bin"),
        }
        assert "SEBAGIAN" in _plain(
            screen.query_one("#leftovers-title", Static)
        )

    asyncio.run(_run_app(tmp_path, scenario, fake, restore))
