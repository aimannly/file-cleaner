from __future__ import annotations

import asyncio
from collections.abc import Awaitable, Callable
from pathlib import Path

from rich.text import Text
from textual.pilot import Pilot
from textual.widgets import Input, OptionList, Static

from filecleaner.engine import Environment
from filecleaner.system import (
    AppxEntry,
    AppxScan,
    UninstallEntry,
    UninstallScan,
)
from filecleaner.ui.app import FileCleanerApp
from filecleaner.ui.main import MainScreen
from filecleaner.ui.programs import ProgramsScreen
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
                "Beta Tool",
                DisplayVersion="2.1",
                Publisher="Beta Corp",
                EstimatedSize=2048,
                InstallLocation=r"C:\Program Files\Beta",
                UninstallString=r'"C:\Program Files\Beta\unins000.exe" /S',
            ),
            _entry(
                "Alpha App",
                DisplayVersion="1.0",
                Publisher="Alpha Corp",
                EstimatedSize=1024,
                InstallLocation=r"C:\Program Files\Alpha",
                UninstallString=r'"C:\Program Files\Alpha\unins000.exe" /S',
                QuietUninstallString=r'"C:\Program Files\Alpha\unins000.exe" /S /Q',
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
            AppxEntry(
                name="Microsoft.VCLibs.140.00",
                package_full_name="Microsoft.VCLibs.140.00_14.0_x64__abc",
                is_framework=True,
            ),
        )
    )
    return fake


async def _run_app(
    tmp_path: Path,
    scenario: Scenario,
    fake: FakeSystem | None = None,
) -> None:
    app = FileCleanerApp(
        prefs_path=tmp_path / "prefs.json",
        report_dir=tmp_path / "reports",
        environment=Environment(
            services=FakeServices(),
            system=fake or _fake_system(),
        ),
        restore_points=FakeRestorePoints(),
    )
    async with app.run_test(size=(100, 30)) as pilot:
        await pilot.pause()
        await scenario(app, pilot)


def _plain(widget: Static) -> str:
    content = widget.content
    if isinstance(content, Text):
        return content.plain
    return str(content)


def _prompt(list_view: OptionList, index: int) -> str:
    prompt = list_view.get_option_at_index(index).prompt
    if isinstance(prompt, Text):
        return prompt.plain
    return str(prompt)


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


def test_programs_screen_lists_registry_and_appx(tmp_path: Path) -> None:
    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        screen = await _open_programs(app, pilot)
        widget = screen.query_one("#programs", OptionList)

        assert widget.option_count == 3
        assert _prompt(widget, 0).startswith("Alpha App")
        assert "1.0" in _prompt(widget, 0)
        assert "[Registry" in _prompt(widget, 0)
        assert "Microsoft.Zeta" in _prompt(widget, 2)
        assert "[Appx]" in _prompt(widget, 2)
        assert "3 program" in _plain(screen.query_one("#programs-subtitle", Static))
        assert "1 paket framework disembunyikan" in _plain(
            screen.query_one("#programs-subtitle", Static)
        )
        assert "Non-admin" in _plain(
            screen.query_one("#programs-subtitle", Static)
        )
        assert "Administrator" in _plain(
            screen.query_one("#programs-notice", Static)
        )

        detail = _plain(screen.query_one("#program-detail", Static))
        assert "Alpha App" in detail
        assert "Alpha Corp" in detail
        assert r"C:\Program Files\Alpha" in detail
        assert "unins000.exe" in detail
        assert "pratinjau uninstall" in detail

        await pilot.press("down")
        await pilot.pause()
        detail = _plain(screen.query_one("#program-detail", Static))
        assert "Beta Tool" in detail
        assert "Beta Corp" in detail

        await pilot.press("escape")
        await pilot.pause()
        assert isinstance(app.screen, MainScreen)

    asyncio.run(_run_app(tmp_path, scenario))


