"""Detection and cleanup of orphaned Win32 services and scheduled tasks.

Scanning is read-only: service registry keys and task XML are inspected but
never modified. A candidate is an orphan only when its executable (or, for a
shared svchost service, its service DLL) is definitely missing; targets that
cannot be verified (access errors, offline drives, unresolved account-specific
variables) are skipped instead.

Cleanup re-validates every selected candidate, exports the service key or task
XML before touching anything, and aborts before the first deletion when a
backup fails. Task XML backups are UTF-16 with a BOM, the format Task Scheduler
accepts through ``schtasks /Create /XML``. Services are removed with
``sc.exe delete`` and tasks with ``schtasks /Delete /F``; both are argument
vectors without a shell.
"""

from __future__ import annotations

import os
import re
import shutil
import stat
import xml.etree.ElementTree as ET
from dataclasses import dataclass
from datetime import datetime
from enum import Enum
from pathlib import Path
from typing import TYPE_CHECKING

from . import safety

if TYPE_CHECKING:
    from .system import ServiceEntry, SystemApi

_SERVICES_ROOT = r"HKLM:\SYSTEM\CurrentControlSet\Services"
_SERVICE_WIN32_MASK = 0x30
_SERVICE_SHARE_PROCESS = 0x20
_SAFE_FILENAME = re.compile(r"[^A-Za-z0-9._-]+")

_SERVICE_REASON_MISSING_IMAGE = "missing_image"
_SERVICE_REASON_MISSING_DLL = "missing_service_dll"
_TASK_REASON_MISSING_COMMAND = "missing_command"

# Environment variables that have the same meaning for every account and
# service context. Account-specific variables (USERPROFILE, TEMP, ...) are not
# expanded because a service or task may run under a different profile.
_MACHINE_ENV_VARS = {
    "systemroot": "SystemRoot",
    "windir": "windir",
    "systemdrive": "SystemDrive",
    "programfiles": "ProgramFiles",
    "programfiles(x86)": "ProgramFiles(x86)",
    "programdata": "ProgramData",
    "allusersprofile": "ALLUSERSPROFILE",
    "commonprogramfiles": "CommonProgramFiles",
    "commonprogramfiles(x86)": "CommonProgramFiles(x86)",
}
_ENV_VAR = re.compile(r"%([^%]+)%")


class _TargetState(str, Enum):
    PRESENT = "present"
    MISSING = "missing"
    UNKNOWN = "unknown"


@dataclass(frozen=True)
class OrphanCandidate:
    """A service or task whose target no longer exists."""

    id: str
    kind: str
    name: str
    target: str
    display_name: str = ""
    reason: str = ""
    key: str = ""


@dataclass(frozen=True)
class OrphanSkip:
    """An entry that was rejected before it became a candidate."""

    kind: str
    name: str
    reason_key: str
    reason_args: tuple[str, ...] = ()


@dataclass(frozen=True)
class OrphanScan:
    """Read-only result of scanning services and scheduled tasks."""

    candidates: tuple[OrphanCandidate, ...] = ()
    warnings: tuple[str, ...] = ()
    skipped: tuple[OrphanSkip, ...] = ()
    elevated: bool = False
    hidden_system_tasks: int = 0
    hidden_drivers: int = 0


@dataclass(frozen=True)
class OrphanBackup:
    """A mandatory backup written before an orphan is removed."""

    kind: str
    name: str
    path: Path


@dataclass(frozen=True)
class OrphanResult:
    """Outcome for one selected service or task."""

    candidate_id: str
    kind: str
    name: str
    target: str
    outcome: str
    errors: tuple[str, ...] = ()
    message_key: str | None = None
    message_args: tuple[str, ...] = ()


@dataclass(frozen=True)
class OrphanOutcome:
    """Every result plus backups; ``aborted`` means nothing was deleted."""

    results: tuple[OrphanResult, ...] = ()
    backups: tuple[OrphanBackup, ...] = ()
    aborted: str = ""


