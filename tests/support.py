from __future__ import annotations

import os
from collections.abc import Awaitable, Callable
from pathlib import Path
from typing import TypeVar

from rich.text import Text
from textual.pilot import Pilot
from textual.widgets import OptionList, Static

from filecleaner.restore import RestorePointResult
from filecleaner.services import ServiceError, ServiceNotFound
from filecleaner.system import (
    AppxScan,
    CommandResult,
    ProcessInfo,
    ServiceScan,
    TaskScan,
    UninstallScan,
)
from filecleaner.ui.app import FileCleanerApp
from filecleaner.ui.dialogs import ConfirmScreen

WidgetT = TypeVar("WidgetT")
Scenario = Callable[[FileCleanerApp, Pilot], Awaitable[None]]


def plain(widget: Static) -> str:
    """Render a ``Static`` widget's content as plain text."""
    content = widget.content
    if isinstance(content, Text):
        return content.plain
    return str(content)


def prompt(list_view: OptionList, index: int) -> str:
    """Plain-text prompt of one option in an ``OptionList``."""
    text = list_view.get_option_at_index(index).prompt
    if isinstance(text, Text):
        return text.plain
    return str(text)


async def settle(app: FileCleanerApp, pilot: Pilot) -> None:
    """Wait until every Textual worker finished and the UI is idle."""
    for _ in range(100):
        if not app.workers:
            await pilot.pause()
            return
        await app.workers.wait_for_complete()
        await pilot.pause()
    raise AssertionError("workers did not finish")


async def ack_confirm(pilot: Pilot) -> ConfirmScreen:
    """Tick the acknowledgement checkbox and confirm; returns the dialog."""
    modal = pilot.app.screen
    assert isinstance(modal, ConfirmScreen)
    await pilot.click("#info-ack")
    await pilot.pause()
    await pilot.click("#info-ok")
    await pilot.pause()
    return modal


class FakeServices:
    """Deterministic service controller; records every stop/start call."""

    def __init__(
        self,
        running: tuple[str, ...] = (),
        missing: tuple[str, ...] = (),
        stop_errors: dict[str, str] | None = None,
        start_errors: dict[str, str] | None = None,
    ) -> None:
        self.running = set(running)
        self.missing = set(missing)
        self.stop_errors = stop_errors or {}
        self.start_errors = start_errors or {}
        self.calls: list[tuple[str, str]] = []

    def is_running(self, name: str) -> bool:
        if name in self.missing:
            raise ServiceNotFound(name)
        return name in self.running

    def stop(self, name: str) -> None:
        self.calls.append(("stop", name))
        if name in self.stop_errors:
            raise ServiceError(self.stop_errors[name])
        self.running.discard(name)

    def start(self, name: str) -> None:
        self.calls.append(("start", name))
        if name in self.start_errors:
            raise ServiceError(self.start_errors[name])
        self.running.add(name)


