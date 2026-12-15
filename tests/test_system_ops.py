from __future__ import annotations

import subprocess
from pathlib import Path

import pytest

from filecleaner.engine import Environment
from filecleaner.engine.system_ops import run_system_option
from filecleaner.models import (
    ActionSpec,
    OperationKind,
    Option,
    Outcome,
    RunMode,
    Safety,
)
from filecleaner.report import describe
from filecleaner.system import ProcessInfo
from tests.support import FakeServices, FakeSystem


def make_option(
    kind: OperationKind, params: dict[str, object] | None = None, option_id: str = "synthetic"
) -> Option:
    return Option(
        id=option_id,
        name="Synthetic",
        description="Synthetic option",
        safety=Safety.SAFE,
        presets=(),
        action=ActionSpec(kind=kind, params=params or {}),
    )


@pytest.fixture()
def env() -> Environment:
    return Environment(services=FakeServices(), system=FakeSystem())


def test_dism_dry_run_does_not_execute(env: Environment) -> None:
    option = make_option(OperationKind.DISM, {"Arguments": ("/online", "/Cleanup-Image")})
    result = run_system_option(option, RunMode.DRY, env)

    assert result.outcome is Outcome.DRY
    assert result.message_key == "msg_dry_run_fmt"
    assert env.system.commands == []


@pytest.mark.parametrize("code", [0, 3010, 1641])
def test_dism_success_exit_codes(env: Environment, code: int) -> None:
    option = make_option(OperationKind.DISM, {"Arguments": ("/online", "/Cleanup-Image")})
    env.system.command_codes[("dism.exe", ("/online", "/Cleanup-Image"))] = code

    result = run_system_option(option, RunMode.REAL, env)

    assert result.outcome is Outcome.OK
    assert result.message_key == "msg_exit_code_fmt"
    assert result.message_args == (str(code),)


def test_dism_nonzero_exit_is_a_failure(env: Environment) -> None:
    option = make_option(OperationKind.DISM, {"Arguments": ("/online", "/Cleanup-Image")})
    env.system.command_codes[("dism.exe", ("/online", "/Cleanup-Image"))] = 5

    result = run_system_option(option, RunMode.REAL, env)

    assert result.outcome is Outcome.FAILED
    assert result.message_args == ("5",)


def test_external_sequence_reports_optional_failure_as_warning(env: Environment) -> None:
    option = make_option(
        OperationKind.EXTERNAL_SEQUENCE,
        {
            "Commands": (
                {"File": "arp.exe", "Args": ("-d", "*")},
                {"File": "nbtstat.exe", "Args": ("-R",)},
                {"File": "nbtstat.exe", "Args": ("-RR",), "Optional": True},
            )
        },
    )
    env.system.command_codes[("nbtstat.exe", ("-RR",))] = 1

    result = run_system_option(option, RunMode.REAL, env)

    assert result.outcome is Outcome.OK
    assert result.warnings
    assert "optional" in result.warnings[0]
    assert len(env.system.commands) == 3


def test_external_sequence_required_failure_is_failed(env: Environment) -> None:
    option = make_option(
        OperationKind.EXTERNAL_SEQUENCE,
        {
            "Commands": (
                {"File": "arp.exe", "Args": ("-d", "*")},
                {"File": "nbtstat.exe", "Args": ("-R",)},
            )
        },
    )
    env.system.command_codes[("nbtstat.exe", ("-R",))] = 2

    result = run_system_option(option, RunMode.REAL, env)

    assert result.outcome is Outcome.FAILED
    assert result.message_key == "msg_cmd_mixed_fmt"
    assert result.message_args[0] == "1"
    assert result.message_args[1] == "1"
    assert "exit code 2" in result.errors[0]


@pytest.mark.parametrize("name", ["C:\\evil.exe", "arp.exe:stream", "arp.exe\x01"])
def test_external_sequence_rejects_unsafe_command_names(
    env: Environment, name: str
) -> None:
    option = make_option(
        OperationKind.EXTERNAL_SEQUENCE,
        {"Commands": ({"File": name, "Args": ()},)},
    )

    result = run_system_option(option, RunMode.REAL, env)

    assert result.outcome is Outcome.FAILED
    assert "unsafe command name" in result.errors[0]
    assert env.system.commands == []