def scan_orphans(api: "SystemApi") -> OrphanScan:
    """Read services and tasks, returning only targets that no longer exist."""
    warnings: list[str] = []
    skipped: list[OrphanSkip] = []
    candidates: list[OrphanCandidate] = []
    hidden_system_tasks = 0
    hidden_drivers = 0

    try:
        services = api.service_entries()
    except Exception as exc:  # noqa: BLE001 - surface read failures honestly
        warnings.append(f"services: {exc}")
    else:
        warnings.extend(services.warnings)
        for entry in services.entries:
            service_type = _service_type(entry)
            if service_type == 0:
                # Performance-counter keys live under Services but have no Type.
                continue
            if not service_type & _SERVICE_WIN32_MASK:
                hidden_drivers += 1
                continue
            candidate, skip = _service_candidate(entry)
            if candidate is not None:
                candidates.append(candidate)
            elif skip is not None:
                skipped.append(skip)

    try:
        tasks = api.scheduled_tasks()
    except Exception as exc:  # noqa: BLE001 - surface read failures honestly
        warnings.append(f"tasks: {exc}")
    else:
        warnings.extend(tasks.warnings)
        for entry in tasks.entries:
            if _protected_task(entry.name):
                hidden_system_tasks += 1
                continue
            candidate, skip = _task_candidate(entry.name, entry.xml)
            if candidate is not None:
                candidates.append(candidate)
            elif skip is not None:
                skipped.append(skip)

    elevated = False
    try:
        elevated = bool(api.is_elevated())
    except Exception as exc:  # noqa: BLE001 - unknown elevation is reported
        warnings.append(f"administrator check: {exc}")

    candidates.sort(key=lambda item: (item.kind, item.name.casefold()))
    return OrphanScan(
        tuple(candidates),
        tuple(warnings),
        tuple(skipped),
        elevated,
        hidden_system_tasks,
        hidden_drivers,
    )


def delete_orphans(
    scan: OrphanScan,
    selected_ids: set[str] | frozenset[str],
    api: "SystemApi",
    *,
    backup_dir: Path,
) -> OrphanOutcome:
    """Back up every selected orphan, then remove it and verify the result."""
    selected = [
        candidate
        for candidate in scan.candidates
        if candidate.id in selected_ids
    ]
    if not selected:
        return OrphanOutcome()

    results: list[OrphanResult] = []
    valid: list[tuple[OrphanCandidate, str]] = []
    service_cache: dict[str, "ServiceEntry"] | None = None
    service_error = ""
    service_loaded = False

    for candidate in selected:
        if candidate.kind == "service":
            if not _valid_service_name(candidate.name):
                results.append(_failed(candidate, message_key="orphans_invalid_name"))
                continue
            if not service_loaded:
                service_loaded = True
                service_cache, service_error = _service_map(api)
            if service_cache is None:
                results.append(_failed(candidate, error=service_error))
                continue
            entry = service_cache.get(candidate.name.casefold())
            if entry is None:
                results.append(_skipped(candidate))
                continue
            if not _service_type(entry) & _SERVICE_WIN32_MASK:
                results.append(_skipped(candidate))
                continue
            recheck, _ = _service_candidate(entry)
            if recheck is None:
                results.append(_skipped(candidate))
                continue
            if not _same_target(recheck.target, candidate.target):
                results.append(
                    _skipped(candidate, message_key="orphans_target_changed")
                )
                continue
            valid.append((candidate, entry.key))
            continue

        if candidate.kind != "task" or not _valid_task_name(candidate.name):
            results.append(_failed(candidate, message_key="orphans_invalid_name"))
            continue
        try:
            xml = api.task_xml(candidate.name)
        except Exception as exc:  # noqa: BLE001 - unknown is not "gone"
            results.append(_failed(candidate, error=str(exc)))
            continue
        recheck, _ = _task_candidate(candidate.name, xml)
        if recheck is None:
            results.append(_skipped(candidate))
            continue
        if not _same_target(recheck.target, candidate.target):
            results.append(
                _skipped(candidate, message_key="orphans_target_changed")
            )
            continue
        valid.append((candidate, xml))

    if not valid:
        return OrphanOutcome(results=tuple(results))

    backups: list[OrphanBackup] = []
    try:
        backup_dir.mkdir(parents=True, exist_ok=True)
    except OSError as exc:
        return OrphanOutcome(
            results=tuple(results), aborted=f"{backup_dir}: {exc}"
        )
    stamp = datetime.now().strftime("%Y%m%d-%H%M%S-%f")
    for index, (candidate, payload) in enumerate(valid, start=1):
        slug = _SAFE_FILENAME.sub("_", candidate.name).strip("_") or "orphan"
        slug = slug[:60]
        if candidate.kind == "service":
            destination = (
                backup_dir / f"{stamp}-{index:02d}-service-{slug}.reg"
            )
            try:
                api.registry_export(payload, str(destination))
            except Exception as exc:  # noqa: BLE001 - abort before delete
                return OrphanOutcome(
                    results=tuple(results),
                    backups=tuple(backups),
                    aborted=f"{candidate.name}: {exc}",
                )
        else:
            destination = backup_dir / f"{stamp}-{index:02d}-task-{slug}.xml"
            try:
                # Task Scheduler only imports UTF-16 XML through /Create /XML.
                destination.write_bytes(payload.encode("utf-16"))
            except OSError as exc:
                return OrphanOutcome(
                    results=tuple(results),
                    backups=tuple(backups),
                    aborted=f"{candidate.name}: {exc}",
                )
        if not _backup_written(destination):
            return OrphanOutcome(
                results=tuple(results),
                backups=tuple(backups),
                aborted=f"{destination}: backup file is missing or empty",
            )
        backups.append(OrphanBackup(candidate.kind, candidate.name, destination))

    for candidate, payload in valid:
        state = _target_state(candidate.target)
        if state is _TargetState.PRESENT:
            results.append(
                _skipped(candidate, message_key="orphans_target_restored")
            )
            continue
        if state is _TargetState.UNKNOWN:
            results.append(
                _skipped(candidate, message_key="orphans_skip_target")
            )
            continue
        if candidate.kind == "service":
            results.append(_delete_service(candidate, payload, api))
        else:
            results.append(_delete_task(candidate, api))

    return OrphanOutcome(
        results=tuple(results), backups=tuple(backups)
    )


