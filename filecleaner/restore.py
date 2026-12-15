"""System restore point creation behind an injectable interface.

The real implementation shells out to Windows PowerShell because
``Checkpoint-Computer`` and ``Get-ComputerRestorePoint`` are the supported
Windows tools for this job. The UI never runs it in dry-run mode, and tests
inject their own provider so no test creates a real restore point.
"""

from __future__ import annotations

import json
import os
import subprocess
from dataclasses import dataclass
from typing import Callable, Protocol

_CREATE_NO_WINDOW = getattr(subprocess, "CREATE_NO_WINDOW", 0)
_DEFAULT_TIMEOUT_SECONDS = 180.0

# The script deliberately verifies the sequence number: Checkpoint-Computer can
# silently skip a restore point when Windows created one in the last 24 hours.
_POWERSHELL_SCRIPT = r"""
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
try {
    [Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false)
} catch {
    # Older hosts may reject the change; the JSON result is ASCII anyway.
}
try {
    $beforeSequence = 0
    $beforeKnown = $false
    try {
        $before = @(Get-ComputerRestorePoint -ErrorAction Stop |
            Sort-Object SequenceNumber -Descending |
            Select-Object -First 1)
        $beforeKnown = $true
        if ($before.Count -gt 0) {
            $beforeSequence = [int64]$before[0].SequenceNumber
        }
    } catch {
        # Creating the point can still work; verify afterwards instead.
    }
    $startedAt = Get-Date
    Checkpoint-Computer -Description 'FileCleaner' `
        -RestorePointType 'MODIFY_SETTINGS' -ErrorAction Stop
    $after = @(Get-ComputerRestorePoint -ErrorAction Stop |
        Sort-Object SequenceNumber -Descending |
        Select-Object -First 1)
    if ($after.Count -eq 0) {
        throw 'Restore point created but no restore point was found.'
    }
    $afterSequence = [int64]$after[0].SequenceNumber
    if ($beforeKnown) {
        if ($afterSequence -le $beforeSequence) {
            throw 'No new restore point was detected (Windows may limit restore points to one per 24 hours).'
        }
    } elseif ($after[0].ConvertToDateTime($after[0].CreationTime) -lt $startedAt.AddMinutes(-2)) {
        throw 'No new restore point was detected; the newest point predates this run.'
    }
    [pscustomobject]@{
        ok = $true
        sequence = [int64]$after[0].SequenceNumber
    } | ConvertTo-Json -Compress
} catch {
    [pscustomobject]@{
        ok = $false
        message = [string]$_.Exception.Message
    } | ConvertTo-Json -Compress
}
"""


@dataclass(frozen=True)
class RestorePointResult:
    """Outcome of one restore point attempt."""

    ok: bool
    message: str = ""


class RestorePointProvider(Protocol):
    """Minimal surface the UI needs; replaced by fakes in tests."""

    def create(self) -> RestorePointResult: ...


PowershellRunner = Callable[[tuple[str, ...], float], subprocess.CompletedProcess[str]]


def _powershell_executable() -> str:
    """Resolve ``powershell.exe`` under ``%SystemRoot%``, never through PATH."""
    root = os.environ.get("SystemRoot") or os.environ.get("WINDIR") or r"C:\Windows"
    for candidate in (
        os.path.join(root, "System32", "powershell.exe"),
        os.path.join(
            root, "System32", "WindowsPowerShell", "v1.0", "powershell.exe"
        ),
        os.path.join(root, "powershell.exe"),
    ):
        if os.path.isfile(candidate):
            return candidate
    raise FileNotFoundError(f"powershell.exe was not found under {root}")


def _powershell_command() -> tuple[str, ...]:
    return (
        _powershell_executable(),
        "-NoProfile",
        "-NonInteractive",
        "-ExecutionPolicy",
        "Bypass",
        "-Command",
        _POWERSHELL_SCRIPT,
    )


def _last_non_empty_line(text: str) -> str:
    for line in reversed(text.splitlines()):
        stripped = line.strip()
        if stripped:
            return stripped
    return ""


def parse_restore_output(
    returncode: int,
    stdout: str,
    stderr: str,
) -> RestorePointResult:
    """Interpret the JSON emitted by the PowerShell script."""
    line = _last_non_empty_line(stdout)
    payload: object = None
    if line:
        try:
            payload = json.loads(line)
        except json.JSONDecodeError:
            payload = None

    if returncode == 0 and isinstance(payload, dict) and payload.get("ok") is True:
        sequence = payload.get("sequence")
        if sequence is None:
            return RestorePointResult(True, "restore point created")
        return RestorePointResult(True, f"restore point sequence {sequence}")

    if isinstance(payload, dict) and payload.get("ok") is False:
        message = str(payload.get("message") or "").strip()
        return RestorePointResult(
            False, message or "restore point creation failed"
        )

    detail = (stderr or stdout).strip()
    if not detail:
        detail = f"powershell.exe exit code {returncode}"
    return RestorePointResult(False, detail)


def _run_powershell(
    command: tuple[str, ...], timeout: float
) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        list(command),
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
        timeout=timeout,
        creationflags=_CREATE_NO_WINDOW,
        check=False,
    )


class WindowsRestorePoints:
    """Create and verify a System Restore point with Windows PowerShell."""

    def __init__(
        self,
        runner: PowershellRunner | None = None,
        timeout: float = _DEFAULT_TIMEOUT_SECONDS,
    ) -> None:
        self._runner = runner or _run_powershell
        self.timeout = timeout

    def create(self) -> RestorePointResult:
        try:
            command = _powershell_command()
        except OSError as exc:
            return RestorePointResult(False, str(exc))
        try:
            completed = self._runner(command, self.timeout)
        except subprocess.TimeoutExpired:
            return RestorePointResult(
                False,
                f"restore point creation timed out after {self.timeout:.0f}s",
            )
        except OSError as exc:
            return RestorePointResult(False, f"powershell.exe: {exc}")
        return parse_restore_output(
            completed.returncode,
            completed.stdout or "",
            completed.stderr or "",
        )


class UnavailableRestorePoints:
    """Fallback used off Windows: the operation fails loudly."""

    def create(self) -> RestorePointResult:
        return RestorePointResult(
            False, "restore points are only available on Windows"
        )


def default_restore_points() -> RestorePointProvider:
    if os.name == "nt":
        return WindowsRestorePoints()
    return UnavailableRestorePoints()
