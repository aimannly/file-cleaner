from __future__ import annotations

import re

import pytest

from filecleaner import i18n
from filecleaner.i18n import (
    CATEGORY_TEXT_EN,
    OPTION_TEXT_EN,
    STRINGS,
    category_title,
    option_text,
    t,
)

_PLACEHOLDER = re.compile(r"\{(\d+)\}")


def test_both_languages_cover_the_same_keys() -> None:
    assert set(STRINGS["id"]) == set(STRINGS["en"])
    assert i18n.SUPPORTED_LANGUAGES == ("id", "en")


def test_no_empty_translations() -> None:
    for lang, table in STRINGS.items():
        empty = [key for key, value in table.items() if not value.strip()]
        assert not empty, f"{lang} has empty values: {empty[:5]}"


def test_placeholders_match_between_languages() -> None:
    for key, value in STRINGS["id"].items():
        id_args = sorted(_PLACEHOLDER.findall(value))
        en_args = sorted(_PLACEHOLDER.findall(STRINGS["en"][key]))
        assert id_args == en_args, f"placeholder mismatch for {key}"


def test_newer_gui_wording_overrides_older_duplicates() -> None:
    assert "folder log" in STRINGS["id"]["settings_log_desc"]
    assert "log folder" in STRINGS["en"]["settings_log_desc"]


def test_t_formats_positional_placeholders() -> None:
    assert t("id", "header_selected_fmt", 3) == "3 dipilih"
    assert t("en", "header_selected_fmt", 7) == "7 selected"


def test_t_falls_back_to_english_then_key() -> None:
    assert t("id", "header_selected_fmt") == "{0} dipilih"
    assert t("xx", "header_dry") == "DRY-RUN"
    assert t("id", "missing_key_xyz") == "missing_key_xyz"


def test_t_returns_raw_text_when_formatting_fails() -> None:
    assert t("id", "header_selected_fmt", "a", "b") == "a dipilih"
    raw = STRINGS["id"]["exec_progress_fmt"]
    assert "{1}" in raw
    assert t("id", "exec_progress_fmt", "only-one-arg") == raw


def test_t_returns_raw_text_when_named_placeholder_is_missing(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    monkeypatch.setitem(STRINGS["id"], "test_named_placeholder", "Value {missing}")

    assert t("id", "test_named_placeholder", "arg") == "Value {missing}"


def test_option_text_uses_english_catalog_when_available() -> None:
    name, description = option_text("en", "user_temp", "User Temp", "desc-id")
    assert name == "User Temp"
    assert description.startswith("Removes temporary files")


def test_option_text_keeps_indonesian_catalog_text() -> None:
    assert option_text("id", "user_temp", "Temp Pengguna", "desc-id") == (
        "Temp Pengguna",
        "desc-id",
    )


def test_option_text_falls_back_to_catalog_when_english_is_missing() -> None:
    assert option_text("en", "not_in_english", "Nama ID", "Desc ID") == ("Nama ID", "Desc ID")


def test_category_title_translation() -> None:
    assert category_title("en", "cat-1", "File Sementara") == "Temporary Files & System Logs"
    assert category_title("id", "cat-1", "File Sementara") == "File Sementara"
    assert category_title("en", "cat-99", "Lainnya") == "Lainnya"


@pytest.mark.parametrize("option_id", sorted(OPTION_TEXT_EN))
def test_english_options_have_name_and_description(option_id: str) -> None:
    entry = OPTION_TEXT_EN[option_id]
    assert entry["name"].strip()
    assert entry["description"].strip()


def test_english_options_cover_every_category() -> None:
    assert set(CATEGORY_TEXT_EN) == {f"cat-{index}" for index in range(1, 9)}