def _service_map(
    api: "SystemApi",
) -> tuple[dict[str, "ServiceEntry"] | None, str]:
    try:
        scan = api.service_entries()
    except Exception as exc:  # noqa: BLE001 - revalidation failure is a result
        return None, str(exc) or exc.__class__.__name__
    return {entry.name.casefold(): entry for entry in scan.entries}, ""


def _service_candidate(
    entry: "ServiceEntry",
) -> tuple[OrphanCandidate | None, OrphanSkip | None]:
    values = entry.values
    display_name = _text(values.get("DisplayName")).strip() or entry.name
    image = program_path(_text(values.get("ImagePath")))
    if not image:
        return None, OrphanSkip(
            "service", entry.name, "orphans_skip_image"
        )

    image_state = _target_state(image)
    if image_state is _TargetState.UNKNOWN:
        return None, OrphanSkip("service", entry.name, "orphans_skip_target")
    if image_state is _TargetState.PRESENT:
        dll_raw = _text(entry.parameters.get("ServiceDll")).strip()
        if dll_raw and _service_type(entry) & _SERVICE_SHARE_PROCESS:
            dll = program_path(dll_raw)
            if not dll:
                return None, OrphanSkip(
                    "service", entry.name, "orphans_skip_target"
                )
            dll_state = _target_state(dll)
            if dll_state is _TargetState.UNKNOWN:
                return None, OrphanSkip(
                    "service", entry.name, "orphans_skip_target"
                )
            if dll_state is _TargetState.MISSING:
                return (
                    OrphanCandidate(
                        id=f"service:{entry.name.casefold()}",
                        kind="service",
                        name=entry.name,
                        target=dll,
                        display_name=display_name,
                        reason=_SERVICE_REASON_MISSING_DLL,
                        key=entry.key,
                    ),
                    None,
                )
        return None, None

    return (
        OrphanCandidate(
            id=f"service:{entry.name.casefold()}",
            kind="service",
            name=entry.name,
            target=image,
            display_name=display_name,
            reason=_SERVICE_REASON_MISSING_IMAGE,
            key=entry.key,
        ),
        None,
    )


