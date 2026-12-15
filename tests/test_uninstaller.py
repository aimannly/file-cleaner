from __future__ import annotations

from filecleaner.restore import RestorePointResult
from filecleaner.system import CommandResult
from filecleaner.uninstall import UninstallPlan
from filecleaner.uninstaller import attempt_restore, execute_plan
from tests.support import FakeSystem

_KEY = r"HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\{Alpha}"


def _plan(
    *,
    file: str = r"C:\Program Files\Alpha\unins000.exe",
    args: tuple[str, ...] = ("/S",),
    registry_key: str = _KEY,
) -> UninstallPlan:
    return UninstallPlan(
        program_id=f"reg:{_KEY}",
        name="Alpha App",
        file=file,
        args=args,
        registry_key=registry_key,
    )


def _command(plan: UninstallPlan) -> tuple[str, tuple[str, ...]]:
    return (plan.file, plan.args)


def test_execute_plan_reports_success_and_removed_key() -> None:
    fake = FakeSystem()
    plan = _plan()
    fake.capture_results[_command(plan)] = CommandResult(0, "done\n", "")

    outcome = execute_plan(plan, fake)

    assert outcome.ok is True
    assert outcome.exit_code == 0
    assert outcome.still_registered is False
    assert outcome.error == ""
    assert outcome.registry_check_error == ""
    assert fake.captured_commands == [_command(plan)]
    assert outcome.duration_seconds >= 0.0


def test_execute_plan_reports_nonzero_exit_code_honestly() -> None:
    fake = FakeSystem()
    plan = _plan()
    fake.capture_results[_command(plan)] = CommandResult(
        1603, "started\n", "fatal error during installation\n"
    )

    outcome = execute_plan(plan, fake)

    assert outcome.ok is False
    assert outcome.exit_code == 1603
    assert outcome.stdout == "started\n"
    assert "fatal error" in outcome.stderr
    assert outcome.still_registered is False


def test_execute_plan_flags_entry_that_survived_exit_zero() -> None:
    fake = FakeSystem()
    plan = _plan()
    fake.registry[_KEY] = ("DisplayName",)
    fake.capture_results[_command(plan)] = CommandResult(0)

    outcome = execute_plan(plan, fake)

    assert outcome.ok is False
    assert outcome.exit_code == 0
    assert outcome.still_registered is True


def test_execute_plan_reports_registry_check_failure_as_unknown() -> None:
    fake = FakeSystem()
    plan = _plan()
    fake.registry_errors[_KEY] = RuntimeError("access denied")
    fake.capture_results[_command(plan)] = CommandResult(0)

    outcome = execute_plan(plan, fake)

    assert outcome.ok is False
    assert outcome.still_registered is None
    assert "access denied" in outcome.registry_check_error


def test_execute_plan_reports_launch_failure() -> None:
    fake = FakeSystem()
    plan = _plan()
    fake.capture_errors[_command(plan)] = RuntimeError("file not found")

    outcome = execute_plan(plan, fake)

    assert outcome.ok is False
    assert outcome.exit_code is None
    assert "file not found" in outcome.error
    assert outcome.elevation_required is False


class _ElevationRequired(OSError):
    winerror = 740


def test_execute_plan_detects_elevation_requirement() -> None:
    fake = FakeSystem()
    plan = _plan()
    fake.capture_errors[_command(plan)] = _ElevationRequired("requires elevation")

    outcome = execute_plan(plan, fake)

    assert outcome.ok is False
    assert outcome.elevation_required is True


def test_execute_plan_skips_registry_check_without_key() -> None:
    fake = FakeSystem()
    plan = _plan(registry_key="")
    fake.capture_results[_command(plan)] = CommandResult(0)

    outcome = execute_plan(plan, fake)

    assert outcome.ok is True
    assert outcome.still_registered is None
    assert fake.registry_reads == []


class _BrokenRestoreProvider:
    def create(self) -> RestorePointResult:
        raise RuntimeError("restore service unavailable")


class _OkRestoreProvider:
    def create(self) -> RestorePointResult:
        return RestorePointResult(True, "sequence 42")


def test_attempt_restore_returns_provider_result() -> None:
    result = attempt_restore(_OkRestoreProvider())

    assert result.ok is True
    assert result.message == "sequence 42"


def test_attempt_restore_converts_provider_exception_to_failure() -> None:
    result = attempt_restore(_BrokenRestoreProvider())

    assert result.ok is False
    assert "restore service unavailable" in result.message


def test_execute_plan_uses_validated_argv_verbatim() -> None:
    fake = FakeSystem()
    plan = _plan(
        file="msiexec.exe",
        args=("/x", "{11111111-1111-1111-1111-111111111111}"),
    )
    fake.capture_results[_command(plan)] = CommandResult(0)

    execute_plan(plan, fake)

    assert fake.captured_commands == [
        ("msiexec.exe", ("/x", "{11111111-1111-1111-1111-111111111111}"))
    ]


def test_execute_plan_treats_3010_as_success_with_reboot_required() -> None:
    fake = FakeSystem()
    plan = _plan()
    fake.capture_results[_command(plan)] = CommandResult(3010)

    outcome = execute_plan(plan, fake)

    assert outcome.ok is True
    assert outcome.reboot_required is True
    assert outcome.reboot_initiated is False


def test_execute_plan_allows_registry_entry_that_waits_for_reboot() -> None:
    fake = FakeSystem()
    plan = _plan()
    fake.registry[_KEY] = ("DisplayName",)
    fake.capture_results[_command(plan)] = CommandResult(3010)

    outcome = execute_plan(plan, fake)

    assert outcome.ok is True
    assert outcome.reboot_required is True
    assert outcome.still_registered is True


def test_execute_plan_flags_1641_as_initiated_restart() -> None:
    fake = FakeSystem()
    plan = _plan()
    fake.capture_results[_command(plan)] = CommandResult(1641)

    outcome = execute_plan(plan, fake)

    assert outcome.ok is True
    assert outcome.reboot_required is True
    assert outcome.reboot_initiated is True
