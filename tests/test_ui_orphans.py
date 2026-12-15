from __future__ import annotations

import asyncio
from collections.abc import Awaitable, Callable
from pathlib import Path

from textual.pilot import Pilot
from textual.widgets import OptionList, Static

from filecleaner.engine import Environment
from filecleaner.system import ServiceEntry, ServiceScan, TaskEntry, TaskScan
from filecleaner.ui.app import FileCleanerApp
from filecleaner.ui.dialogs import ConfirmScreen
from filecleaner.ui.orphans import OrphansScreen
from tests.support import FakeRestorePoints, FakeServices, FakeSystem

Scenario = Callable[[FileCleanerApp, Pilot], Awaitable[None]]
SERVICES = r"HKLM:\SYSTEM\CurrentControlSet\Services"
TASK_NS = "http://schemas.microsoft.com/windows/2004/02/mit/task"


def _service(name: str, image: str) -> ServiceEntry:
    return ServiceEntry(
        name=name,
        key=f"{SERVICES}\\{name}",
        values={"Type": 0x10, "ImagePath": image, "DisplayName": name},
    )


def _task_xml(command: str) -> str:
    return (
        f'<Task xmlns="{TASK_NS}"><Actions><Exec>'
        f"<Command>{command}</Command>"
        "</Exec></Actions></Task>"
    )


async def _run_app(
    tmp_path: Path,
    scenario: Scenario,
    fake: FakeSystem,
) -> None:
    app = FileCleanerApp(
        prefs_path=tmp_path / "prefs.json",
        report_dir=tmp_path / "reports",
        environment=Environment(services=FakeServices(), system=fake),
        restore_points=FakeRestorePoints(),
    )
    async with app.run_test(size=(100, 34)) as pilot:
        await pilot.pause()
        await scenario(app, pilot)


async def _settle(app: FileCleanerApp, pilot: Pilot) -> None:
    for _ in range(100):
        if not app.workers:
            await pilot.pause()
            return
        await app.workers.wait_for_complete()
        await pilot.pause()
    raise AssertionError("workers did not finish")


async def _ack_confirm(pilot: Pilot) -> ConfirmScreen:
    modal = pilot.app.screen
    assert isinstance(modal, ConfirmScreen)
    await pilot.click("#info-ack")
    await pilot.pause()
    await pilot.click("#info-ok")
    await pilot.pause()
    return modal


def test_main_opens_orphan_scan_and_service_delete(tmp_path: Path) -> None:
    fake = FakeSystem()
    fake.elevated = True
    entry = _service("GoneSvc", r"C:\Program Files\Gone\svc.exe")
    fake.service_scan = ServiceScan((entry,))
    fake.registry[entry.key] = ("DisplayName",)

    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        await pilot.press("o")
        await pilot.pause()
        await _settle(app, pilot)

        screen = app.screen
        assert isinstance(screen, OrphansScreen)
        assert screen.phase == "list"
        list_view = screen.query_one("#orphans", OptionList)
        assert list_view.option_count == 1

        await pilot.press("space")
        await pilot.pause()
        assert screen.selected == {screen.scan.candidates[0].id}

        await pilot.press("d")
        await pilot.pause()
        modal = app.screen
        assert isinstance(modal, ConfirmScreen)
        assert modal.query_one("#info-ok").disabled
        await _ack_confirm(pilot)
        await _settle(app, pilot)

        assert screen.phase == "done"
        assert fake.service_deletes == ["GoneSvc"]
        assert entry.key not in fake.registry
        assert len(fake.registry_exports) == 1
        backup = Path(fake.registry_exports[0][1])
        assert backup.is_file()
        assert backup.parent == app.report_dir / "registry-backups"
        assert "DIBERSIHKAN" in _plain(
            screen.query_one("#orphans-title", Static)
        )

    asyncio.run(_run_app(tmp_path, scenario, fake))


def test_orphan_task_delete_writes_xml_backup(tmp_path: Path) -> None:
    fake = FakeSystem()
    fake.elevated = True
    name = r"\Vendor\Gone"
    xml = _task_xml(r"C:\Program Files\Gone\app.exe")
    fake.task_scan = TaskScan((TaskEntry(name, xml),))
    fake.task_xml_values[name] = xml
    fake.existing_tasks.add(name)

    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        await pilot.press("o")
        await pilot.pause()
        await _settle(app, pilot)

        screen = app.screen
        assert isinstance(screen, OrphansScreen)
        await pilot.press("space")
        await pilot.pause()
        await pilot.press("d")
        await pilot.pause()
        await _ack_confirm(pilot)
        await _settle(app, pilot)

        assert screen.phase == "done"
        assert fake.task_deletes == [name]
        assert name not in fake.existing_tasks
        xml_backups = [
            path for path in (app.report_dir / "registry-backups").iterdir()
            if path.suffix == ".xml"
        ]
        assert len(xml_backups) == 1
        assert xml_backups[0].read_text(encoding="utf-16") == xml

    asyncio.run(_run_app(tmp_path, scenario, fake))


def test_orphan_backup_failure_aborts_before_delete(tmp_path: Path) -> None:
    fake = FakeSystem()
    fake.elevated = True
    entry = _service("GoneSvc", r"C:\Program Files\Gone\svc.exe")
    fake.service_scan = ServiceScan((entry,))
    fake.registry[entry.key] = ("DisplayName",)
    fake.registry_export_errors[entry.key] = RuntimeError("disk full")

    async def scenario(app: FileCleanerApp, pilot: Pilot) -> None:
        await pilot.press("o")
        await pilot.pause()
        await _settle(app, pilot)

        screen = app.screen
        assert isinstance(screen, OrphansScreen)
        await pilot.press("space")
        await pilot.pause()
        await pilot.press("d")
        await pilot.pause()
        await _ack_confirm(pilot)
        await _settle(app, pilot)

        assert screen.phase == "done"
        assert screen.outcome is not None
        assert "disk full" in screen.outcome.aborted
        assert fake.service_deletes == []
        assert entry.key in fake.registry
        assert "DIBATALKAN" in _plain(
            screen.query_one("#orphans-title", Static)
        )

    asyncio.run(_run_app(tmp_path, scenario, fake))


def _plain(widget: Static) -> str:
    content = widget.content
    text = getattr(content, "plain", None)
    return text if isinstance(text, str) else str(content)
