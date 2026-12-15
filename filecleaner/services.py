"""Service control used while a cache folder is unlocked.

The engine only calls this in real runs. Tests inject their own controller, so
no test ever stops a real Windows service.
"""

from __future__ import annotations

import ctypes
import os
import time
from dataclasses import dataclass
from typing import Protocol

_SC_MANAGER_CONNECT = 0x0001
_SERVICE_QUERY_STATUS = 0x0004
_SERVICE_START = 0x0010
_SERVICE_STOP = 0x0020
_SERVICE_CONTROL_STOP = 0x00000001
_ERROR_SERVICE_DOES_NOT_EXIST = 1060

_SERVICE_STOPPED = 1
_SERVICE_START_PENDING = 2
_SERVICE_STOP_PENDING = 3
_SERVICE_RUNNING = 4

_POLL_INTERVAL_SECONDS = 0.1
_STOP_TIMEOUT_SECONDS = 30.0


class ServiceError(RuntimeError):
    """A service operation failed."""


class ServiceNotFound(ServiceError):
    """The named service is not installed."""


@dataclass(frozen=True)
class ServiceState:
    """What happened to one service during a run."""

    name: str
    existed: bool
    was_running: bool
    stopped: bool
    error: str | None = None


class ServiceController(Protocol):
    """Minimal surface the engine needs; replaced by fakes in tests."""

    def is_running(self, name: str) -> bool: ...

    def stop(self, name: str) -> None: ...

    def start(self, name: str) -> None: ...


class _SERVICE_STATUS(ctypes.Structure):
    _fields_ = [
        ("dwServiceType", ctypes.c_uint32),
        ("dwCurrentState", ctypes.c_uint32),
        ("dwControlsAccepted", ctypes.c_uint32),
        ("dwWin32ExitCode", ctypes.c_uint32),
        ("dwServiceSpecificExitCode", ctypes.c_uint32),
        ("dwCheckPoint", ctypes.c_uint32),
        ("dwWaitHint", ctypes.c_uint32),
    ]


