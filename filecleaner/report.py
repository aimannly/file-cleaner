"""Cleanup report rendering and export (txt, csv, json)."""

from __future__ import annotations

import csv
import io
import json
from pathlib import Path

from .catalog import get_option
from .i18n import option_text, t
from .models import CUSTOM_FOLDER_ID, Outcome, RunReport, TargetResult

_RULE = "-" * 79


def format_bytes(size: int) -> str:
    """Human readable size with one decimal for KB and above."""
    value = float(size)
    if value < 1024:
        return f"{int(value)} B"
    for unit in ("KB", "MB", "GB", "TB"):
        value /= 1024
        if value < 1024:
            return f"{value:.1f} {unit}"
    return f"{value:.1f} PB"


def _label(option_id: str, lang: str) -> str:
    if option_id == CUSTOM_FOLDER_ID:
        return t(lang, "menu_custom")
    option = get_option(option_id)
    return option_text(lang, option.id, option.name, option.description)[0]


def describe(result: TargetResult, lang: str) -> str:
    """Localized one-line summary for a target result."""
    if result.message_key is not None:
        return t(lang, result.message_key, *result.message_args)

    if result.outcome is Outcome.SKIPPED and not result.items:
        if result.missing:
            return t(lang, "msg_missing_only_fmt", result.missing)
        return t(lang, "msg_nothing_to_clean")

    if result.outcome is Outcome.DRY:
        verb = t(lang, "msg_will_delete")
    else:
        verb = t(lang, "msg_deleted")

    text = t(lang, "msg_entries_fmt", result.items, verb)
    if result.failed:
        text += t(lang, "msg_failed_suffix_fmt", result.failed)
    if result.missing:
        text += t(lang, "msg_missing_suffix_fmt", result.missing)
    if result.bytes:
        text += f" ({format_bytes(result.bytes)})"
    return text


def render_text(report: RunReport, lang: str = "id") -> str:
    """Render the report as plain text (the legacy log format)."""
    mode_label = t(lang, "header_dry" if report.mode.value == "dry" else "header_active")
    lines = [
        t(lang, "log_title"),
        f"{t(lang, 'log_time')} : {report.finished_at:%Y-%m-%d %H:%M:%S}",
        f"{t(lang, 'log_mode')} : {mode_label}",
        _RULE,
        t(
            lang,
            "log_summary_fmt",
            len(report.options),
            report.count(Outcome.OK),
            report.count(Outcome.DRY),
            report.count(Outcome.SKIPPED),
            report.count(Outcome.FAILED),
            f"{report.duration_seconds:.1f}",
        ),
        t(lang, "report_freed_fmt", format_bytes(report.bytes)),
    ]
    if report.warnings:
        lines.extend(f"! {warning}" for warning in report.warnings)
    lines.append(_RULE)

    for option in report.options:
        label = _label(option.option_id, lang)
        for result in option.targets:
            key = "log_folder_fmt" if option.option_id == CUSTOM_FOLDER_ID else "log_task_fmt"
            lines.append(
                t(lang, key, label, t(lang, result.outcome.label_key), describe(result, lang))
            )
            lines.append(f"  {t(lang, 'detail_target')}: {result.target}")
            lines.extend(f"  ! {warning}" for warning in result.warnings)
            lines.extend(f"  x {error}" for error in result.errors)

    return "\n".join(lines) + "\n"


def render_csv(report: RunReport) -> str:
    """Render one row per target result for spreadsheets."""
    buffer = io.StringIO(newline="")
    writer = csv.writer(buffer)
    writer.writerow(
        [
            "option_id",
            "target",
            "outcome",
            "items",
            "bytes",
            "failed",
            "missing",
            "errors",
            "warnings",
        ]
    )
    for option in report.options:
        for result in option.targets:
            writer.writerow(
                [
                    result.option_id,
                    result.target,
                    result.outcome.value,
                    result.items,
                    result.bytes,
                    result.failed,
                    result.missing,
                    " | ".join(result.errors),
                    " | ".join(result.warnings),
                ]
            )
    return buffer.getvalue()


def render_json(report: RunReport) -> str:
    """Structured report for machine consumption."""
    payload = {
        "mode": report.mode.value,
        "started_at": report.started_at.isoformat(timespec="seconds"),
        "finished_at": report.finished_at.isoformat(timespec="seconds"),
        "duration_seconds": round(report.duration_seconds, 3),
        "warnings": list(report.warnings),
        "totals": {
            "options": len(report.options),
            "items": report.items,
            "bytes": report.bytes,
            "ok": report.count(Outcome.OK),
            "dry": report.count(Outcome.DRY),
            "skipped": report.count(Outcome.SKIPPED),
            "failed": report.count(Outcome.FAILED),
        },
        "options": [
            {
                "option_id": option.option_id,
                "outcome": option.outcome.value,
                "items": option.items,
                "bytes": option.bytes,
                "failed": option.failed,
                "missing": option.missing,
                "targets": [
                    {
                        "target": result.target,
                        "outcome": result.outcome.value,
                        "items": result.items,
                        "bytes": result.bytes,
                        "failed": result.failed,
                        "missing": result.missing,
                        "message_key": result.message_key,
                        "message_args": list(result.message_args),
                        "errors": list(result.errors),
                        "warnings": list(result.warnings),
                    }
                    for result in option.targets
                ],
            }
            for option in report.options
        ],
    }
    return json.dumps(payload, indent=2, ensure_ascii=False) + "\n"


def _unique_path(directory: Path, stem: str, suffix: str) -> Path:
    candidate = directory / f"{stem}{suffix}"
    counter = 2
    while candidate.exists():
        candidate = directory / f"{stem}_{counter}{suffix}"
        counter += 1
    return candidate


def write_report(
    report: RunReport,
    directory: Path,
    lang: str = "id",
    formats: tuple[str, ...] = ("txt",),
) -> tuple[Path, ...]:
    """Write the report files and return their paths."""
    if not directory.is_dir():
        raise NotADirectoryError(str(directory))

    stem = f"Cleanup_Report_{report.finished_at:%Y%m%d_%H%M%S}"
    written: list[Path] = []
    for extension in formats:
        if extension == "txt":
            content, suffix = render_text(report, lang), ".txt"
        elif extension == "csv":
            content, suffix = render_csv(report), ".csv"
        elif extension == "json":
            content, suffix = render_json(report), ".json"
        else:
            raise ValueError(f"unsupported report format: {extension}")
        path = _unique_path(directory, stem, suffix)
        path.write_text(content, encoding="utf-8", newline="\n")
        written.append(path)
    return tuple(written)
