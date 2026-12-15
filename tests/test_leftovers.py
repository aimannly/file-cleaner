from __future__ import annotations

import contextlib
import os
import sys
from pathlib import Path

import pytest

from filecleaner import safety
from filecleaner.leftovers import (
    LeftoverCandidate,
    LeftoverScan,
    _regular_files,
    check_uninstall_key,
    delete_leftovers,
    scan_leftovers,
    schedule_leftovers,
)
from filecleaner.uninstall import UninstallPlan
from tests.support import FakeSystem

HKLM = r"HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall"
WOW = r"HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall"
HKCU = r"HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall"


def _plan(**overrides: str) -> UninstallPlan:
    values = {
        "program_id": "test-app",
        "name": "Test App",
        "file": "C:\\Temp\\TestApp\\uninstall.exe",
        "install_location": "C:\\Temp\\TestApp",
    }
    values.update(overrides)
    return UninstallPlan(**values)


# -- registry key validation ------------------------------------------------


@pytest.mark.parametrize("root", (HKLM, WOW, HKCU))
def test_uninstall_key_accepts_direct_child(root: str) -> None:
    key = root + r"\TestApp_is1"

    check = check_uninstall_key(key)

    assert check.ok
    assert check.path == key


def test_uninstall_key_accepts_mixed_case_child() -> None:
    check = check_uninstall_key(HKLM + r"\testAPP_is1")

    assert check.ok


@pytest.mark.parametrize("root", (HKLM, WOW, HKCU))
def test_uninstall_key_rejects_the_root_itself(root: str) -> None:
    assert check_uninstall_key(root).error_key == "err_registry_root"
    assert check_uninstall_key(root + "\\").error_key == "err_registry_root"


def test_uninstall_key_rejects_nested_child() -> None:
    check = check_uninstall_key(HKLM + r"\TestApp_is1\Sub")

    assert check.error_key == "err_registry_nested"


def test_uninstall_key_rejects_outside_root() -> None:
    assert (
        check_uninstall_key(r"HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run")
        .error_key
        == "err_registry_outside"
    )
    assert (
        check_uninstall_key(r"HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft")
        .error_key
        == "err_registry_outside"
    )


def test_uninstall_key_rejects_empty_and_control_characters() -> None:
    assert check_uninstall_key("").error_key == "err_registry_invalid"
    assert (
        check_uninstall_key(HKLM + "\\bad\x00key").error_key
        == "err_registry_invalid"
    )


# -- leftover path validation ----------------------------------------------


def test_leftover_path_accepts_plain_install_folder(tmp_path: Path) -> None:
    target = tmp_path / "Vendor" / "App"
    target.mkdir(parents=True)

    check = safety.check_leftover_path(str(target))

    assert check.ok
    assert check.path == os.path.normpath(str(target))


def test_leftover_path_accepts_program_files_subfolder() -> None:
    root = os.environ.get("ProgramFiles")
    if not root:
        pytest.skip("ProgramFiles is not defined")

    check = safety.check_leftover_path(os.path.join(root, "Vendor", "App"))

    assert check.ok, check.error_key


def test_leftover_path_rejects_program_files_root() -> None:
    root = os.environ.get("ProgramFiles")
    if not root:
        pytest.skip("ProgramFiles is not defined")

    assert safety.check_leftover_path(root).error_key == "err_system_path_fmt"


def test_leftover_path_rejects_windows_subfolder() -> None:
    windows = os.environ.get("SystemRoot")
    if not windows:
        pytest.skip("SystemRoot is not defined")

    check = safety.check_leftover_path(os.path.join(windows, "System32"))

    assert check.error_key == "err_leftover_windows_fmt"


