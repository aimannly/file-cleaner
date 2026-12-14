from __future__ import annotations

from dataclasses import FrozenInstanceError

import pytest

from filecleaner.models import (
    ActionSpec,
    Category,
    OperationKind,
    Option,
    Preset,
    Safety,
)


def test_operation_kinds_match_the_legacy_catalog() -> None:
    assert {kind.value for kind in OperationKind} == {
        "ClearFolder",
        "DeleteFiles",
        "DeletePaths",
        "ExplorerCache",
        "RecycleBin",
        "RegistryValues",
        "ScheduledTask",
        "EventLogs",
        "Dism",
        "Cleanmgr",
        "DnsCache",
        "Clipboard",
        "TrimWorkingSet",
        "ExternalSequence",
        "Catroot2",
    }


def test_safety_labels_map_to_localization_keys() -> None:
    assert Safety.VERY_SAFE.label_key == "safety_very_safe"
    assert Safety.SAFE.label_key == "safety_safe"
    assert Safety.ADVANCED.label_key == "safety_advanced"


def test_action_spec_values_normalizes_parameters() -> None:
    spec = ActionSpec(
        kind=OperationKind.CLEAR_FOLDER,
        params={"Paths": ("%TEMP%",), "StopServices": "FontCache"},
    )
    assert spec.values("Paths") == ("%TEMP%",)
    assert spec.values("StopServices") == ("FontCache",)
    assert spec.values("Missing") == ()


def test_action_spec_parameters_are_read_only() -> None:
    source = {"Paths": ("%TEMP%",)}
    spec = ActionSpec(kind=OperationKind.CLEAR_FOLDER, params=source)
    source["Paths"] = ("%SystemRoot%",)
    assert spec.values("Paths") == ("%TEMP%",)
    with pytest.raises(TypeError):
        spec.params["Paths"] = ("x",)  # type: ignore[index]


def test_option_and_category_are_frozen() -> None:
    option = Option(
        id="user_temp",
        name="User Temp",
        description="desc",
        safety=Safety.VERY_SAFE,
        presets=("daily",),
        action=ActionSpec(kind=OperationKind.CLEAR_FOLDER, params={"Paths": ("%TEMP%",)}),
    )
    category = Category(id="cat-1", title="Title", options=(option,))
    preset = Preset(id="daily", name_key="preset_daily", description_key="preset_daily_desc")

    assert category.options[0].id == "user_temp"
    assert preset.name_key == "preset_daily"
    with pytest.raises(FrozenInstanceError):
        option.name = "Changed"  # type: ignore[misc]
