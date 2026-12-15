"""Handlers for non-filesystem option kinds.

Dry runs never mutate anything: they only read what is needed to preview (for
example registry value names or large processes). Every real call goes through
the injectable :class:`~filecleaner.system.SystemApi`, so tests can verify the
exact calls without touching the machine.
"""

from __future__ import annotations

import os
from collections.abc import Mapping
from datetime import datetime
from typing import TYPE_CHECKING

from .. import safety
from ..fsops import RemovalStats, measure, remove
from ..models import (
    SUCCESS_EXIT_CODES,
    ActionSpec,
    OperationKind,
    Option,
    Outcome,
    RunMode,
    TargetResult,
)
from ..services import resume, suspend
from ..system import SystemCallError
from .filesystem import _outcome
from .pathing import dedupe, resolve_pattern

if TYPE_CHECKING:
    from ..system import ProcessInfo, SystemApi
    from . import Environment

_SILENT_CLEANUP = "SilentCleanup"
_MIN_WORKING_SET_BYTES = 100 * 1024 * 1024
_COMMAND_TIMEOUT = 300.0
_DISM_TIMEOUT = 3600.0
_CLEANMGR_TIMEOUT = 3600.0
_UNSAFE_COMMAND_CHARS = frozenset('\\/:*?"<>|')


def run_system_option(option: Option, mode: RunMode, env: "Environment") -> TargetResult:
    """Dispatch one system option; always returns exactly one target result."""
    handler = _HANDLERS.get(option.action.kind)
    kind = option.action.kind
    if handler is None:
        return TargetResult(
            option_id=option.id,
            target=kind.value,
            outcome=Outcome.FAILED,
            failed=1,
            message_key="msg_unknown_kind_fmt",
            message_args=(kind.value,),
        )
    return handler(option, mode, env, env.system_api())


def _failure(option: Option, target: str, message: str, *, args: tuple[str, ...]) -> TargetResult:
    return TargetResult(
        option_id=option.id,
        target=target,
        outcome=Outcome.FAILED,
        failed=1,
        errors=(message,),
        message_key="msg_exception_fmt",
        message_args=args,
    )


def _display_command(file: str, args: tuple[str, ...]) -> str:
    return " ".join((file, *args))


def _dism(option: Option, mode: RunMode, env: "Environment", api: "SystemApi") -> TargetResult:
    action = option.action
    args = action.values("Arguments")
    display = _display_command("dism.exe", args)
    if mode is RunMode.DRY:
        return TargetResult(option.id, display, Outcome.DRY, message_key="msg_dry_run_fmt")
    try:
        code = api.run_command("dism.exe", args, _DISM_TIMEOUT)
    except Exception as exc:
        return _failure(option, display, str(exc), args=(str(exc),))
    outcome = Outcome.OK if code in SUCCESS_EXIT_CODES else Outcome.FAILED
    return TargetResult(
        option_id=option.id,
        target=display,
        outcome=outcome,
        failed=0 if outcome is Outcome.OK else 1,
        message_key="msg_exit_code_fmt",
        message_args=(str(code),),
    )


def _parse_commands(raw: object) -> tuple[tuple[str, tuple[str, ...], bool], ...]:
    if not isinstance(raw, (tuple, list)) or not raw:
        raise ValueError("Commands must be a non-empty sequence")
    parsed = []
    for item in raw:
        if not isinstance(item, Mapping):
            raise ValueError("each command must be a mapping")
        file = str(item.get("File", "")).strip()
        if (
            not file
            or file != os.path.basename(file)
            or not file.isprintable()
            or any(char in _UNSAFE_COMMAND_CHARS for char in file)
        ):
            raise ValueError(f"unsafe command name: {file!r}")
        args = item.get("Args", ())
        if isinstance(args, str) or not isinstance(args, (tuple, list)):
            raise ValueError(f"{file}: Args must be a sequence")
        parsed.append((file, tuple(str(arg) for arg in args), bool(item.get("Optional", False))))
    return tuple(parsed)


