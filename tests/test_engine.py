from __future__ import annotations

from pathlib import Path

import pytest

from filecleaner.engine import Environment, ProgressEvent, run_plan
from filecleaner.engine.filesystem import run_custom_folders, run_path_option
from filecleaner.models import (
    CUSTOM_FOLDER_ID,
    ActionSpec,
    CleanupPlan,
    OperationKind,
    Option,
    Outcome,
    RunMode,
    Safety,
)
from tests.support import FakeServices, FakeSystem


def make_option(
    kind: OperationKind, params: dict[str, object], option_id: str = "synthetic"
) -> Option:
    return Option(
        id=option_id,
        name="Synthetic",
        description="Synthetic option",
        safety=Safety.SAFE,
        presets=(),
        action=ActionSpec(kind=kind, params=params),
    )


@pytest.fixture()
def folder(tmp_path: Path) -> Path:
    path = tmp_path / "cache"
    (path / "sub").mkdir(parents=True)
    (path / "a.tmp").write_bytes(b"a" * 10)
    (path / "sub" / "b.bin").write_bytes(b"b" * 90)
    return path


@pytest.fixture()
def env() -> Environment:
    return Environment(services=FakeServices())


def test_clear_folder_dry_run_reports_without_deleting(folder: Path, env: Environment) -> None:
    option = make_option(OperationKind.CLEAR_FOLDER, {"Paths": (str(folder),)})
    (result,) = run_path_option(option, RunMode.DRY, env)

    assert result.outcome is Outcome.DRY
    assert result.items == 3
    assert result.bytes == 100
    assert result.failed == 0
    assert folder.exists() and (folder / "a.tmp").exists()


def test_clear_folder_real_run(folder: Path, env: Environment) -> None:
    option = make_option(OperationKind.CLEAR_FOLDER, {"Paths": (str(folder),)})
    (result,) = run_path_option(option, RunMode.REAL, env)

    assert result.outcome is Outcome.OK
    assert result.items == 3
    assert result.bytes == 100
    assert folder.is_dir()
    assert list(folder.iterdir()) == []


def test_clear_folder_also_removes_delete_paths(
    folder: Path, tmp_path: Path, env: Environment
) -> None:
    extra = tmp_path / "dmp"
    extra.mkdir()
    (extra / "dump.bin").write_bytes(b"d" * 40)
    option = make_option(
        OperationKind.CLEAR_FOLDER,
        {"Paths": (str(folder),), "DeletePaths": (str(extra),)},
    )
    (result,) = run_path_option(option, RunMode.REAL, env)

    assert result.outcome is Outcome.OK
    assert result.items == 5
    assert result.bytes == 140
    assert not extra.exists()
    assert folder.is_dir()


def test_delete_files_only_matches_pattern(tmp_path: Path, env: Environment) -> None:
    (tmp_path / "a.tmp").write_bytes(b"a")
    (tmp_path / "b.tmp").write_bytes(b"b")
    keep = tmp_path / "keep.txt"
    keep.write_bytes(b"keep")

    option = make_option(OperationKind.DELETE_FILES, {"Paths": (str(tmp_path / "*.tmp"),)})
    (result,) = run_path_option(option, RunMode.REAL, env)

    assert result.outcome is Outcome.OK
    assert result.items == 2
    assert not (tmp_path / "a.tmp").exists()
    assert not (tmp_path / "b.tmp").exists()
    assert keep.exists()


def test_delete_paths_removes_folder_and_extra_files(tmp_path: Path, env: Environment) -> None:
    stale = tmp_path / "old-upgrade"
    stale.mkdir()
    (stale / "file.txt").write_bytes(b"x" * 5)
    log = tmp_path / "panther.log"
    log.write_bytes(b"y" * 5)

    option = make_option(
        OperationKind.DELETE_PATHS,
        {"Paths": (str(stale),), "DeleteFiles": (str(log),)},
    )
    (result,) = run_path_option(option, RunMode.REAL, env)

    assert result.outcome is Outcome.OK
    assert result.items == 3
    assert result.bytes == 10
    assert not stale.exists()
    assert not log.exists()


