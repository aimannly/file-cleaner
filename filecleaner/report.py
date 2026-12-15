"""Cleanup report rendering and export (txt, csv, json, html)."""

from __future__ import annotations

import csv
import html
import io
import json
from pathlib import Path

from .catalog import get_option
from .disk import DiskSpace
from .i18n import option_text, t
from .models import CUSTOM_FOLDER_ID, Outcome, RunReport, TargetResult

_RULE = "-" * 79
_REPORT_FORMATS = ("txt", "csv", "json", "html")
_CSV_INJECTION_PREFIXES = ("=", "+", "-", "@", "\t", "\r")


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


def format_delta_bytes(delta: int) -> str:
    """Signed byte delta such as ``+1.5 MB`` or ``-2.0 KB``."""
    if delta > 0:
        return "+" + format_bytes(delta)
    if delta < 0:
        return "-" + format_bytes(-delta)
    return format_bytes(0)


def describe_disk(space: DiskSpace, lang: str, label: str | None = None) -> str:
    """Localized ``C: 12.3 GB free of 48.5 GB`` line for a disk snapshot."""
    name = label or space.drive
    return t(
        lang,
        "disk_line_fmt",
        name,
        format_bytes(space.free),
        format_bytes(space.total),
    )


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


def _disk_lines(report: RunReport, lang: str) -> list[str]:
    lines: list[str] = []
    if report.disk_before is not None:
        lines.append(
            f"{t(lang, 'disk_before')} : {describe_disk(report.disk_before, lang)}"
        )
    if report.disk_after is not None:
        lines.append(
            f"{t(lang, 'disk_after')} : {describe_disk(report.disk_after, lang)}"
        )
    return lines


def _same_drive(before: DiskSpace, after: DiskSpace) -> bool:
    return before.drive.casefold() == after.drive.casefold()


def _disk_delta_lines(report: RunReport, lang: str) -> list[str]:
    before, after = report.disk_before, report.disk_after
    if before is None or after is None or not _same_drive(before, after):
        return []
    delta = after.free - before.free
    return [f"{t(lang, 'disk_delta')} : {format_delta_bytes(delta)} ({after.drive})"]


def render_text(report: RunReport, lang: str = "id") -> str:
    """Render the report as plain text (the legacy log format)."""
    mode_label = t(lang, "header_dry" if report.mode.value == "dry" else "header_active")
    lines = [
        t(lang, "log_title"),
        f"{t(lang, 'log_time')} : {report.finished_at:%Y-%m-%d %H:%M:%S}",
        f"{t(lang, 'log_mode')} : {mode_label}",
    ]
    lines.extend(_disk_lines(report, lang))
    lines.append(_RULE)
    lines.extend(
        [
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
    )
    if report.warnings:
        lines.extend(f"! {warning}" for warning in report.warnings)
    lines.extend(_disk_delta_lines(report, lang))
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


def _csv_cell(value: object) -> object:
    """Neutralize spreadsheet formula prefixes in text cells."""
    if not isinstance(value, str):
        return value
    if value.startswith(_CSV_INJECTION_PREFIXES):
        return "'" + value
    return value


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
                    _csv_cell(result.option_id),
                    _csv_cell(result.target),
                    _csv_cell(result.outcome.value),
                    result.items,
                    result.bytes,
                    result.failed,
                    result.missing,
                    _csv_cell(" | ".join(result.errors)),
                    _csv_cell(" | ".join(result.warnings)),
                ]
            )
    return buffer.getvalue()


def _disk_snapshot(space: DiskSpace | None) -> dict[str, object] | None:
    if space is None:
        return None
    return {
        "drive": space.drive,
        "total": space.total,
        "free": space.free,
        "used": space.used,
    }


def _disk_payload(report: RunReport) -> dict[str, object]:
    before, after = report.disk_before, report.disk_after
    delta = (
        after.free - before.free
        if before is not None
        and after is not None
        and _same_drive(before, after)
        else None
    )
    return {
        "before": _disk_snapshot(before),
        "after": _disk_snapshot(after),
        "free_delta": delta,
    }