def _external(
    option: Option, mode: RunMode, env: "Environment", api: "SystemApi"
) -> TargetResult:
    try:
        commands = _parse_commands(option.action.params.get("Commands"))
    except ValueError as exc:
        return _failure(option, "ExternalSequence", str(exc), args=(str(exc),))

    display = " ; ".join(_display_command(file, args) for file, args, _ in commands)
    if mode is RunMode.DRY:
        return TargetResult(option.id, display, Outcome.DRY, message_key="msg_dry_run_fmt")

    done = 0
    errors: list[str] = []
    warnings: list[str] = []
    for file, args, optional in commands:
        try:
            code = api.run_command(file, args, _COMMAND_TIMEOUT)
        except Exception as exc:
            errors.append(f"{file}: {exc}")
            continue
        if code == 0:
            done += 1
        elif optional:
            warnings.append(f"{file}: exit code {code} (optional, skipped)")
        else:
            errors.append(f"{file}: exit code {code}")

    if errors:
        detail = " ; ".join((*errors, *warnings))
        return TargetResult(
            option_id=option.id,
            target=display,
            outcome=Outcome.FAILED,
            failed=len(errors),
            errors=tuple(errors),
            warnings=tuple(warnings),
            message_key="msg_cmd_mixed_fmt",
            message_args=(str(done), str(len(errors)), detail),
        )
    return TargetResult(
        option_id=option.id,
        target=display,
        outcome=Outcome.OK,
        warnings=tuple(warnings),
        message_key="msg_cmd_ok_fmt",
        message_args=(str(done),),
    )


def _dns(option: Option, mode: RunMode, env: "Environment", api: "SystemApi") -> TargetResult:
    target = "DNS resolver cache"
    if mode is RunMode.DRY:
        return TargetResult(option.id, target, Outcome.DRY, message_key="msg_dns_dry")
    try:
        api.flush_dns()
    except Exception as exc:
        return _failure(option, target, str(exc), args=(str(exc),))
    return TargetResult(option.id, target, Outcome.OK, message_key="msg_dns_ok")


def _clipboard(
    option: Option, mode: RunMode, env: "Environment", api: "SystemApi"
) -> TargetResult:
    target = "Clipboard"
    if mode is RunMode.DRY:
        return TargetResult(option.id, target, Outcome.DRY, message_key="msg_clipboard_dry")
    try:
        api.clear_clipboard()
    except Exception as exc:
        return _failure(option, target, str(exc), args=(str(exc),))
    return TargetResult(option.id, target, Outcome.OK, message_key="msg_clipboard_ok")


def _registry(
    option: Option, mode: RunMode, env: "Environment", api: "SystemApi"
) -> TargetResult:
    keys = option.action.values("Paths")
    target = " | ".join(keys)
    dry_run = mode is RunMode.DRY
    removed = 0
    failed = 0
    missing = 0
    errors: list[str] = []

    for key in keys:
        try:
            if not api.registry_key_exists(key):
                missing += 1
                continue
            values = api.registry_values(key)
        except Exception as exc:
            failed += 1
            errors.append(f"{key}: {exc}")
            continue

        for name in values:
            if dry_run:
                removed += 1
                continue
            try:
                api.delete_registry_value(key, name)
                removed += 1
            except Exception as exc:
                failed += 1
                errors.append(f"{key}\\{name}: {exc}")

    if failed:
        outcome = Outcome.FAILED
    elif removed:
        outcome = Outcome.DRY if dry_run else Outcome.OK
    else:
        outcome = Outcome.SKIPPED
    return TargetResult(
        option_id=option.id,
        target=target,
        outcome=outcome,
        items=removed,
        failed=failed,
        missing=missing,
        errors=tuple(errors),
    )


def _task_name(action: ActionSpec) -> str:
    values = action.values("TaskPath")
    path = values[0] if values else "\\"
    full = path.rstrip("\\") + "\\" + _SILENT_CLEANUP
    return full if full.startswith("\\") else "\\" + full