def test_external_sequence_dry_run_lists_commands_without_running(env: Environment) -> None:
    option = make_option(
        OperationKind.EXTERNAL_SEQUENCE,
        {"Commands": ({"File": "arp.exe", "Args": ("-d", "*")},)},
    )

    result = run_system_option(option, RunMode.DRY, env)

    assert result.outcome is Outcome.DRY
    assert "arp.exe -d *" in result.target
    assert env.system.commands == []


def test_registry_dry_run_counts_values_without_deleting(env: Environment) -> None:
    key = "HKCU:\\Software\\Test\\RunMRU"
    env.system.registry[key] = ("a", "b")
    option = make_option(OperationKind.REGISTRY_VALUES, {"Paths": (key,)})

    result = run_system_option(option, RunMode.DRY, env)

    assert result.outcome is Outcome.DRY
    assert result.items == 2
    assert env.system.registry_reads == [key]
    assert env.system.registry_deletes == []


def test_registry_real_deletes_every_value(env: Environment) -> None:
    key = "HKCU:\\Software\\Test\\RunMRU"
    env.system.registry[key] = ("a", "b")
    option = make_option(OperationKind.REGISTRY_VALUES, {"Paths": (key,)})

    result = run_system_option(option, RunMode.REAL, env)

    assert result.outcome is Outcome.OK
    assert result.items == 2
    assert env.system.registry_deletes == [(key, "a"), (key, "b")]


def test_registry_missing_key_is_skipped(env: Environment) -> None:
    option = make_option(OperationKind.REGISTRY_VALUES, {"Paths": ("HKCU:\\Software\\Absent",)})

    result = run_system_option(option, RunMode.REAL, env)

    assert result.outcome is Outcome.SKIPPED
    assert result.missing == 1
    assert describe(result, "id") == "1 target tidak ditemukan"


def test_registry_permission_error_is_not_reported_as_missing(env: Environment) -> None:
    key = "HKCU:\\Software\\Test\\RunMRU"
    env.system.registry_errors[key] = PermissionError("Access is denied")
    option = make_option(OperationKind.REGISTRY_VALUES, {"Paths": (key,)})

    result = run_system_option(option, RunMode.REAL, env)

    assert result.outcome is Outcome.FAILED
    assert result.missing == 0
    assert "Access is denied" in result.errors[0]


def test_registry_partial_delete_failure_is_failed(env: Environment) -> None:
    key = "HKCU:\\Software\\Test\\RunMRU"
    env.system.registry[key] = ("a", "b")
    env.system.registry_delete_errors[(key, "b")] = PermissionError("denied")
    option = make_option(OperationKind.REGISTRY_VALUES, {"Paths": (key,)})

    result = run_system_option(option, RunMode.REAL, env)

    assert result.outcome is Outcome.FAILED
    assert result.items == 1
    assert result.failed == 1


def test_scheduled_task_missing_is_reported_as_failed(env: Environment) -> None:
    option = make_option(
        OperationKind.SCHEDULED_TASK,
        {"TaskPath": ("\\Microsoft\\Windows\\DiskCleanup\\",)},
    )

    result = run_system_option(option, RunMode.REAL, env)

    assert result.outcome is Outcome.FAILED
    assert result.message_key == "msg_task_failed_fmt"
    assert "exit code 1" in result.errors[0]


def test_scheduled_task_start(env: Environment) -> None:
    full = "\\Microsoft\\Windows\\DiskCleanup\\SilentCleanup"
    env.system.tasks.add(full)
    option = make_option(
        OperationKind.SCHEDULED_TASK,
        {"TaskPath": ("\\Microsoft\\Windows\\DiskCleanup\\",)},
    )

    result = run_system_option(option, RunMode.REAL, env)

    assert result.outcome is Outcome.OK
    assert env.system.started_tasks == [full]


def test_scheduled_task_start_error_is_failed(env: Environment) -> None:
    full = "\\Microsoft\\Windows\\DiskCleanup\\SilentCleanup"
    env.system.tasks.add(full)
    env.system.task_start_error = RuntimeError("denied")
    option = make_option(
        OperationKind.SCHEDULED_TASK,
        {"TaskPath": ("\\Microsoft\\Windows\\DiskCleanup\\",)},
    )

    result = run_system_option(option, RunMode.REAL, env)

    assert result.outcome is Outcome.FAILED
    assert result.message_key == "msg_task_failed_fmt"
    assert result.message_args == (full, "denied")


