from __future__ import annotations

import asyncio

from textual.app import App, ComposeResult

from filecleaner.ui.spinner import SPINNER_FRAMES, Spinner


class SpinnerApp(App[None]):
    ANIMATION_LEVEL = "full"

    def compose(self) -> ComposeResult:
        yield Spinner(id="spinner")

    def on_mount(self) -> None:
        self.animation_level = self.ANIMATION_LEVEL


def _plain(spinner: Spinner) -> str:
    return str(spinner.content)


def test_spinner_idle_until_started() -> None:
    async def scenario() -> None:
        app = SpinnerApp()
        async with app.run_test() as pilot:
            await pilot.pause()
            spinner = app.query_one("#spinner", Spinner)
            assert not spinner.running
            assert _plain(spinner) == SPINNER_FRAMES[0]
            await asyncio.sleep(0.3)
            await pilot.pause()
            assert _plain(spinner) == SPINNER_FRAMES[0]

    asyncio.run(scenario())


def test_spinner_advances_and_stops() -> None:
    async def scenario() -> None:
        app = SpinnerApp()
        async with app.run_test() as pilot:
            await pilot.pause()
            spinner = app.query_one("#spinner", Spinner)
            spinner.start()
            assert spinner.running
            frames: list[str] = []
            for _ in range(12):
                await asyncio.sleep(0.1)
                await pilot.pause()
                frames.append(_plain(spinner))
            assert len(set(frames)) > 1
            assert set(frames) <= set(SPINNER_FRAMES)
            spinner.stop()
            assert not spinner.running
            assert _plain(spinner) == SPINNER_FRAMES[0]
            await asyncio.sleep(0.3)
            await pilot.pause()
            assert _plain(spinner) == SPINNER_FRAMES[0]

    asyncio.run(scenario())


def test_spinner_start_is_idempotent() -> None:
    async def scenario() -> None:
        app = SpinnerApp()
        async with app.run_test() as pilot:
            await pilot.pause()
            spinner = app.query_one("#spinner", Spinner)
            spinner.start()
            spinner.start()
            assert spinner.running
            await asyncio.sleep(0.25)
            await pilot.pause()
            assert _plain(spinner) in SPINNER_FRAMES
            spinner.stop()

    asyncio.run(scenario())


def test_spinner_stays_still_when_animations_disabled() -> None:
    class StillSpinnerApp(SpinnerApp):
        ANIMATION_LEVEL = "none"

    async def scenario() -> None:
        app = StillSpinnerApp()
        async with app.run_test() as pilot:
            await pilot.pause()
            assert app.animation_level == "none"
            spinner = app.query_one("#spinner", Spinner)
            spinner.start()
            assert spinner.running
            await asyncio.sleep(0.35)
            await pilot.pause()
            assert _plain(spinner) == SPINNER_FRAMES[0]
            spinner.stop()
            assert not spinner.running

    asyncio.run(scenario())
