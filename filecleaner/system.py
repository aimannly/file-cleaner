"""Windows system operations behind an injectable interface.

Everything that touches services, the registry, event logs, processes, or shell
state lives here so the engine can be tested without a real system. Tests inject
their own :class:`SystemApi`; only real runs use :class:`WindowsSystemApi`.

No function in this module elevates privileges. A permission error is raised and
reported, never hidden.
"""

from __future__ import annotations

import ctypes
import os
import string
import subprocess
import winreg
from dataclasses import dataclass
from typing import Protocol

_PROCESS_QUERY_INFORMATION = 0x0400
_PROCESS_QUERY_LIMITED_INFORMATION = 0x1000
_PROCESS_VM_READ = 0x0010
_PROCESS_SET_QUOTA = 0x0100

_CREATE_NO_WINDOW = getattr(subprocess, "CREATE_NO_WINDOW", 0)

_DRIVE_REMOVABLE = 2
_DRIVE_FIXED = 3

_SHERB_NOCONFIRMATION = 0x00000001
_SHERB_NOPROGRESSUI = 0x00000002
_SHERB_NOSOUND = 0x00000004

_REGISTRY_HIVES = {
    "HKCU": winreg.HKEY_CURRENT_USER,
    "HKLM": winreg.HKEY_LOCAL_MACHINE,
    "HKCR": winreg.HKEY_CLASSES_ROOT,
    "HKU": winreg.HKEY_USERS,
    "HKCC": winreg.HKEY_CURRENT_CONFIG,
}

_DLLS: dict[str, ctypes.WinDLL] = {}


@dataclass(frozen=True)
class ProcessInfo:
    """A process eligible for a working-set trim."""

    pid: int
    name: str


class SystemCallError(RuntimeError):
    """A Windows API or external command failed."""


class SystemApi(Protocol):
    """Minimal surface the engine needs; replaced by fakes in tests."""

    def run_command(self, file: str, args: tuple[str, ...], timeout: float) -> int: ...

    def start_task(self, full_name: str) -> None: ...

    def registry_key_exists(self, key: str) -> bool: ...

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
    drive, separator, subkey = key.partition(":")
    hive = _REGISTRY_HIVES.get(drive.strip().upper())
    if hive is None or not separator or not subkey.strip("\\"):
        raise ValueError(f"unsupported registry path: {key}")
    return winreg.OpenKey(hive, subkey.lstrip("\\"), 0, access)


class WindowsSystemApi:
    """Real Windows implementation used only by ``Environment``."""

    def run_command(self, file: str, args: tuple[str, ...], timeout: float) -> int:
        try:
            completed = subprocess.run(
                [file, *args],
                capture_output=True,
                text=True,
                encoding="utf-8",
                errors="replace",
                timeout=timeout,
                creationflags=_CREATE_NO_WINDOW,
                check=False,
            )
        except subprocess.TimeoutExpired as exc:
            raise SystemCallError(f"{file}: timed out after {timeout:.0f}s") from exc
        return completed.returncode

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

    def delete_registry_value(self, key: str, name: str) -> None:
        with _open_registry_key(key, winreg.KEY_SET_VALUE) as handle:
            winreg.DeleteValue(handle, name)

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
        code = self.run_command("taskkill.exe", ("/F", "/IM", "explorer.exe"), 60.0)
        if code not in (0, 128):
            raise SystemCallError(f"taskkill.exe exit code {code}")

    def start_explorer(self) -> None:
        try:
            subprocess.Popen(["explorer.exe"], close_fds=True)
        except OSError as exc:
            raise SystemCallError(f"explorer.exe: {exc}") from exc

    def catroot2_path(self) -> str:
        root = os.environ.get("SystemRoot", r"C:\Windows")
        return os.path.join(root, "System32", "catroot2")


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