def test_event_logs_clear_all(env: Environment) -> None:
    option = make_option(OperationKind.EVENT_LOGS, {"Logs": ("Application", "System")})

    result = run_system_option(option, RunMode.REAL, env)

    assert result.outcome is Outcome.OK
    assert result.items == 2
    assert env.system.cleared_logs == ["Application", "System"]
    assert result.message_args == ("2", "0")


def test_event_logs_partial_failure_is_failed(env: Environment) -> None:
    option = make_option(OperationKind.EVENT_LOGS, {"Logs": ("Application", "System")})
    env.system.event_log_errors["System"] = PermissionError("denied")

    result = run_system_option(option, RunMode.REAL, env)

    assert result.outcome is Outcome.FAILED
    assert result.items == 1
    assert result.failed == 1
    assert result.message_key == "msg_eventlog_done_fmt"


def test_event_logs_all_failed_uses_none_message(env: Environment) -> None:
    option = make_option(OperationKind.EVENT_LOGS, {"Logs": ("Application",)})
    env.system.event_log_errors["Application"] = PermissionError("denied")

    result = run_system_option(option, RunMode.REAL, env)

    assert result.outcome is Outcome.FAILED
    assert result.message_key == "msg_eventlog_none"


def test_cleanmgr_dry_run_does_not_execute(env: Environment) -> None:
    result = run_system_option(make_option(OperationKind.CLEANMGR), RunMode.DRY, env)

    assert result.outcome is Outcome.DRY
    assert env.system.commands == []


def test_cleanmgr_nonzero_exit_is_failed(env: Environment) -> None:
    env.system.command_codes[("cleanmgr.exe", ("/verylowdisk",))] = 12
    result = run_system_option(make_option(OperationKind.CLEANMGR), RunMode.REAL, env)

    assert result.outcome is Outcome.FAILED
    assert result.message_args == ("12",)


def test_trim_without_eligible_processes_is_skipped(env: Environment) -> None:
    result = run_system_option(make_option(OperationKind.TRIM_WORKING_SET), RunMode.DRY, env)

    assert result.outcome is Outcome.SKIPPED
    assert result.message_key == "msg_no_process_100"


def test_trim_asks_the_api_for_the_100_mb_threshold(env: Environment) -> None:
    """Regression: the fake used to ignore ``min_bytes`` entirely."""
    env.system.processes = (ProcessInfo(1, "a.exe"),)
    run_system_option(make_option(OperationKind.TRIM_WORKING_SET), RunMode.DRY, env)

    assert env.system.process_reads == [100 * 1024 * 1024]


def test_registry_real_delete_removes_values_from_the_fake_state(
    env: Environment,
) -> None:
    """Regression: the fake recorded deletes without mutating its registry."""
    key = "HKCU:\\Software\\Test\\RunMRU"
    env.system.registry[key] = ("a", "b")
    option = make_option(OperationKind.REGISTRY_VALUES, {"Paths": (key,)})

    run_system_option(option, RunMode.REAL, env)

    assert env.system.registry[key] == ()


def test_trim_dry_run_counts_processes_without_trimming(env: Environment) -> None:
    env.system.processes = (ProcessInfo(1, "a.exe"), ProcessInfo(2, "b.exe"))
    result = run_system_option(make_option(OperationKind.TRIM_WORKING_SET), RunMode.DRY, env)

    assert result.outcome is Outcome.DRY
    assert result.message_args == ("2",)
    assert env.system.trimmed == []


def test_trim_reports_partial_failures_as_failed(env: Environment) -> None:
    env.system.processes = (ProcessInfo(1, "a.exe"), ProcessInfo(2, "b.exe"))
    env.system.trim_failures.add(2)
    result = run_system_option(make_option(OperationKind.TRIM_WORKING_SET), RunMode.REAL, env)

    assert result.outcome is Outcome.FAILED
    assert result.items == 1
    assert result.failed == 1
    assert "b.exe" in result.errors[0]
    assert result.message_args == ("1", "1")


