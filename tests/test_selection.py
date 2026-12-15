from __future__ import annotations

import pytest

from filecleaner.catalog import get_option
from filecleaner.models import Safety
from filecleaner.selection import Selection


def test_toggle_and_plan_are_deterministic() -> None:
    selection = Selection()

    assert selection.toggle("steam_cache") is True
    assert selection.toggle("user_temp") is True
    assert selection.toggle("steam_cache") is False
    assert selection.selected_ids == ("user_temp",)
    assert selection.plan().option_ids == ("user_temp",)


def test_selected_ids_follow_catalog_order() -> None:
    selection = Selection(("recycle_bin", "user_temp", "flush_dns"))

    assert selection.selected_ids == ("user_temp", "flush_dns", "recycle_bin")


def test_plan_carries_custom_folders() -> None:
    selection = Selection(("user_temp",))

    plan = selection.plan(("D:\\scratch", "E:\\cache"))

    assert plan.option_ids == ("user_temp",)
    assert plan.custom_folders == ("D:\\scratch", "E:\\cache")


@pytest.mark.parametrize(
    ("preset_id", "expected"),
    [("daily", 16), ("gaming", 14), ("deep", 40), ("dev", 18)],
)
def test_preset_counts(preset_id: str, expected: int) -> None:
    selection = Selection(("recycle_bin",))

    selection.select_preset(preset_id)

    assert len(selection) == expected
    assert "recycle_bin" not in selection
    assert all(
        get_option(option_id).safety is not Safety.ADVANCED
        for option_id in selection.selected_ids
    )


def test_safe_all_excludes_advanced() -> None:
    selection = Selection()
    selection.select_safe()

    assert len(selection) == 42
    assert selection.advanced_ids == ()


def test_select_all_includes_advanced() -> None:
    selection = Selection()
    selection.select_all()

    assert len(selection) == 52
    assert len(selection.advanced_ids) == 10
    assert "recycle_bin" in selection


def test_clear_and_replace() -> None:
    selection = Selection(("user_temp", "recycle_bin"))

    selection.replace(("flush_dns",))

    assert selection.selected_ids == ("flush_dns",)
    selection.clear()
    assert len(selection) == 0
    assert selection.selected_ids == ()


def test_replace_validates_before_dropping_current_selection() -> None:
    selection = Selection(("user_temp", "recycle_bin"))

    with pytest.raises(KeyError):
        selection.replace(("flush_dns", "missing"))

    assert selection.selected_ids == ("user_temp", "recycle_bin")


def test_select_and_deselect_validate_ids() -> None:
    selection = Selection()

    with pytest.raises(KeyError):
        selection.select(("user_temp", "missing"))
    assert len(selection) == 0

    with pytest.raises(KeyError):
        selection.deselect(("missing",))
    with pytest.raises(KeyError):
        selection.toggle("missing")

    selection.select(("user_temp", "flush_dns"))
    selection.deselect(("user_temp",))
    assert selection.selected_ids == ("flush_dns",)


def test_count_in_visible_subset() -> None:
    selection = Selection(("user_temp", "flush_dns", "recycle_bin"))

    assert selection.count_in(("user_temp", "steam_cache")) == 1
    assert selection.count_in(()) == 0
