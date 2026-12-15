"""Discovery and validated uninstall planning for installed programs.

Enumeration is read-only. :func:`plan_uninstall` turns one registry
``UninstallString`` into an argument vector with Windows quoting rules; no shell
is involved and MSI commands are normalized to ``msiexec /x {GUID}``. Execution
lives in :mod:`filecleaner.uninstaller` so this module stays free of side
effects.
"""

from __future__ import annotations

import os
import re
import subprocess
from dataclasses import dataclass
from typing import TYPE_CHECKING

from . import safety

if TYPE_CHECKING:
    from .system import SystemApi, UninstallEntry

_SHELL_METACHARS = frozenset("&|<>^%!")
_REJECTED_EXECUTABLES = frozenset(
    {
        "cmd",
        "cmd.exe",
        "powershell",
        "powershell.exe",
        "pwsh",
        "pwsh.exe",
        "cscript",
        "cscript.exe",
        "wscript",
        "wscript.exe",
    }
)
_MSI_FLAG = re.compile(
    r"^/(x|i)(\{[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-"
    r"[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}\})?$",
    re.IGNORECASE,
)
_MSI_GUID = re.compile(
    r"^\{[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-"
    r"[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}\}$"
)


class CommandParseError(ValueError):
    """An uninstall command line cannot be split safely."""


class UninstallError(ValueError):
    """A registry uninstall command cannot be turned into a safe plan."""


@dataclass(frozen=True)
class UninstallPlan:
    """Validated executable and arguments for one registry uninstall."""

    program_id: str
    name: str
    file: str
    args: tuple[str, ...] = ()
    raw: str = ""
    registry_key: str = ""
    normalized: bool = False
    quiet: bool = False
    install_location: str = ""

    @property
    def command_line(self) -> str:
        """Display form; also safe to show in the confirmation dialog."""
        return subprocess.list2cmdline([self.file, *self.args])

    @property
    def machine_wide(self) -> bool:
        return self.registry_key.casefold().startswith("hklm:")


@dataclass(frozen=True)
class CommandSpec:
    """An executable plus its arguments, split without a shell."""

    file: str
    args: tuple[str, ...] = ()


@dataclass(frozen=True)
class InstalledProgram:
    """One program reported by the registry or the Appx package manager."""

    id: str
    name: str
    version: str = ""
    publisher: str = ""
    install_location: str = ""
    uninstall_string: str = ""
    quiet_uninstall_string: str = ""
    estimated_size_kb: int = 0
    source: str = "registry"
    arch: str = ""
    system_component: bool = False


@dataclass(frozen=True)
class ProgramScan:
    """Programs plus non-fatal problems encountered while enumerating."""

    programs: tuple[InstalledProgram, ...] = ()
    warnings: tuple[str, ...] = ()
    elevated: bool = False
    hidden_frameworks: int = 0


