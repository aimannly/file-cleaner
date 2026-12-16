from __future__ import annotations

import os
from pathlib import Path

import pytest

from filecleaner.orphans import (
    check_service_name,
    check_task_name,
    delete_orphans,
    program_path,
    scan_orphans,
    task_commands,
)
from filecleaner.system import ServiceEntry, ServiceScan, TaskEntry, TaskScan
from tests.support import FakeSystem

SERVICES = r"HKLM:\SYSTEM\CurrentControlSet\Services"
TASK_NS = "http://schemas.microsoft.com/windows/2004/02/mit/task"


def _service(
    name: str,
    image: str,
    *,
    service_type: int = 0x10,
    dll: str = "",
    display: str = "",
) -> ServiceEntry:
    parameters = {"ServiceDll": dll} if dll else {}
    return ServiceEntry(
        name=name,
        key=f"{SERVICES}\\{name}",
        values={
            "Type": service_type,
            "ImagePath": image,
            "DisplayName": display or name,
        },
        parameters=parameters,
    )


def _task_xml(command: str) -> str:
    return (
        f'<Task xmlns="{TASK_NS}"><Actions><Exec>'
        f"<Command>{command}</Command>"
        "</Exec></Actions></Task>"
    )


def _fake(
    services: tuple[ServiceEntry, ...] = (),
    tasks: tuple[TaskEntry, ...] = (),
) -> FakeSystem:
    fake = FakeSystem()
    fake.service_scan = ServiceScan(services)
    fake.task_scan = TaskScan(tasks)
    fake.elevated = True
    return fake


# -- parsing ----------------------------------------------------------------


def test_program_path_accepts_quoted_and_unquoted_commands() -> None:
    assert program_path(r'"C:\Program Files\App\svc.exe" -k') == (
        r"C:\Program Files\App\svc.exe"
    )
    assert program_path(r"C:\Program Files\App\svc.exe -service") == (
        r"C:\Program Files\App\svc.exe"
    )


def test_program_path_expands_systemroot_and_rejects_unknown_vars() -> None:
    windows = os.environ.get("SystemRoot", r"C:\Windows")

    assert program_path(r"\SystemRoot\System32\svchost.exe -k netsvcs") == (
        windows + r"\System32\svchost.exe"
    )
    assert program_path("%MISSING_VAR_FC%\\tool.exe") == ""


