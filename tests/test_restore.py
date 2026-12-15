from __future__ import annotations

import os
import subprocess
from pathlib import Path

import pytest

from filecleaner.restore import (
    _POWERSHELL_SCRIPT,
    UnavailableRestorePoints,
    WindowsRestorePoints,
    _powershell_command,
    parse_restore_output,
)


def _completed(
    returncode: int = 0,
    stdout: str = "",
    stderr: str = "",
) -> subprocess.CompletedProcess[str]:
    return subprocess.CompletedProcess([], returncode, stdout, stderr)


def test_parse_success_reports_sequence() -> None:
    result = parse_restore_output(
        0, '{"ok":true,"sequence":42}\n', ""
    )

    assert result.ok
    assert "42" in result.message


def test_parse_success_without_sequence() -> None:
    result = parse_restore_output(0, '{"ok":true}', "")

    assert result.ok
    assert result.message


def test_script_always_verifies_that_a_new_point_was_created() -> None:
    assert "$beforeKnown" in _POWERSHELL_SCRIPT
    assert "CreationTime" in _POWERSHELL_SCRIPT
    assert "AddMinutes(-2)" in _POWERSHELL_SCRIPT


def test_script_converts_wmi_creation_time_instead_of_casting_it() -> None:
    assert "ConvertToDateTime($after[0].CreationTime)" in _POWERSHELL_SCRIPT
    assert "[datetime]$after" not in _POWERSHELL_SCRIPT


def test_parse_failure_uses_json_message() -> None:
    result = parse_restore_output(
        0, '{"ok":false,"message":"Access denied"}', ""
    )

    assert not result.ok
    assert result.message == "Access denied"


def test_parse_failure_without_json_uses_stderr() -> None:
    result = parse_restore_output(1, "", "powershell exploded")

    assert not result.ok
    assert result.message == "powershell exploded"


def test_parse_failure_without_output_reports_exit_code() -> None:
    result = parse_restore_output(7, "", "")

    assert not result.ok
    assert "7" in result.message


def test_parse_non_json_output_is_a_failure() -> None:
    result = parse_restore_output(0, "not json", "")

    assert not result.ok
    assert result.message == "not json"


def test_windows_provider_passes_command_and_timeout_to_runner() -> None:
    calls: list[tuple[tuple[str, ...], float]] = []

    def runner(
        command: tuple[str, ...], timeout: float
    ) -> subprocess.CompletedProcess[str]:
        calls.append((command, timeout))
        return _completed(stdout='{"ok":true,"sequence":7}')

    provider = WindowsRestorePoints(runner=runner, timeout=12.0)
    result = provider.create()

    assert result.ok
    assert len(calls) == 1
    command, timeout = calls[0]
    assert timeout == 12.0
    assert os.path.basename(command[0]).lower() == "powershell.exe"
    assert "-NoProfile" in command
    assert "-NonInteractive" in command
    assert "Checkpoint-Computer" in command[-1]


def test_powershell_command_prefers_the_system_windows_powershell(
    monkeypatch: pytest.MonkeyPatch, tmp_path: Path
) -> None:
    executable = (
        tmp_path / "System32" / "WindowsPowerShell" / "v1.0" / "powershell.exe"
    )
    executable.parent.mkdir(parents=True)
    executable.write_bytes(b"")
    monkeypatch.setenv("SystemRoot", str(tmp_path))

    assert _powershell_command()[0] == str(executable)


def test_powershell_command_fails_without_a_system_binary(
    monkeypatch: pytest.MonkeyPatch, tmp_path: Path
) -> None:
    missing = tmp_path / "missing"
    monkeypatch.setenv("SystemRoot", str(missing))

    with pytest.raises(FileNotFoundError, match="powershell.exe"):
        _powershell_command()


def test_windows_provider_reports_missing_system_powershell(
    monkeypatch: pytest.MonkeyPatch, tmp_path: Path
) -> None:
    monkeypatch.setenv("SystemRoot", str(tmp_path / "missing"))
    calls: list[tuple[str, ...]] = []

    def runner(
        command: tuple[str, ...], timeout: float
    ) -> subprocess.CompletedProcess[str]:
        calls.append(command)
        return _completed()

    result = WindowsRestorePoints(runner=runner).create()

    assert not result.ok
    assert "powershell.exe" in result.message
    assert calls == []


def test_windows_provider_reports_timeout() -> None:
    def runner(
        command: tuple[str, ...], timeout: float
    ) -> subprocess.CompletedProcess[str]:
        raise subprocess.TimeoutExpired(command[0], timeout)

    result = WindowsRestorePoints(runner=runner, timeout=5.0).create()

    assert not result.ok
    assert "timed out" in result.message


def test_windows_provider_reports_missing_powershell() -> None:
    def runner(
        command: tuple[str, ...], timeout: float
    ) -> subprocess.CompletedProcess[str]:
        raise FileNotFoundError("powershell.exe")

    result = WindowsRestorePoints(runner=runner).create()

    assert not result.ok
    assert "powershell.exe" in result.message


def test_unavailable_provider_fails_loudly() -> None:
    result = UnavailableRestorePoints().create()

    assert not result.ok
    assert "Windows" in result.message
