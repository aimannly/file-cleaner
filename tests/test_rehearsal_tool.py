from __future__ import annotations

from pathlib import Path

from tools.rehearsal_m3_m4 import _decode_export, main, pending_entry_matches


def test_pending_entry_matches_strips_nt_prefix_and_normalizes_case() -> None:
    assert pending_entry_matches(
        r"\??\C:\Temp\X.TXT", Path(r"c:\temp\x.txt")
    )


def test_pending_entry_matches_rejects_empty_and_other_paths() -> None:
    assert not pending_entry_matches("", r"C:\Temp\x.txt")
    assert not pending_entry_matches(
        r"\??\C:\Temp\other.txt", r"C:\Temp\x.txt"
    )


def test_decode_export_handles_utf16_bom_and_utf8() -> None:
    text = "Windows Registry Editor Version 5.00\n"
    assert _decode_export(text.encode("utf-16")).startswith(
        "Windows Registry Editor"
    )
    assert _decode_export(b"plain utf-8") == "plain utf-8"


def test_main_refuses_to_run_without_explicit_yes(capsys) -> None:
    assert main([]) == 2
    output = capsys.readouterr().out
    assert "Refusing to run without --yes" in output
