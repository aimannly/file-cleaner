from __future__ import annotations

import asyncio
from collections.abc import Awaitable, Callable
from pathlib import Path

from textual.pilot import Pilot
from textual.widgets import Button, Input, OptionList, Static

from filecleaner.disk import DiskSpace
from filecleaner.engine import Environment
from filecleaner.prefs import SelectionProfile
from filecleaner.ui.app import FileCleanerApp
from filecleaner.ui.dialogs import ConfirmScreen
from filecleaner.ui.help import HelpScreen
from filecleaner.ui.main import MainScreen
from filecleaner.ui.profiles import ProfileNameScreen, ProfilesScreen
from filecleaner.ui.run import RunScreen
from tests.support import FakeRestorePoints, FakeServices, FakeSystem
from tests.support import plain as _plain
from tests.support import settle as _settle

Scenario = Callable[[FileCleanerApp, Pilot], Awaitable[None]]


def _disk_provider(path: str) -> DiskSpace:
    if path.startswith("D:"):
        return DiskSpace(200 * 1024**3, 50 * 1024**3, 150 * 1024**3, "D:")
    return DiskSpace(100 * 1024**3, 25 * 1024**3, 75 * 1024**3, "C:")


def _make_app(
    tmp_path: Path,
    *,
    disk_provider=_disk_provider,
    open_folder=None,
) -> FileCleanerApp:
    return FileCleanerApp(
        prefs_path=tmp_path / "prefs.json",
        report_dir=tmp_path / "reports",
        environment=Environment(services=FakeServices(), system=FakeSystem()),
        restore_points=FakeRestorePoints(),
        disk_provider=disk_provider,
        open_folder=open_folder,
    )


async def _run_app(
    tmp_path: Path,
    scenario: Scenario,
    *,
    size: tuple[int, int] = (100, 30),
    open_folder=None,
) -> None:
    app = _make_app(tmp_path, open_folder=open_folder)
    async with app.run_test(size=size) as pilot:
        await pilot.pause()
        await scenario(app, pilot)


def test_help_screen_opens_from_main_and_closes(tmp_path: Path) -> None:
    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        assert isinstance(app.screen, MainScreen)
        await pilot.press("?")
        await pilot.pause()
        help_screen = app.screen
        assert isinstance(help_screen, HelpScreen)
        body = help_screen.query_one("#help-body")
        assert body is not None
        sections = help_screen.query(".help-section")
        assert len(sections) == 3
        rows = help_screen.query(".help-row")
        assert len(rows) >= 15

        await pilot.press("?")
        await pilot.pause()
        assert isinstance(app.screen, MainScreen)

        await pilot.press("?")
        await pilot.pause()
        assert isinstance(app.screen, HelpScreen)
        await pilot.press("escape")
        await pilot.pause()
        assert isinstance(app.screen, MainScreen)

    asyncio.run(_run_app(tmp_path, scenario))


def test_help_screen_works_in_small_terminal(tmp_path: Path) -> None:
    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        await pilot.press("?")
        await pilot.pause()
        help_screen = app.screen
        assert isinstance(help_screen, HelpScreen)
        assert help_screen.size.width == 60
        assert help_screen.size.height == 20
        hint = help_screen.query_one("#help-hint", Static)
        assert hint.display is False

    asyncio.run(_run_app(tmp_path, scenario, size=(60, 20)))


def test_main_footer_shows_disk_free_space(tmp_path: Path) -> None:
    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        footer = _plain(app.screen.query_one("#footer", Static))
        assert "Disk C: 25.0 GB kosong" in footer
        assert "0 opsi dipilih" in footer

    asyncio.run(_run_app(tmp_path, scenario))


def test_main_footer_reports_unavailable_disk(tmp_path: Path) -> None:
    def broken(path: str) -> DiskSpace:
        raise OSError("drive not ready")

    app = _make_app(tmp_path, disk_provider=broken)

    async def scenario() -> None:
        async with app.run_test(size=(100, 30)) as pilot:
            await pilot.pause()
            footer = _plain(app.screen.query_one("#footer", Static))
            assert "Disk tidak tersedia" in footer
            assert "drive not ready" in footer

    asyncio.run(scenario())