def _task_candidate(
    name: str, xml: str
) -> tuple[OrphanCandidate | None, OrphanSkip | None]:
    try:
        commands = task_commands(xml)
    except ET.ParseError as exc:
        return None, OrphanSkip(
            "task", name, "orphans_skip_task_xml", (str(exc),)
        )
    if not commands:
        return None, OrphanSkip("task", name, "orphans_skip_no_command")
    paths = [program_path(command) for command in commands]
    if any(not path for path in paths):
        return None, OrphanSkip("task", name, "orphans_skip_target")
    states = [_target_state(path) for path in paths]
    if any(state is _TargetState.PRESENT for state in states):
        return None, None
    if any(state is _TargetState.UNKNOWN for state in states):
        return None, OrphanSkip("task", name, "orphans_skip_target")
    return (
        OrphanCandidate(
            id=f"task:{name.casefold()}",
            kind="task",
            name=name,
            target=paths[0],
            reason=_TASK_REASON_MISSING_COMMAND,
        ),
        None,
    )


def task_commands(xml: str) -> tuple[str, ...]:
    """Return every ``Exec/Command`` value from a task XML document."""
    root = ET.fromstring(xml)
    commands: list[str] = []
    for node in root.iter():
        if _local_name(node.tag) != "Exec":
            continue
        for child in node:
            if _local_name(child.tag) != "Command":
                continue
            text = (child.text or "").strip()
            if text:
                commands.append(text)
    return tuple(commands)


def _expand_machine_vars(text: str) -> str:
    def replace(match: re.Match[str]) -> str:
        canonical = _MACHINE_ENV_VARS.get(match.group(1).casefold())
        if canonical is None:
            return match.group(0)
        return os.environ.get(canonical, match.group(0))

    return _ENV_VAR.sub(replace, text)


def _volume_root(path: str) -> str:
    drive, _tail = os.path.splitdrive(path)
    return f"{drive}{os.sep}" if drive else ""


def _volume_available(path: str) -> bool:
    root = _volume_root(path)
    return not root or os.path.exists(root)


def _target_state(path: str) -> _TargetState:
    try:
        info = os.stat(path)
    except (FileNotFoundError, NotADirectoryError):
        # A missing path on a detached USB drive or disconnected network share
        # is not proof that its executable was deleted. Verify the volume root
        # before accepting FileNotFoundError as MISSING.
        if not _volume_available(path):
            return _TargetState.UNKNOWN
        return _TargetState.MISSING
    except (OSError, ValueError):
        return _TargetState.UNKNOWN
    if stat.S_ISREG(info.st_mode):
        return _TargetState.PRESENT
    return _TargetState.UNKNOWN


def program_path(raw: str) -> str:
    """Resolve the executable path from a service image or task command.

    Quoted paths, unquoted paths with arguments, ``\\SystemRoot\\``,
    ``\\??\\``, and machine-wide environment variables are handled.
    Account-specific or unknown variables are left unresolved; ``""`` means
    the value cannot be resolved safely and must not be treated as an orphan.
    """
    text = (raw or "").strip()
    if not text:
        return ""
    if text.startswith('"'):
        end = text.find('"', 1)
        if end < 0:
            return ""
        text = text[1:end]
    else:
        expanded = _expand_machine_vars(text)
        match = re.match(
            r"(?i)^(.+?\.(?:exe|com|bat|cmd|ps1|vbs|js|dll|sys|scr|cpl))"
            r"(?:\s|$)",
            expanded,
        )
        if match:
            text = match.group(1)
        elif os.path.isabs(expanded):
            # Absolute paths without a known extension may contain spaces;
            # treat the whole value as the target instead of guessing.
            text = expanded
        else:
            text = text.split()[0]
    text = text.strip().strip('"')
    text = _expand_machine_vars(text)
    if "%" in text:
        return ""

    if text.upper().startswith("\\SYSTEMROOT\\"):
        root = os.environ.get("SystemRoot", r"C:\Windows")
        text = os.path.join(root, text[len("\\SystemRoot\\") :])
    elif text.startswith("\\??\\"):
        text = text[4:]
    elif text.startswith("\\\\?\\"):
        text = text[4:]

    if not os.path.isabs(text):
        root = os.environ.get("SystemRoot")
        if root and "\\" in text:
            text = os.path.join(root, text)
        else:
            found = shutil.which(text)
            if found is None:
                return ""
            text = found
    return os.path.normpath(text)