def split_command_line(raw: str) -> tuple[str, ...]:
    """Split a Windows command line into arguments (CommandLineToArgvW rules).

    Raises :class:`CommandParseError` for control characters or an unbalanced
    quote, because such input cannot be interpreted reliably.
    """
    text = (raw or "").strip()
    if not text:
        return ()
    if safety.CONTROL_CHARS.search(text):
        raise CommandParseError("command line contains control characters")

    args: list[str] = []
    current: list[str] = []
    in_quotes = False
    has_token = False
    index = 0

    while index < len(text):
        char = text[index]
        if char == "\\":
            end = index
            while end < len(text) and text[end] == "\\":
                end += 1
            count = end - index
            if end < len(text) and text[end] == '"':
                current.append("\\" * (count // 2))
                if count % 2:
                    current.append('"')
                else:
                    in_quotes = not in_quotes
                has_token = True
                index = end + 1
                continue
            current.append("\\" * count)
            has_token = True
            index = end
            continue
        if char == '"':
            if in_quotes and index + 1 < len(text) and text[index + 1] == '"':
                current.append('"')
                index += 2
                has_token = True
                continue
            in_quotes = not in_quotes
            has_token = True
            index += 1
            continue
        if char in " \t" and not in_quotes:
            if has_token:
                args.append("".join(current))
                current = []
                has_token = False
            index += 1
            continue
        current.append(char)
        has_token = True
        index += 1

    if in_quotes:
        raise CommandParseError("command line has an unbalanced quote")
    if has_token:
        args.append("".join(current))
    return tuple(args)


def parse_command(raw: str | None) -> CommandSpec | None:
    """Parse *raw* into a :class:`CommandSpec`, or ``None`` when empty."""
    parts = split_command_line(raw or "")
    if not parts:
        return None
    return CommandSpec(file=parts[0], args=parts[1:])


def plan_uninstall(program: InstalledProgram) -> UninstallPlan:
    """Validate *program*'s registry command and normalize MSI uninstalls.

    Raises :class:`UninstallError` instead of guessing when the command is
    missing, unsafe, or not a real uninstaller.
    """
    if program.source != "registry":
        raise UninstallError("Appx packages cannot be uninstalled by this path.")

    normal = program.uninstall_string.strip()
    quiet = program.quiet_uninstall_string.strip()
    candidates: list[tuple[str, bool]] = []
    if normal:
        candidates.append((normal, False))
    if quiet and quiet != normal:
        candidates.append((quiet, True))
    if not candidates:
        raise UninstallError("no uninstall command is registered for this program")

    failures: list[str] = []
    for raw, is_quiet in candidates:
        try:
            return _plan_from_raw(program, raw, is_quiet)
        except (UninstallError, CommandParseError) as exc:
            failures.append(str(exc))
            if len(candidates) == 1:
                raise
    raise UninstallError(
        "UninstallString rejected: "
        + failures[0]
        + "; QuietUninstallString rejected: "
        + failures[1]
    )


def _plan_from_raw(
    program: InstalledProgram, raw: str, quiet: bool
) -> UninstallPlan:
    """Validate one candidate command after expanding environment variables."""
    expanded = _expand_environment(raw)
    for char in expanded:
        if char in _SHELL_METACHARS:
            raise UninstallError(
                f"uninstall command contains shell metacharacter {char!r}"
            )

    spec = parse_command(expanded)
    if spec is None:
        raise UninstallError("uninstall command is empty")

    basename = os.path.basename(spec.file).casefold()
    if basename in _REJECTED_EXECUTABLES:
        raise UninstallError(f"refusing to run a shell host: {spec.file}")
    if basename.endswith((".bat", ".cmd", ".msi")):
        raise UninstallError(f"unsupported uninstall executable type: {spec.file}")

    registry_key = (
        program.id[len("reg:") :] if program.id.startswith("reg:") else ""
    )
    if basename in ("msiexec", "msiexec.exe"):
        guid = _msi_uninstall_guid(spec.args)
        return UninstallPlan(
            program_id=program.id,
            name=program.name,
            file="msiexec.exe",
            args=("/x", guid),
            raw=expanded,
            registry_key=registry_key,
            normalized=True,
            quiet=quiet,
            install_location=program.install_location,
        )
    return UninstallPlan(
        program_id=program.id,
        name=program.name,
        file=spec.file,
        args=spec.args,
        raw=expanded,
        registry_key=registry_key,
        quiet=quiet,
        install_location=program.install_location,
    )


def _expand_environment(raw: str) -> str:
    """Expand ``%NAME%`` variables; unknown names are left for validation."""

    def replace(match: re.Match[str]) -> str:
        name = match.group(1)
        value = os.environ.get(name)
        if value is None:
            folded = name.casefold()
            for key, candidate in os.environ.items():
                if key.casefold() == folded:
                    value = candidate
                    break
        return match.group(0) if value is None else value

    return re.sub(r"%([^%]+)%", replace, raw)


def _msi_uninstall_guid(args: tuple[str, ...]) -> str:
    for index, arg in enumerate(args):
        match = _MSI_FLAG.fullmatch(arg.strip())
        if match is None:
            continue
        # Uninstall keys often register ``msiexec /I{GUID}`` (the maintenance
        # dialog) instead of ``/X``. The entry is an uninstall entry, so the
        # plan always normalizes both forms to ``/x {GUID}``.
        guid = match.group(2)
        if guid is None and index + 1 < len(args):
            candidate = args[index + 1].strip()
            if _MSI_GUID.fullmatch(candidate):
                guid = candidate
        if guid is None:
            raise UninstallError("MSI command has no product GUID")
        return guid
    raise UninstallError("MSI command has no /x product GUID")


def enum_programs(api: "SystemApi") -> ProgramScan:
    """Read every installed program known to *api* without modifying anything."""
    warnings: list[str] = []
    programs: list[InstalledProgram] = []
    hidden_frameworks = 0

    try:
        scan = api.uninstall_entries()
    except Exception as exc:  # noqa: BLE001 - surface the API failure honestly
        warnings.append(f"uninstall registry: {exc}")
    else:
        warnings.extend(scan.warnings)
        for entry in scan.entries:
            program = _registry_program(entry)
            if program is not None:
                programs.append(program)

    try:
        appx = api.appx_packages()
    except Exception as exc:  # noqa: BLE001 - surface the API failure honestly
        warnings.append(f"Get-AppxPackage: {exc}")
    else:
        warnings.extend(appx.warnings)
        for entry in appx.entries:
            if entry.is_framework or entry.is_resource_package:
                hidden_frameworks += 1
                continue
            programs.append(
                InstalledProgram(
                    id=f"appx:{entry.package_full_name}",
                    name=entry.name,
                    version=entry.version,
                    publisher=entry.publisher,
                    install_location=entry.install_location,
                    source="appx",
                    system_component=entry.non_removable,
                )
            )

    elevated = False
    try:
        elevated = bool(api.is_elevated())
    except Exception as exc:  # noqa: BLE001 - an unknown elevation state is reported
        warnings.append(f"administrator check: {exc}")

    programs.sort(key=lambda program: (program.name.casefold(), program.id.casefold()))
    return ProgramScan(
        tuple(programs), tuple(warnings), elevated, hidden_frameworks
    )


def _registry_program(entry: "UninstallEntry") -> InstalledProgram | None:
    values = entry.values
    name = _text(values.get("DisplayName")).strip()
    if not name:
        return None
    return InstalledProgram(
        id=f"reg:{entry.key}",
        name=name,
        version=_text(values.get("DisplayVersion")).strip(),
        publisher=_text(values.get("Publisher")).strip(),
        install_location=_text(values.get("InstallLocation"))
        .strip()
        .strip('"'),
        uninstall_string=_text(values.get("UninstallString")).strip(),
        quiet_uninstall_string=_text(values.get("QuietUninstallString")).strip(),
        estimated_size_kb=_as_int(values.get("EstimatedSize")),
        source="registry",
        arch=entry.arch,
        system_component=_as_int(values.get("SystemComponent")) == 1,
    )


def _text(value: object) -> str:
    if value is None:
        return ""
    if isinstance(value, bytes):
        return value.decode("utf-8", "replace").rstrip("\x00")
    return str(value).rstrip("\x00")


def _as_int(value: object) -> int:
    if isinstance(value, bool):
        return int(value)
    if isinstance(value, int):
        return max(value, 0)
    if isinstance(value, str):
        digits = value.strip()
        if digits.isdigit():
            return int(digits)
    return 0
