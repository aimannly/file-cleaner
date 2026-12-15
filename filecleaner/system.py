"""Windows system operations behind an injectable interface.

Everything that touches services, the registry, event logs, processes, or shell
state lives here so the engine can be tested without a real system. Tests inject
their own :class:`SystemApi`; only real runs use :class:`WindowsSystemApi`.

No function in this module elevates privileges. A permission error is raised and
reported, never hidden.
"""

from __future__ import annotations

import ctypes
import json
import os
import re
import string
import subprocess
from collections.abc import Mapping
from dataclasses import dataclass, field
from typing import Protocol

try:
    import winreg
except ImportError:  # pragma: no cover - non-Windows hosts
    winreg = None  # type: ignore[assignment]

from . import safety

_PROCESS_QUERY_INFORMATION = 0x0400
_PROCESS_QUERY_LIMITED_INFORMATION = 0x1000
_PROCESS_VM_READ = 0x0010
_PROCESS_SET_QUOTA = 0x0100

_CREATE_NO_WINDOW = getattr(subprocess, "CREATE_NO_WINDOW", 0)
_MOVEFILE_DELAY_UNTIL_REBOOT = 0x00000004

_APPX_TIMEOUT = 120.0
_TASK_TIMEOUT = 120.0
_SERVICES_ROOT = r"SYSTEM\CurrentControlSet\Services"
_TASK_COMMENT = re.compile(r"<!--\s*(\\[^<>\r\n]+?)\s*-->")
_XML_DECLARATION = re.compile(r"^\s*<\?xml[^>]*\?>\s*", re.IGNORECASE)

# (hive, subkey, architecture) triples that hold installed-program metadata.
_UNINSTALL_ROOTS: tuple[tuple[str, str, str], ...] = (
    ("HKLM", r"SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall", "64"),
    ("HKLM", r"SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall", "32"),
    ("HKCU", r"SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall", "64"),
)

_APPX_SCRIPT = r"""
$ErrorActionPreference = 'Stop'
try {
    [Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false)
} catch {
    # Older hosts may reject the change; the JSON payload is ASCII-safe anyway.
}
$items = @(Get-AppxPackage | ForEach-Object {
    [pscustomobject]@{
        Name = [string]$_.Name
        PackageFullName = [string]$_.PackageFullName
        Version = [string]$_.Version
        Publisher = [string]$_.Publisher
        InstallLocation = [string]$_.InstallLocation
        IsFramework = [bool]$_.IsFramework
        IsResourcePackage = [bool]$_.IsResourcePackage
        NonRemovable = [bool]$_.NonRemovable
    }
})
if ($items.Count -eq 0) { '[]' } else {
    ConvertTo-Json -InputObject $items -Compress
}
"""

_DRIVE_REMOVABLE = 2
_DRIVE_FIXED = 3

_SHERB_NOCONFIRMATION = 0x00000001
_SHERB_NOPROGRESSUI = 0x00000002
_SHERB_NOSOUND = 0x00000004

_REGISTRY_HIVES: dict[str, object] = {}
if winreg is not None:
    _REGISTRY_HIVES = {
        "HKCU": winreg.HKEY_CURRENT_USER,
        "HKLM": winreg.HKEY_LOCAL_MACHINE,
        "HKCR": winreg.HKEY_CLASSES_ROOT,
        "HKU": winreg.HKEY_USERS,
        "HKCC": winreg.HKEY_CURRENT_CONFIG,
    }

# ``reg.exe`` accepts predeclared root abbreviations only for these five hives.
_REG_EXE_HIVES = {
    "HKCU": "HKCU",
    "HKLM": "HKLM",
    "HKCR": "HKCR",
    "HKU": "HKU",
    "HKCC": "HKCC",
}

_DLLS: dict[str, ctypes.WinDLL] = {}


@dataclass(frozen=True)
class ProcessInfo:
    """A process eligible for a working-set trim."""

    pid: int
    name: str


@dataclass(frozen=True)
class CommandResult:
    """Exit code and captured output of one external command."""

    code: int
    stdout: str = ""
    stderr: str = ""


@dataclass(frozen=True)
class UninstallEntry:
    """Raw values read from one ``Uninstall`` registry key.

    ``values`` keeps the registry data types intact; normalization happens in
    :mod:`filecleaner.uninstall` so this layer stays a thin reader.
    """

    key: str
    hive: str
    arch: str
    values: Mapping[str, object]