def test_trim_all_failures_is_failed(env: Environment) -> None:
    env.system.processes = (ProcessInfo(1, "a.exe"),)
    env.system.trim_errors[1] = OSError("denied")
    result = run_system_option(make_option(OperationKind.TRIM_WORKING_SET), RunMode.REAL, env)

    assert result.outcome is Outcome.FAILED
    assert result.message_key == "msg_no_process_trimmed"


def test_dns_and_clipboard_dry_run_do_not_call_apis(env: Environment) -> None:
    dns = run_system_option(make_option(OperationKind.DNS_CACHE), RunMode.DRY, env)
    clipboard = run_system_option(make_option(OperationKind.CLIPBOARD), RunMode.DRY, env)

    assert dns.outcome is Outcome.DRY and clipboard.outcome is Outcome.DRY
    assert env.system.dns_calls == 0
    assert env.system.clipboard_calls == 0


def test_dns_and_clipboard_real_calls(env: Environment) -> None:
    dns = run_system_option(make_option(OperationKind.DNS_CACHE), RunMode.REAL, env)
    clipboard = run_system_option(make_option(OperationKind.CLIPBOARD), RunMode.REAL, env)

    assert dns.outcome is Outcome.OK
    assert clipboard.outcome is Outcome.OK
    assert env.system.dns_calls == 1
    assert env.system.clipboard_calls == 1


def test_dns_error_is_failed(env: Environment) -> None:
    env.system.dns_error = OSError("resolver failed")
    result = run_system_option(make_option(OperationKind.DNS_CACHE), RunMode.REAL, env)

    assert result.outcome is Outcome.FAILED
    assert "resolver failed" in result.errors[0]


def test_explorer_cache_dry_run_measures_without_deleting(
    tmp_path: Path, env: Environment
) -> None:
    first = tmp_path / "thumbcache_1.db"
    second = tmp_path / "thumbcache_2.db"
    first.write_bytes(b"a" * 10)
    second.write_bytes(b"b" * 20)
    option = make_option(
        OperationKind.EXPLORER_CACHE, {"Patterns": (str(tmp_path / "thumbcache_*.db"),)}
    )

    result = run_system_option(option, RunMode.DRY, env)

    assert result.outcome is Outcome.DRY
    assert result.items == 2
    assert result.bytes == 30
    assert first.exists() and second.exists()
    assert env.system.explorer_calls == []


def test_explorer_cache_real_run_stops_and_restarts_shell(
    tmp_path: Path, env: Environment
) -> None:
    target = tmp_path / "iconcache_1.db"
    target.write_bytes(b"x" * 5)
    env.system.explorer = True
    option = make_option(OperationKind.EXPLORER_CACHE, {"Patterns": (str(target),)})

    result = run_system_option(option, RunMode.REAL, env)

    assert result.outcome is Outcome.OK
    assert not target.exists()
    assert env.system.explorer_calls == ["running", "stop", "start"]
    assert env.system.explorer is True


def test_explorer_cache_restart_failure_is_failed(
    tmp_path: Path, env: Environment
) -> None:
    target = tmp_path / "iconcache_1.db"
    target.write_bytes(b"x" * 5)
    env.system.explorer = True
    env.system.start_explorer_error = RuntimeError("no shell")
    option = make_option(OperationKind.EXPLORER_CACHE, {"Patterns": (str(target),)})

    result = run_system_option(option, RunMode.REAL, env)

    assert result.outcome is Outcome.FAILED
    assert "no shell" in result.errors[0]
    assert not target.exists()


def test_explorer_cache_stop_failure_aborts_deletion_and_does_not_start(
    tmp_path: Path, env: Environment
) -> None:
    target = tmp_path / "iconcache_1.db"
    target.write_bytes(b"x" * 5)
    env.system.explorer = True
    env.system.stop_explorer_error = RuntimeError("locked")
    option = make_option(OperationKind.EXPLORER_CACHE, {"Patterns": (str(target),)})

    result = run_system_option(option, RunMode.REAL, env)

    assert result.outcome is Outcome.FAILED
    assert "locked" in result.errors[0]
    assert result.message_key == "msg_explorer_close_fmt"
    assert result.message_args == ("locked",)
    assert env.system.explorer_calls == ["running"]
    assert target.exists()