def test_profiles_save_apply_and_delete(tmp_path: Path) -> None:
    folder = tmp_path / "cache"
    folder.mkdir()

    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        screen = app.screen
        assert isinstance(screen, MainScreen)

        await pilot.press("m")
        await pilot.pause()
        profiles = app.screen
        assert isinstance(profiles, ProfilesScreen)
        empty = _plain(profiles.query_one("#profiles-empty", Static))
        assert "Belum ada" in empty

        await pilot.press("escape")
        await pilot.pause()
        assert isinstance(app.screen, MainScreen)

        screen.selection.add("flush_dns")
        screen.selection.add("user_temp")
        screen.custom_folders.append(str(folder))
        screen._update_footer()
        await pilot.press("m")
        await pilot.pause()
        profiles = app.screen
        assert isinstance(profiles, ProfilesScreen)

        await pilot.press("s")
        await pilot.pause()
        name_screen = app.screen
        assert isinstance(name_screen, ProfileNameScreen)
        await pilot.press("enter")
        await pilot.pause()
        assert app.screen is name_screen
        error = _plain(name_screen.query_one("#profile-name-error", Static))
        assert "1-40" in error

        name_screen.query_one("#profile-name-input", Input).value = "My Cache"
        await pilot.press("enter")
        await pilot.pause()
        assert app.screen is profiles
        listing = profiles.query_one("#profiles-list", OptionList)
        assert listing.option_count == 1
        assert app.profiles[0] == SelectionProfile(
            name="My Cache",
            option_ids=("user_temp", "flush_dns"),
            custom_folders=(str(folder),),
        )
        stored = (tmp_path / "prefs.json").read_text(encoding="utf-8")
        assert "My Cache" in stored

        await pilot.press("escape")
        await pilot.pause()
        assert isinstance(app.screen, MainScreen)
        screen.selection.clear()
        screen.custom_folders.clear()

        await pilot.press("m")
        await pilot.pause()
        profiles = app.screen
        assert isinstance(profiles, ProfilesScreen)
        await pilot.press("enter")
        await pilot.pause()
        assert isinstance(app.screen, MainScreen)
        assert set(screen.selection.selected_ids) == {"user_temp", "flush_dns"}
        assert screen.custom_folders == [str(folder)]
        footer = _plain(screen.query_one("#footer", Static))
        assert "2 opsi dipilih" in footer
        assert "1 folder kustom" in footer

        await pilot.press("m")
        await pilot.pause()
        profiles = app.screen
        assert isinstance(profiles, ProfilesScreen)
        await pilot.press("delete")
        await pilot.pause()
        confirm = app.screen
        assert isinstance(confirm, ConfirmScreen)
        # A destructive confirm without an acknowledgement must focus cancel,
        # so a stray Enter can never delete a profile by accident.
        assert confirm.focused is confirm.query_one("#info-cancel")
        await pilot.click("#info-ok")
        await pilot.pause()
        assert app.screen is profiles
        assert app.profiles == ()
        listing = profiles.query_one("#profiles-list", OptionList)
        assert listing.option_count == 0

    asyncio.run(_run_app(tmp_path, scenario))


def test_profile_delete_confirm_must_not_default_to_the_danger_button(
    tmp_path: Path,
) -> None:
    """Enter on a destructive confirm without an ack must not delete anything."""
    from filecleaner.ui.dialogs import ConfirmScreen

    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        screen = app.screen
        assert isinstance(screen, MainScreen)
        screen.selection.add("flush_dns")

        await pilot.press("m")
        await pilot.pause()
        profiles = app.screen
        assert isinstance(profiles, ProfilesScreen)
        await pilot.press("s")
        await pilot.pause()
        modal = app.screen
        assert isinstance(modal, ProfileNameScreen)
        modal.query_one("#profile-name-input", Input).value = "Fast"
        await pilot.press("enter")
        await pilot.pause()
        assert app.screen is profiles

        await pilot.press("delete")
        await pilot.pause()
        confirm = app.screen
        assert isinstance(confirm, ConfirmScreen)
        await pilot.press("enter")
        await pilot.pause()

        # Focus stayed on cancel, so the profile survived the stray Enter.
        assert app.screen is profiles
        assert [profile.name for profile in app.profiles] == ["Fast"]

    asyncio.run(_run_app(tmp_path, scenario))


def test_profiles_overwrite_requires_confirmation(tmp_path: Path) -> None:
    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        screen = app.screen
        assert isinstance(screen, MainScreen)
        screen.selection.add("flush_dns")

        await pilot.press("m")
        await pilot.pause()
        profiles = app.screen
        assert isinstance(profiles, ProfilesScreen)
        await pilot.press("s")
        await pilot.pause()
        modal = app.screen
        assert isinstance(modal, ProfileNameScreen)
        modal.query_one("#profile-name-input", Input).value = "Fast"
        await pilot.press("enter")
        await pilot.pause()
        assert app.screen is profiles

        await pilot.press("s")
        await pilot.pause()
        modal = app.screen
        assert isinstance(modal, ProfileNameScreen)
        modal.query_one("#profile-name-input", Input).value = "fast"
        await pilot.press("enter")
        await pilot.pause()
        confirm = app.screen
        assert isinstance(confirm, ConfirmScreen)
        await pilot.press("escape")
        await pilot.pause()
        assert app.screen is profiles
        assert len(app.profiles) == 1

    asyncio.run(_run_app(tmp_path, scenario))