@dataclass(frozen=True)
class UninstallScan:
    """Entries plus per-root read problems worth surfacing to the user."""

    entries: tuple[UninstallEntry, ...] = ()
    warnings: tuple[str, ...] = ()


@dataclass(frozen=True)
class AppxEntry:
    """One package reported by ``Get-AppxPackage``."""

    name: str
    package_full_name: str
    version: str = ""
    publisher: str = ""
    install_location: str = ""
    is_framework: bool = False
    is_resource_package: bool = False
    non_removable: bool = False


@dataclass(frozen=True)
class AppxScan:
    """Packages plus command problems worth surfacing to the user."""

    entries: tuple[AppxEntry, ...] = ()
    warnings: tuple[str, ...] = ()


@dataclass(frozen=True)
class ServiceEntry:
    """Raw values of one service key, including its ``Parameters`` subkey."""

    name: str
    key: str
    values: Mapping[str, object] = field(default_factory=dict)
    parameters: Mapping[str, object] = field(default_factory=dict)


@dataclass(frozen=True)
class ServiceScan:
    """Services plus per-key read problems."""

    entries: tuple[ServiceEntry, ...] = ()
    warnings: tuple[str, ...] = ()


@dataclass(frozen=True)
class TaskEntry:
    """One scheduled task name and its XML document; read-only."""

    name: str
    xml: str


@dataclass(frozen=True)
class TaskScan:
    """Tasks plus command or parsing problems."""

    entries: tuple[TaskEntry, ...] = ()
    warnings: tuple[str, ...] = ()


class SystemCallError(RuntimeError):
    """A Windows API or external command failed."""


class SystemApi(Protocol):
    """Minimal surface the engine needs; replaced by fakes in tests."""

    def run_command(self, file: str, args: tuple[str, ...], timeout: float) -> int: ...

    def run_capture(
        self, file: str, args: tuple[str, ...], timeout: float
    ) -> CommandResult: ...

    def start_task(self, full_name: str) -> None: ...

    def registry_key_exists(self, key: str) -> bool: ...

    def registry_export(self, key: str, destination: str) -> None: ...

    def delete_registry_tree(self, key: str) -> None: ...

    def registry_values(self, key: str) -> tuple[str, ...]: ...

    def delete_registry_value(self, key: str, name: str) -> None: ...

    def clear_event_log(self, name: str) -> None: ...

    def flush_dns(self) -> None: ...

    def clear_clipboard(self) -> None: ...

    def eligible_processes(self, min_bytes: int) -> tuple[ProcessInfo, ...]: ...

    def trim_process(self, pid: int) -> bool: ...

    def logical_drives(self) -> tuple[str, ...]: ...

    def has_recycle_bin(self, drive: str) -> bool: ...

    def empty_recycle_bin(self, drive: str) -> None: ...

    def explorer_running(self) -> bool: ...

    def stop_explorer(self) -> None: ...

    def start_explorer(self) -> None: ...

    def catroot2_path(self) -> str: ...

    def rename_path(self, source: str, destination: str) -> None: ...

    def uninstall_entries(self) -> UninstallScan: ...

    def appx_packages(self) -> AppxScan: ...

    def service_entries(self) -> ServiceScan: ...

    def scheduled_tasks(self) -> TaskScan: ...

    def task_xml(self, name: str) -> str: ...

    def task_exists(self, name: str) -> bool: ...

    def delete_service(self, name: str) -> None: ...

    def delete_task(self, name: str) -> None: ...

    def schedule_delete_on_reboot(self, path: str) -> None: ...

    def is_elevated(self) -> bool: ...


class _PROCESS_MEMORY_COUNTERS(ctypes.Structure):
    _fields_ = [
        ("cb", ctypes.c_uint32),
        ("PageFaultCount", ctypes.c_uint32),
        ("PeakWorkingSetSize", ctypes.c_size_t),
        ("WorkingSetSize", ctypes.c_size_t),
        ("QuotaPeakPagedPoolUsage", ctypes.c_size_t),
        ("QuotaPagedPoolUsage", ctypes.c_size_t),
        ("QuotaPeakNonPagedPoolUsage", ctypes.c_size_t),
        ("QuotaNonPagedPoolUsage", ctypes.c_size_t),
        ("PagefileUsage", ctypes.c_size_t),
        ("PeakPagefileUsage", ctypes.c_size_t),
    ]


