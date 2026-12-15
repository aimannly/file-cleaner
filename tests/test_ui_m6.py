from __future__ import annotations

import asyncio
import json
from collections.abc import Awaitable, Callable
from pathlib import Path

import pytest
from textual.geometry import Size
from textual.pilot import Pilot
from textual.widgets import Checkbox, Input, OptionList, Static

from filecleaner.engine import Environment
from filecleaner.models import CUSTOM_FOLDER_ID, Outcome, RunMode
from filecleaner.prefs import THEMES
from filecleaner.safety import PathCheck
from filecleaner.ui.app import FileCleanerApp
from filecleaner.ui.dialogs import ConfirmScreen, CustomFolderInputScreen
from filecleaner.ui.guard import TooSmallScreen
from filecleaner.ui.help import HelpScreen
from filecleaner.ui.main import MainScreen
from filecleaner.ui.run import RunScreen
from filecleaner.ui.theme import TEXTUAL_THEMES
from filecleaner.ui.theme_picker import ThemePickerScreen
from tests.support import FakeRestorePoints, FakeServices, FakeSystem
from tests.support import plain as _plain
from tests.support import prompt as _prompt
from tests.support import settle as _settle

Scenario = Callable[[FileCleanerApp, Pilot], Awaitable[None]]


def _make_app(tmp_path: Path) -> FileCleanerApp:
    return FileCleanerApp(
        prefs_path=tmp_path / "prefs.json",
        report_dir=tmp_path / "reports",
        environment=Environment(
            services=FakeServices(),
            system=FakeSystem(),
        ),
        restore_points=FakeRestorePoints(),
    )


async def _run_app(
    tmp_path: Path,
    scenario: Scenario,
    *,
    size: tuple[int, int] = (100, 30),
) -> None:
    app = _make_app(tmp_path)
    async with app.run_test(size=size) as pilot:
        await pilot.pause()
        await scenario(app, pilot)


async def _add_custom_folder(
    app: FileCleanerApp, pilot: Pilot, folder: Path
) -> MainScreen:
    await pilot.press("a")
    await pilot.pause()
    modal = app.screen
    assert isinstance(modal, CustomFolderInputScreen)
    modal.query_one("#custom-input", Input).value = str(folder)
    await pilot.press("enter")
    await pilot.pause()
    screen = app.screen
    assert isinstance(screen, MainScreen)
    return screen


def test_theme_picker_previews_and_cancel_reverts(tmp_path: Path) -> None:
    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        assert app.theme == TEXTUAL_THEMES["opencode"]

        await pilot.press("t")
        await pilot.pause()
        picker = app.screen
        assert isinstance(picker, ThemePickerScreen)
        choices = picker.query_one("#theme-choices", OptionList)
        assert choices.option_count == len(THEMES)
        assert choices.highlighted == THEMES.index("opencode")
        assert _prompt(choices, 0).endswith("Aktif")

        await pilot.press("down")
        await pilot.pause()
        assert app.theme == TEXTUAL_THEMES["midnight"]
        assert app.theme_name == "opencode"
        assert not (tmp_path / "prefs.json").exists()

        await pilot.press("escape")
        await pilot.pause()
        assert isinstance(app.screen, MainScreen)
        assert app.theme == TEXTUAL_THEMES["opencode"]

    asyncio.run(_run_app(tmp_path, scenario))


def test_theme_picker_commits_to_preferences(tmp_path: Path) -> None:
    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        await pilot.press("t")
        await pilot.pause()
        await pilot.press("down")
        await pilot.press("enter")
        await pilot.pause()

        assert isinstance(app.screen, MainScreen)
        assert app.theme_name == "midnight"
        assert app.theme == TEXTUAL_THEMES["midnight"]
        saved = json.loads((tmp_path / "prefs.json").read_text(encoding="utf-8"))
        assert saved["theme"] == "midnight"

    asyncio.run(_run_app(tmp_path, scenario))