class WindowsServiceController:
    """Thin ``advapi32`` wrapper; no PowerShell and no output parsing."""

    def __init__(self) -> None:
        if os.name != "nt":
            raise ServiceError("service control is only available on Windows")
        self._api = ctypes.WinDLL("advapi32", use_last_error=True)
        self._api.OpenSCManagerW.argtypes = [ctypes.c_wchar_p, ctypes.c_wchar_p, ctypes.c_uint32]
        self._api.OpenSCManagerW.restype = ctypes.c_void_p
        self._api.OpenServiceW.argtypes = [ctypes.c_void_p, ctypes.c_wchar_p, ctypes.c_uint32]
        self._api.OpenServiceW.restype = ctypes.c_void_p
        self._api.CloseServiceHandle.argtypes = [ctypes.c_void_p]
        self._api.CloseServiceHandle.restype = ctypes.c_int
        self._api.QueryServiceStatus.argtypes = [ctypes.c_void_p, ctypes.POINTER(_SERVICE_STATUS)]
        self._api.QueryServiceStatus.restype = ctypes.c_int
        self._api.ControlService.argtypes = [
            ctypes.c_void_p,
            ctypes.c_uint32,
            ctypes.POINTER(_SERVICE_STATUS),
        ]
        self._api.ControlService.restype = ctypes.c_int
        self._api.StartServiceW.argtypes = [ctypes.c_void_p, ctypes.c_uint32, ctypes.c_void_p]
        self._api.StartServiceW.restype = ctypes.c_int

    def _open(self, name: str, access: int) -> int:
        manager = self._api.OpenSCManagerW(None, None, _SC_MANAGER_CONNECT)
        if not manager:
            raise ServiceError(_format_error())
        try:
            handle = self._api.OpenServiceW(manager, name, access)
            if handle:
                return handle
            code = ctypes.get_last_error()
            if code == _ERROR_SERVICE_DOES_NOT_EXIST:
                raise ServiceNotFound(name)
            raise ServiceError(_format_error(code))
        finally:
            self._api.CloseServiceHandle(manager)

    def _status(self, handle: int) -> int:
        status = _SERVICE_STATUS()
        if not self._api.QueryServiceStatus(handle, ctypes.byref(status)):
            raise ServiceError(_format_error())
        return status.dwCurrentState

    def is_running(self, name: str) -> bool:
        handle = self._open(name, _SERVICE_QUERY_STATUS)
        try:
            return self._status(handle) == _SERVICE_RUNNING
        finally:
            self._api.CloseServiceHandle(handle)

    def stop(self, name: str) -> None:
        handle = self._open(name, _SERVICE_QUERY_STATUS | _SERVICE_STOP)
        try:
            state = self._status(handle)
            if state == _SERVICE_STOPPED:
                return
            if state != _SERVICE_STOP_PENDING:
                status = _SERVICE_STATUS()
                control_ok = self._api.ControlService(
                    handle, _SERVICE_CONTROL_STOP, ctypes.byref(status)
                )
                if not control_ok:
                    raise ServiceError(_format_error())
            deadline = time.monotonic() + _STOP_TIMEOUT_SECONDS
            while time.monotonic() < deadline:
                state = self._status(handle)
                if state == _SERVICE_STOPPED:
                    return
                if state not in (_SERVICE_STOP_PENDING, _SERVICE_RUNNING):
                    raise ServiceError(f"{name}: service did not stop (state {state})")
                time.sleep(_POLL_INTERVAL_SECONDS)
            raise ServiceError(f"{name}: timed out waiting for the service to stop")
        finally:
            self._api.CloseServiceHandle(handle)

    def start(self, name: str) -> None:
        handle = self._open(name, _SERVICE_QUERY_STATUS | _SERVICE_START)
        try:
            if self._status(handle) == _SERVICE_RUNNING:
                return
            if not self._api.StartServiceW(handle, 0, None):
                raise ServiceError(_format_error())
        finally:
            self._api.CloseServiceHandle(handle)


def _format_error(code: int | None = None) -> str:
    return ctypes.FormatError(code if code is not None else ctypes.get_last_error()).strip()


class UnavailableServiceController:
    """Fallback used off Windows: reports every service as unusable."""

    def is_running(self, name: str) -> bool:
        raise ServiceError("service control is not available on this platform")

    def stop(self, name: str) -> None:
        raise ServiceError("service control is not available on this platform")

    def start(self, name: str) -> None:
        raise ServiceError("service control is not available on this platform")


def default_controller() -> ServiceController:
    if os.name == "nt":
        return WindowsServiceController()
    return UnavailableServiceController()


def suspend(names: tuple[str, ...], controller: ServiceController) -> tuple[ServiceState, ...]:
    """Stop each running service, recording what can be resumed afterwards."""
    states: list[ServiceState] = []
    for name in names:
        try:
            running = controller.is_running(name)
        except ServiceNotFound:
            states.append(ServiceState(name, False, False, False, "missing"))
            continue
        except ServiceError as exc:
            states.append(ServiceState(name, True, False, False, str(exc)))
            continue

        if not running:
            states.append(ServiceState(name, True, False, True, None))
            continue

        try:
            controller.stop(name)
        except ServiceError as exc:
            states.append(ServiceState(name, True, True, False, str(exc)))
            continue
        states.append(ServiceState(name, True, True, True, None))
    return tuple(states)


def resume(states: tuple[ServiceState, ...], controller: ServiceController) -> tuple[str, ...]:
    """Restart services this run stopped; returns human-readable failures."""
    warnings: list[str] = []
    for state in reversed(states):
        if not (state.existed and state.was_running and state.stopped):
            continue
        try:
            controller.start(state.name)
        except ServiceError as exc:
            warnings.append(f"{state.name}: {exc}")
    return tuple(warnings)