def _dll(name: str) -> ctypes.WinDLL:
    library = _DLLS.get(name)
    if library is None:
        library = ctypes.WinDLL(name, use_last_error=True)
        _DLLS[name] = library
    return library


def _last_error(context: str) -> SystemCallError:
    code = ctypes.get_last_error()
    return SystemCallError(f"{context}: {ctypes.FormatError(code).strip()} ({code})")


def _open_registry_key(key: str, access: int):
    if winreg is None:
        raise SystemCallError("registry operations are only available on Windows")
    drive, separator, subkey = key.partition(":")
    hive = _REGISTRY_HIVES.get(drive.strip().upper())
    if hive is None or not separator or not subkey.strip("\\"):
        raise ValueError(f"unsupported registry path: {key}")
    return winreg.OpenKey(hive, subkey.lstrip("\\"), 0, access)


def _reg_exe_key(key: str) -> str:
    """Convert ``HKLM:\\Software\\...`` to the ``HKLM\\Software`` form reg.exe wants.

    All five predeclared roots supported by :func:`_open_registry_key` map to the
    abbreviations ``reg.exe`` understands, so a key readable through ``winreg``
    is also exported/deletable through ``reg.exe``.
    """
    drive, separator, subkey = key.strip().partition(":")
    hive = drive.strip().upper()
    if hive not in _REG_EXE_HIVES or not separator or not subkey.strip("\\"):
        raise ValueError(f"unsupported registry path: {key}")
    return f"{_REG_EXE_HIVES[hive]}\\{subkey.lstrip('\\')}"


def _windows_root() -> str:
    """Absolute ``%SystemRoot%`` path taken from the environment, not from ``PATH``."""
    return os.environ.get("SystemRoot") or os.environ.get("WINDIR") or r"C:\Windows"


def _resolve_tool(file: str) -> str:
    """Return the absolute path of a bare Windows utility name.

    Every tool this module runs lives in ``%SystemRoot%`` (``explorer.exe``),
    ``%SystemRoot%\\System32`` (``reg.exe``, ``schtasks.exe``, ``wevtutil.exe``,
    ``taskkill.exe``, ``sc.exe``), or ``System32\\WindowsPowerShell\\v1.0``
    (``powershell.exe``). Resolving here keeps the injectable command names
    readable while the process spawn never searches the user's ``PATH``. Names
    that already include a directory are returned unchanged.
    """
    if not file or os.sep in file or (os.altsep and os.altsep in file):
        return file
    root = _windows_root()
    for candidate in (
        os.path.join(root, "System32", file),
        os.path.join(root, "System32", "WindowsPowerShell", "v1.0", file),
        os.path.join(root, file),
    ):
        if os.path.isfile(candidate):
            return candidate
    return file