def test_theme_commit_rolls_back_when_prefs_cannot_be_saved(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    def locked(src: object, dst: object) -> None:
        raise PermissionError("locked")

    monkeypatch.setattr("filecleaner.prefs.os.replace", locked)

    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        await pilot.press("t")
        await pilot.pause()
        await pilot.press("down")
        await pilot.pause()
        assert app.theme == TEXTUAL_THEMES["midnight"]

        await pilot.press("enter")
        await pilot.pause()

        assert isinstance(app.screen, MainScreen)
        assert app.theme_name == "opencode"
        assert app.theme == TEXTUAL_THEMES["opencode"]
        assert not (tmp_path / "prefs.json").exists()

    asyncio.run(_run_app(tmp_path, scenario))


def test_theme_picker_marks_saved_theme(tmp_path: Path) -> None:
    prefs_path = tmp_path / "prefs.json"
    prefs_path.write_text(
        json.dumps({"language": "en", "theme": "nord"}), encoding="utf-8"
    )

    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        await pilot.press("t")
        await pilot.pause()
        picker = app.screen
        assert isinstance(picker, ThemePickerScreen)
        choices = picker.query_one("#theme-choices", OptionList)
        assert choices.highlighted == THEMES.index("nord")
        assert "Active" in _prompt(choices, THEMES.index("nord"))
        await pilot.press("escape")
        await pilot.pause()
        assert app.theme == "nord"

    asyncio.run(_run_app(tmp_path, scenario))


def test_custom_folder_runs_dry_and_removes_from_list(tmp_path: Path) -> None:
    folder = tmp_path / "custom cache"
    folder.mkdir()
    (folder / "junk.tmp").write_text("x", encoding="utf-8")

    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        screen = await _add_custom_folder(app, pilot, folder)

        assert screen.custom_folders == [str(folder)]
        assert screen.category_id == "custom"
        options = screen.query_one("#options", OptionList)
        assert options.option_count == 1
        categories = screen.query_one("#categories", OptionList)
        custom_row = _prompt(categories, categories.option_count - 1)
        assert "1" in custom_row
        assert "Folder kustom" in custom_row
        footer = _plain(screen.query_one("#footer", Static))
        assert "1 folder kustom" in footer

        await pilot.press("d")
        await pilot.pause()
        run = app.screen
        assert isinstance(run, RunScreen)
        summary = _plain(run.query_one("#run-summary", Static))
        assert "FOLDER KUSTOM" in summary
        assert str(folder) in summary

        await pilot.press("enter")
        await pilot.pause()
        await _settle(app, pilot)
        assert run.phase == "done"
        assert run.report is not None
        assert run.report.mode is RunMode.DRY
        custom = [
            option
            for option in run.report.options
            if option.option_id == CUSTOM_FOLDER_ID
        ]
        assert len(custom) == 1
        assert custom[0].outcome is Outcome.DRY
        assert custom[0].items >= 1
        assert (folder / "junk.tmp").exists()

        await pilot.press("escape")
        await pilot.pause()
        assert app.screen is screen

        await pilot.press("delete")
        await pilot.pause()
        confirm = app.screen
        assert isinstance(confirm, ConfirmScreen)
        await pilot.press("enter")
        await pilot.pause()
        assert screen.custom_folders == []
        assert (folder / "junk.tmp").exists()

    asyncio.run(_run_app(tmp_path, scenario))


def test_custom_folder_duplicate_is_rejected(tmp_path: Path) -> None:
    folder = tmp_path / "duplicate"
    folder.mkdir()

    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        await _add_custom_folder(app, pilot, folder)

        await pilot.press("a")
        await pilot.pause()
        modal = app.screen
        assert isinstance(modal, CustomFolderInputScreen)
        modal.query_one("#custom-input", Input).value = str(folder)
        await pilot.press("enter")
        await pilot.pause()

        assert app.screen is modal
        error = _plain(modal.query_one("#custom-error", Static))
        assert "sudah ada" in error

        await pilot.press("escape")
        await pilot.pause()
        screen = app.screen
        assert isinstance(screen, MainScreen)
        assert screen.custom_folders == [str(folder)]

    asyncio.run(_run_app(tmp_path, scenario))


def test_custom_folder_invalid_path_is_rejected(tmp_path: Path) -> None:
    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        await pilot.press("a")
        await pilot.pause()
        modal = app.screen
        assert isinstance(modal, CustomFolderInputScreen)
        modal.query_one("#custom-input", Input).value = "relative\\cache"
        await pilot.press("enter")
        await pilot.pause()

        assert app.screen is modal
        error = _plain(modal.query_one("#custom-error", Static))
        assert "absolut" in error.lower()
        assert modal.query_one("#custom-input", Input).has_focus

    asyncio.run(_run_app(tmp_path, scenario))


def test_top_level_custom_folder_requires_acknowledgement(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    def fake_check(raw: str) -> PathCheck:
        return PathCheck(path="D:\\TopLevel")

    monkeypatch.setattr(
        "filecleaner.ui.dialogs.check_custom_folder", fake_check
    )

    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        await pilot.press("a")
        await pilot.pause()
        modal = app.screen
        assert isinstance(modal, CustomFolderInputScreen)
        modal.query_one("#custom-input", Input).value = "D:\\TopLevel"
        await pilot.press("enter")
        await pilot.pause()

        confirm = app.screen
        assert isinstance(confirm, ConfirmScreen)
        ok_button = confirm.query_one("#info-ok")
        assert ok_button.disabled
        ack = confirm.query_one("#info-ack", Checkbox)
        ack.value = True
        await pilot.pause()
        assert not ok_button.disabled
        await pilot.click("#info-ok")
        await pilot.pause()

        screen = app.screen
        assert isinstance(screen, MainScreen)
        assert screen.custom_folders == ["D:\\TopLevel"]

    asyncio.run(_run_app(tmp_path, scenario))


def test_terminal_below_minimum_shows_and_clears_overlay(
    tmp_path: Path,
) -> None:
    app = _make_app(tmp_path)

    async def scenario() -> None:
        async with app.run_test(size=(50, 16)) as pilot:
            await pilot.pause()
            assert isinstance(app.screen, TooSmallScreen)
            await pilot.press("x")
            await pilot.pause()
            assert isinstance(app.screen, TooSmallScreen)

            await pilot.resize_terminal(100, 30)
            await pilot.pause()
            assert isinstance(app.screen, MainScreen)

            await pilot.resize_terminal(50, 16)
            await pilot.pause()
            assert isinstance(app.screen, TooSmallScreen)

            await pilot.resize_terminal(60, 20)
            await pilot.pause()
            assert isinstance(app.screen, MainScreen)

    asyncio.run(scenario())


def test_terminal_overlay_is_not_stacked_above_a_modal(
    tmp_path: Path,
) -> None:
    app = _make_app(tmp_path)

    async def scenario() -> None:
        async with app.run_test(size=(50, 16)) as pilot:
            await pilot.pause()
            assert isinstance(app.screen, TooSmallScreen)

            app.push_screen(HelpScreen(app.language))
            await pilot.pause()
            app.enforce_terminal_minimum(Size(50, 16))
            await pilot.pause()

            overlays = [
                screen
                for screen in app.screen_stack
                if isinstance(screen, TooSmallScreen)
            ]
            assert len(overlays) == 1

    asyncio.run(scenario())


def test_terminal_overlay_is_removed_when_resize_clears_a_covered_modal(
    tmp_path: Path,
) -> None:
    app = _make_app(tmp_path)

    async def scenario() -> None:
        async with app.run_test(size=(50, 16)) as pilot:
            await pilot.pause()
            assert isinstance(app.screen, TooSmallScreen)
            help_screen = HelpScreen(app.language)
            app.push_screen(help_screen)
            await pilot.pause()
            assert app.screen is help_screen

            await pilot.resize_terminal(100, 30)
            await pilot.pause()

            assert not any(
                isinstance(screen, TooSmallScreen)
                for screen in app.screen_stack
            )
            assert app.screen is help_screen

    asyncio.run(scenario())
