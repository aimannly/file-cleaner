"""Braille spinner shown while cleanup work is in progress."""

from __future__ import annotations

from textual.timer import Timer
from textual.widgets import Static

SPINNER_FRAMES = "⠋⠙⠹⠸⠼⠴⠦⠧⠇⠏"


class Spinner(Static):
    """Single-cell braille spinner advanced by a timer."""

    INTERVAL = 0.1

    def __init__(self, *, id: str | None = None) -> None:
        super().__init__(SPINNER_FRAMES[0], id=id, markup=False)
        self._index = 0
        self._spinning = False
        self._timer: Timer | None = None

    @property
    def running(self) -> bool:
        return self._spinning

    def on_mount(self) -> None:
        self._timer = self.set_interval(self.INTERVAL, self._advance, pause=True)

    def start(self) -> None:
        if self._timer is None or self._spinning:
            return
        self._index = 0
        self._render_frame()
        self._spinning = True
        self._timer.resume()

    def stop(self) -> None:
        if self._timer is not None:
            self._timer.pause()
        self._spinning = False
        self._index = 0
        self._render_frame()

    def _advance(self) -> None:
        if self.app.animation_level == "none":
            return
        self._index = (self._index + 1) % len(SPINNER_FRAMES)
        self._render_frame()

    def _render_frame(self) -> None:
        self.update(SPINNER_FRAMES[self._index], layout=False)