class WindowsSystemApi:
    """Real Windows implementation used only by ``Environment``."""

    def run_command(self, file: str, args: tuple[str, ...], timeout: float) -> int:
        return self.run_capture(file, args, timeout).code

    def run_capture(
        self, file: str, args: tuple[str, ...], timeout: float
    ) -> CommandResult:
        try:
            code, stdout, stderr = _run_command_bytes(file, args, timeout)
        except subprocess.TimeoutExpired as exc:
            raise SystemCallError(f"{file}: timed out after {timeout:.0f}s") from exc
        except OSError as exc:
            raise SystemCallError(f"{file}: {exc}") from exc
        return CommandResult(code, _decode_console(stdout), _decode_console(stderr))

    def start_task(self, full_name: str) -> None:
        code = self.run_command("schtasks.exe", ("/Run", "/TN", full_name), 120.0)
        if code != 0:
            raise SystemCallError(f"schtasks.exe exit code {code}")

    def registry_key_exists(self, key: str) -> bool:
        try:
            with _open_registry_key(key, winreg.KEY_READ):
                return True
        except FileNotFoundError:
            return False

    def registry_values(self, key: str) -> tuple[str, ...]:
        with _open_registry_key(key, winreg.KEY_READ) as handle:
            _, value_count, _ = winreg.QueryInfoKey(handle)
            names = (winreg.EnumValue(handle, index)[0] for index in range(value_count))
            return tuple(name for name in names if name)

    def registry_export(self, key: str, destination: str) -> None:
        result = self.run_capture(
            "reg.exe",
            ("export", _reg_exe_key(key), destination, "/y"),
            120.0,
        )
        if result.code != 0:
            detail = (result.stderr or result.stdout).strip()
            raise SystemCallError(
                f"reg.exe export {key} exit code {result.code}: {detail}"
            )

    def delete_registry_tree(self, key: str) -> None:
        result = self.run_capture(
            "reg.exe", ("delete", _reg_exe_key(key), "/f"), 120.0
        )
        if result.code != 0:
            detail = (result.stderr or result.stdout).strip()
            raise SystemCallError(
                f"reg.exe delete {key} exit code {result.code}: {detail}"
            )

    def delete_registry_value(self, key: str, name: str) -> None:
        try:
            with _open_registry_key(key, winreg.KEY_SET_VALUE) as handle:
                winreg.DeleteValue(handle, name)
        except OSError as exc:
            raise SystemCallError(f"{key}\\{name}: {exc}") from exc

    def clear_event_log(self, name: str) -> None:
        code = self.run_command("wevtutil.exe", ("cl", name), 120.0)
        if code != 0:
            raise SystemCallError(f"wevtutil.exe exit code {code}")

    def flush_dns(self) -> None:
        dnsapi = _dll("dnsapi")
        dnsapi.DnsFlushResolverCache.argtypes = []
        dnsapi.DnsFlushResolverCache.restype = ctypes.c_bool
        if not dnsapi.DnsFlushResolverCache():
            raise _last_error("DnsFlushResolverCache")

    def clear_clipboard(self) -> None:
        user32 = _dll("user32")
        user32.OpenClipboard.argtypes = [ctypes.c_void_p]
        user32.OpenClipboard.restype = ctypes.c_bool
        user32.EmptyClipboard.argtypes = []
        user32.EmptyClipboard.restype = ctypes.c_bool
        user32.CloseClipboard.argtypes = []
        user32.CloseClipboard.restype = ctypes.c_bool
        if not user32.OpenClipboard(None):
            raise _last_error("OpenClipboard")
        try:
            if not user32.EmptyClipboard():
                raise _last_error("EmptyClipboard")
        finally:
            user32.CloseClipboard()

    def eligible_processes(self, min_bytes: int) -> tuple[ProcessInfo, ...]:
        kernel32 = _dll("kernel32")
        psapi = _dll("psapi")
        psapi.GetProcessMemoryInfo.argtypes = [
            ctypes.c_void_p,
            ctypes.POINTER(_PROCESS_MEMORY_COUNTERS),
            ctypes.c_uint32,
        ]
        psapi.GetProcessMemoryInfo.restype = ctypes.c_bool

        eligible: list[ProcessInfo] = []
        for pid in _process_ids():
            handle = _open_process(
                pid,
                _PROCESS_QUERY_LIMITED_INFORMATION | _PROCESS_VM_READ | _PROCESS_SET_QUOTA,
            )
            if not handle:
                continue
            try:
                counters = _PROCESS_MEMORY_COUNTERS()
                counters.cb = ctypes.sizeof(counters)
                if not psapi.GetProcessMemoryInfo(
                    handle, ctypes.byref(counters), counters.cb
                ):
                    continue
                if counters.WorkingSetSize < min_bytes:
                    continue
                name = _process_name(handle) or str(pid)
                eligible.append(ProcessInfo(pid, name))
            finally:
                kernel32.CloseHandle(handle)
        return tuple(eligible)

    def trim_process(self, pid: int) -> bool:
        psapi = _dll("psapi")
        psapi.EmptyWorkingSet.argtypes = [ctypes.c_void_p]
        psapi.EmptyWorkingSet.restype = ctypes.c_bool
        handle = _open_process(pid, _PROCESS_QUERY_INFORMATION | _PROCESS_SET_QUOTA)
        if not handle:
            return False
        try:
            return bool(psapi.EmptyWorkingSet(handle))
        finally:
            _dll("kernel32").CloseHandle(handle)

    def logical_drives(self) -> tuple[str, ...]:
        kernel32 = _dll("kernel32")
        kernel32.GetDriveTypeW.argtypes = [ctypes.c_wchar_p]
        kernel32.GetDriveTypeW.restype = ctypes.c_uint
        drives = []
        for letter in string.ascii_uppercase:
            root = f"{letter}:\\"
            if kernel32.GetDriveTypeW(root) in (_DRIVE_REMOVABLE, _DRIVE_FIXED):
                drives.append(root)
        return tuple(drives)

    def has_recycle_bin(self, drive: str) -> bool:
        return os.path.isdir(f"{drive}$Recycle.Bin")

    def empty_recycle_bin(self, drive: str) -> None:
        shell32 = _dll("shell32")
        shell32.SHEmptyRecycleBinW.argtypes = [
            ctypes.c_void_p,
            ctypes.c_wchar_p,
            ctypes.c_uint32,
        ]
        shell32.SHEmptyRecycleBinW.restype = ctypes.c_long
        flags = _SHERB_NOCONFIRMATION | _SHERB_NOPROGRESSUI | _SHERB_NOSOUND
        result = shell32.SHEmptyRecycleBinW(None, drive, flags)
        if result != 0:
            raise SystemCallError(
                f"SHEmptyRecycleBinW({drive}) failed: 0x{result & 0xFFFFFFFF:08X}"
            )

    def explorer_running(self) -> bool:
        for pid in _process_ids():
            handle = _open_process(pid, _PROCESS_QUERY_LIMITED_INFORMATION)
            if not handle:
                continue
            try:
                if _process_name(handle).casefold() == "explorer.exe":
                    return True
            finally:
                _dll("kernel32").CloseHandle(handle)
        return False

    def stop_explorer(self) -> None:
        code = self.run_command(
            "taskkill.exe", ("/F", "/IM", "explorer.exe"), 60.0
        )
        if code not in (0, 128):
            raise SystemCallError(f"taskkill.exe exit code {code}")

    def start_explorer(self) -> None:
        try:
            subprocess.Popen([_resolve_tool("explorer.exe")], close_fds=True)
        except OSError as exc:
            raise SystemCallError(f"explorer.exe: {exc}") from exc

    def catroot2_path(self) -> str:
        return os.path.join(_windows_root(), "System32", "catroot2")

    def rename_path(self, source: str, destination: str) -> None:
        try:
            os.rename(source, destination)
        except OSError as exc:
            raise SystemCallError(f"{source}: {exc}") from exc

    def uninstall_entries(self) -> UninstallScan:
        entries: list[UninstallEntry] = []
        warnings: list[str] = []
        for hive, subkey, arch in _UNINSTALL_ROOTS:
            root = f"{hive}:\\{subkey}"
            try:
                with _open_registry_key(root, winreg.KEY_READ) as handle:
                    names = _subkey_names(handle)
            except FileNotFoundError:
                continue
            except OSError as exc:
                warnings.append(f"{root}: {exc}")
                continue
            for name in names:
                key = f"{root}\\{name}"
                try:
                    with _open_registry_key(key, winreg.KEY_READ) as handle:
                        values = _read_registry_values(handle)
                except OSError as exc:
                    warnings.append(f"{key}: {exc}")
                    continue
                entries.append(UninstallEntry(key, hive, arch, values))
        return UninstallScan(tuple(entries), tuple(warnings))

    def appx_packages(self) -> AppxScan:
        try:
            completed = _run_powershell_capture(_APPX_SCRIPT, _APPX_TIMEOUT)
        except subprocess.TimeoutExpired:
            return AppxScan(
                warnings=(f"Get-AppxPackage timed out after {_APPX_TIMEOUT:.0f}s",)
            )
        except OSError as exc:
            return AppxScan(warnings=(f"powershell.exe: {exc}",))

        if completed.returncode != 0:
            detail = (completed.stderr or completed.stdout or "").strip()
            return AppxScan(
                warnings=(
                    f"Get-AppxPackage exit code {completed.returncode}: {detail}",
                )
            )
        return _parse_appx_output(completed.stdout or "")

    def service_entries(self) -> ServiceScan:
        root = f"HKLM:\\{_SERVICES_ROOT}"
        entries: list[ServiceEntry] = []
        warnings: list[str] = []
        try:
            with _open_registry_key(root, winreg.KEY_READ) as handle:
                names = _subkey_names(handle)
        except FileNotFoundError:
            return ServiceScan()
        except OSError as exc:
            return ServiceScan(warnings=(f"{root}: {exc}",))

        for name in names:
            key = f"{root}\\{name}"
            try:
                with _open_registry_key(key, winreg.KEY_READ) as handle:
                    values = _read_registry_values(handle)
            except OSError as exc:
                warnings.append(f"{key}: {exc}")
                continue
            parameters: dict[str, object] = {}
            try:
                with _open_registry_key(
                    f"{key}\\Parameters", winreg.KEY_READ
                ) as handle:
                    parameters = _read_registry_values(handle)
            except FileNotFoundError:
                pass
            except OSError as exc:
                warnings.append(f"{key}\\Parameters: {exc}")
            entries.append(ServiceEntry(name, key, values, parameters))
        return ServiceScan(tuple(entries), tuple(warnings))

    def scheduled_tasks(self) -> TaskScan:
        try:
            code, stdout, stderr = _run_command_bytes(
                "schtasks.exe", ("/Query", "/XML"), _TASK_TIMEOUT
            )
        except subprocess.TimeoutExpired:
            return TaskScan(
                warnings=(f"schtasks /Query /XML timed out after {_TASK_TIMEOUT:.0f}s",)
            )
        except OSError as exc:
            return TaskScan(warnings=(f"schtasks.exe: {exc}",))
        if code != 0:
            detail = _decode_console(stderr or stdout).strip()
            return TaskScan(
                warnings=(
                    f"schtasks /Query /XML exit code {code}: {detail}",
                )
            )
        return _parse_task_dump(_decode_console(stdout))

    def task_xml(self, name: str) -> str:
        task = _valid_task_name(name)
        try:
            code, stdout, stderr = _run_command_bytes(
                "schtasks.exe", ("/Query", "/TN", task, "/XML"), _TASK_TIMEOUT
            )
        except subprocess.TimeoutExpired as exc:
            raise SystemCallError(
                f"schtasks /Query /TN {task} timed out after {_TASK_TIMEOUT:.0f}s"
            ) from exc
        except OSError as exc:
            raise SystemCallError(f"schtasks.exe: {exc}") from exc
        if code != 0:
            detail = _decode_console(stderr or stdout).strip()
            raise SystemCallError(
                f"schtasks /Query /TN {task} exit code {code}: {detail}"
            )
        return _normalize_task_xml(_decode_console(stdout))

    def task_exists(self, name: str) -> bool:
        task = _valid_task_name(name)
        result = self.run_capture(
            "schtasks.exe", ("/Query", "/TN", task, "/XML"), _TASK_TIMEOUT
        )
        if result.code == 0:
            return True
        # A failed query is not proof of absence: access can be denied too.
        # Fall back to the full task dump before concluding the task is gone.
        scan = self.scheduled_tasks()
        if any(entry.name.casefold() == task.casefold() for entry in scan.entries):
            return True
        if scan.warnings:
            # That dump failed as well, so absence still cannot be proven.
            detail = (result.stderr or result.stdout).strip()
            raise SystemCallError(
                f"schtasks /Query /TN {task} exit code {result.code}: {detail}"
            )
        return False

    def delete_service(self, name: str) -> None:
        service = _valid_service_name(name)
        result = self.run_capture("sc.exe", ("delete", service), _TASK_TIMEOUT)
        if result.code != 0:
            detail = (result.stderr or result.stdout).strip()
            raise SystemCallError(
                f"sc.exe delete {service} exit code {result.code}: {detail}"
            )

    def delete_task(self, name: str) -> None:
        task = _valid_task_name(name)
        result = self.run_capture(
            "schtasks.exe", ("/Delete", "/TN", task, "/F"), _TASK_TIMEOUT
        )
        if result.code != 0:
            detail = (result.stderr or result.stdout).strip()
            raise SystemCallError(
                f"schtasks /Delete /TN {task} exit code {result.code}: {detail}"
            )

    def schedule_delete_on_reboot(self, path: str) -> None:
        text = (path or "").strip()
        if not text or not os.path.isabs(text) or safety.CONTROL_CHARS.search(text):
            raise ValueError(f"invalid path for reboot deletion: {path!r}")
        kernel32 = _dll("kernel32")
        kernel32.MoveFileExW.argtypes = [
            ctypes.c_wchar_p,
            ctypes.c_wchar_p,
            ctypes.c_uint32,
        ]
        kernel32.MoveFileExW.restype = ctypes.c_bool
        if not kernel32.MoveFileExW(text, None, _MOVEFILE_DELAY_UNTIL_REBOOT):
            raise _last_error(f"MoveFileExW({text})")

    def is_elevated(self) -> bool:
        try:
            return bool(ctypes.windll.shell32.IsUserAnAdmin())
        except (AttributeError, OSError):
            return False


