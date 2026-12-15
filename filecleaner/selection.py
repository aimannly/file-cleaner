"""Selected cleanup options, independent from the UI toolkit.

The Textual layer renders this state and the engine consumes the resulting
:class:`~filecleaner.models.CleanupPlan`. Keeping the state here makes preset
and ordering behavior testable without starting a terminal.
"""

from __future__ import annotations

from collections.abc import Iterable

from .catalog import ALL_OPTIONS, get_option, preset_option_ids, safe_option_ids
from .models import CleanupPlan, Safety


class Selection:
    """A set of catalog option ids with catalog-order output."""

    def __init__(self, option_ids: Iterable[str] = ()) -> None:
        self._selected: set[str] = set()
        self.select(option_ids)

    def __contains__(self, option_id: str) -> bool:
        return option_id in self._selected

    def __len__(self) -> int:
        return len(self._selected)

    @property
    def selected_ids(self) -> tuple[str, ...]:
        """Selected ids in catalog order, so plans are deterministic."""
        return tuple(option.id for option in ALL_OPTIONS if option.id in self._selected)

    @property
    def advanced_ids(self) -> tuple[str, ...]:
        return tuple(
            option.id
            for option in ALL_OPTIONS
            if option.safety is Safety.ADVANCED and option.id in self._selected
        )

    def add(self, option_id: str) -> None:
        get_option(option_id)
        self._selected.add(option_id)

    def discard(self, option_id: str) -> None:
        get_option(option_id)
        self._selected.discard(option_id)

    def toggle(self, option_id: str) -> bool:
        """Toggle *option_id* and return its new selected state."""
        get_option(option_id)
        if option_id in self._selected:
            self._selected.remove(option_id)
            return False
        self._selected.add(option_id)
        return True

    def select(self, option_ids: Iterable[str]) -> None:
        validated = {option_id for option_id in option_ids}
        for option_id in validated:
            get_option(option_id)
        self._selected.update(validated)

    def deselect(self, option_ids: Iterable[str]) -> None:
        validated = {option_id for option_id in option_ids}
        for option_id in validated:
            get_option(option_id)
        self._selected.difference_update(validated)

    def clear(self) -> None:
        self._selected.clear()

    def replace(self, option_ids: Iterable[str]) -> None:
        validated = {option_id for option_id in option_ids}
        for option_id in validated:
            get_option(option_id)
        self._selected = validated

    def select_preset(self, preset_id: str) -> None:
        self.replace(preset_option_ids(preset_id))

    def select_safe(self) -> None:
        self.replace(safe_option_ids())

    def select_all(self) -> None:
        self.replace(option.id for option in ALL_OPTIONS)

    def count_in(self, option_ids: Iterable[str]) -> int:
        return sum(1 for option_id in option_ids if option_id in self._selected)

    def plan(self, custom_folders: Iterable[str] = ()) -> CleanupPlan:
        return CleanupPlan(
            option_ids=self.selected_ids,
            custom_folders=tuple(custom_folders),
        )
