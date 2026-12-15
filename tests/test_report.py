from __future__ import annotations

import csv
import io
import json
from datetime import datetime
from pathlib import Path

import pytest

from filecleaner.models import (
    CUSTOM_FOLDER_ID,
    OptionResult,
    Outcome,
    RunMode,
    RunReport,
    TargetResult,
)
from filecleaner.report import (
    describe,
    format_bytes,
    render_csv,
    render_json,
    render_text,
    write_report,
)

START = datetime(2026, 12, 14, 10, 30, 0)
END = datetime(2026, 12, 14, 10, 30, 2)


def make_report(mode: RunMode = RunMode.DRY) -> RunReport:
    targets = (
        TargetResult(
            option_id="user_temp",
            target="%TEMP%",
            outcome=Outcome.DRY if mode is RunMode.DRY else Outcome.OK,
            items=12,
            bytes=4096,
        ),
        TargetResult(
            option_id="user_temp",
            target="C:\\Windows\\Temp",
            outcome=Outcome.SKIPPED,
            missing=1,
            message_key="msg_missing_only_fmt",
            message_args=("1",),
        ),
    )
    custom = OptionResult(
        option_id=CUSTOM_FOLDER_ID,
        targets=(TargetResult(CUSTOM_FOLDER_ID, "D:\\Scratch", Outcome.OK, items=3, bytes=2048),),
    )
    return RunReport(
        mode=mode,
        started_at=START,
        finished_at=END,
        options=(OptionResult("user_temp", targets), custom),
    )


def test_format_bytes_boundaries() -> None:
    assert format_bytes(0) == "0 B"
    assert format_bytes(1023) == "1023 B"
    assert format_bytes(1024) == "1.0 KB"
    assert format_bytes(1536) == "1.5 KB"
    assert format_bytes(1024 * 1024) == "1.0 MB"
    assert format_bytes(5 * 1024**3) == "5.0 GB"


def test_describe_dry_and_real_entries() -> None:
    dry = TargetResult("user_temp", "%TEMP%", Outcome.DRY, items=5, bytes=1024)
    assert "5" in describe(dry, "id")
    assert "akan dihapus" in describe(dry, "id")

    real = TargetResult("user_temp", "%TEMP%", Outcome.OK, items=2, bytes=0)
    assert "dihapus" in describe(real, "id")
    assert "2.0 KB" not in describe(real, "id")


def test_describe_failed_and_missing_suffixes() -> None:
    failed = TargetResult("user_temp", "%TEMP%", Outcome.FAILED, items=1, failed=2)
    text = describe(failed, "id")
    assert "1 entri" in text
    assert "2 gagal" in text

    missing = TargetResult(
        "user_temp",
        "%TEMP%",
        Outcome.SKIPPED,
        message_key="msg_missing_only_fmt",
        message_args=("3",),
    )
    assert describe(missing, "id") == "3 target tidak ditemukan"


def test_render_text_contains_header_summary_and_rows() -> None:
    text = render_text(make_report(), "id")
    lines = text.splitlines()

    assert lines[0]
    assert "DRY-RUN" in text
    assert "Total tugas: 2" in text
    assert "OK: 1" in text and "DRY-RUN: 1" in text
    assert "OPSI User Temp -> DRY-RUN" in text
    assert "FOLDER Folder kustom -> OK" in text
    assert "  Target: %TEMP%" in text
    assert "4.0 KB" in text
    assert text.endswith("\n")


def test_render_text_english() -> None:
    text = render_text(make_report(RunMode.REAL), "en")
    assert "Mode : ACTIVE" in text
    assert "OPTION User Temp -> OK" in text
    assert "Total tasks: 2" in text
    assert "OK: 2" in text
    assert "Space freed: 6.0 KB" in text


def test_render_text_includes_global_warnings() -> None:
    report = RunReport(
        mode=RunMode.REAL,
        started_at=START,
        finished_at=END,
        options=(),
        warnings=("Restore point failed",),
    )

    text = render_text(report, "en")

    assert "! Restore point failed" in text


def test_render_json_includes_global_warnings() -> None:
    report = RunReport(
        mode=RunMode.REAL,
        started_at=START,
        finished_at=END,
        options=(),
        warnings=("Restore point failed",),
    )

    payload = json.loads(render_json(report))

    assert payload["warnings"] == ["Restore point failed"]


def test_render_csv_has_one_row_per_target() -> None:
    rows = list(csv.reader(io.StringIO(render_csv(make_report()))))
    assert rows[0][0] == "option_id"
    assert len(rows) == 4  # header + three targets
    assert rows[1][0] == "user_temp"
    assert rows[1][2] == "dry"
    assert rows[3][0] == CUSTOM_FOLDER_ID


def test_render_csv_neutralizes_formula_prefixes() -> None:
    report = RunReport(
        mode=RunMode.REAL,
        started_at=START,
        finished_at=END,
        options=(
            OptionResult(
                "user_temp",
                (
                    TargetResult(
                        "user_temp",
                        "=cmd|' /C calc'!A0",
                        Outcome.FAILED,
                        failed=1,
                        errors=("+boom",),
                        warnings=("@warn",),
                    ),
                ),
            ),
        ),
    )

    rows = list(csv.reader(io.StringIO(render_csv(report))))

    assert rows[1][1].startswith("'=")
    assert rows[1][7].startswith("'+")
    assert rows[1][8].startswith("'@")