def _subkey_names(handle) -> tuple[str, ...]:
    """Return every subkey name; ``QueryInfoKey`` reports subkeys first."""
    subkey_count, _, _ = winreg.QueryInfoKey(handle)
    return tuple(winreg.EnumKey(handle, index) for index in range(subkey_count))


def _read_registry_values(handle) -> dict[str, object]:
    _, value_count, _ = winreg.QueryInfoKey(handle)
    values: dict[str, object] = {}
    for index in range(value_count):
        name, value, _ = winreg.EnumValue(handle, index)
        values[name] = value
    return values


def _valid_service_name(name: str) -> str:
    text = (name or "").strip()
    if (
        not text
        or text in (".", "..")
        or "\\" in text
        or "/" in text
        or safety.CONTROL_CHARS.search(text)
    ):
        raise ValueError(f"invalid service name: {name!r}")
    return text


def _valid_task_name(name: str) -> str:
    text = (name or "").strip()
    if not text.startswith("\\") or text == "\\" or safety.CONTROL_CHARS.search(text):
        raise ValueError(f"invalid task name: {name!r}")
    parts = text.split("\\")
    if any(part in ("", ".", "..") for part in parts[1:]):
        raise ValueError(f"invalid task name: {name!r}")
    return text


def _parse_task_dump(text: str) -> TaskScan:
    """Split ``schtasks /Query /XML`` output into named task XML documents."""
    entries: list[TaskEntry] = []
    warnings: list[str] = []
    matches = list(_TASK_COMMENT.finditer(text))
    for index, match in enumerate(matches):
        name = match.group(1).strip()
        boundary = (
            matches[index + 1].start() if index + 1 < len(matches) else len(text)
        )
        segment = text[match.end() : boundary]
        start = segment.find("<Task")
        end = segment.find("</Task>", start + 1)
        if start < 0 or end < 0:
            warnings.append(f"{name}: task XML not found")
            continue
        entries.append(TaskEntry(name, segment[start : end + len("</Task>")]))
    if not matches and text.strip():
        warnings.append("schtasks /Query /XML: no task XML found")
    return TaskScan(tuple(entries), tuple(warnings))