def _scheduled_task(
    option: Option, mode: RunMode, env: "Environment", api: "SystemApi"
) -> TargetResult:
    full_name = _task_name(option.action)
    if mode is RunMode.DRY:
        return TargetResult(
            option_id=option.id,
            target=full_name,
            outcome=Outcome.DRY,
            message_key="msg_task_trigger_fmt",
            message_args=(full_name,),
        )
    try:
        api.start_task(full_name)
    except Exception as exc:
        return TargetResult(
            option_id=option.id,
            target=full_name,
            outcome=Outcome.FAILED,
            failed=1,
            errors=(str(exc),),
            message_key="msg_task_failed_fmt",
            message_args=(full_name, str(exc)),
        )
    return TargetResult(
        option_id=option.id, target=full_name, outcome=Outcome.OK, message_key="msg_task_ok"
    )


def _event_logs(
    option: Option, mode: RunMode, env: "Environment", api: "SystemApi"
) -> TargetResult:
    logs = option.action.values("Logs")
    joined = ", ".join(logs)
    if mode is RunMode.DRY:
        return TargetResult(
            option_id=option.id,
            target=joined,
            outcome=Outcome.DRY,
            message_key="msg_eventlog_dry_fmt",
            message_args=(joined,),
        )

    cleared = 0
    errors: list[str] = []
    for log in logs:
        try:
            api.clear_event_log(log)
            cleared += 1
        except Exception as exc:
            errors.append(f"{log}: {exc}")

    failed = len(errors)
    if cleared == 0:
        return TargetResult(
            option_id=option.id,
            target=joined,
            outcome=Outcome.FAILED,
            failed=failed,
            errors=tuple(errors),
            message_key="msg_eventlog_none",
        )
    return TargetResult(
        option_id=option.id,
        target=joined,
        outcome=Outcome.FAILED if failed else Outcome.OK,
        items=cleared,
        failed=failed,
        errors=tuple(errors),
        message_key="msg_eventlog_done_fmt",
        message_args=(str(cleared), str(failed)),
    )


def _cleanmgr(
    option: Option, mode: RunMode, env: "Environment", api: "SystemApi"
) -> TargetResult:
    target = "cleanmgr.exe /verylowdisk"
    if mode is RunMode.DRY:
        return TargetResult(option.id, target, Outcome.DRY, message_key="msg_dry_run_fmt")
    try:
        code = api.run_command("cleanmgr.exe", ("/verylowdisk",), _CLEANMGR_TIMEOUT)
    except Exception as exc:
        return _failure(option, target, str(exc), args=(str(exc),))
    if code == 0:
        return TargetResult(option.id, target, Outcome.OK, message_key="msg_cleanmgr_ok")
    return TargetResult(
        option_id=option.id,
        target=target,
        outcome=Outcome.FAILED,
        failed=1,
        message_key="msg_cleanmgr_exit_fmt",
        message_args=(str(code),),
    )


def _trim(
    option: Option, mode: RunMode, env: "Environment", api: "SystemApi"
) -> TargetResult:
    target = "working set >= 100 MB"
    try:
        processes: tuple[ProcessInfo, ...] = api.eligible_processes(_MIN_WORKING_SET_BYTES)
    except Exception as exc:
        return _failure(option, target, str(exc), args=(str(exc),))
    if not processes:
        return TargetResult(
            option_id=option.id,
            target=target,
            outcome=Outcome.SKIPPED,
            missing=1,
            message_key="msg_no_process_100",
        )
    if mode is RunMode.DRY:
        return TargetResult(
            option_id=option.id,
            target=target,
            outcome=Outcome.DRY,
            message_key="msg_processes_trim_fmt",
            message_args=(str(len(processes)),),
        )

    trimmed = 0
    errors: list[str] = []
    for process in processes:
        try:
            if api.trim_process(process.pid):
                trimmed += 1
            else:
                errors.append(f"{process.name}: EmptyWorkingSet failed")
        except Exception as exc:
            errors.append(f"{process.name}: {exc}")

    if trimmed == 0:
        return TargetResult(
            option_id=option.id,
            target=target,
            outcome=Outcome.FAILED,
            failed=max(len(errors), 1),
            errors=tuple(errors),
            message_key="msg_no_process_trimmed",
        )
    return TargetResult(
        option_id=option.id,
        target=target,
        outcome=Outcome.FAILED if errors else Outcome.OK,
        items=trimmed,
        failed=len(errors),
        errors=tuple(errors),
        message_key="msg_processes_trimmed_fmt",
        message_args=(str(trimmed), str(len(errors))),
    )