def check_service_name(name: str) -> tuple[bool, str]:
    """Validate a direct child name under the services registry root."""
    text = (name or "").strip()
    if (
        not text
        or text in (".", "..")
        or "\\" in text
        or "/" in text
        or safety.CONTROL_CHARS.search(text)
    ):
        return False, text
    return True, text


def check_task_name(name: str) -> tuple[bool, str]:
    """Validate an absolute Task Scheduler path such as ``\\Vendor\\Task``."""
    text = (name or "").strip()
    if not text.startswith("\\") or text == "\\" or safety.CONTROL_CHARS.search(text):
        return False, text
    parts = text.split("\\")
    if any(part in ("", ".", "..") for part in parts[1:]):
        return False, text
    return True, text


def _delete_service(
    candidate: OrphanCandidate, key: str, api: "SystemApi"
) -> OrphanResult:
    try:
        api.delete_service(candidate.name)
    except Exception as exc:  # noqa: BLE001 - report the Windows error
        return _failed(candidate, error=str(exc))
    try:
        survived = api.registry_key_exists(key)
    except Exception as exc:  # noqa: BLE001 - unknown key state
        return _failed(candidate, error=str(exc))
    if survived:
        return _failed(candidate, message_key="orphans_service_survived")
    return OrphanResult(
        candidate_id=candidate.id,
        kind=candidate.kind,
        name=candidate.name,
        target=candidate.target,
        outcome="ok",
    )


def _delete_task(candidate: OrphanCandidate, api: "SystemApi") -> OrphanResult:
    try:
        api.delete_task(candidate.name)
    except Exception as exc:  # noqa: BLE001 - report the Windows error
        return _failed(candidate, error=str(exc))
    try:
        survived = api.task_exists(candidate.name)
    except Exception as exc:  # noqa: BLE001 - unknown task state
        return _failed(candidate, error=str(exc))
    if survived:
        return _failed(candidate, message_key="orphans_task_survived")
    return OrphanResult(
        candidate_id=candidate.id,
        kind=candidate.kind,
        name=candidate.name,
        target=candidate.target,
        outcome="ok",
    )


def _failed(
    candidate: OrphanCandidate,
    message_key: str | None = None,
    message_args: tuple[str, ...] = (),
    *,
    error: str = "",
) -> OrphanResult:
    return OrphanResult(
        candidate_id=candidate.id,
        kind=candidate.kind,
        name=candidate.name,
        target=candidate.target,
        outcome="failed",
        errors=(error,) if error else (),
        message_key=message_key,
        message_args=message_args,
    )


def _skipped(
    candidate: OrphanCandidate, message_key: str | None = None
) -> OrphanResult:
    return OrphanResult(
        candidate_id=candidate.id,
        kind=candidate.kind,
        name=candidate.name,
        target=candidate.target,
        outcome="skipped",
        message_key=message_key,
    )


def _service_type(entry: "ServiceEntry") -> int:
    return _int_value(entry.values.get("Type"))


def _int_value(value: object) -> int:
    if isinstance(value, bool):
        return int(value)
    if isinstance(value, int):
        return value
    if isinstance(value, bytes):
        value = value.decode("utf-8", "replace").rstrip("\x00")
    if isinstance(value, str):
        text = value.strip()
        try:
            return int(text, 0)
        except ValueError:
            return 0
    return 0


def _text(value: object) -> str:
    if value is None:
        return ""
    if isinstance(value, bytes):
        return value.decode("utf-8", "replace").rstrip("\x00")
    return str(value).rstrip("\x00")


def _protected_task(name: str) -> bool:
    lowered = name.casefold()
    return lowered == "\\microsoft" or lowered.startswith("\\microsoft\\")


def _valid_service_name(name: str) -> bool:
    return check_service_name(name)[0]


def _valid_task_name(name: str) -> bool:
    return check_task_name(name)[0]


def _same_target(left: str, right: str) -> bool:
    return safety.path_key(left) == safety.path_key(right)


def _backup_written(path: Path) -> bool:
    try:
        return path.is_file() and path.stat().st_size > 0
    except OSError:
        return False


def _local_name(tag: str) -> str:
    return tag.rsplit("}", 1)[-1]