def test_overlapping_patterns_are_counted_once(tmp_path: Path, env: Environment) -> None:
    target = tmp_path / "a.tmp"
    target.write_bytes(b"x" * 5)
    option = make_option(
        OperationKind.DELETE_FILES,
        {"Paths": (str(tmp_path / "*.tmp"), str(target))},
    )
    (result,) = run_path_option(option, RunMode.REAL, env)

    assert result.outcome is Outcome.OK
    assert result.items == 1
    assert result.bytes == 5


def test_missing_targets_are_skipped_not_faked(tmp_path: Path, env: Environment) -> None:
    option = make_option(OperationKind.CLEAR_FOLDER, {"Paths": (str(tmp_path / "absent"),)})
    (result,) = run_path_option(option, RunMode.REAL, env)

    assert result.outcome is Outcome.SKIPPED
    assert result.items == 0
    assert result.missing == 1
    assert result.failed == 0


def test_services_are_stopped_and_restarted_in_real_mode(folder: Path) -> None:
    services = FakeServices(running=("wuauserv",))
    option = make_option(
        OperationKind.CLEAR_FOLDER,
        {"Paths": (str(folder),), "StopServices": ("wuauserv",)},
    )
    (result,) = run_path_option(option, RunMode.REAL, Environment(services=services))

    assert result.outcome is Outcome.OK
    assert services.calls == [("stop", "wuauserv"), ("start", "wuauserv")]
    assert "wuauserv" in services.running


def test_dry_run_never_touches_services(folder: Path) -> None:
    services = FakeServices(running=("wuauserv",))
    option = make_option(
        OperationKind.CLEAR_FOLDER,
        {"Paths": (str(folder),), "StopServices": ("wuauserv",)},
    )
    run_path_option(option, RunMode.DRY, Environment(services=services))
    assert services.calls == []


def test_stop_failure_is_reported_and_resume_skipped(folder: Path) -> None:
    services = FakeServices(running=("wuauserv",), stop_errors={"wuauserv": "denied"})
    option = make_option(
        OperationKind.CLEAR_FOLDER,
        {"Paths": (str(folder),), "StopServices": ("wuauserv",)},
    )
    (result,) = run_path_option(option, RunMode.REAL, Environment(services=services))

    assert result.outcome is Outcome.FAILED
    assert result.failed == 1
    assert any("denied" in error for error in result.errors)
    assert ("start", "wuauserv") not in services.calls
    assert folder.exists()
    assert list(folder.iterdir())


def test_stop_failure_resumes_services_stopped_before_it(folder: Path) -> None:
    services = FakeServices(
        running=("first_svc", "second_svc"),
        stop_errors={"second_svc": "denied"},
    )
    option = make_option(
        OperationKind.CLEAR_FOLDER,
        {
            "Paths": (str(folder),),
            "StopServices": ("first_svc", "second_svc"),
        },
    )
    (result,) = run_path_option(option, RunMode.REAL, Environment(services=services))

    assert result.outcome is Outcome.FAILED
    assert folder.exists()
    assert ("start", "first_svc") in services.calls
    assert "first_svc" in services.running
    assert ("start", "second_svc") not in services.calls


def test_restart_failure_is_a_warning_not_a_deletion_failure(folder: Path) -> None:
    services = FakeServices(running=("wuauserv",), start_errors={"wuauserv": "boom"})
    option = make_option(
        OperationKind.CLEAR_FOLDER,
        {"Paths": (str(folder),), "StopServices": ("wuauserv",)},
    )
    (result,) = run_path_option(option, RunMode.REAL, Environment(services=services))

    assert result.outcome is Outcome.OK
    assert result.warnings and "boom" in result.warnings[0]


def test_missing_service_is_warned_but_not_fatal(folder: Path) -> None:
    services = FakeServices(missing=("ghost",))
    option = make_option(
        OperationKind.CLEAR_FOLDER,
        {"Paths": (str(folder),), "StopServices": ("ghost",)},
    )
    (result,) = run_path_option(option, RunMode.REAL, Environment(services=services))

    assert result.outcome is Outcome.OK
    assert result.failed == 0


