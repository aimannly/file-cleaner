from __future__ import annotations

import pytest

import filecleaner.system as system
from filecleaner.system import (
    CommandResult,
    SystemCallError,
    TaskEntry,
    TaskScan,
    WindowsSystemApi,
)


# -- task dump parsing -------------------------------------------------------


def test_parse_task_dump_splits_named_documents() -> None:
    text = (
        "<?xml version=\"1.0\" encoding=\"UTF-16\"?>\r\r\n"
        "<Tasks>\r\r\n"
        "<!-- \\Vendor\\Alpha -->\r\r\n"
        "<?xml version=\"1.0\"?>\r\r\n"
        "<Task><Actions><Exec><Command>C:\\A\\a.exe</Command>"
        "</Exec></Actions></Task>\r\r\n"
        "<!-- \\Vendor\\Beta -->\r\r\n"
        "<Task><Actions><Exec><Command>C:\\B\\b.exe</Command>"
        "</Exec></Actions></Task>\r\r\n"
        "</Tasks>"
    )

    scan = system._parse_task_dump(text)

    assert scan.warnings == ()
    assert [entry.name for entry in scan.entries] == [
        r"\Vendor\Alpha",
        r"\Vendor\Beta",
    ]
    assert all(entry.xml.startswith("<Task>") for entry in scan.entries)
    assert "a.exe" in scan.entries[0].xml
    assert "b.exe" in scan.entries[1].xml


def test_parse_task_dump_warns_when_document_is_missing() -> None:
    scan = system._parse_task_dump(
        "<!-- \\Vendor\\Broken -->\r\r\n<NotATask/>"
    )

    assert scan.entries == ()
    assert scan.warnings == (r"\Vendor\Broken: task XML not found",)


def test_parse_task_dump_warns_when_nothing_is_parsed() -> None:
    scan = system._parse_task_dump("garbage")

    assert scan.entries == ()
    assert scan.warnings == ("schtasks /Query /XML: no task XML found",)


# -- console decoding --------------------------------------------------------


def test_decode_console_reads_utf16_output() -> None:
    data = "<!-- \\Vendor\\Tâche -->".encode("utf-16")

    assert system._decode_console(data) == "<!-- \\Vendor\\Tâche -->"


def test_decode_console_reads_utf8_output() -> None:
    data = "Task Name: Tâche".encode("utf-8")

    assert system._decode_console(data) == "Task Name: Tâche"


def test_normalize_task_xml_matches_the_utf16_backup_encoding() -> None:
    text = (
        '\ufeff<?xml version="1.0" encoding="utf-8"?>\r\r\n'
        "<Task><Actions/></Task>"
    )

    normalized = system._normalize_task_xml(text)

    assert normalized.startswith('<?xml version="1.0" encoding="UTF-16"?>')
    assert "utf-8" not in normalized.splitlines()[0].casefold()
    assert normalized.rstrip().endswith("</Task>")


def test_normalize_task_xml_leaves_plain_documents_alone() -> None:
    text = "<Task><Actions/></Task>"

    assert system._normalize_task_xml(text) == text


# -- name validation ---------------------------------------------------------


@pytest.mark.parametrize("name", ["VendorSvc", "svc_1", "A.B"])
def test_valid_service_name_accepts_direct_children(name: str) -> None:
    assert system._valid_service_name(name) == name


@pytest.mark.parametrize(
    "name",
    ["", " ", "Vendor\\Svc", "Vendor/Svc", ".", "..", "a\x00b"],
)
def test_valid_service_name_rejects_invalid_values(name: str) -> None:
    with pytest.raises(ValueError):
        system._valid_service_name(name)


@pytest.mark.parametrize("name", [r"\Vendor\Task", r"\Task", r"\A\B\C"])
def test_valid_task_name_accepts_absolute_paths(name: str) -> None:
    assert system._valid_task_name(name) == name


@pytest.mark.parametrize(
    "name",
    ["", "Vendor\\Task", "\\", r"\Vendor\..\Task", r"\Vendor\\Task", "\\a\x00b"],
)
def test_valid_task_name_rejects_invalid_values(name: str) -> None:
    with pytest.raises(ValueError):
        system._valid_task_name(name)


# -- reboot scheduling validation -------------------------------------------


@pytest.mark.parametrize(
    "path",
    ["", "relative\\file.txt", "C:\\bad\x00path", "   "],
)
def test_schedule_delete_on_reboot_rejects_unsafe_paths(path: str) -> None:
    with pytest.raises(ValueError):
        WindowsSystemApi().schedule_delete_on_reboot(path)


# -- task verification fallback ---------------------------------------------


def test_task_exists_trusts_a_successful_query(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    monkeypatch.setattr(
        WindowsSystemApi,
        "run_capture",
        lambda self, file, args, timeout: CommandResult(0),
    )
    monkeypatch.setattr(
        WindowsSystemApi,
        "scheduled_tasks",
        lambda self: TaskScan(),
    )

    assert WindowsSystemApi().task_exists(r"\Vendor\Task") is True


def test_task_exists_falls_back_to_full_dump(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    monkeypatch.setattr(
        WindowsSystemApi,
        "run_capture",
        lambda self, file, args, timeout: CommandResult(1, stderr="access denied"),
    )
    monkeypatch.setattr(
        WindowsSystemApi,
        "scheduled_tasks",
        lambda self: TaskScan(
            (TaskEntry(r"\Microsoft\Windows\Live", "<Task/>"),)
        ),
    )

    api = WindowsSystemApi()

    assert api.task_exists(r"\Vendor\Gone") is False
    assert api.task_exists(r"\Microsoft\Windows\Live") is True


def test_task_exists_raises_when_absence_cannot_be_proven(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    monkeypatch.setattr(
        WindowsSystemApi,
        "run_capture",
        lambda self, file, args, timeout: CommandResult(1, stderr="access denied"),
    )
    monkeypatch.setattr(
        WindowsSystemApi,
        "scheduled_tasks",
        lambda self: TaskScan(warnings=("schtasks failed",)),
    )

    with pytest.raises(SystemCallError, match="access denied"):
        WindowsSystemApi().task_exists(r"\Vendor\Task")