def _make_junction(link: Path, target: Path) -> None:
    result = subprocess.run(
        ["cmd", "/c", "mklink", "/J", str(link), str(target)],
        capture_output=True,
        text=True,
    )
    if result.returncode != 0:
        pytest.skip(
            f"cannot create junction: {result.stderr.strip() or result.stdout.strip()}"
        )


def test_explorer_cache_refuses_paths_behind_junction(
    tmp_path: Path, env: Environment
) -> None:
    outside = tmp_path / "outside"
    outside.mkdir()
    target = outside / "iconcache_1.db"
    target.write_bytes(b"x" * 5)
    _make_junction(tmp_path / "link", outside)
    env.system.explorer = True
    option = make_option(
        OperationKind.EXPLORER_CACHE,
        {"Patterns": (str(tmp_path / "link" / "iconcache_*.db"),)},
    )

    result = run_system_option(option, RunMode.REAL, env)

    assert result.outcome is Outcome.FAILED
    assert target.exists()
    assert any("err_path_reparse" in error for error in result.errors)
    assert env.system.explorer is True
    assert env.system.explorer_calls == ["running", "stop", "start"]


def test_explorer_cache_dry_run_refuses_paths_behind_junction(
    tmp_path: Path, env: Environment
) -> None:
    outside = tmp_path / "outside"
    outside.mkdir()
    target = outside / "iconcache_1.db"
    target.write_bytes(b"x" * 5)
    _make_junction(tmp_path / "link", outside)
    option = make_option(
        OperationKind.EXPLORER_CACHE,
        {"Patterns": (str(tmp_path / "link" / "iconcache_*.db"),)},
    )

    result = run_system_option(option, RunMode.DRY, env)

    assert result.outcome is Outcome.FAILED
    assert any("err_path_reparse" in error for error in result.errors)
    assert target.exists()
    assert env.system.explorer_calls == []


def test_explorer_cache_missing_is_skipped(tmp_path: Path, env: Environment) -> None:
    option = make_option(
        OperationKind.EXPLORER_CACHE, {"Patterns": (str(tmp_path / "absent_*.db"),)}
    )

    result = run_system_option(option, RunMode.REAL, env)

    assert result.outcome is Outcome.SKIPPED
    assert result.message_key == "msg_explorer_missing"


def test_recycle_bin_dry_run_does_not_touch_drives(env: Environment) -> None:
    result = run_system_option(make_option(OperationKind.RECYCLE_BIN), RunMode.DRY, env)

    assert result.outcome is Outcome.DRY
    assert result.message_key == "msg_recycle_dry"
    assert env.system.emptied_drives == []


def test_recycle_bin_reports_cleared_missing_and_failed(env: Environment) -> None:
    env.system.drives = ("C:\\", "D:\\", "E:\\")
    env.system.recycle_bins = {"C:\\", "E:\\"}
    env.system.recycle_errors["E:\\"] = OSError("locked")
    result = run_system_option(make_option(OperationKind.RECYCLE_BIN), RunMode.REAL, env)

    assert result.outcome is Outcome.FAILED
    assert result.items == 1
    assert result.failed == 1
    assert result.missing == 1
    assert result.message_args == ("1", "1", "1")
    assert env.system.emptied_drives == ["C:\\"]


def test_recycle_bin_without_bins_is_skipped(env: Environment) -> None:
    env.system.drives = ("C:\\",)
    result = run_system_option(make_option(OperationKind.RECYCLE_BIN), RunMode.REAL, env)

    assert result.outcome is Outcome.SKIPPED
    assert result.message_key == "msg_recycle_none"
    assert result.missing == 1


def test_catroot2_dry_run_does_not_rename(tmp_path: Path, env: Environment) -> None:
    folder = tmp_path / "catroot2"
    folder.mkdir()
    env.system.catroot2 = str(folder)
    option = make_option(OperationKind.CATROOT2)

    result = run_system_option(option, RunMode.DRY, env)

    assert result.outcome is Outcome.DRY
    assert folder.is_dir()
    assert env.services.calls == []


