from __future__ import annotations

import asyncio
import json
from collections.abc import Awaitable, Callable
from pathlib import Path

import pytest
from textual.pilot import Pilot
from textual.widgets import OptionList, Static

from filecleaner.catalog import preset_option_ids
from filecleaner.prefs import THEMES
from filecleaner.ui.app import FileCleanerApp
from filecleaner.ui.choice import ChoiceScreen
from filecleaner.ui.main import MainScreen
from filecleaner.ui.theme import TEXTUAL_THEMES
from tests.support import plain as _plain
from tests.support import prompt as _prompt

Scenario = Callable[[FileCleanerApp, Pilot], Awaitable[None]]


async def _run_app(
    tmp_path: Path,
    scenario: Scenario,
    prefs: dict[str, object] | None = None,
) -> None:
    prefs_path = tmp_path / "prefs.json"
    if prefs is not None:
        prefs_path.write_text(json.dumps(prefs), encoding="utf-8")
    app = FileCleanerApp(prefs_path=prefs_path)
    async with app.run_test(size=(100, 30)) as pilot:
        await pilot.pause()
        await scenario(app, pilot)


def test_every_preference_theme_maps_to_a_textual_theme() -> None:
    assert set(TEXTUAL_THEMES) == set(THEMES)


def test_startup_layout_and_initial_category(tmp_path: Path) -> None:
    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        assert isinstance(app.screen, MainScreen)
        assert app.language == "id"
        assert app.title == "FILE CLEANER"
        assert app.theme == "fc-opencode"

        screen = app.screen
        categories = screen.query_one("#categories", OptionList)
        options = screen.query_one("#options", OptionList)

        assert categories.option_count == 10
        assert options.option_count == 8
        assert screen.category_id == "cat-1"
        assert categories.has_focus
        assert categories.highlighted == 1
        assert _plain(screen.query_one("#main-title", Static)) == (
            "File Sementara & Log Sistem"
        )
        assert _prompt(options, 0).startswith("[ ] User Temp")
        detail = _plain(screen.query_one("#detail", Static))
        assert "User Temp" in detail
        assert "Target" in detail
        assert "Deskripsi" in detail
        assert "0 opsi dipilih" in _plain(screen.query_one("#footer", Static))

    asyncio.run(_run_app(tmp_path, scenario))


def test_space_toggles_and_updates_counts(tmp_path: Path) -> None:
    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        screen = app.screen
        assert isinstance(screen, MainScreen)
        options = screen.query_one("#options", OptionList)
        categories = screen.query_one("#categories", OptionList)

        await pilot.press("tab")
        await pilot.pause()
        assert options.has_focus

        await pilot.press("space")
        await pilot.pause()
        assert screen.selection.selected_ids == ("user_temp",)
        assert _prompt(options, 0).startswith("[x] User Temp")
        assert "1 opsi dipilih" in _plain(screen.query_one("#footer", Static))
        assert _prompt(categories, 0) == "1/52  Semua Opsi"
        assert _plain(screen.query_one("#main-subtitle", Static)) == (
            "1/8 opsi dipilih"
        )

        await pilot.press("space")
        await pilot.pause()
        assert len(screen.selection) == 0
        assert _prompt(options, 0).startswith("[ ] User Temp")
        assert "0 opsi dipilih" in _plain(screen.query_one("#footer", Static))

    asyncio.run(_run_app(tmp_path, scenario))


def test_category_navigation_and_all_options_view(tmp_path: Path) -> None:
    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        screen = app.screen
        assert isinstance(screen, MainScreen)
        categories = screen.query_one("#categories", OptionList)
        options = screen.query_one("#options", OptionList)

        await pilot.press("down")
        await pilot.press("enter")
        await pilot.pause()
        assert screen.category_id == "cat-2"
        assert options.option_count == 3
        assert options.has_focus
        assert _plain(screen.query_one("#main-title", Static)) == (
            "Windows Update & Komponen Sistem"
        )

        categories.focus()
        await pilot.press("home")
        await pilot.press("enter")
        await pilot.pause()
        assert screen.category_id == "all"
        assert options.option_count == 52
        assert _plain(screen.query_one("#main-title", Static)) == "Semua Opsi"
        assert _plain(screen.query_one("#main-subtitle", Static)) == (
            "0/52 opsi dipilih"
        )

    asyncio.run(_run_app(tmp_path, scenario))