def test_drive_root_target_is_blocked(tmp_path: Path, env: Environment) -> None:
    option = make_option(OperationKind.CLEAR_FOLDER, {"Paths": ("C:\\",)})
    summary, blocked = run_path_option(option, RunMode.REAL, env)

    assert summary.outcome is Outcome.FAILED
    assert blocked.outcome is Outcome.FAILED
    assert blocked.message_key == "err_root_drive"
    assert blocked.target == "C:\\"


def test_custom_folders_validate_and_clear(folder: Path, tmp_path: Path) -> None:
    results = run_custom_folders((str(folder), "relative"), RunMode.REAL)

    assert len(results) == 2
    assert results[0].option_id == CUSTOM_FOLDER_ID
    assert results[0].outcome is Outcome.OK
    assert list(folder.iterdir()) == []
    assert results[1].outcome is Outcome.FAILED
    assert results[1].message_key == "err_path_relative"


def test_custom_folders_are_deduplicated(folder: Path) -> None:
    results = run_custom_folders((str(folder), str(folder).upper()), RunMode.REAL)

    assert len(results) == 1
    assert results[0].outcome is Outcome.OK
    assert list(folder.iterdir()) == []


def test_run_plan_dispatches_system_option(monkeypatch: pytest.MonkeyPatch) -> None:
    option = make_option(OperationKind.DNS_CACHE, {}, option_id="dns_test")
    monkeypatch.setattr("filecleaner.engine.get_option", lambda option_id: option)
    system = FakeSystem()

    report = run_plan(
        CleanupPlan(option_ids=("dns_test",)),
        RunMode.DRY,
        env=Environment(system=system),
    )

    (result,) = report.options
    assert result.option_id == "dns_test"
    assert result.outcome is Outcome.DRY
    assert system.dns_calls == 0


def test_every_system_kind_has_a_handler() -> None:
    from filecleaner.engine.system_ops import _HANDLERS

    filesystem_kinds = {
        OperationKind.CLEAR_FOLDER,
        OperationKind.DELETE_FILES,
        OperationKind.DELETE_PATHS,
    }
    assert set(_HANDLERS) == set(OperationKind) - filesystem_kinds


def test_run_plan_mixes_options_and_custom_folders(
    folder: Path, tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    extra = tmp_path / "extra"
    extra.mkdir()
    (extra / "x.txt").write_bytes(b"x" * 7)
    option = make_option(
        OperationKind.CLEAR_FOLDER,
        {"Paths": (str(folder),)},
        option_id="temp_test",
    )
    monkeypatch.setattr("filecleaner.engine.get_option", lambda option_id: option)

    events: list[ProgressEvent] = []
    report = run_plan(
        CleanupPlan(option_ids=("temp_test",), custom_folders=(str(extra),)),
        RunMode.REAL,
        env=Environment(services=FakeServices()),
        on_progress=events.append,
    )

    assert [event.completed for event in events] == [1, 2]
    assert [event.total for event in events] == [2, 2]
    assert [event.option_id for event in events] == ["temp_test", CUSTOM_FOLDER_ID]
    assert report.items == 4
    assert report.bytes == 107
    assert report.count(Outcome.OK) == 2
    assert list(extra.iterdir()) == []


def test_run_plan_rejects_unknown_option() -> None:
    with pytest.raises(KeyError):
        run_plan(CleanupPlan(option_ids=("no_such_option",)), RunMode.DRY)


def test_run_plan_progress_is_optional(folder: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    option = make_option(
        OperationKind.CLEAR_FOLDER, {"Paths": (str(folder),)}, option_id="temp_test"
    )
    monkeypatch.setattr("filecleaner.engine.get_option", lambda option_id: option)
    report = run_plan(CleanupPlan(option_ids=("temp_test",)), RunMode.DRY)
    assert report.options[0].outcome is Outcome.DRY