def test_catroot2_real_run_renames_and_restarts_cryptsvc(
    tmp_path: Path, env: Environment
) -> None:
    folder = tmp_path / "catroot2"
    folder.mkdir()
    (folder / "data.bin").write_bytes(b"x")
    env.system.catroot2 = str(folder)
    env.services.running.add("cryptsvc")
    option = make_option(OperationKind.CATROOT2)

    result = run_system_option(option, RunMode.REAL, env)

    assert result.outcome is Outcome.OK
    assert result.message_key == "msg_catroot2_ok_fmt"
    assert not folder.exists()
    renamed = [path for path in tmp_path.iterdir() if path.name.startswith("catroot2.old_")]
    assert len(renamed) == 1
    assert (renamed[0] / "data.bin").exists()
    assert env.services.calls == [("stop", "cryptsvc"), ("start", "cryptsvc")]


def test_catroot2_missing_is_skipped(tmp_path: Path, env: Environment) -> None:
    env.system.catroot2 = str(tmp_path / "absent")
    result = run_system_option(make_option(OperationKind.CATROOT2), RunMode.REAL, env)

    assert result.outcome is Outcome.SKIPPED
    assert result.message_key == "msg_folder_missing_fmt"


def test_catroot2_stop_failure_aborts_rename(
    tmp_path: Path, env: Environment
) -> None:
    folder = tmp_path / "catroot2"
    folder.mkdir()
    env.system.catroot2 = str(folder)
    env.services.running.add("cryptsvc")
    env.services.stop_errors["cryptsvc"] = "Access denied"

    result = run_system_option(make_option(OperationKind.CATROOT2), RunMode.REAL, env)

    assert result.outcome is Outcome.FAILED
    assert result.message_key == "msg_catroot2_stop_failed_fmt"
    assert result.message_args == ("Access denied",)
    assert any("Access denied" in error for error in result.errors)
    assert folder.is_dir()
    assert not [
        path for path in tmp_path.iterdir() if path.name.startswith("catroot2.old_")
    ]
    assert env.services.calls == [("stop", "cryptsvc")]


def test_catroot2_rename_failure_is_reported_and_service_resumed(
    tmp_path: Path, env: Environment
) -> None:
    folder = tmp_path / "catroot2"
    folder.mkdir()
    env.system.catroot2 = str(folder)
    env.services.running.add("cryptsvc")
    env.system.rename_error = PermissionError(13, "Access is denied", str(folder))

    result = run_system_option(make_option(OperationKind.CATROOT2), RunMode.REAL, env)

    assert result.outcome is Outcome.FAILED
    assert result.message_key == "msg_catroot2_failed_fmt"
    assert "Access is denied" in result.errors[0]
    assert env.services.calls == [("stop", "cryptsvc"), ("start", "cryptsvc")]


def test_all_system_kinds_have_a_dry_run_handler(
    tmp_path: Path, env: Environment
) -> None:
    cache = tmp_path / "thumbcache_1.db"
    cache.write_bytes(b"x")
    catroot = tmp_path / "catroot2"
    catroot.mkdir()
    env.system.registry["HKCU:\\Software\\Test"] = ("a",)
    env.system.tasks.add("\\Microsoft\\Windows\\DiskCleanup\\SilentCleanup")
    env.system.processes = (ProcessInfo(1, "a.exe"),)
    env.system.catroot2 = str(catroot)

    cases = (
        (OperationKind.DISM, {"Arguments": ("/online", "/Cleanup-Image")}),
        (
            OperationKind.EXTERNAL_SEQUENCE,
            {"Commands": ({"File": "arp.exe", "Args": ("-d", "*")},)},
        ),
        (OperationKind.DNS_CACHE, {}),
        (OperationKind.CLIPBOARD, {}),
        (OperationKind.REGISTRY_VALUES, {"Paths": ("HKCU:\\Software\\Test",)}),
        (OperationKind.SCHEDULED_TASK, {"TaskPath": ("\\Microsoft\\Windows\\DiskCleanup\\",)}),
        (OperationKind.EVENT_LOGS, {"Logs": ("Application",)}),
        (OperationKind.CLEANMGR, {}),
        (OperationKind.TRIM_WORKING_SET, {}),
        (OperationKind.EXPLORER_CACHE, {"Patterns": (str(cache),)}),
        (OperationKind.RECYCLE_BIN, {}),
        (OperationKind.CATROOT2, {}),
    )

    for kind, params in cases:
        result = run_system_option(make_option(kind, params), RunMode.DRY, env)
        assert result.message_key != "msg_not_implemented_fmt", kind
        assert result.outcome is Outcome.DRY, kind