def test_preset_daily_and_none(tmp_path: Path) -> None:
    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        screen = app.screen
        assert isinstance(screen, MainScreen)
        categories = screen.query_one("#categories", OptionList)
        options = screen.query_one("#options", OptionList)

        await pilot.press("p")
        await pilot.pause()
        assert isinstance(app.screen, ChoiceScreen)
        choices = app.screen.query_one("#choices", OptionList)
        assert choices.option_count == 7
        assert _prompt(choices, 0).startswith("Harian (aman)")

        await pilot.press("enter")
        await pilot.pause()
        assert app.screen is screen
        assert screen.selection.selected_ids == preset_option_ids("daily")
        assert len(screen.selection) == 16
        assert _prompt(categories, 0) == "16/52  Semua Opsi"
        assert _prompt(options, 0).startswith("[x] User Temp")
        assert "16 opsi dipilih" in _plain(screen.query_one("#footer", Static))

        await pilot.press("p")
        await pilot.pause()
        await pilot.press("end")
        await pilot.press("enter")
        await pilot.pause()
        assert len(screen.selection) == 0
        assert "0 opsi dipilih" in _plain(screen.query_one("#footer", Static))

    asyncio.run(_run_app(tmp_path, scenario))


def test_safe_all_preset_excludes_advanced_options(tmp_path: Path) -> None:
    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        screen = app.screen
        assert isinstance(screen, MainScreen)

        await pilot.press("p")
        await pilot.pause()
        for _ in range(4):
            await pilot.press("down")
        await pilot.press("enter")
        await pilot.pause()

        assert len(screen.selection) == 42
        assert screen.selection.advanced_ids == ()
        assert "42 opsi dipilih" in _plain(screen.query_one("#footer", Static))

    asyncio.run(_run_app(tmp_path, scenario))


def test_language_switch_updates_ui_and_saves_prefs(tmp_path: Path) -> None:
    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        screen = app.screen
        assert isinstance(screen, MainScreen)

        await pilot.press("l")
        await pilot.pause()
        assert isinstance(app.screen, ChoiceScreen)
        assert app.screen.query_one("#choices", OptionList).option_count == 2

        await pilot.press("down")
        await pilot.press("enter")
        await pilot.pause()
        assert app.language == "en"
        assert _plain(screen.query_one("#main-title", Static)) == (
            "Temporary Files & System Logs"
        )
        assert _plain(screen.query_one("#footer", Static)).startswith(
            "0 options selected"
        )
        assert "Tab focus" in _plain(screen.query_one("#footer", Static))

        saved = json.loads((tmp_path / "prefs.json").read_text(encoding="utf-8"))
        assert saved == {"language": "en", "theme": "opencode"}

    asyncio.run(_run_app(tmp_path, scenario))


def test_language_switch_rolls_back_when_prefs_cannot_be_saved(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    def locked(src: object, dst: object) -> None:
        raise PermissionError("locked")

    monkeypatch.setattr("filecleaner.prefs.os.replace", locked)

    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        await pilot.press("l")
        await pilot.pause()
        await pilot.press("down")
        await pilot.press("enter")
        await pilot.pause()

        assert app.language == "id"
        assert app.title == "FILE CLEANER"
        screen = app.screen
        assert isinstance(screen, MainScreen)
        assert _plain(screen.query_one("#main-title", Static)) == (
            "File Sementara & Log Sistem"
        )
        assert not (tmp_path / "prefs.json").exists()

    asyncio.run(_run_app(tmp_path, scenario))


def test_saved_language_and_theme_are_loaded(tmp_path: Path) -> None:
    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        assert app.language == "en"
        assert app.theme_name == "nord"
        assert app.theme == "nord"
        assert isinstance(app.screen, MainScreen)
        assert _plain(app.screen.query_one("#main-title", Static)) == (
            "Temporary Files & System Logs"
        )
        assert "0 options selected" in _plain(
            app.screen.query_one("#footer", Static)
        )

    asyncio.run(
        _run_app(tmp_path, scenario, prefs={"language": "en", "theme": "nord"})
    )


def test_escape_closes_preset_modal_without_changing_selection(
    tmp_path: Path,
) -> None:
    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        screen = app.screen
        assert isinstance(screen, MainScreen)
        screen.selection.add("user_temp")

        await pilot.press("p")
        await pilot.pause()
        assert isinstance(app.screen, ChoiceScreen)
        await pilot.press("escape")
        await pilot.pause()

        assert app.screen is screen
        assert screen.selection.selected_ids == ("user_temp",)

    asyncio.run(_run_app(tmp_path, scenario))