def _oem_encoding() -> str:
    try:
        return f"cp{ctypes.windll.kernel32.GetOEMCP()}"
    except (AttributeError, OSError):
        return "mbcs"


def _decode_console(data: bytes) -> str:
    """Decode redirected console output, preferring the OEM code page."""
    if not data:
        return ""
    if data.startswith((b"\xff\xfe", b"\xfe\xff")) or b"\x00" in data[:64]:
        try:
            return data.decode("utf-16")
        except UnicodeDecodeError:
            pass
    for encoding in ("utf-8", _oem_encoding()):
        try:
            return data.decode(encoding)
        except (LookupError, UnicodeDecodeError):
            continue
    return data.decode("utf-8", "replace")


def _normalize_task_xml(text: str) -> str:
    """Drop the BOM and make the declaration match the UTF-16 backup file."""
    text = text.lstrip("\ufeff")
    if _XML_DECLARATION.match(text):
        text = _XML_DECLARATION.sub(
            '<?xml version="1.0" encoding="UTF-16"?>\r\n', text, count=1
        )
    return text


def _run_command_bytes(
    file: str, args: tuple[str, ...], timeout: float
) -> tuple[int, bytes, bytes]:
    completed = subprocess.run(
        [_resolve_tool(file), *args],
        stdin=subprocess.DEVNULL,
        capture_output=True,
        timeout=timeout,
        creationflags=_CREATE_NO_WINDOW,
        check=False,
    )
    return completed.returncode, completed.stdout or b"", completed.stderr or b""