class FakeSystem:
    """In-memory stand-in for every Windows call used by the engine."""

    def __init__(self) -> None:
        self.command_codes: dict[tuple[str, tuple[str, ...]], int] = {}
        self.command_default = 0
        self.command_errors: dict[tuple[str, tuple[str, ...]], Exception] = {}
        self.commands: list[tuple[str, tuple[str, ...]]] = []
        self.capture_results: dict[tuple[str, tuple[str, ...]], CommandResult] = {}
        self.capture_errors: dict[tuple[str, tuple[str, ...]], Exception] = {}
        self.captured_commands: list[tuple[str, tuple[str, ...]]] = []

        self.registry: dict[str, tuple[str, ...]] = {}
        self.registry_errors: dict[str, Exception] = {}
        self.registry_reads: list[str] = []
        self.registry_deletes: list[tuple[str, str]] = []
        self.registry_delete_errors: dict[tuple[str, str], Exception] = {}
        self.registry_exports: list[tuple[str, str]] = []
        self.registry_export_errors: dict[str, Exception] = {}
        self.registry_key_deletes: list[str] = []
        self.registry_key_delete_errors: dict[str, Exception] = {}

        self.tasks: set[str] = set()
        self.task_start_error: Exception | None = None
        self.started_tasks: list[str] = []

        self.cleared_logs: list[str] = []
        self.event_log_errors: dict[str, Exception] = {}

        self.dns_error: Exception | None = None
        self.dns_calls = 0
        self.clipboard_error: Exception | None = None
        self.clipboard_calls = 0

        self.processes: tuple[ProcessInfo, ...] = ()
        self.process_error: Exception | None = None
        self.process_reads: list[int] = []
        self.trim_failures: set[int] = set()
        self.trim_errors: dict[int, Exception] = {}
        self.trimmed: list[int] = []

        self.drives: tuple[str, ...] = ()
        self.recycle_bins: set[str] = set()
        self.recycle_errors: dict[str, Exception] = {}
        self.emptied_drives: list[str] = []

        self.explorer = False
        self.stop_explorer_error: Exception | None = None
        self.start_explorer_error: Exception | None = None
        self.explorer_calls: list[str] = []

        self.catroot2 = str(Path("C:/Windows/System32/catroot2"))
        self.rename_error: Exception | None = None

        self.uninstall_scan = UninstallScan()
        self.uninstall_error: Exception | None = None
        self.uninstall_reads = 0
        self.appx_scan = AppxScan()
        self.appx_error: Exception | None = None
        self.appx_reads = 0

        self.service_scan = ServiceScan()
        self.service_error: Exception | None = None
        self.service_reads = 0
        self.task_scan = TaskScan()
        self.task_error: Exception | None = None
        self.task_reads = 0
        self.task_xml_values: dict[str, str] = {}
        self.task_xml_errors: dict[str, Exception] = {}
        self.existing_tasks: set[str] = set()
        self.task_exists_error: Exception | None = None
        self.service_deletes: list[str] = []
        self.service_delete_errors: dict[str, Exception] = {}
        self.task_deletes: list[str] = []
        self.task_delete_errors: dict[str, Exception] = {}
        self.scheduled_deletes: list[str] = []
        self.schedule_errors: dict[str, Exception] = {}

        self.elevated = False
        self.elevated_error: Exception | None = None

    def run_command(self, file: str, args: tuple[str, ...], timeout: float) -> int:
        key = (file, tuple(args))
        self.commands.append(key)
        if key in self.command_errors:
            raise self.command_errors[key]
        return self.command_codes.get(key, self.command_default)

    def run_capture(
        self, file: str, args: tuple[str, ...], timeout: float
    ) -> CommandResult:
        key = (file, tuple(args))
        self.captured_commands.append(key)
        if key in self.capture_errors:
            raise self.capture_errors[key]
        return self.capture_results.get(key, CommandResult(0))

    def start_task(self, full_name: str) -> None:
        if self.task_start_error is not None:
            raise self.task_start_error
        if full_name not in self.tasks:
            raise RuntimeError("schtasks.exe exit code 1")
        self.started_tasks.append(full_name)

    def registry_key_exists(self, key: str) -> bool:
        if key in self.registry_errors:
            raise self.registry_errors[key]
        return key in self.registry

    def registry_values(self, key: str) -> tuple[str, ...]:
        self.registry_reads.append(key)
        if key in self.registry_errors:
            raise self.registry_errors[key]
        return self.registry.get(key, ())

    def delete_registry_value(self, key: str, name: str) -> None:
        error = self.registry_delete_errors.get((key, name))
        if error is not None:
            raise error
        self.registry_deletes.append((key, name))
        remaining = tuple(
            value for value in self.registry.get(key, ()) if value != name
        )
        if remaining:
            self.registry[key] = remaining
        elif key in self.registry:
            # Windows keeps the key; only the value disappears.
            self.registry[key] = ()

    def registry_export(self, key: str, destination: str) -> None:
        error = self.registry_export_errors.get(key)
        if error is not None:
            raise error
        Path(destination).write_text(
            "Windows Registry Editor Version 5.00\n", encoding="utf-8"
        )
        self.registry_exports.append((key, destination))

    def delete_registry_tree(self, key: str) -> None:
        error = self.registry_key_delete_errors.get(key)
        if error is not None:
            raise error
        self.registry_key_deletes.append(key)
        for existing in tuple(self.registry):
            if existing == key or existing.startswith(key + "\\"):
                del self.registry[existing]

    def clear_event_log(self, name: str) -> None:
        error = self.event_log_errors.get(name)
        if error is not None:
            raise error
        self.cleared_logs.append(name)

    def flush_dns(self) -> None:
        if self.dns_error is not None:
            raise self.dns_error
        self.dns_calls += 1

    def clear_clipboard(self) -> None:
        if self.clipboard_error is not None:
            raise self.clipboard_error
        self.clipboard_calls += 1

    def eligible_processes(self, min_bytes: int) -> tuple[ProcessInfo, ...]:
        if self.process_error is not None:
            raise self.process_error
        self.process_reads.append(min_bytes)
        return self.processes

    def trim_process(self, pid: int) -> bool:
        error = self.trim_errors.get(pid)
        if error is not None:
            raise error
        if pid in self.trim_failures:
            return False
        self.trimmed.append(pid)
        return True

    def logical_drives(self) -> tuple[str, ...]:
        return self.drives

    def has_recycle_bin(self, drive: str) -> bool:
        return drive in self.recycle_bins

    def empty_recycle_bin(self, drive: str) -> None:
        error = self.recycle_errors.get(drive)
        if error is not None:
            raise error
        self.emptied_drives.append(drive)

    def explorer_running(self) -> bool:
        self.explorer_calls.append("running")
        return self.explorer

    def stop_explorer(self) -> None:
        if self.stop_explorer_error is not None:
            raise self.stop_explorer_error
        self.explorer_calls.append("stop")
        self.explorer = False

    def start_explorer(self) -> None:
        if self.start_explorer_error is not None:
            raise self.start_explorer_error
        self.explorer_calls.append("start")
        self.explorer = True

    def catroot2_path(self) -> str:
        return self.catroot2

    def rename_path(self, source: str, destination: str) -> None:
        if self.rename_error is not None:
            raise self.rename_error
        os.rename(source, destination)

    def uninstall_entries(self) -> UninstallScan:
        self.uninstall_reads += 1
        if self.uninstall_error is not None:
            raise self.uninstall_error
        return self.uninstall_scan

    def appx_packages(self) -> AppxScan:
        self.appx_reads += 1
        if self.appx_error is not None:
            raise self.appx_error
        return self.appx_scan

    def service_entries(self) -> ServiceScan:
        self.service_reads += 1
        if self.service_error is not None:
            raise self.service_error
        return self.service_scan

    def scheduled_tasks(self) -> TaskScan:
        self.task_reads += 1
        if self.task_error is not None:
            raise self.task_error
        return self.task_scan

    def task_xml(self, name: str) -> str:
        error = self.task_xml_errors.get(name)
        if error is not None:
            raise error
        if name not in self.task_xml_values:
            raise RuntimeError(f"task not found: {name}")
        return self.task_xml_values[name]

    def task_exists(self, name: str) -> bool:
        if self.task_exists_error is not None:
            raise self.task_exists_error
        return name in self.existing_tasks

    def delete_service(self, name: str) -> None:
        error = self.service_delete_errors.get(name)
        if error is not None:
            raise error
        self.service_deletes.append(name)
        key = rf"HKLM:\SYSTEM\CurrentControlSet\Services\{name}"
        for existing in tuple(self.registry):
            if existing == key or existing.startswith(key + "\\"):
                del self.registry[existing]

    def delete_task(self, name: str) -> None:
        error = self.task_delete_errors.get(name)
        if error is not None:
            raise error
        self.task_deletes.append(name)
        self.existing_tasks.discard(name)
        self.task_xml_values.pop(name, None)

    def schedule_delete_on_reboot(self, path: str) -> None:
        error = self.schedule_errors.get(path)
        if error is not None:
            raise error
        self.scheduled_deletes.append(path)

    def is_elevated(self) -> bool:
        if self.elevated_error is not None:
            raise self.elevated_error
        return self.elevated


class FakeRestorePoints:
    """Deterministic restore point provider; records every attempt."""

    def __init__(
        self,
        fail: bool = False,
        message: str = "restore point unavailable",
    ) -> None:
        self.fail = fail
        self.message = message
        self.calls = 0

    def create(self) -> RestorePointResult:
        self.calls += 1
        if self.fail:
            return RestorePointResult(False, self.message)
        return RestorePointResult(True, "restore point created")
