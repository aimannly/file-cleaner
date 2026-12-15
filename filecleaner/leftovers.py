"""Leftover discovery and cleanup after a registry uninstall.

Scanning is read-only: paths are measured and the uninstall registry key is
checked, never modified. Cleanup validates every target again, exports every
selected registry key with ``reg export``, and aborts before deleting anything
if a backup fails. Files are removed with :mod:`filecleaner.fsops` unless the
caller opted into shredding for that item.
"""

from __future__ import annotations

import os
import re
import stat
from collections.abc import Iterator
from dataclasses import dataclass
from datetime import datetime
from pathlib import Path
from typing import TYPE_CHECKING

from . import safety
from .fsops import RemovalStats, _is_reparse, measure, remove
from .shred import DEFAULT_SHRED_PASSES, shred_tree
from .uninstall import UninstallPlan

if TYPE_CHECKING:
    from .system import SystemApi

_UNINSTALL_ROOTS = (
    r"HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall",
    r"HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall",
    r"HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall",
)
_SAFE_FILENAME = re.compile(r"[^A-Za-z0-9._-]+")


@dataclass(frozen=True)
class LeftoverCandidate:
    """One path or registry key offered for cleanup."""

    id: str
    kind: str
    target: str
    items: int = 0
    bytes: int = 0

    @property
    def is_registry(self) -> bool:
        return self.kind == "registry"


@dataclass(frozen=True)
class LeftoverSkip:
    """A candidate that was rejected before cleanup."""

    target: str
    reason_key: str
    reason_args: tuple[str, ...] = ()


@dataclass(frozen=True)
class LeftoverScan:
    program_name: str
    candidates: tuple[LeftoverCandidate, ...] = ()
    warnings: tuple[str, ...] = ()
    skipped: tuple[LeftoverSkip, ...] = ()


@dataclass(frozen=True)
class LeftoverBackup:
    key: str
    path: Path


@dataclass(frozen=True)
class LeftoverResult:
    candidate_id: str
    kind: str
    target: str
    outcome: str
    items: int = 0
    bytes: int = 0
    shredded: bool = False
    errors: tuple[str, ...] = ()
    message_key: str | None = None
    message_args: tuple[str, ...] = ()


@dataclass(frozen=True)
class CleanupOutcome:
    results: tuple[LeftoverResult, ...] = ()
    backups: tuple[LeftoverBackup, ...] = ()
    aborted: str = ""


@dataclass(frozen=True)
class ScheduledResult:
    """Result of scheduling one leftover path for deletion at reboot."""

    candidate_id: str
    kind: str
    target: str
    outcome: str
    items: int = 0
    failed: int = 0
    errors: tuple[str, ...] = ()
    message_key: str | None = None
    message_args: tuple[str, ...] = ()


@dataclass(frozen=True)
class ScheduleOutcome:
    results: tuple[ScheduledResult, ...] = ()
    aborted: str = ""


def check_uninstall_key(key: str) -> safety.PathCheck:
    """Accept only direct children of the three supported Uninstall roots."""
    text = (key or "").strip().rstrip("\\")
    if not text or safety.CONTROL_CHARS.search(text):
        return safety.PathCheck(error_key="err_registry_invalid")
    lowered = text.casefold()
    for root in _UNINSTALL_ROOTS:
        root_lower = root.casefold()
        if lowered == root_lower:
            return safety.PathCheck(error_key="err_registry_root")
        prefix = root_lower + "\\"
        if not lowered.startswith(prefix):
            continue
        child = text[len(root):].strip("\\")
        if not child or child in (".", ".."):
            return safety.PathCheck(error_key="err_registry_invalid")
        if "\\" in child:
            return safety.PathCheck(error_key="err_registry_nested")
        return safety.PathCheck(path=text)
    return safety.PathCheck(error_key="err_registry_outside")