def test_disk_delta_is_hidden_when_drives_differ() -> None:
    from filecleaner.disk import DiskSpace

    report = make_report(RunMode.REAL)
    report = RunReport(
        mode=report.mode,
        started_at=report.started_at,
        finished_at=report.finished_at,
        options=report.options,
        disk_before=DiskSpace(10 * 1024**3, 4 * 1024**3, 6 * 1024**3, "C:"),
        disk_after=DiskSpace(20 * 1024**3, 5 * 1024**3, 15 * 1024**3, "D:"),
    )

    payload = json.loads(render_json(report))

    assert payload["disk"]["free_delta"] is None
    assert "Free space change" not in render_text(report, "en")


def test_render_json_round_trips() -> None:
    payload = json.loads(render_json(make_report()))
    assert payload["mode"] == "dry"
    assert payload["totals"]["options"] == 2
    assert payload["totals"]["items"] == 15
    assert payload["totals"]["bytes"] == 6144
    assert payload["options"][0]["option_id"] == "user_temp"
    assert payload["options"][0]["targets"][0]["outcome"] == "dry"
    assert payload["options"][1]["targets"][0]["target"] == "D:\\Scratch"


def test_write_report_creates_unique_files(tmp_path: Path) -> None:
    report = make_report()
    first = write_report(report, tmp_path, "id", formats=("txt", "csv", "json"))
    second = write_report(report, tmp_path, "id", formats=("txt",))

    assert [path.suffix for path in first] == [".txt", ".csv", ".json"]
    assert all(path.is_file() for path in first)
    assert second[0].name != first[0].name
    assert second[0].stem.endswith("_2")
    assert "Cleanup_Report_20261214_103002" in second[0].name


def test_write_report_requires_existing_directory(tmp_path: Path) -> None:
    with pytest.raises(NotADirectoryError):
        write_report(make_report(), tmp_path / "missing")


def test_write_report_rejects_unknown_format_without_writing(
    tmp_path: Path,
) -> None:
    with pytest.raises(ValueError):
        write_report(make_report(), tmp_path, formats=("txt", "pdf"))

    assert list(tmp_path.iterdir()) == []


def test_report_counts_and_totals() -> None:
    report = make_report()
    assert report.count(Outcome.DRY) == 1
    assert report.count(Outcome.OK) == 1
    assert report.count(Outcome.SKIPPED) == 0
    assert report.items == 15
    assert report.bytes == 6144
    assert report.duration_seconds == 2.0


def test_render_html_is_standalone_and_escaped() -> None:
    from filecleaner.disk import DiskSpace
    from filecleaner.report import render_html

    report = RunReport(
        mode=RunMode.REAL,
        started_at=START,
        finished_at=END,
        options=(
            OptionResult(
                "user_temp",
                (
                    TargetResult(
                        "user_temp",
                        "C:\\Temp<script>alert(1)</script>",
                        Outcome.OK,
                        items=2,
                        bytes=2048,
                        warnings=("warn & <b>",),
                        errors=("err <i>",),
                    ),
                ),
            ),
        ),
        warnings=("global <warn>",),
        disk_before=DiskSpace(1000, 400, 600, "C:"),
        disk_after=DiskSpace(1000, 500, 500, "C:"),
    )

    html_text = render_html(report, "en")

    assert html_text.startswith("<!DOCTYPE html>")
    assert "<style>" in html_text
    assert "<script>" not in html_text
    assert "&lt;script&gt;" in html_text
    assert "&lt;warn&gt;" in html_text
    assert "&lt;b&gt;" in html_text
    assert "global &lt;warn&gt;" in html_text
    assert "Disk before" in html_text
    assert "Disk after" in html_text
    assert "Free space change" in html_text
    assert "+100 B" in html_text
    assert "TARGET DETAILS" in html_text


def test_render_text_and_json_include_disk_snapshots() -> None:
    from filecleaner.disk import DiskSpace
    from filecleaner.report import format_delta_bytes

    report = make_report(RunMode.REAL)
    report = RunReport(
        mode=report.mode,
        started_at=report.started_at,
        finished_at=report.finished_at,
        options=report.options,
        disk_before=DiskSpace(10 * 1024**3, 4 * 1024**3, 6 * 1024**3, "C:"),
        disk_after=DiskSpace(10 * 1024**3, 5 * 1024**3, 5 * 1024**3, "C:"),
    )

    text = render_text(report, "en")
    assert "Disk before : C: 4.0 GB free of 10.0 GB" in text
    assert "Disk after : C: 5.0 GB free of 10.0 GB" in text
    assert "Free space change : +1.0 GB (C:)" in text

    payload = json.loads(render_json(report))
    assert payload["disk"]["before"]["drive"] == "C:"
    assert payload["disk"]["free_delta"] == 1024**3

    assert format_delta_bytes(0) == "0 B"
    assert format_delta_bytes(-2048) == "-2.0 KB"
    assert format_delta_bytes(2048) == "+2.0 KB"


def test_write_report_supports_html(tmp_path: Path) -> None:
    from filecleaner.report import render_html

    paths = write_report(make_report(), tmp_path, "id", formats=("html",))
    assert [path.suffix for path in paths] == [".html"]
    content = paths[0].read_text(encoding="utf-8")
    assert content == render_html(make_report(), "id")