def test_leftover_path_rejects_sensitive_profile_folder(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    home = tmp_path / "Users" / "tester"
    (home / "Documents" / "Taxes").mkdir(parents=True)
    monkeypatch.setenv("USERPROFILE", str(home))

    check = safety.check_leftover_path(str(home / "Documents" / "Taxes"))

    assert check.error_key == "err_leftover_profile_fmt"


def test_leftover_path_rejects_temp_root_but_allows_its_subfolder(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    temp = tmp_path / "TempRoot"
    subfolder = temp / "AppInstaller"
    subfolder.mkdir(parents=True)
    monkeypatch.setenv("TEMP", str(temp))
    monkeypatch.setenv("TMP", str(temp))

    assert safety.check_leftover_path(str(temp)).error_key == "err_leftover_temp_fmt"
    assert safety.check_leftover_path(str(subfolder)).ok


def test_leftover_path_rejects_shared_program_files_tree() -> None:
    root = os.environ.get("ProgramFiles")
    if not root:
        pytest.skip("ProgramFiles is not defined")

    check = safety.check_leftover_path(
        os.path.join(root, "Common Files", "Vendor", "Shared")
    )

    assert check.error_key == "err_leftover_shared_fmt"


def test_leftover_path_rejects_package_cache(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    programdata = os.environ.get("ProgramData")
    if programdata:
        check = safety.check_leftover_path(
            os.path.join(programdata, "Package Cache", "{GUID}")
        )
        assert check.error_key == "err_leftover_shared_fmt"

    home = tmp_path / "home"
    monkeypatch.setenv("USERPROFILE", str(home))
    check = safety.check_leftover_path(
        str(home / "AppData" / "Local" / "Package Cache" / "{GUID}")
    )
    assert check.error_key == "err_leftover_shared_fmt"


def test_leftover_path_rejects_other_users_profile(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    home = tmp_path / "Users" / "tester"
    home.mkdir(parents=True)
    other = tmp_path / "Users" / "someone-else" / "App"
    other.mkdir(parents=True)
    monkeypatch.setenv("USERPROFILE", str(home))

    assert (
        safety.check_leftover_path(str(other)).error_key
        == "err_leftover_other_profile_fmt"
    )
    assert safety.check_leftover_path(
        str(home / "AppData" / "Local" / "Vendor")
    ).ok


def test_leftover_path_rejects_own_executable_folder(
    monkeypatch: pytest.MonkeyPatch, tmp_path: Path
) -> None:
    app = tmp_path / "Vendor" / "App"
    app.mkdir(parents=True)
    executable = app / "FileCleaner.exe"
    executable.write_bytes(b"x")
    monkeypatch.setattr(safety.sys, "executable", str(executable))

    check = safety.check_leftover_path(str(app))

    assert check.error_key == "err_leftover_own_app"


def test_leftover_path_rejects_the_running_executable_folder() -> None:
    import sys

    check = safety.check_leftover_path(str(Path(sys.executable).parent))

    assert not check.ok


def test_leftover_path_rejects_drive_root_and_unc() -> None:
    assert safety.check_leftover_path("C:\\").error_key == "err_root_drive"
    assert safety.check_leftover_path(r"\\server\share").error_key == "err_path_unc"


# -- read-only scan ---------------------------------------------------------


def test_scan_finds_install_folder_and_registry_key(tmp_path: Path) -> None:
    install = tmp_path / "Vendor" / "App"
    install.mkdir(parents=True)
    (install / "app.exe").write_bytes(b"x" * 32)
    key = HKLM + r"\TestApp_is1"
    api = FakeSystem()
    api.registry[key] = ("DisplayName",)

    scan = scan_leftovers(
        _plan(install_location=str(install), registry_key=key), api
    )

    kinds = {candidate.kind for candidate in scan.candidates}
    assert kinds == {"path", "registry"}
    path = next(c for c in scan.candidates if c.kind == "path")
    assert path.target == os.path.normpath(str(install))
    assert path.items >= 2
    assert path.bytes == 32
    registry = next(c for c in scan.candidates if c.kind == "registry")
    assert registry.target == key
    assert api.registry_exports == []
    assert api.registry_key_deletes == []


def test_scan_merges_nested_paths_into_parent(tmp_path: Path) -> None:
    install = tmp_path / "Vendor" / "App"
    install.mkdir(parents=True)
    exe = install / "uninstall.exe"
    exe.write_bytes(b"x")
    api = FakeSystem()

    scan = scan_leftovers(
        _plan(
            file=str(exe),
            install_location=str(install),
            registry_key="",
        ),
        api,
    )

    paths = [c for c in scan.candidates if c.kind == "path"]
    assert len(paths) == 1
    assert paths[0].target == os.path.normpath(str(install))


def test_scan_skips_protected_paths(tmp_path: Path) -> None:
    api = FakeSystem()
    windows = os.environ.get("SystemRoot") or "C:\\Windows"
    install = tmp_path / "Vendor" / "App"
    install.mkdir(parents=True)

    scan = scan_leftovers(
        _plan(install_location=windows, file="", registry_key=""), api
    )

    assert scan.candidates == ()
    assert any(
        skip.reason_key in ("err_leftover_windows_fmt", "err_system_path_fmt")
        for skip in scan.skipped
    )


def test_scan_ignores_missing_folders_and_missing_keys(tmp_path: Path) -> None:
    api = FakeSystem()

    scan = scan_leftovers(
        _plan(
            install_location=str(tmp_path / "missing"),
            file="",
            registry_key=HKLM + r"\Gone_is1",
        ),
        api,
    )

    assert scan.candidates == ()
    assert scan.warnings == ()


def test_scan_reports_registry_read_errors_as_warnings() -> None:
    api = FakeSystem()
    key = HKLM + r"\Broken_is1"
    api.registry_errors[key] = RuntimeError("access denied")

    scan = scan_leftovers(
        _plan(file="", install_location="", registry_key=key), api
    )

    assert scan.candidates == ()
    assert any("access denied" in warning for warning in scan.warnings)


def test_scan_skips_registry_key_outside_uninstall_roots() -> None:
    api = FakeSystem()
    key = r"HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run"

    scan = scan_leftovers(
        _plan(file="", install_location="", registry_key=key), api
    )

    assert scan.candidates == ()
    assert scan.skipped[0].reason_key == "err_registry_outside"


# -- deletion ---------------------------------------------------------------


def _path_candidate(target: Path) -> LeftoverCandidate:
    return LeftoverCandidate(
        id=f"path:{os.path.normcase(str(target))}",
        kind="path",
        target=str(target),
        items=1,
        bytes=4,
    )


def _registry_candidate(key: str) -> LeftoverCandidate:
    return LeftoverCandidate(
        id=f"registry:{key.casefold()}",
        kind="registry",
        target=key,
        items=1,
    )


def test_delete_removes_selected_folder_only(tmp_path: Path) -> None:
    keep = tmp_path / "keep"
    keep.mkdir()
    selected = tmp_path / "selected"
    selected.mkdir()
    (selected / "file.bin").write_bytes(b"data")
    scan = LeftoverScan(
        program_name="Test App",
        candidates=(
            _path_candidate(selected),
            _path_candidate(keep),
        ),
    )
    api = FakeSystem()

    outcome = delete_leftovers(
        scan,
        {scan.candidates[0].id},
        set(),
        api,
        backup_dir=tmp_path / "backups",
    )

    assert not selected.exists()
    assert keep.exists()
    assert [result.outcome for result in outcome.results] == ["ok"]
    assert outcome.aborted == ""


def test_delete_shreds_only_opt_in_candidates(tmp_path: Path) -> None:
    shredded = tmp_path / "shredded"
    shredded.mkdir()
    (shredded / "secret.bin").write_bytes(b"secret")
    plain = tmp_path / "plain"
    plain.mkdir()
    (plain / "file.bin").write_bytes(b"data")
    scan = LeftoverScan(
        program_name="Test App",
        candidates=(_path_candidate(shredded), _path_candidate(plain)),
    )

    outcome = delete_leftovers(
        scan,
        {candidate.id for candidate in scan.candidates},
        {scan.candidates[0].id},
        FakeSystem(),
        backup_dir=tmp_path / "backups",
        passes=1,
    )

    assert not shredded.exists()
    assert not plain.exists()
    by_id = {result.candidate_id: result for result in outcome.results}
    assert by_id[scan.candidates[0].id].shredded is True
    assert by_id[scan.candidates[1].id].shredded is False


def test_delete_backs_up_registry_before_deleting(tmp_path: Path) -> None:
    key = HKLM + r"\TestApp_is1"
    scan = LeftoverScan(
        program_name="Test App",
        candidates=(_registry_candidate(key),),
    )
    api = FakeSystem()
    api.registry[key] = ("DisplayName",)
    backup_dir = tmp_path / "backups"

    outcome = delete_leftovers(
        scan, {scan.candidates[0].id}, set(), api, backup_dir=backup_dir
    )

    assert outcome.aborted == ""
    assert api.registry_key_deletes == [key]
    assert len(api.registry_exports) == 1
    _, destination = api.registry_exports[0]
    assert Path(destination).is_file()
    assert Path(destination).parent == backup_dir
    assert outcome.backups[0].key == key
    assert [result.outcome for result in outcome.results] == ["ok"]


def test_delete_aborts_everything_when_registry_backup_fails(tmp_path: Path) -> None:
    folder = tmp_path / "leftover"
    folder.mkdir()
    (folder / "file.bin").write_bytes(b"data")
    key = HKCU + r"\TestApp_is1"
    scan = LeftoverScan(
        program_name="Test App",
        candidates=(_path_candidate(folder), _registry_candidate(key)),
    )
    api = FakeSystem()
    api.registry[key] = ("DisplayName",)
    api.registry_export_errors[key] = RuntimeError("disk full")

    outcome = delete_leftovers(
        scan,
        {candidate.id for candidate in scan.candidates},
        set(),
        api,
        backup_dir=tmp_path / "backups",
    )

    assert "disk full" in outcome.aborted
    assert outcome.results == ()
    assert folder.exists()
    assert (folder / "file.bin").exists()
    assert api.registry_key_deletes == []


def test_delete_skips_registry_key_that_is_already_gone(tmp_path: Path) -> None:
    key = HKLM + r"\Gone_is1"
    scan = LeftoverScan(
        program_name="Test App",
        candidates=(_registry_candidate(key),),
    )

    outcome = delete_leftovers(
        scan, {scan.candidates[0].id}, set(), FakeSystem(),
        backup_dir=tmp_path / "backups",
    )

    assert outcome.aborted == ""
    assert [result.outcome for result in outcome.results] == ["skipped"]


def test_delete_rejects_registry_key_outside_allowed_roots(tmp_path: Path) -> None:
    key = r"HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run"
    scan = LeftoverScan(
        program_name="Test App",
        candidates=(_registry_candidate(key),),
    )
    api = FakeSystem()

    outcome = delete_leftovers(
        scan, {scan.candidates[0].id}, set(), api,
        backup_dir=tmp_path / "backups",
    )

    assert [result.outcome for result in outcome.results] == ["failed"]
    assert outcome.results[0].message_key == "err_registry_outside"
    assert api.registry_exports == []
    assert api.registry_key_deletes == []


def test_delete_reports_registry_failure(tmp_path: Path) -> None:
    key = HKLM + r"\TestApp_is1"
    scan = LeftoverScan(
        program_name="Test App",
        candidates=(_registry_candidate(key),),
    )
    api = FakeSystem()
    api.registry[key] = ("DisplayName",)
    api.registry_key_delete_errors[key] = RuntimeError("access denied")

    outcome = delete_leftovers(
        scan, {scan.candidates[0].id}, set(), api,
        backup_dir=tmp_path / "backups",
    )

    assert [result.outcome for result in outcome.results] == ["failed"]
    assert any("access denied" in error for error in outcome.results[0].errors)


def test_delete_reports_registry_key_that_survives(tmp_path: Path) -> None:
    key = HKLM + r"\TestApp_is1"
    scan = LeftoverScan(
        program_name="Test App",
        candidates=(_registry_candidate(key),),
    )
    api = FakeSystem()
    api.registry[key] = ("DisplayName",)
    api.delete_registry_tree = lambda target: None  # type: ignore[method-assign]

    outcome = delete_leftovers(
        scan, {scan.candidates[0].id}, set(), api,
        backup_dir=tmp_path / "backups",
    )

    assert [result.outcome for result in outcome.results] == ["failed"]
    assert outcome.results[0].message_key == "err_registry_survived"


def test_delete_revalidates_paths_before_removing(tmp_path: Path) -> None:
    target = tmp_path / "folder"
    target.mkdir()
    scan = LeftoverScan(
        program_name="Test App",
        candidates=(
            LeftoverCandidate(
                id="path:forged",
                kind="path",
                target="C:\\Windows\\System32",
                items=1,
            ),
        ),
    )

    outcome = delete_leftovers(
        scan, {"path:forged"}, set(), FakeSystem(),
        backup_dir=tmp_path / "backups",
    )

    assert [result.outcome for result in outcome.results] == ["failed"]
    assert outcome.results[0].message_key == "err_leftover_windows_fmt"


def test_delete_with_no_selection_does_nothing(tmp_path: Path) -> None:
    scan = LeftoverScan(
        program_name="Test App",
        candidates=(_path_candidate(tmp_path / "folder"),),
    )

    outcome = delete_leftovers(
        scan, set(), set(), FakeSystem(), backup_dir=tmp_path / "backups"
    )

    assert outcome.results == ()
    assert outcome.backups == ()
    assert outcome.aborted == ""

# -- reboot scheduling ------------------------------------------------------


def test_schedule_reboot_queues_regular_files_only(tmp_path: Path) -> None:
    fake = FakeSystem()
    target = tmp_path / "Vendor" / "Alpha"
    (target / "cache").mkdir(parents=True)
    (target / "app.exe").write_bytes(b"x" * 8)
    (target / "cache" / "data.bin").write_bytes(b"y" * 16)
    key = HKLM + r"\{Alpha App}"
    fake.registry[key] = ("DisplayName",)
    scan = LeftoverScan(
        program_name="Alpha App",
        candidates=(
            LeftoverCandidate("path:app", "path", str(target), 3, 24),
            LeftoverCandidate("registry:key", "registry", key, 1, 0),
        ),
    )

    outcome = schedule_leftovers(
        scan,
        {"path:app", "registry:key"},
        fake,
    )

    assert fake.scheduled_deletes == [
        str(target / "app.exe"),
        str(target / "cache" / "data.bin"),
    ]
    assert [result.outcome for result in outcome.results] == [
        "scheduled",
        "unsupported",
    ]
    assert outcome.results[0].items == 2


def test_schedule_reboot_reports_failed_files(tmp_path: Path) -> None:
    fake = FakeSystem()
    target = tmp_path / "Vendor" / "Alpha"
    target.mkdir(parents=True)
    good = target / "good.bin"
    bad = target / "bad.bin"
    good.write_bytes(b"x")
    bad.write_bytes(b"y")
    fake.schedule_errors[str(bad)] = RuntimeError("access denied")
    scan = LeftoverScan(
        program_name="Alpha App",
        candidates=(LeftoverCandidate("path:app", "path", str(target), 2, 2),),
    )

    outcome = schedule_leftovers(scan, {"path:app"}, fake)

    assert fake.scheduled_deletes == [str(good)]
    result = outcome.results[0]
    assert result.outcome == "partial"
    assert result.items == 1
    assert result.failed == 1
    assert any("access denied" in error for error in result.errors)


def test_regular_files_handles_deep_tree_without_recursion(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    monkeypatch.chdir(tmp_path)
    root = Path("deep")
    root.mkdir()
    current = root
    for _ in range(80):
        current = current / "d"
        current.mkdir()
    leaf = current / "leaf.bin"
    leaf.write_bytes(b"x")

    previous = sys.getrecursionlimit()
    sys.setrecursionlimit(80)
    try:
        files = list(_regular_files(str(root)))
    finally:
        sys.setrecursionlimit(previous)

    assert files == [str(leaf)]


def test_regular_files_orders_children_case_insensitively(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    for name in ("b.txt", "A.txt", "C.txt"):
        (tmp_path / name).write_bytes(b"x")
    scanned = (tmp_path / "C.txt", tmp_path / "b.txt", tmp_path / "A.txt")

    class Entry:
        def __init__(self, path: Path) -> None:
            self.path = str(path)
            self.name = path.name

    def fake_scandir(path: str):
        return contextlib.nullcontext(
            iter(Entry(item) for item in scanned)
        )

    monkeypatch.setattr("filecleaner.leftovers.os.scandir", fake_scandir)

    assert list(_regular_files(str(tmp_path))) == [
        str(tmp_path / "A.txt"),
        str(tmp_path / "b.txt"),
        str(tmp_path / "C.txt"),
    ]


def test_schedule_reboot_skips_missing_and_invalid_paths(tmp_path: Path) -> None:
    fake = FakeSystem()
    missing = tmp_path / "Vendor" / "Gone"
    scan = LeftoverScan(
        program_name="Alpha App",
        candidates=(
            LeftoverCandidate("path:missing", "path", str(missing), 1, 0),
            LeftoverCandidate("path:invalid", "path", "C:\\Windows", 1, 0),
        ),
    )

    outcome = schedule_leftovers(
        scan, {"path:missing", "path:invalid"}, fake
    )

    assert fake.scheduled_deletes == []
    assert [result.outcome for result in outcome.results] == [
        "skipped",
        "failed",
    ]


def test_schedule_reboot_with_no_selection_does_nothing() -> None:
    outcome = schedule_leftovers(LeftoverScan("Alpha"), set(), FakeSystem())

    assert outcome.results == ()
    assert outcome.aborted == ""