def scan_leftovers(plan: UninstallPlan, api: "SystemApi") -> LeftoverScan:
    """Build a read-only list of leftover paths and the registry key."""
    warnings: list[str] = []
    skipped: list[LeftoverSkip] = []
    candidates: list[LeftoverCandidate] = []

    checked_paths: list[str] = []
    for raw in _path_candidates(plan):
        check = safety.check_leftover_path(raw)
        if not check.ok:
            skipped.append(
                LeftoverSkip(
                    raw,
                    check.error_key or "err_path_invalid_fmt",
                    check.error_args,
                )
            )
            continue
        target = check.path
        assert target is not None
        if not any(
            safety.same_or_under(target, existing) for existing in checked_paths
        ):
            checked_paths = [
                existing
                for existing in checked_paths
                if not safety.same_or_under(existing, target)
            ]
            checked_paths.append(target)

    for target in checked_paths:
        if not os.path.isdir(target):
            continue
        stats = measure(target)
        if stats.failed:
            warnings.extend(stats.errors)
            if stats.items == 0:
                continue
        candidates.append(
            LeftoverCandidate(
                id=f"path:{os.path.normcase(target)}",
                kind="path",
                target=target,
                items=stats.items,
                bytes=stats.bytes,
            )
        )

    if plan.registry_key:
        key = plan.registry_key.strip().rstrip("\\")
        check = check_uninstall_key(key)
        if not check.ok:
            skipped.append(
                LeftoverSkip(
                    key,
                    check.error_key or "err_registry_invalid",
                    check.error_args,
                )
            )
        else:
            try:
                exists = api.registry_key_exists(key)
            except Exception as exc:  # noqa: BLE001 - report unknown state
                warnings.append(f"{key}: {exc}")
            else:
                if exists:
                    candidates.append(
                        LeftoverCandidate(
                            id=f"registry:{key.casefold()}",
                            kind="registry",
                            target=key,
                            items=1,
                        )
                    )

    return LeftoverScan(
        program_name=plan.name,
        candidates=tuple(candidates),
        warnings=tuple(warnings),
        skipped=tuple(skipped),
    )


def delete_leftovers(
    scan: LeftoverScan,
    selected_ids: set[str] | frozenset[str],
    shred_ids: set[str] | frozenset[str],
    api: "SystemApi",
    *,
    backup_dir: Path,
    passes: int = DEFAULT_SHRED_PASSES,
) -> CleanupOutcome:
    """Back up selected registry keys, then delete the selected leftovers."""
    selected = [
        candidate
        for candidate in scan.candidates
        if candidate.id in selected_ids
    ]
    if not selected:
        return CleanupOutcome()

    results: list[LeftoverResult] = []
    registry_items: list[LeftoverCandidate] = []
    for candidate in selected:
        if not candidate.is_registry:
            continue
        check = check_uninstall_key(candidate.target)
        if not check.ok:
            results.append(
                _failed(candidate, check.error_key, check.error_args)
            )
            continue
        try:
            exists = api.registry_key_exists(candidate.target)
        except Exception as exc:  # noqa: BLE001 - unknown is not "gone"
            results.append(_failed(candidate, error=str(exc)))
            continue
        if exists:
            registry_items.append(candidate)
        else:
            results.append(_skipped(candidate))

    backups: list[LeftoverBackup] = []
    if registry_items:
        try:
            backup_dir.mkdir(parents=True, exist_ok=True)
        except OSError as exc:
            return CleanupOutcome(aborted=f"{backup_dir}: {exc}")
        stamp = datetime.now().strftime("%Y%m%d-%H%M%S-%f")
        for index, candidate in enumerate(registry_items, start=1):
            tail = candidate.target.rstrip("\\").rsplit("\\", 1)[-1]
            slug = _SAFE_FILENAME.sub("_", tail).strip("_") or "key"
            destination = backup_dir / f"{stamp}-{index:02d}-{slug}.reg"
            try:
                api.registry_export(candidate.target, str(destination))
            except Exception as exc:  # noqa: BLE001 - abort before any delete
                return CleanupOutcome(
                    aborted=f"{candidate.target}: {exc}"
                )
            backups.append(LeftoverBackup(candidate.target, destination))

    for candidate in selected:
        if candidate.is_registry:
            existing = next(
                (item for item in results if item.candidate_id == candidate.id),
                None,
            )
            if existing is not None:
                continue
            results.append(_delete_registry(candidate, api))
            continue
        results.append(
            _delete_path(
                candidate,
                shred=candidate.id in shred_ids,
                passes=passes,
            )
        )

    return CleanupOutcome(tuple(results), tuple(backups))


