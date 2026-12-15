"""Filesystem option handlers (ClearFolder, DeleteFiles, DeletePaths, custom)."""

from __future__ import annotations

import os
from typing import TYPE_CHECKING

from .. import safety
from ..fsops import RemovalStats, clear_folder, remove
from ..models import (
    CUSTOM_FOLDER_ID,
    ActionSpec,
    OperationKind,
    Option,
    Outcome,
    RunMode,
    TargetResult,
)
from ..services import resume, suspend
from .pathing import dedupe, resolve_pattern

if TYPE_CHECKING:
    from . import Environment

_CLEAR_CONTENTS = frozenset({OperationKind.CLEAR_FOLDER})


def _patterns(action: ActionSpec) -> tuple[tuple[str, ...], tuple[str, ...]]:
    """Return (primary, extra) patterns for a filesystem action.

    For ClearFolder/DELETE_FILES the extra group is ``DeletePaths``; for
    DELETE_PATHS it is ``DeleteFiles``. Extras are always removed entirely.
    """
    primary = action.values("Paths")
    if action.kind is OperationKind.DELETE_PATHS:
        return primary, action.values("DeleteFiles")
    return primary, action.values("DeletePaths")


def _outcome(stats: RemovalStats, mode: RunMode, blocked: int) -> Outcome:
    if stats.failed or blocked:
        return Outcome.FAILED
    if stats.items:
        return Outcome.DRY if mode is RunMode.DRY else Outcome.OK
    return Outcome.SKIPPED


def run_path_option(option: Option, mode: RunMode, env: "Environment") -> tuple[TargetResult, ...]:
    """Run one catalog option whose kind touches the filesystem."""
    primary, extra = _patterns(option.action)
    dry_run = mode is RunMode.DRY
    display = " | ".join(primary + extra)
    blocked = 0
    missing = 0
    stats = RemovalStats()
    details: list[TargetResult] = []
    warnings: list[str] = []

    stop_services = option.action.values("StopServices")
    states = ()
    controller = None
    stop_failed = False
    if mode is RunMode.REAL and stop_services:
        controller = env.service_controller()
        states = suspend(stop_services, controller)
        for state in states:
            if not state.error:
                continue
            if state.existed:
                stats.add_error(f"{state.name}: {state.error}")
                stop_failed = True
            else:
                warnings.append(f"{state.name}: service not found")

    try:
        # A service that holds the target still runs when stop_failed is set;
        # deleting now would produce partial, misleading results.
        if not stop_failed:
            processed: set[str] = set()
            for group, clear_contents in ((primary, True), (extra, False)):
                for pattern in group:
                    matches = resolve_pattern(pattern)
                    if not matches:
                        missing += 1
                        continue
                    for raw_path in dedupe(matches):
                        key = safety.path_key(raw_path)
                        if key in processed:
                            continue
                        processed.add(key)
                        check = safety.check_catalog_target(raw_path)
                        if not check.ok:
                            blocked += 1
                            details.append(
                                TargetResult(
                                    option_id=option.id,
                                    target=raw_path,
                                    outcome=Outcome.FAILED,
                                    failed=1,
                                    message_key=check.error_key,
                                    message_args=check.error_args,
                                )
                            )
                            continue
                        target = check.path or raw_path
                        should_clear = (
                            clear_contents
                            and option.action.kind in _CLEAR_CONTENTS
                            and os.path.isdir(target)
                        )
                        if should_clear:
                            stats.merge(clear_folder(target, dry_run))
                        else:
                            stats.merge(remove(target, dry_run))
    finally:
        if controller is not None and states:
            warnings.extend(resume(states, controller))

    summary = TargetResult(
        option_id=option.id,
        target=display,
        outcome=_outcome(stats, mode, blocked),
        items=stats.items,
        bytes=stats.bytes,
        failed=stats.failed,
        missing=missing,
        errors=tuple(stats.errors),
        warnings=tuple(warnings),
    )
    return (summary, *details)


def run_custom_folders(folders: tuple[str, ...], mode: RunMode) -> tuple[TargetResult, ...]:
    """Clear the contents of each user-supplied folder after validation."""
    dry_run = mode is RunMode.DRY
    results: list[TargetResult] = []
    seen: set[str] = set()
    for raw in folders:
        check = safety.check_custom_folder(raw)
        if not check.ok:
            results.append(
                TargetResult(
                    option_id=CUSTOM_FOLDER_ID,
                    target=raw,
                    outcome=Outcome.FAILED,
                    failed=1,
                    message_key=check.error_key,
                    message_args=check.error_args,
                )
            )
            continue
        path = check.path or raw
        key = safety.path_key(path)
        if key in seen:
            continue
        seen.add(key)
        stats = clear_folder(path, dry_run)
        results.append(
            TargetResult(
                option_id=CUSTOM_FOLDER_ID,
                target=path,
                outcome=_outcome(stats, mode, 0),
                items=stats.items,
                bytes=stats.bytes,
                failed=stats.failed,
                errors=tuple(stats.errors),
            )
        )
    return tuple(results)
