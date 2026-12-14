from __future__ import annotations

from collections import namedtuple
from pathlib import Path

from filecleaner.catalog import ALL_OPTIONS
from filecleaner.disk import DiskSpace, read_disk_space
from filecleaner.engine import Environment, estimate_plan
from filecleaner.models import CleanupPlan, RunMode
from tests.support import FakeServices, FakeSystem

_Usage = namedtuple("_Usage", "total used free")


def test_read_disk_space_uses_the_system_drive(monkeypatch) -> None:
    monkeypatch.setenv("SystemDrive", "Q:")
    seen: list[str] = []

    def fake_disk_usage(path: str):
        seen.append(path)
        return _Usage(total=100, used=60, free=40)

    monkeypatch.setattr("filecleaner.disk.shutil.disk_usage", fake_disk_usage)

    space = read_disk_space()

    assert seen == ["Q:\\"]
    assert space == DiskSpace(total=100, free=40, used=60, drive="Q:")


def test_read_disk_space_explicit_path_reports_its_drive(
    monkeypatch, tmp_path: Path
) -> None:
    monkeypatch.setattr(
        "filecleaner.disk.shutil.disk_usage",
        lambda path: _Usage(total=200, used=150, free=50),
    )

    space = read_disk_space(tmp_path)

    assert space.drive == "C:"
    assert space.free == 50
    assert space.total == 200


def test_read_disk_space_surfaces_os_errors(monkeypatch) -> None:
    def broken(path: str):
        raise OSError("drive not ready")

    monkeypatch.setattr("filecleaner.disk.shutil.disk_usage", broken)

    try:
        read_disk_space("Z:\\")
    except OSError as exc:
        assert "drive not ready" in str(exc)
    else:  # pragma: no cover - the assertion above is the point
        raise AssertionError("expected OSError")


def test_estimate_plan_is_read_only_and_reports_sizes(tmp_path: Path) -> None:
    cache = tmp_path / "cache"
    cache.mkdir()
    (cache / "a.tmp").write_bytes(b"a" * 100)
    (cache / "b.tmp").write_bytes(b"b" * 924)
    env = Environment(services=FakeServices(), system=FakeSystem())

    plan = CleanupPlan(option_ids=(), custom_folders=(str(cache),))
    report = estimate_plan(plan, env=env)

    assert report.mode is RunMode.DRY
    assert report.items == 2
    assert report.bytes == 1024
    (result,) = report.options[0].targets
    assert result.outcome.value == "dry"
    assert result.items == 2
    assert result.bytes == 1024
    assert cache.exists()
    assert (cache / "a.tmp").exists()
    assert env.services.calls == []


def test_estimate_plan_reports_nothing_for_empty_plan() -> None:
    env = Environment(services=FakeServices(), system=FakeSystem())
    report = estimate_plan(CleanupPlan(), env=env)

    assert report.options == ()
    assert report.items == 0
    assert report.bytes == 0
    assert ALL_OPTIONS