def render_json(report: RunReport) -> str:
    """Structured report for machine consumption."""
    payload = {
        "mode": report.mode.value,
        "started_at": report.started_at.isoformat(timespec="seconds"),
        "finished_at": report.finished_at.isoformat(timespec="seconds"),
        "duration_seconds": round(report.duration_seconds, 3),
        "warnings": list(report.warnings),
        "disk": _disk_payload(report),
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


_HTML_STYLE = """
body { font-family: "Segoe UI", system-ui, sans-serif; margin: 2rem; color: #1f2430; background: #f7f8fa; }
h1 { font-size: 1.4rem; margin: 0 0 .25rem; }
h2 { font-size: 1.05rem; margin: 1.5rem 0 .5rem; }
.meta { color: #5b6475; margin: 0 0 1rem; }
.warn { color: #9a5b00; background: #fff4dc; padding: .5rem .75rem; border-radius: 6px; margin: .25rem 0; }
table { border-collapse: collapse; width: 100%; background: #fff; font-size: .92rem; }
th, td { border: 1px solid #d8dde6; padding: .4rem .55rem; text-align: left; vertical-align: top; }
th { background: #eef1f6; }
td.num { text-align: right; white-space: nowrap; }
.ok { color: #1a7f37; font-weight: 600; }
.dry { color: #9a6700; font-weight: 600; }
.skipped { color: #5b6475; font-weight: 600; }
.failed { color: #b42318; font-weight: 600; }
.small { color: #5b6475; font-size: .85rem; }
""".strip()


def _outcome_class(outcome: Outcome) -> str:
    return outcome.value


def _html_cell(text: str, css: str = "") -> str:
    escaped = html.escape(text)
    if css:
        return f'<td class="{css}">{escaped}</td>'
    return f"<td>{escaped}</td>"


def render_html(report: RunReport, lang: str = "id") -> str:
    """Standalone HTML report with inline CSS and no scripts.

    Every piece of dynamic text (option names, targets, errors, warnings) is
    passed through :func:`html.escape`.
    """
    mode_label = t(
        lang, "header_dry" if report.mode.value == "dry" else "header_active"
    )
    parts: list[str] = [
        "<!DOCTYPE html>",
        f'<html lang="{html.escape(lang)}">',
        "<head>",
        '<meta charset="utf-8">',
        f"<title>{html.escape(t(lang, 'log_title'))}</title>",
        f"<style>\n{_HTML_STYLE}\n</style>",
        "</head>",
        "<body>",
        f"<h1>{html.escape(t(lang, 'log_title'))}</h1>",
        '<p class="meta">',
        html.escape(
            f"{t(lang, 'log_time')} : {report.finished_at:%Y-%m-%d %H:%M:%S}"
        ),
        "<br>",
        html.escape(f"{t(lang, 'log_mode')} : {mode_label}"),
        "</p>",
    ]

    if report.disk_before is not None:
        line = f"{t(lang, 'disk_before')} : {describe_disk(report.disk_before, lang)}"
        parts.append(f"<p>{html.escape(line)}</p>")
    if report.disk_after is not None:
        line = f"{t(lang, 'disk_after')} : {describe_disk(report.disk_after, lang)}"
        parts.append(f"<p>{html.escape(line)}</p>")
    if (
        report.disk_before is not None
        and report.disk_after is not None
        and _same_drive(report.disk_before, report.disk_after)
    ):
        delta = report.disk_after.free - report.disk_before.free
        line = (
            f"{t(lang, 'disk_delta')} : {format_delta_bytes(delta)} "
            f"({report.disk_after.drive})"
        )
        parts.append(f"<p>{html.escape(line)}</p>")

    summary = t(
        lang,
        "log_summary_fmt",
        len(report.options),
        report.count(Outcome.OK),
        report.count(Outcome.DRY),
        report.count(Outcome.SKIPPED),
        report.count(Outcome.FAILED),
        f"{report.duration_seconds:.1f}",
    )
    parts.append(f"<p>{html.escape(summary)}</p>")
    parts.append(
        f"<p>{html.escape(t(lang, 'report_freed_fmt', format_bytes(report.bytes)))}</p>"
    )

    for warning in report.warnings:
        parts.append(f'<div class="warn">{html.escape("! " + warning)}</div>')

    headers = [
        t(lang, "run_summary_options"),
        t(lang, "detail_target"),
        t(lang, "report_col_outcome"),
        t(lang, "report_col_description"),
        t(lang, "report_col_items"),
        t(lang, "report_col_size"),
    ]
    parts.append("<h2>" + html.escape(t(lang, "report_details_title")) + "</h2>")
    parts.append("<table>")
    parts.append(
        "<thead><tr>"
        + "".join(f"<th>{html.escape(header)}</th>" for header in headers)
        + "</tr></thead>"
    )
    parts.append("<tbody>")
    for option in report.options:
        label = _label(option.option_id, lang)
        for result in option.targets:
            outcome_label = t(lang, result.outcome.label_key)
            cells = [
                _html_cell(label),
                _html_cell(result.target),
                _html_cell(outcome_label, _outcome_class(result.outcome)),
                _html_cell(describe(result, lang)),
                _html_cell(str(result.items), "num"),
                _html_cell(format_bytes(result.bytes), "num"),
            ]
            parts.append("<tr>" + "".join(cells) + "</tr>")
            for warning in result.warnings:
                parts.append(
                    f'<tr><td colspan="{len(headers)}" class="small">'
                    + html.escape("! " + warning)
                    + "</td></tr>"
                )
            for error in result.errors:
                parts.append(
                    f'<tr><td colspan="{len(headers)}" class="small failed">'
                    + html.escape("x " + error)
                    + "</td></tr>"
                )
    parts.append("</tbody>")
    parts.append("</table>")
    parts.append("</body>")
    parts.append("</html>")
    return "\n".join(parts) + "\n"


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

    rendered: list[tuple[str, str]] = []
    for extension in formats:
        if extension == "txt":
            rendered.append((render_text(report, lang), ".txt"))
        elif extension == "csv":
            rendered.append((render_csv(report), ".csv"))
        elif extension == "json":
            rendered.append((render_json(report), ".json"))
        elif extension == "html":
            rendered.append((render_html(report, lang), ".html"))
        else:
            raise ValueError(f"unsupported report format: {extension}")

    stem = f"Cleanup_Report_{report.finished_at:%Y%m%d_%H%M%S}"
    written: list[Path] = []
    for content, suffix in rendered:
        path = _unique_path(directory, stem, suffix)
        path.write_text(content, encoding="utf-8", newline="\n")
        written.append(path)
    return tuple(written)