def test_programs_screen_filters_by_name_publisher_and_shows_empty_state(
    tmp_path: Path,
) -> None:
    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        fake = _fake_system()
        app.environment.system = fake
        screen = await _open_programs(app, pilot)
        filter_input = screen.query_one("#programs-filter", Input)
        widget = screen.query_one("#programs", OptionList)

        await pilot.press("f")
        await pilot.pause()
        assert filter_input.has_focus

        await pilot.press("r", "u", "n")
        await pilot.pause()
        assert filter_input.value == "run"
        assert fake.uninstall_reads == 1
        assert widget.option_count == 0
        assert "Tidak ada program yang cocok" in _plain(
            screen.query_one("#program-detail", Static)
        )
        assert "0/3 program" in _plain(
            screen.query_one("#programs-subtitle", Static)
        )

        filter_input.value = "microsoft"
        await pilot.pause()
        assert widget.option_count == 1
        assert "Microsoft.Zeta" in _prompt(widget, 0)
        assert "1/3 program" in _plain(
            screen.query_one("#programs-subtitle", Static)
        )

        filter_input.value = "corp"
        await pilot.pause()
        assert widget.option_count == 2
        first = _prompt(widget, 0)
        second = _prompt(widget, 1)
        assert "Alpha App" in first or "Alpha App" in second
        assert "Beta Tool" in first or "Beta Tool" in second

        await pilot.press("escape")
        await pilot.pause()
        assert isinstance(app.screen, MainScreen)

    asyncio.run(_run_app(tmp_path, scenario))


def test_programs_screen_empty_state(tmp_path: Path) -> None:
    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        fake = FakeSystem()
        app.environment.system = fake
        screen = await _open_programs(app, pilot)

        assert screen.query_one("#programs", OptionList).option_count == 0
        assert "0 program" in _plain(
            screen.query_one("#programs-subtitle", Static)
        )
        assert "Tidak ada program" in _plain(
            screen.query_one("#program-detail", Static)
        )

    asyncio.run(_run_app(tmp_path, scenario, FakeSystem()))


def test_programs_screen_reports_scan_failure_honestly(tmp_path: Path) -> None:
    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        fake = FakeSystem()
        fake.uninstall_error = RuntimeError("access denied")
        fake.appx_error = RuntimeError("powershell missing")
        app.environment.system = fake
        screen = await _open_programs(app, pilot)

        assert screen.query_one("#programs", OptionList).option_count == 0
        notice = _plain(screen.query_one("#programs-notice", Static))
        assert "access denied" in notice
        assert "powershell missing" in notice

    asyncio.run(_run_app(tmp_path, scenario, FakeSystem()))


def test_programs_screen_scan_error_is_shown(
    tmp_path: Path, monkeypatch
) -> None:
    def broken_scan(api):
        raise RuntimeError("boom")

    monkeypatch.setattr("filecleaner.ui.programs.enum_programs", broken_scan)

    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        screen = await _open_programs(app, pilot)

        assert "Gagal memindai" in _plain(
            screen.query_one("#programs-subtitle", Static)
        )
        assert "boom" in _plain(screen.query_one("#programs-subtitle", Static))

    asyncio.run(_run_app(tmp_path, scenario, FakeSystem()))


def test_programs_screen_refresh_rescans(tmp_path: Path) -> None:
    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        fake = _fake_system()
        app.environment.system = fake
        screen = await _open_programs(app, pilot)
        assert fake.uninstall_reads == 1

        await pilot.press("r")
        await pilot.pause()
        await _settle(app, pilot)

        assert fake.uninstall_reads == 2
        assert screen.query_one("#programs", OptionList).option_count == 3

    asyncio.run(_run_app(tmp_path, scenario))


def test_programs_screen_marks_system_components(tmp_path: Path) -> None:
    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        fake = FakeSystem()
        fake.uninstall_scan = UninstallScan(
            entries=(
                _entry("Shared Runtime", SystemComponent=1),
            )
        )
        app.environment.system = fake
        screen = await _open_programs(app, pilot)

        row = _prompt(screen.query_one("#programs", OptionList), 0)
        assert "Shared Runtime" in row
        assert "[SISTEM]" in row
        detail = _plain(screen.query_one("#program-detail", Static))
        assert "Komponen sistem" in detail

    asyncio.run(_run_app(tmp_path, scenario, FakeSystem()))
