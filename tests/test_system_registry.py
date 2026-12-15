from __future__ import annotations

import contextlib
import subprocess
import sys
from pathlib import Path

import pytest

import filecleaner.system as system
from filecleaner import __version__


def test_modules_and_version_flag_work_without_winreg() -> None:
    script = """
import sys

sys.modules["winreg"] = None

import filecleaner.__main__ as entry
import filecleaner.system as system
import tools.rehearsal_m3_m4 as rehearsal

assert system.winreg is None
assert rehearsal.winreg is None
try:
    system._open_registry_key("HKLM:Software", 0)
except system.SystemCallError:
    pass
else:
    raise AssertionError("registry access must fail loudly")
sys.argv = ["file-cleaner", "--version"]
entry.main()
"""
    completed = subprocess.run(
        [sys.executable, "-c", script],
        cwd=Path(__file__).resolve().parents[1],
        capture_output=True,
        text=True,
        check=False,
    )

    assert completed.returncode == 0, completed.stderr
    assert completed.stdout.strip() == f"File Cleaner {__version__}"


def test_uninstall_entries_reads_registry_subkeys(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    """Regression: ``QueryInfoKey`` reports subkeys first, values second."""
    tree: dict[str, tuple[tuple[str, ...], dict[str, object]]] = {
        r"HKLM:\Root": (("Alpha", "{222}"), {}),
        r"HKLM:\Root\Alpha": ((), {"DisplayName": "Alpha App"}),
        r"HKLM:\Root\{222}": (
            (),
            {"DisplayName": "Beta Tool", "SystemComponent": 1},
        ),
    }

    @contextlib.contextmanager
    def fake_open(key: str, access: int):
        yield key

    def query_info(key: str) -> tuple[int, int, int]:
        subkeys, values = tree[key]
        return (len(subkeys), len(values), 0)

    def enum_key(key: str, index: int) -> str:
        return tree[key][0][index]

    def enum_value(key: str, index: int) -> tuple[str, object, int]:
        name, value = tuple(tree[key][1].items())[index]
        return (name, value, 1)

    monkeypatch.setattr(system, "_open_registry_key", fake_open)
    monkeypatch.setattr(system, "_UNINSTALL_ROOTS", (("HKLM", "Root", "64"),))
    monkeypatch.setattr(system.winreg, "QueryInfoKey", query_info)
    monkeypatch.setattr(system.winreg, "EnumKey", enum_key)
    monkeypatch.setattr(system.winreg, "EnumValue", enum_value)

    scan = system.WindowsSystemApi().uninstall_entries()

    assert scan.warnings == ()
    assert [entry.key for entry in scan.entries] == [
        r"HKLM:\Root\Alpha",
        r"HKLM:\Root\{222}",
    ]
    assert scan.entries[0].values == {"DisplayName": "Alpha App"}
    assert scan.entries[1].values["SystemComponent"] == 1
    assert all(entry.arch == "64" for entry in scan.entries)


def test_registry_export_invokes_reg_exe(
    monkeypatch: pytest.MonkeyPatch, tmp_path: Path
) -> None:
    api = system.WindowsSystemApi()
    calls: list[tuple[str, tuple[str, ...], float]] = []

    def fake_capture(
        file: str, args: tuple[str, ...], timeout: float
    ) -> system.CommandResult:
        calls.append((file, args, timeout))
        return system.CommandResult(0)

    monkeypatch.setattr(api, "run_capture", fake_capture)
    key = r"HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\{GUID}"
    destination = tmp_path / "backup.reg"

    api.registry_export(key, str(destination))

    assert calls == [
        (
            "reg.exe",
            (
                "export",
                r"HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\{GUID}",
                str(destination),
                "/y",
            ),
            120.0,
        )
    ]


def test_registry_export_reports_failure(monkeypatch: pytest.MonkeyPatch) -> None:
    api = system.WindowsSystemApi()
    monkeypatch.setattr(
        api,
        "run_capture",
        lambda file, args, timeout: system.CommandResult(1, "", "access denied"),
    )

    with pytest.raises(system.SystemCallError, match="access denied"):
        api.registry_export(
            r"HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\X",
            "C:\\Temp\\x.reg",
        )


def test_delete_registry_tree_invokes_reg_exe_delete(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    api = system.WindowsSystemApi()
    calls: list[tuple[str, tuple[str, ...], float]] = []

    def fake_capture(
        file: str, args: tuple[str, ...], timeout: float
    ) -> system.CommandResult:
        calls.append((file, args, timeout))
        return system.CommandResult(0)

    monkeypatch.setattr(api, "run_capture", fake_capture)

    api.delete_registry_tree(
        r"HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\App"
    )

    assert calls == [
        (
            "reg.exe",
            (
                "delete",
                r"HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\App",
                "/f",
            ),
            120.0,
        )
    ]


def test_registry_commands_accept_all_predeclared_hives(
    monkeypatch: pytest.MonkeyPatch, tmp_path: Path
) -> None:
    """``reg.exe`` understands HKCR/HKU/HKCC too, so winreg and reg.exe agree."""
    api = system.WindowsSystemApi()
    calls: list[tuple[str, tuple[str, ...], float]] = []

    def fake_capture(
        file: str, args: tuple[str, ...], timeout: float
    ) -> system.CommandResult:
        calls.append((file, args, timeout))
        return system.CommandResult(0)

    monkeypatch.setattr(api, "run_capture", fake_capture)

    for hive in ("HKCR", "HKU", "HKCC"):
        api.registry_export(
            rf"{hive}:\Software\App", str(tmp_path / f"{hive}.reg")
        )

    assert [args[1] for _, args, _ in calls] == [
        r"HKCR\Software\App",
        r"HKU\Software\App",
        r"HKCC\Software\App",
    ]


def test_registry_commands_reject_unsupported_hives(
    monkeypatch: pytest.MonkeyPatch, tmp_path: Path
) -> None:
    api = system.WindowsSystemApi()
    monkeypatch.setattr(
        api,
        "run_capture",
        lambda file, args, timeout: system.CommandResult(0),
    )

    with pytest.raises(ValueError, match="unsupported registry path"):
        api.registry_export(r"HKXX:\Software\App", str(tmp_path / "backup.reg"))
    with pytest.raises(ValueError, match="unsupported registry path"):
        api.delete_registry_tree(r"HKXX:\Software\App")
    with pytest.raises(ValueError, match="unsupported registry path"):
        api.registry_export("Software\\App", str(tmp_path / "backup.reg"))