def _run_powershell_capture(
    script: str, timeout: float
) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        [
            _resolve_tool("powershell.exe"),
            "-NoProfile",
            "-NonInteractive",
            "-ExecutionPolicy",
            "Bypass",
            "-Command",
            script,
        ],
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
        timeout=timeout,
        creationflags=_CREATE_NO_WINDOW,
        check=False,
    )


def _parse_appx_output(stdout: str) -> AppxScan:
    raw = (stdout or "").strip()
    if not raw:
        return AppxScan()
    try:
        payload = json.loads(raw)
    except json.JSONDecodeError as exc:
        return AppxScan(warnings=(f"Get-AppxPackage: invalid JSON: {exc}",))
    if isinstance(payload, dict):
        payload = [payload]
    if not isinstance(payload, list):
        return AppxScan(warnings=("Get-AppxPackage: unexpected output",))

    entries: list[AppxEntry] = []
    for item in payload:
        if not isinstance(item, dict):
            continue
        name = str(item.get("Name") or "").strip()
        full_name = str(item.get("PackageFullName") or "").strip()
        if not name or not full_name:
            continue
        entries.append(
            AppxEntry(
                name=name,
                package_full_name=full_name,
                version=str(item.get("Version") or "").strip(),
                publisher=str(item.get("Publisher") or "").strip(),
                install_location=str(item.get("InstallLocation") or "").strip(),
                is_framework=_as_bool(item.get("IsFramework")),
                is_resource_package=_as_bool(item.get("IsResourcePackage")),
                non_removable=_as_bool(item.get("NonRemovable")),
            )
        )
    return AppxScan(tuple(entries))