def test_program_path_only_expands_machine_wide_variables(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    monkeypatch.setenv("USERPROFILE", r"C:\Users\Other")
    assert program_path(r"%USERPROFILE%\App\svc.exe") == ""

    monkeypatch.setenv("ProgramData", r"C:\ProgramData")
    assert program_path(r"%ProgramData%\Vendor\svc.exe") == os.path.normpath(
        r"C:\ProgramData\Vendor\svc.exe"
    )


def test_task_commands_reads_exec_nodes() -> None:
    xml = (
        f'<Task xmlns="{TASK_NS}"><Actions>'
        "<Exec><Command>C:\\App\\one.exe</Command></Exec>"
        "<Exec><Command>C:\\App\\two.exe</Command></Exec>"
        "</Actions></Task>"
    )

    assert task_commands(xml) == (
        "C:\\App\\one.exe",
        "C:\\App\\two.exe",
    )


def test_name_checks_reject_nested_or_relative_values() -> None:
    assert check_service_name("VendorSvc")[0] is True
    assert check_service_name("Vendor\\Svc")[0] is False
    assert check_task_name(r"\Vendor\Task")[0] is True
    assert check_task_name(r"\Vendor\..\Task")[0] is False
    assert check_task_name("Vendor\\Task")[0] is False


# -- scanning ---------------------------------------------------------------


def test_scan_finds_missing_service_image_and_ignores_drivers() -> None:
    fake = _fake(
        services=(
            _service("GoneSvc", r"C:\Program Files\Gone\svc.exe"),
            _service("LiveSvc", r"C:\Windows\System32\svchost.exe"),
            _service("Driver", r"C:\Windows\System32\drivers\gone.sys", service_type=1),
            ServiceEntry("Perf", rf"{SERVICES}\Perf", {}, {}),
        )
    )

    scan = scan_orphans(fake)

    assert [candidate.name for candidate in scan.candidates] == ["GoneSvc"]
    assert scan.hidden_drivers == 1
    assert scan.elevated is True


def test_scan_finds_missing_service_dll_for_shared_service() -> None:
    fake = _fake(
        services=(
            _service(
                "SharedSvc",
                r"C:\Windows\System32\svchost.exe -k netsvcs",
                service_type=0x20,
                dll=r"C:\Program Files\Gone\shared.dll",
            ),
        )
    )

    scan = scan_orphans(fake)

    assert len(scan.candidates) == 1
    assert scan.candidates[0].reason == "missing_service_dll"
    assert scan.candidates[0].target.endswith("shared.dll")


def test_scan_finds_missing_task_command_and_hides_microsoft_tasks() -> None:
    missing = r"\Vendor\Gone"
    existing = r"\Vendor\Live"
    fake = _fake(
        tasks=(
            TaskEntry(missing, _task_xml(r"C:\Program Files\Gone\app.exe")),
            TaskEntry(existing, _task_xml(r"C:\Windows\System32\cmd.exe")),
            TaskEntry(
                r"\Microsoft\Windows\Gone",
                _task_xml(r"C:\Missing\system.exe"),
            ),
        )
    )

    scan = scan_orphans(fake)

    assert [candidate.name for candidate in scan.candidates] == [missing]
    assert scan.hidden_system_tasks == 1


def test_scan_uses_real_target_state_for_present_and_missing(
    tmp_path: Path,
) -> None:
    present = tmp_path / "present.exe"
    present.write_bytes(b"x")
    missing = tmp_path / "gone" / "svc.exe"
    fake = _fake(
        services=(
            _service("PresentSvc", str(present)),
            _service("MissingSvc", str(missing)),
        )
    )

    scan = scan_orphans(fake)

    assert [candidate.name for candidate in scan.candidates] == ["MissingSvc"]


def test_scan_skips_unreadable_service_target_as_unknown(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    denied = tmp_path / "denied" / "svc.exe"
    denied.parent.mkdir()
    real_stat = os.stat

    def guarded_stat(path, *args, **kwargs):
        if os.path.normcase(str(path)) == os.path.normcase(str(denied)):
            raise PermissionError(13, "Access is denied", str(path))
        return real_stat(path, *args, **kwargs)

    monkeypatch.setattr("filecleaner.orphans.os.stat", guarded_stat)
    fake = _fake(services=(_service("DeniedSvc", str(denied)),))

    scan = scan_orphans(fake)

    assert scan.candidates == ()
    assert [(skip.name, skip.reason_key) for skip in scan.skipped] == [
        ("DeniedSvc", "orphans_skip_target")
    ]


def test_scan_skips_target_on_unavailable_drive(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    missing = tmp_path / "gone" / "svc.exe"
    drive, _tail = os.path.splitdrive(str(missing))
    if not drive:
        pytest.skip("drive roots are only meaningful on Windows")
    root = drive + os.sep
    real_exists = os.path.exists

    def guarded_exists(path) -> bool:
        if os.path.normcase(str(path)) == os.path.normcase(root):
            return False
        return real_exists(path)

    monkeypatch.setattr("filecleaner.orphans.os.path.exists", guarded_exists)
    fake = _fake(services=(_service("OfflineSvc", str(missing)),))

    scan = scan_orphans(fake)

    assert scan.candidates == ()
    assert [(skip.name, skip.reason_key) for skip in scan.skipped] == [
        ("OfflineSvc", "orphans_skip_target")
    ]


def test_scan_skips_task_when_any_command_is_unreadable(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    missing = tmp_path / "gone" / "one.exe"
    denied = tmp_path / "denied" / "two.exe"
    denied.parent.mkdir()
    real_stat = os.stat

    def guarded_stat(path, *args, **kwargs):
        if os.path.normcase(str(path)) == os.path.normcase(str(denied)):
            raise PermissionError(13, "Access is denied", str(path))
        return real_stat(path, *args, **kwargs)

    monkeypatch.setattr("filecleaner.orphans.os.stat", guarded_stat)
    name = r"\Vendor\Mixed"
    xml = (
        f'<Task xmlns="{TASK_NS}"><Actions>'
        f"<Exec><Command>{missing}</Command></Exec>"
        f"<Exec><Command>{denied}</Command></Exec>"
        "</Actions></Task>"
    )
    fake = _fake(tasks=(TaskEntry(name, xml),))

    scan = scan_orphans(fake)

    assert scan.candidates == ()
    assert [(skip.name, skip.reason_key) for skip in scan.skipped] == [
        (name, "orphans_skip_target")
    ]


def test_scan_skips_unreadable_and_unparseable_entries() -> None:
    fake = _fake(
        services=(_service("BadSvc", "%UNKNOWN_FC%\\svc.exe"),),
        tasks=(
            TaskEntry(r"\Vendor\Broken", "<Task>"),
            TaskEntry(r"\Vendor\NoCommand", f'<Task xmlns="{TASK_NS}"/>'),
        ),
    )

    scan = scan_orphans(fake)

    assert scan.candidates == ()
    assert {skip.reason_key for skip in scan.skipped} == {
        "orphans_skip_image",
        "orphans_skip_task_xml",
        "orphans_skip_no_command",
    }


# -- deletion ---------------------------------------------------------------


def test_delete_service_backs_up_then_removes_and_verifies(tmp_path: Path) -> None:
    fake = _fake(services=(_service("GoneSvc", r"C:\Program Files\Gone\svc.exe"),))
    scan = scan_orphans(fake)
    key = scan.candidates[0].key
    fake.registry[key] = ("DisplayName",)

    outcome = delete_orphans(
        scan, {scan.candidates[0].id}, fake, backup_dir=tmp_path / "backups"
    )

    assert outcome.aborted == ""
    assert [result.outcome for result in outcome.results] == ["ok"]
    assert fake.service_deletes == ["GoneSvc"]
    assert fake.registry_key_deletes == []
    assert len(outcome.backups) == 1
    assert outcome.backups[0].path.is_file()
    assert fake.registry_exports == [(key, str(outcome.backups[0].path))]


def test_delete_service_scan_failure_is_not_retried(tmp_path: Path) -> None:
    fake = _fake(
        services=(
            _service("GoneA", r"C:\Program Files\GoneA\svc.exe"),
            _service("GoneB", r"C:\Program Files\GoneB\svc.exe"),
        )
    )
    scan = scan_orphans(fake)
    ids = {candidate.id for candidate in scan.candidates}
    assert len(ids) == 2

    fake.service_reads = 0
    fake.service_error = RuntimeError("access denied")

    outcome = delete_orphans(scan, ids, fake, backup_dir=tmp_path / "backups")

    assert fake.service_reads == 1
    assert [result.outcome for result in outcome.results] == ["failed", "failed"]
    assert all("access denied" in result.errors[0] for result in outcome.results)


def test_delete_task_backs_up_xml_then_removes_and_verifies(
    tmp_path: Path,
) -> None:
    name = r"\Vendor\Gone"
    xml = _task_xml(r"C:\Program Files\Gone\app.exe")
    fake = _fake(tasks=(TaskEntry(name, xml),))
    fake.task_xml_values[name] = xml
    fake.existing_tasks.add(name)
    scan = scan_orphans(fake)

    outcome = delete_orphans(
        scan, {scan.candidates[0].id}, fake, backup_dir=tmp_path / "backups"
    )

    assert [result.outcome for result in outcome.results] == ["ok"]
    assert fake.task_deletes == [name]
    assert outcome.backups[0].path.suffix == ".xml"
    assert outcome.backups[0].path.read_bytes().startswith(b"\xff\xfe")
    assert outcome.backups[0].path.read_text(encoding="utf-16") == xml


def test_delete_aborts_before_any_deletion_when_backup_fails(
    tmp_path: Path,
) -> None:
    fake = _fake(
        services=(
            _service("GoneA", r"C:\Program Files\GoneA\svc.exe"),
            _service("GoneB", r"C:\Program Files\GoneB\svc.exe"),
        )
    )
    scan = scan_orphans(fake)
    for candidate in scan.candidates:
        fake.registry[candidate.key] = ("DisplayName",)
    fake.registry_export_errors[scan.candidates[0].key] = RuntimeError("disk full")

    outcome = delete_orphans(
        scan,
        {candidate.id for candidate in scan.candidates},
        fake,
        backup_dir=tmp_path / "backups",
    )

    assert "disk full" in outcome.aborted
    assert fake.service_deletes == []


def test_delete_aborts_before_any_deletion_when_backup_file_is_empty(
    tmp_path: Path,
) -> None:
    fake = _fake(services=(_service("GoneSvc", r"C:\Program Files\Gone\svc.exe"),))
    scan = scan_orphans(fake)
    fake.registry[scan.candidates[0].key] = ("DisplayName",)

    def write_empty(key: str, destination: str) -> None:
        Path(destination).write_bytes(b"")

    fake.registry_export = write_empty  # type: ignore[method-assign]

    outcome = delete_orphans(
        scan, {scan.candidates[0].id}, fake, backup_dir=tmp_path / "backups"
    )

    assert "backup file is missing or empty" in outcome.aborted
    assert fake.service_deletes == []


def test_delete_skips_targets_that_changed_since_the_scan(
    tmp_path: Path,
) -> None:
    fake = _fake(services=(_service("GoneSvc", r"C:\Program Files\Gone\svc.exe"),))
    scan = scan_orphans(fake)
    fake.service_scan = ServiceScan(
        (_service("GoneSvc", r"C:\Windows\System32\svchost.exe"),)
    )

    outcome = delete_orphans(
        scan, {scan.candidates[0].id}, fake, backup_dir=tmp_path / "backups"
    )

    assert [result.outcome for result in outcome.results] == ["skipped"]
    assert fake.service_deletes == []
    assert fake.registry_exports == []


def test_delete_skips_when_target_cannot_be_verified(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    target = tmp_path / "gone" / "svc.exe"
    fake = _fake(services=(_service("GoneSvc", str(target)),))
    scan = scan_orphans(fake)
    assert len(scan.candidates) == 1

    real_stat = os.stat

    def guarded_stat(path, *args, **kwargs):
        if os.path.normcase(str(path)) == os.path.normcase(str(target)):
            raise PermissionError(13, "Access is denied", str(path))
        return real_stat(path, *args, **kwargs)

    monkeypatch.setattr("filecleaner.orphans.os.stat", guarded_stat)
    outcome = delete_orphans(
        scan, {scan.candidates[0].id}, fake, backup_dir=tmp_path / "backups"
    )

    assert [result.outcome for result in outcome.results] == ["skipped"]
    assert outcome.backups == ()
    assert fake.service_deletes == []
    assert fake.registry_exports == []


def test_delete_reports_service_that_survives_verification(
    tmp_path: Path,
) -> None:
    fake = _fake(services=(_service("GoneSvc", r"C:\Program Files\Gone\svc.exe"),))
    scan = scan_orphans(fake)
    key = scan.candidates[0].key
    fake.registry[key] = ("DisplayName",)

    def keep_key(name: str) -> None:
        fake.service_deletes.append(name)

    fake.delete_service = keep_key  # type: ignore[method-assign]

    outcome = delete_orphans(
        scan, {scan.candidates[0].id}, fake, backup_dir=tmp_path / "backups"
    )

    assert [result.outcome for result in outcome.results] == ["failed"]
    assert outcome.results[0].message_key == "orphans_service_survived"