def schedule_leftovers(
    scan: LeftoverScan,
    selected_ids: set[str] | frozenset[str],
    api: "SystemApi",
) -> ScheduleOutcome:
    """Ask Windows to delete the selected leftover files at the next reboot.

    Only regular files are scheduled; directories, registry keys, and reparse
    points are never queued. Every target is validated again before the call.
    """
    selected = [
        candidate
        for candidate in scan.candidates
        if candidate.id in selected_ids
    ]
    if not selected:
        return ScheduleOutcome()

    results: list[ScheduledResult] = []
    for candidate in selected:
        if candidate.is_registry:
            results.append(
                ScheduledResult(
                    candidate_id=candidate.id,
                    kind=candidate.kind,
                    target=candidate.target,
                    outcome="unsupported",
                    message_key="leftovers_schedule_registry",
                )
            )
            continue

        check = safety.check_leftover_path(candidate.target)
        if not check.ok:
            results.append(
                ScheduledResult(
                    candidate_id=candidate.id,
                    kind=candidate.kind,
                    target=candidate.target,
                    outcome="failed",
                    message_key=check.error_key,
                    message_args=check.error_args,
                )
            )
            continue

        target = check.path or candidate.target
        if not os.path.exists(target):
            results.append(
                ScheduledResult(
                    candidate_id=candidate.id,
                    kind=candidate.kind,
                    target=target,
                    outcome="skipped",
                )
            )
            continue

        scheduled = 0
        failed = 0
        errors: list[str] = []
        try:
            files = tuple(_regular_files(target))
        except OSError as exc:
            files = ()
            failed += 1
            errors.append(f"{target}: {exc.strerror or exc}")

        for path in files:
            try:
                api.schedule_delete_on_reboot(path)
            except Exception as exc:  # noqa: BLE001 - report every failed file
                failed += 1
                if len(errors) < 5:
                    errors.append(f"{path}: {exc}")
                continue
            scheduled += 1

        if failed and scheduled:
            outcome = "partial"
        elif failed:
            outcome = "failed"
        elif scheduled:
            outcome = "scheduled"
        else:
            outcome = "skipped"
        results.append(
            ScheduledResult(
                candidate_id=candidate.id,
                kind=candidate.kind,
                target=target,
                outcome=outcome,
                items=scheduled,
                failed=failed,
                errors=tuple(errors),
            )
        )
    return ScheduleOutcome(tuple(results))


def _regular_files(root: str) -> Iterator[str]:
    """Yield regular files under *root* without following reparse points."""
    stack = [root]
    while stack:
        current = stack.pop()
        try:
            info = os.stat(current, follow_symlinks=False)
        except FileNotFoundError:
            continue
        if _is_reparse(info):
            continue
        if not stat.S_ISDIR(info.st_mode):
            if stat.S_ISREG(info.st_mode):
                yield current
            continue

        with os.scandir(current) as entries:
            children = sorted(
                entries, key=lambda entry: (entry.name.casefold(), entry.name)
            )
        stack.extend(entry.path for entry in reversed(children))


def _path_candidates(plan: UninstallPlan) -> tuple[str, ...]:
    raw: list[str] = []
    location = _clean_path(plan.install_location)
    if location:
        raw.append(location)
    file = plan.file.strip().strip('"')
    if file and os.path.isabs(file):
        parent = os.path.dirname(os.path.normpath(file))
        if parent:
            raw.append(parent)

    unique: list[str] = []
    seen: set[str] = set()
    for item in raw:
        key = os.path.normcase(os.path.normpath(item))
        if key in seen:
            continue
        seen.add(key)
        unique.append(os.path.normpath(item))
    return tuple(unique)


def _clean_path(raw: str) -> str:
    text = (raw or "").strip().strip('"').strip()
    if not text:
        return ""
    try:
        return os.path.normpath(os.path.expandvars(text))
    except OSError:
        return text


def _delete_path(
    candidate: LeftoverCandidate, *, shred: bool, passes: int
) -> LeftoverResult:
    check = safety.check_leftover_path(candidate.target)
    if not check.ok:
        return _failed(candidate, check.error_key, check.error_args)

    target = check.path or candidate.target
    stats: RemovalStats = (
        shred_tree(target, passes) if shred else remove(target, dry_run=False)
    )
    outcome = "failed" if stats.failed else ("ok" if stats.items else "skipped")
    return LeftoverResult(
        candidate_id=candidate.id,
        kind=candidate.kind,
        target=target,
        outcome=outcome,
        items=stats.items,
        bytes=stats.bytes,
        shredded=shred,
        errors=tuple(stats.errors),
    )


def _delete_registry(
    candidate: LeftoverCandidate, api: "SystemApi"
) -> LeftoverResult:
    try:
        api.delete_registry_tree(candidate.target)
    except Exception as exc:  # noqa: BLE001 - report the Windows error
        return _failed(candidate, error=str(exc))
    try:
        survived = api.registry_key_exists(candidate.target)
    except Exception as exc:  # noqa: BLE001 - unknown key state
        return _failed(candidate, error=str(exc))
    if survived:
        return _failed(candidate, message_key="err_registry_survived")
    return LeftoverResult(
        candidate_id=candidate.id,
        kind=candidate.kind,
        target=candidate.target,
        outcome="ok",
        items=1,
    )


def _failed(
    candidate: LeftoverCandidate,
    message_key: str | None = None,
    message_args: tuple[str, ...] = (),
    *,
    error: str = "",
) -> LeftoverResult:
    return LeftoverResult(
        candidate_id=candidate.id,
        kind=candidate.kind,
        target=candidate.target,
        outcome="failed",
        errors=(error,) if error else (),
        message_key=message_key,
        message_args=message_args,
    )


def _skipped(candidate: LeftoverCandidate) -> LeftoverResult:
    return LeftoverResult(
        candidate_id=candidate.id,
        kind=candidate.kind,
        target=candidate.target,
        outcome="skipped",
    )