def test_profiles_reenter_after_cancel_ignores_stale_button_flash(
    tmp_path: Path,
) -> None:
    """Esc then Enter must reopen the name dialog while the flash lingers."""

    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        screen = app.screen
        assert isinstance(screen, MainScreen)
        screen.selection.add("flush_dns")

        await pilot.press("m")
        await pilot.pause()
        profiles = app.screen
        assert isinstance(profiles, ProfilesScreen)
        save = profiles.query_one("#profiles-save", Button)
        save.active_effect_duration = 5.0

        await pilot.press("enter")
        await pilot.pause()
        assert isinstance(app.screen, ProfileNameScreen)
        await pilot.press("escape")
        await pilot.pause()
        assert app.screen is profiles
        assert not save.has_class("-active")

        save.focus()
        await pilot.press("enter")
        await pilot.pause()
        assert isinstance(app.screen, ProfileNameScreen)

    asyncio.run(_run_app(tmp_path, scenario))


def test_profiles_reject_empty_selection(tmp_path: Path) -> None:
    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        await pilot.press("m")
        await pilot.pause()
        profiles = app.screen
        assert isinstance(profiles, ProfilesScreen)
        await pilot.press("s")
        await pilot.pause()
        assert app.screen is profiles
        assert app.profiles == ()

    asyncio.run(_run_app(tmp_path, scenario))


def test_run_scan_shows_estimate_without_deleting(tmp_path: Path) -> None:
    folder = tmp_path / "custom cache"
    folder.mkdir()
    (folder / "junk.bin").write_bytes(b"x" * 2048)

    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        screen = app.screen
        assert isinstance(screen, MainScreen)
        screen.custom_folders.append(str(folder))
        screen._update_footer()
        await pilot.press("d")
        await pilot.pause()
        run = app.screen
        assert isinstance(run, RunScreen)
        summary = _plain(run.query_one("#run-summary", Static))
        assert "PERKIRAAN UKURAN" not in summary
        assert "Disk sebelum: C: 25.0 GB kosong dari 100.0 GB" in summary

        await pilot.press("s")
        await pilot.pause()
        assert run.phase in ("scan", "summary")
        await _settle(app, pilot)
        assert run.phase == "summary"
        assert run.estimate is not None
        assert run.estimate.mode.value == "dry"
        assert run.report is None
        assert (folder / "junk.bin").exists()

        summary = _plain(run.query_one("#run-summary", Static))
        assert "PERKIRAAN UKURAN" in summary
        assert "2.0 KB" in summary
        assert "read-only" in summary
        assert not (tmp_path / "reports").exists()

    asyncio.run(_run_app(tmp_path, scenario))


def test_run_result_shows_disk_change_and_opens_reports(tmp_path: Path) -> None:
    opened: list[str] = []

    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        screen = app.screen
        assert isinstance(screen, MainScreen)
        screen.selection.add("flush_dns")
        await pilot.press("d")
        await pilot.pause()
        run = app.screen
        assert isinstance(run, RunScreen)
        await pilot.press("enter")
        await pilot.pause()
        await _settle(app, pilot)
        assert run.phase == "done"
        result = _plain(run.query_one("#run-summary", Static))
        assert "Perubahan ruang bebas" in result
        assert "Disk sebelum" in result

        await pilot.press("o")
        await pilot.pause()
        assert opened == [str(tmp_path / "reports")]
        assert (tmp_path / "reports").is_dir()

    asyncio.run(_run_app(tmp_path, scenario, open_folder=opened.append))


def test_run_open_reports_failure_is_reported(tmp_path: Path) -> None:
    def failing_open(path: str) -> None:
        raise OSError("no shell")

    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        screen = app.screen
        assert isinstance(screen, MainScreen)
        screen.selection.add("flush_dns")
        await pilot.press("d")
        await pilot.pause()
        run = app.screen
        assert isinstance(run, RunScreen)
        await pilot.press("enter")
        await pilot.pause()
        await _settle(app, pilot)
        assert run.phase == "done"
        await pilot.press("o")
        await pilot.pause()
        assert run.open_error == "no shell"
        result = _plain(run.query_one("#run-summary", Static))
        assert "Gagal membuka folder" in result

    asyncio.run(_run_app(tmp_path, scenario, open_folder=failing_open))


def test_run_help_screen_opens(tmp_path: Path) -> None:
    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        screen = app.screen
        assert isinstance(screen, MainScreen)
        screen.selection.add("flush_dns")
        await pilot.press("d")
        await pilot.pause()
        run = app.screen
        assert isinstance(run, RunScreen)
        await pilot.press("?")
        await pilot.pause()
        assert isinstance(app.screen, HelpScreen)
        await pilot.press("escape")
        await pilot.pause()
        assert app.screen is run
        assert run.phase == "summary"

    asyncio.run(_run_app(tmp_path, scenario))