def _explorer(
    option: Option, mode: RunMode, env: "Environment", api: "SystemApi"
) -> TargetResult:
    patterns = option.action.values("Patterns")
    target = " | ".join(patterns)
    paths = dedupe(
        match for pattern in patterns for match in resolve_pattern(pattern)
    )
    if not paths:
        return TargetResult(
            option_id=option.id,
            target=target,
            outcome=Outcome.SKIPPED,
            missing=1,
            message_key="msg_explorer_missing",
        )

    if mode is RunMode.DRY:
        stats = RemovalStats()
        for path in paths:
            check = safety.check_catalog_target(path)
            if not check.ok:
                stats.add_error(f"{path}: {check.error_key}")
                continue
            stats.merge(measure(check.path or path))
        return TargetResult(
            option_id=option.id,
            target=target,
            outcome=_outcome(stats, RunMode.DRY, 0),
            items=stats.items,
            bytes=stats.bytes,
            failed=stats.failed,
            errors=tuple(stats.errors),
            message_key="msg_explorer_dry_fmt",
            message_args=(str(len(paths)),),
        )

    stats = RemovalStats()
    stopped = False
    stop_failed = False
    stop_error = ""
    try:
        if api.explorer_running():
            try:
                api.stop_explorer()
                stopped = True
            except Exception as exc:
                stop_failed = True
                stop_error = str(exc) or exc.__class__.__name__
                stats.add_error(f"explorer: {exc}")
        # Explorer still holds the cache files; deleting them now would only
        # produce partial, misleading results.
        if not stop_failed:
            for path in paths:
                check = safety.check_catalog_target(path)
                if not check.ok:
                    stats.add_error(f"{path}: {check.error_key}")
                    continue
                stats.merge(remove(check.path or path, dry_run=False))
    finally:
        if stopped:
            try:
                api.start_explorer()
            except Exception as exc:
                stats.add_error(f"explorer: {exc}")

    return TargetResult(
        option_id=option.id,
        target=target,
        outcome=_outcome(stats, RunMode.REAL, 0),
        items=stats.items,
        bytes=stats.bytes,
        failed=stats.failed,
        errors=tuple(stats.errors),
        message_key="msg_explorer_close_fmt" if stop_failed else None,
        message_args=(stop_error,) if stop_failed else (),
    )


def _recycle_bin(
    option: Option, mode: RunMode, env: "Environment", api: "SystemApi"
) -> TargetResult:
    target = "Recycle Bin"
    if mode is RunMode.DRY:
        return TargetResult(option.id, target, Outcome.DRY, message_key="msg_recycle_dry")

    try:
        drives = api.logical_drives()
    except Exception as exc:
        return _failure(option, target, str(exc), args=(str(exc),))

    cleared = 0
    missing = 0
    errors: list[str] = []
    for drive in drives:
        try:
            if not api.has_recycle_bin(drive):
                missing += 1
                continue
            api.empty_recycle_bin(drive)
            cleared += 1
        except Exception as exc:
            errors.append(f"{drive}: {exc}")

    if cleared == 0 and not errors:
        return TargetResult(
            option_id=option.id,
            target=target,
            outcome=Outcome.SKIPPED,
            missing=missing,
            message_key="msg_recycle_none",
        )
    return TargetResult(
        option_id=option.id,
        target=target,
        outcome=Outcome.FAILED if errors else Outcome.OK,
        items=cleared,
        failed=len(errors),
        missing=missing,
        errors=tuple(errors),
        message_key="msg_recycle_summary_fmt",
        message_args=(str(cleared), str(len(errors)), str(missing)),
    )


