from __future__ import annotations

from collections import Counter

import pytest

from filecleaner import i18n
from filecleaner.catalog import (
    ALL_OPTIONS,
    CATEGORIES,
    PRESETS,
    get_option,
    preset_option_ids,
    safe_option_ids,
    validate_catalog,
)
from filecleaner.models import KIND_SPECS, OperationKind, Safety

# Port fidelity: counts from the legacy JunkCleaner catalog.
EXPECTED_CATEGORY_SIZES = (8, 3, 5, 7, 6, 8, 6, 9)
EXPECTED_SAFETY = {Safety.VERY_SAFE: 26, Safety.SAFE: 16, Safety.ADVANCED: 10}
EXPECTED_PRESETS = {"daily": 16, "gaming": 14, "deep": 40, "dev": 18}


def test_catalog_validates() -> None:
    validate_catalog()


def test_category_order_and_sizes_match_legacy() -> None:
    assert [category.id for category in CATEGORIES] == [f"cat-{n}" for n in range(1, 9)]
    assert tuple(len(category.options) for category in CATEGORIES) == EXPECTED_CATEGORY_SIZES
    assert all(category.title.strip() for category in CATEGORIES)


def test_option_ids_are_unique() -> None:
    ids = [option.id for option in ALL_OPTIONS]
    assert len(ids) == 52
    assert len(set(ids)) == len(ids)


def test_safety_distribution_matches_legacy() -> None:
    assert dict(Counter(option.safety for option in ALL_OPTIONS)) == EXPECTED_SAFETY


def test_advanced_options_are_never_preselected() -> None:
    advanced = [option for option in ALL_OPTIONS if option.safety is Safety.ADVANCED]
    assert advanced
    assert all(not option.presets for option in advanced)


def test_presets_match_legacy_selection_sizes() -> None:
    for preset in PRESETS:
        ids = preset_option_ids(preset.id)
        assert len(ids) == EXPECTED_PRESETS[preset.id]
        assert len(set(ids)) == len(ids)
        advanced = {option.id for option in ALL_OPTIONS if option.safety is Safety.ADVANCED}
        assert not advanced & set(ids)


def test_safe_option_ids_excludes_advanced() -> None:
    safe = safe_option_ids()
    assert len(safe) == 42
    advanced = {option.id for option in ALL_OPTIONS if option.safety is Safety.ADVANCED}
    assert not advanced & set(safe)


def test_chkdsk_recovery_files_require_advanced_opt_in() -> None:
    option = get_option("chkdsk_files")
    assert option.safety is Safety.ADVANCED
    assert not option.presets
    assert "chkdsk_files" not in safe_option_ids()
    assert all(
        "chkdsk_files" not in preset_option_ids(preset.id) for preset in PRESETS
    )


def test_get_option_and_unknown_id() -> None:
    assert get_option("user_temp").name == "User Temp"
    with pytest.raises(KeyError):
        get_option("does_not_exist")


def test_preset_lookup_rejects_unknown_preset() -> None:
    with pytest.raises(KeyError):
        preset_option_ids("weekly")


def test_every_kind_is_used_and_its_parameters_are_declared() -> None:
    used = {option.action.kind for option in ALL_OPTIONS}
    assert used == set(OperationKind)
    for option in ALL_OPTIONS:
        spec = KIND_SPECS[option.action.kind]
        names = set(option.action.params)
        assert spec.required <= names, option.id
        assert names <= spec.allowed, option.id


def test_parameter_values_are_tuples_of_strings_or_mappings() -> None:
    for option in ALL_OPTIONS:
        for name, value in option.action.params.items():
            assert isinstance(value, tuple), (option.id, name)
            assert value, (option.id, name)
            for entry in value:
                assert isinstance(entry, (str, dict)), (option.id, name)


def test_external_commands_have_file_and_arguments() -> None:
    option = get_option("arp_netbios")
    commands = option.action.values("Commands")
    assert [command["File"] for command in commands] == ["arp.exe", "nbtstat.exe", "nbtstat.exe"]
    assert commands[0]["Args"] == ("-d", "*")
    assert commands[2]["Optional"] is True
    assert "Optional" not in commands[0]


def test_every_option_has_english_text() -> None:
    catalog_ids = {option.id for option in ALL_OPTIONS}
    assert set(i18n.OPTION_TEXT_EN) == catalog_ids
    for option_id in catalog_ids:
        entry = i18n.OPTION_TEXT_EN[option_id]
        assert entry["name"].strip(), option_id
        assert entry["description"].strip(), option_id


def test_every_category_has_english_title() -> None:
    assert set(i18n.CATEGORY_TEXT_EN) == {category.id for category in CATEGORIES}


def test_preset_and_safety_text_keys_exist() -> None:
    for preset in PRESETS:
        assert preset.name_key in i18n.STRINGS["id"], preset.id
        assert preset.description_key in i18n.STRINGS["id"], preset.id
    for safety in Safety:
        assert safety.label_key in i18n.STRINGS["id"], safety.value


def test_no_option_triggers_an_unsupported_kind_for_advanced_data() -> None:
    # Guard against silent catalog drift: unknown kinds raise during validation.
    for option in ALL_OPTIONS:
        assert option.action.kind in KIND_SPECS, option.id