def _as_bool(value: object) -> bool:
    if isinstance(value, bool):
        return value
    if isinstance(value, str):
        return value.strip().casefold() == "true"
    return bool(value)


def _process_ids() -> tuple[int, ...]:
    kernel32 = _dll("kernel32")
    kernel32.K32EnumProcesses.argtypes = [
        ctypes.POINTER(ctypes.c_uint32),
        ctypes.c_uint32,
        ctypes.POINTER(ctypes.c_uint32),
    ]
    kernel32.K32EnumProcesses.restype = ctypes.c_bool
    capacity = 1024
    while True:
        buffer = (ctypes.c_uint32 * capacity)()
        needed = ctypes.c_uint32()
        if not kernel32.K32EnumProcesses(
            buffer, ctypes.sizeof(buffer), ctypes.byref(needed)
        ):
            raise _last_error("K32EnumProcesses")
        if needed.value < ctypes.sizeof(buffer):
            count = needed.value // ctypes.sizeof(ctypes.c_uint32)
            return tuple(buffer[index] for index in range(count))
        capacity *= 2


def _open_process(pid: int, access: int) -> int:
    kernel32 = _dll("kernel32")
    kernel32.OpenProcess.argtypes = [ctypes.c_uint32, ctypes.c_bool, ctypes.c_uint32]
    kernel32.OpenProcess.restype = ctypes.c_void_p
    kernel32.CloseHandle.argtypes = [ctypes.c_void_p]
    kernel32.CloseHandle.restype = ctypes.c_bool
    return kernel32.OpenProcess(access, False, pid) or 0


def _process_name(handle: int) -> str:
    kernel32 = _dll("kernel32")
    kernel32.QueryFullProcessImageNameW.argtypes = [
        ctypes.c_void_p,
        ctypes.c_uint32,
        ctypes.c_wchar_p,
        ctypes.POINTER(ctypes.c_uint32),
    ]
    kernel32.QueryFullProcessImageNameW.restype = ctypes.c_bool
    buffer = ctypes.create_unicode_buffer(1024)
    size = ctypes.c_uint32(len(buffer))
    if not kernel32.QueryFullProcessImageNameW(handle, 0, buffer, ctypes.byref(size)):
        return ""
    return os.path.basename(buffer.value)


class UnavailableSystemApi:
    """Fallback used off Windows: every operation fails loudly."""

    def __getattr__(self, name: str):
        if name.startswith("_"):
            raise AttributeError(name)

        def unavailable(*args, **kwargs):
            raise SystemCallError("system operations are only available on Windows")

        return unavailable


def default_api() -> SystemApi:
    if os.name == "nt":
        return WindowsSystemApi()
    return UnavailableSystemApi()