def _next_catroot_name(directory: str) -> str:
    stamp = datetime.now().strftime("%Y%m%d_%H%M%S")
    base = f"catroot2.old_{stamp}"
    candidate = base
    counter = 2
    while os.path.exists(os.path.join(directory, candidate)):
        candidate = f"{base}_{counter}"
        counter += 1
    return candidate


def _catroot2(
    option: Option, mode: RunMode, env: "Environment", api: "SystemApi"
) -> TargetResult:
    path = api.catroot2_path()
    if not os.path.isdir(path):
        return TargetResult(
            option_id=option.id,
            target=path,
            outcome=Outcome.SKIPPED,
            missing=1,
            message_key="msg_folder_missing_fmt",
            message_args=(path,),
        )
    if safety.chain_contains_reparse(path):
        return TargetResult(
            option_id=option.id,
            target=path,
            outcome=Outcome.FAILED,
            failed=1,
            message_key="msg_reparse_blocked_fmt",
            message_args=(path,),
        )
    if mode is RunMode.DRY:
        return TargetResult(
            option_id=option.id,
            target=path,
            outcome=Outcome.DRY,
            message_key="msg_catroot2_dry_fmt",
            message_args=(path,),
        )

    controller = env.service_controller()
    states = suspend(("cryptsvc",), controller)
    warnings: list[str] = []
    errors: list[str] = []
    stop_failed = False
    stop_error = ""
    for state in states:
        if state.error is None:
            continue
        if state.existed:
            stop_failed = True
            stop_error = state.error
            errors.append(f"{state.name}: {state.error}")
        else:
            warnings.append(f"{state.name}: service not found")

    directory = os.path.dirname(path)
    outcome = Outcome.OK
    message_key = "msg_catroot2_ok_fmt"
    message_args: tuple[str, ...] = ()
    try:
        # Renaming while cryptsvc still runs risks corrupting the update cache.
        if stop_failed:
            outcome = Outcome.FAILED
            message_key = "msg_catroot2_stop_failed_fmt"
            message_args = (stop_error,)
        else:
            new_name = _next_catroot_name(directory)
            api.rename_path(path, os.path.join(directory, new_name))
            message_args = (new_name,)
    except (OSError, SystemCallError) as exc:
        outcome = Outcome.FAILED
        message_key = "msg_catroot2_failed_fmt"
        message_args = (str(exc),)
        errors.append(str(exc))
    finally:
        warnings.extend(resume(states, controller))

    return TargetResult(
        option_id=option.id,
        target=path,
        outcome=outcome,
        items=1 if outcome is Outcome.OK else 0,
        failed=1 if outcome is Outcome.FAILED else 0,
        errors=tuple(errors),
        warnings=tuple(warnings),
        message_key=message_key,
        message_args=message_args,
    )


_HANDLERS = {
    OperationKind.DISM: _dism,
    OperationKind.EXTERNAL_SEQUENCE: _external,
    OperationKind.DNS_CACHE: _dns,
    OperationKind.CLIPBOARD: _clipboard,
    OperationKind.REGISTRY_VALUES: _registry,
    OperationKind.SCHEDULED_TASK: _scheduled_task,
    OperationKind.EVENT_LOGS: _event_logs,
    OperationKind.CLEANMGR: _cleanmgr,
    OperationKind.TRIM_WORKING_SET: _trim,
    OperationKind.EXPLORER_CACHE: _explorer,
    OperationKind.RECYCLE_BIN: _recycle_bin,
    OperationKind.CATROOT2: _catroot2,
}
