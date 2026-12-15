"""Manual M3/M4 rehearsal against disposable dummy objects.

This tool is intentionally outside the pytest suite because it deletes real
files and registry keys. It only touches objects it creates itself:

* a unique sandbox under ``%TEMP%``;
* a unique ``HKCU`` uninstall key;
* a disposable scheduled task with a deliberately missing command;
* when elevated, a disposable service and a reboot-delete entry.

Run it only after explicit approval:

    .\\.venv\\Scripts\\python.exe tools\\rehearsal_m3_m4.py --yes

``--keep`` leaves the sandbox and backups in place for inspection. Without
Administrator rights the service and reboot checks are reported as skipped.
"""

from __future__ import annotations

import argparse
import os
import shutil
import stat
import sys
import tempfile
from dataclasses import dataclass
from datetime import datetime
from pathlib import Path

try:
    import winreg
except ImportError:  # pragma: no cover - non-Windows hosts
    winreg = None  # type: ignore[assignment]

_ROOT = Path(__file__).resolve().parents[1]
if str(_ROOT) not in sys.path:
    sys.path.insert(0, str(_ROOT))

from filecleaner.leftovers import (  # noqa: E402
    delete_leftovers,
    scan_leftovers,
)
from filecleaner.orphans import delete_orphans, scan_orphans  # noqa: E402
from filecleaner.system import WindowsSystemApi  # noqa: E402
from filecleaner.uninstall import UninstallPlan  # noqa: E402

_UNINSTALL_ROOT = r"Software\Microsoft\Windows\CurrentVersion\Uninstall"
_TIMEOUT = 120.0


@dataclass
class Check:
    """One rehearsal result."""

    name: str
    status: str
    detail: str = ""


class SkipCheck(RuntimeError):
    """The current environment cannot run this check."""


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Destructive M3/M4 rehearsal with disposable dummy objects."
    )
    parser.add_argument(
        "--yes",
        action="store_true",
        help="confirm that dummy files, HKCU keys, and a task may be deleted",
    )
    parser.add_argument(
        "--keep",
        action="store_true",
        help="keep the sandbox and backups after the run",
    )
    args = parser.parse_args(argv)
    if not args.yes:
        parser.print_usage()
        print(
            "Refusing to run without --yes: this tool creates and deletes "
            "dummy files, HKCU keys, and a scheduled task."
        )
        return 2
    if os.name != "nt":
        print("This rehearsal is Windows-only.")
        return 2

    rehearsal = Rehearsal(keep=args.keep)
    return rehearsal.run()


class Rehearsal:
    """Run every safe check, then remove all disposable objects."""

    def __init__(self, *, keep: bool) -> None:
        self.keep = keep
        self.api = WindowsSystemApi()
        stamp = datetime.now().strftime("%Y%m%d-%H%M%S")
        self.token = f"{stamp}-{os.getpid()}"
        self.sandbox = Path(
            tempfile.mkdtemp(prefix=f"filecleaner-rehearsal-{self.token}-")
        )
        self.checks: list[Check] = []
        self.registry_keys: set[str] = set()
        self.task_names: set[str] = set()
        self.service_names: set[str] = set()

    def run(self) -> int:
        print(f"Sandbox: {self.sandbox}")
        try:
            self._run_checks()
        finally:
            self._cleanup()
        return self._report()

    def _run_checks(self) -> None:
        self._run_check("file tree deletion (M3)", self._check_file_delete)
        self._run_check("file tree shredding (M3)", self._check_file_shred)
        self._run_check(
            "registry backup and deletion (M3)", self._check_registry_delete
        )
        self._run_check(
            "abort before deletion when backup fails (M3)",
            self._check_abort_before_delete,
        )
        self._run_check(
            "orphan task backup and deletion (M4B)", self._check_orphan_task
        )
        if self._elevated():
            self._run_check(
                "reboot deletion scheduling (M4A)",
                self._check_reboot_schedule,
            )
            self._run_check(
                "orphan service backup and deletion (M4B)",
                self._check_orphan_service,
            )
        else:
            self.add(
                "reboot deletion scheduling (M4A)",
                "SKIP",
                "requires Administrator",
            )
            self.add(
                "orphan service backup and deletion (M4B)",
                "SKIP",
                "requires Administrator",
            )

    def add(self, name: str, status: str, detail: str = "") -> None:
        self.checks.append(Check(name, status, detail))

    def _run_check(self, name: str, action) -> None:
        try:
            detail = action()
        except SkipCheck as exc:
            self.add(name, "SKIP", str(exc))
        except Exception as exc:  # noqa: BLE001 - every failure is a result
            self.add(name, "FAIL", f"{type(exc).__name__}: {exc}")
        else:
            self.add(name, "PASS", detail or "")

    def _elevated(self) -> bool:
        try:
            return bool(self.api.is_elevated())
        except Exception as exc:  # noqa: BLE001 - report unknown elevation
            self.add("administrator check", "FAIL", str(exc))
            return False

    def _check_file_delete(self) -> str:
        tree = self.sandbox / "leftover-delete"
        expected = _make_tree(tree)
        scan = scan_leftovers(self._file_plan(tree), self.api)
        candidate = _only_path(scan.candidates, tree)
        outcome = delete_leftovers(
            scan,
            {candidate.id},
            set(),
            self.api,
            backup_dir=self.sandbox / "backups",
        )
        result = _result_for(outcome.results, candidate.id)
        _assert(not outcome.aborted, f"aborted: {outcome.aborted}")
        _assert(result.outcome == "ok", f"outcome: {result.outcome}")
        _assert(not tree.exists(), f"tree still exists: {tree}")
        _assert(result.bytes == expected, f"bytes: {result.bytes} != {expected}")
        return f"{result.items} items, {result.bytes} bytes"

    def _check_file_shred(self) -> str:
        tree = self.sandbox / "leftover-shred"
        expected = _make_tree(tree)
        scan = scan_leftovers(self._file_plan(tree), self.api)
        candidate = _only_path(scan.candidates, tree)
        outcome = delete_leftovers(
            scan,
            {candidate.id},
            {candidate.id},
            self.api,
            backup_dir=self.sandbox / "backups",
        )
        result = _result_for(outcome.results, candidate.id)
        _assert(not outcome.aborted, f"aborted: {outcome.aborted}")
        _assert(result.outcome == "ok", f"outcome: {result.outcome}")
        _assert(result.shredded, "result is not marked as shredded")
        _assert(not tree.exists(), f"tree still exists: {tree}")
        _assert(result.bytes == expected, f"bytes: {result.bytes} != {expected}")
        return f"{result.items} items, {result.bytes} bytes overwritten"

    def _check_registry_delete(self) -> str:
        key = self._create_uninstall_key("delete")
        scan = scan_leftovers(self._registry_plan(key), self.api)
        candidate = _only_registry(scan.candidates, key)
        outcome = delete_leftovers(
            scan,
            {candidate.id},
            set(),
            self.api,
            backup_dir=self.sandbox / "backups",
        )
        result = _result_for(outcome.results, candidate.id)
        _assert(not outcome.aborted, f"aborted: {outcome.aborted}")
        _assert(result.outcome == "ok", f"outcome: {result.outcome}")
        _assert(not self.api.registry_key_exists(key), "key still exists")
        _assert(len(outcome.backups) == 1, "missing registry backup")
        backup = outcome.backups[0].path
        _assert(backup.is_file() and backup.stat().st_size > 0, "empty backup")
        text = _decode_export(backup.read_bytes())
        _assert(_key_tail(key) in text, "backup does not contain the key")
        imported = self.api.run_capture(
            "reg.exe", ("import", str(backup)), _TIMEOUT
        )
        _assert(
            imported.code == 0,
            "reg import failed: "
            f"{(imported.stderr or imported.stdout).strip()}",
        )
        _assert(self.api.registry_key_exists(key), "key was not restored")
        subkey = key.partition(":\\")[2]
        with winreg.OpenKey(
            winreg.HKEY_CURRENT_USER, subkey, 0, winreg.KEY_READ
        ) as handle:
            display, _ = winreg.QueryValueEx(handle, "DisplayName")
        _assert(display == "File Cleaner Rehearsal", "restored value differs")
        self._delete_registry_quietly(key)
        return (
            f"backup {backup.name}, {backup.stat().st_size} bytes; "
            "restored and removed again"
        )

    def _check_abort_before_delete(self) -> str:
        key = self._create_uninstall_key("abort")
        scan = scan_leftovers(self._registry_plan(key), self.api)
        candidate = _only_registry(scan.candidates, key)
        blocker = self.sandbox / "backup-blocker"
        blocker.write_text("not a directory", encoding="utf-8")
        outcome = delete_leftovers(
            scan,
            {candidate.id},
            set(),
            self.api,
            backup_dir=blocker,
        )
        _assert(bool(outcome.aborted), "cleanup did not abort")
        _assert(self.api.registry_key_exists(key), "key was deleted after abort")
        self._delete_registry_quietly(key)
        return f"aborted and kept key: {outcome.aborted}"

    def _check_orphan_task(self) -> str:
        name = rf"\FileCleanerRehearsal\{self.token}"
        missing = rf"C:\FileCleanerRehearsalMissing\{self.token}.exe"
        result = self.api.run_capture(
            "schtasks.exe",
            (
                "/Create",
                "/TN",
                name,
                "/TR",
                missing,
                "/SC",
                "DAILY",
                "/ST",
                "23:59",
                "/F",
            ),
            _TIMEOUT,
        )
        if result.code != 0:
            detail = (result.stderr or result.stdout).strip()
            if "access is denied" in detail.casefold():
                raise SkipCheck("creating a scheduled task was denied")
            raise RuntimeError(
                f"schtasks /Create exit code {result.code}: {detail}"
            )
        self.task_names.add(name)

        scan = scan_orphans(self.api)
        candidate_id = f"task:{name.casefold()}"
        candidate = next(
            (item for item in scan.candidates if item.id == candidate_id),
            None,
        )
        _assert(candidate is not None, f"task not detected as orphan: {name}")
        outcome = delete_orphans(
            scan,
            {candidate_id},
            self.api,
            backup_dir=self.sandbox / "backups",
        )
        result = _result_for(outcome.results, candidate_id)
        _assert(not outcome.aborted, f"aborted: {outcome.aborted}")
        _assert(result.outcome == "ok", f"outcome: {result.outcome}")
        _assert(len(outcome.backups) == 1, "missing task backup")
        backup = outcome.backups[0].path
        _assert(backup.is_file() and backup.stat().st_size > 0, "empty backup")
        _assert(
            "<Task" in backup.read_text(encoding="utf-16"),
            "backup is not task XML",
        )
        _assert(not self.api.task_exists(name), "task still exists")
        self.task_names.discard(name)
        restored = self.api.run_capture(
            "schtasks.exe",
            ("/Create", "/TN", name, "/XML", str(backup), "/F"),
            _TIMEOUT,
        )
        _assert(
            restored.code == 0,
            "schtasks /Create /XML failed: "
            f"{(restored.stderr or restored.stdout).strip()}",
        )
        self.task_names.add(name)
        _assert(self.api.task_exists(name), "task was not restored")
        self.api.delete_task(name)
        _assert(not self.api.task_exists(name), "restored task still exists")
        self.task_names.discard(name)
        return (
            f"backup {backup.name}, {backup.stat().st_size} bytes; "
            "restored and removed again"
        )

    def _check_reboot_schedule(self) -> str:
        target = self.sandbox / "reboot-delete.txt"
        target.write_bytes(b"reboot rehearsal")
        self.api.schedule_delete_on_reboot(str(target))
        _assert(
            _pending_contains(target),
            "path was not added to PendingFileRenameOperations",
        )
        _cancel_reboot_delete(target)
        _assert(
            not _pending_contains(target),
            "path is still pending after cancellation",
        )
        return "scheduled through MoveFileExW and cancelled via registry"

    def _check_orphan_service(self) -> str:
        name = f"FileCleanerRehearsal-{self.token}"
        missing = rf"C:\FileCleanerRehearsalMissing\{self.token}-svc.exe"
        result = self.api.run_capture(
            "sc.exe",
            (
                "create",
                name,
                "binPath=",
                missing,
                "start=",
                "demand",
                "type=",
                "own",
            ),
            _TIMEOUT,
        )
        if result.code != 0:
            detail = (result.stderr or result.stdout).strip()
            raise RuntimeError(
                f"sc.exe create exit code {result.code}: {detail}"
            )
        self.service_names.add(name)

        scan = scan_orphans(self.api)
        candidate_id = f"service:{name.casefold()}"
        candidate = next(
            (item for item in scan.candidates if item.id == candidate_id),
            None,
        )
        _assert(candidate is not None, f"service not detected as orphan: {name}")
        outcome = delete_orphans(
            scan,
            {candidate_id},
            self.api,
            backup_dir=self.sandbox / "backups",
        )
        result = _result_for(outcome.results, candidate_id)
        _assert(not outcome.aborted, f"aborted: {outcome.aborted}")
        _assert(result.outcome == "ok", f"outcome: {result.outcome}")
        _assert(len(outcome.backups) == 1, "missing service backup")
        backup = outcome.backups[0].path
        _assert(backup.is_file() and backup.stat().st_size > 0, "empty backup")
        _assert(
            not self.api.registry_key_exists(candidate.key),
            "service registry key still exists",
        )
        self.service_names.discard(name)
        return f"backup {backup.name}, {backup.stat().st_size} bytes"

    def _file_plan(self, tree: Path) -> UninstallPlan:
        return UninstallPlan(
            program_id="rehearsal-file",
            name="File Cleaner Rehearsal",
            file="",
            install_location=str(tree),
        )

    def _registry_plan(self, key: str) -> UninstallPlan:
        return UninstallPlan(
            program_id="rehearsal-registry",
            name="File Cleaner Rehearsal",
            file="",
            registry_key=key,
        )

    def _create_uninstall_key(self, suffix: str) -> str:
        name = f"FileCleanerRehearsal-{self.token}-{suffix}"
        subkey = rf"{_UNINSTALL_ROOT}\{name}"
        with winreg.CreateKeyEx(
            winreg.HKEY_CURRENT_USER, subkey, 0, winreg.KEY_WRITE
        ) as handle:
            winreg.SetValueEx(
                handle, "DisplayName", 0, winreg.REG_SZ, "File Cleaner Rehearsal"
            )
            winreg.SetValueEx(
                handle,
                "UninstallString",
                0,
                winreg.REG_SZ,
                r'"C:\FileCleanerRehearsalMissing\unins000.exe"',
            )
            with winreg.CreateKeyEx(
                handle, "Nested", 0, winreg.KEY_WRITE
            ) as nested:
                winreg.SetValueEx(
                    nested, "Value", 0, winreg.REG_SZ, "dummy"
                )
        key = f"HKCU:\\{subkey}"
        self.registry_keys.add(key)
        return key

    def _delete_registry_quietly(self, key: str) -> None:
        try:
            self.api.delete_registry_tree(key)
        except Exception:  # noqa: BLE001 - cleanup is best effort
            return
        self.registry_keys.discard(key)

    def _cleanup(self) -> None:
        errors: list[str] = []
        for name in sorted(self.task_names):
            try:
                result = self.api.run_capture(
                    "schtasks.exe", ("/Delete", "/TN", name, "/F"), _TIMEOUT
                )
            except Exception as exc:  # noqa: BLE001 - cleanup is best effort
                errors.append(f"task {name}: {exc}")
                continue
            if result.code == 0:
                self.task_names.discard(name)
                continue
            try:
                exists = self.api.task_exists(name)
            except Exception:  # noqa: BLE001 - keep the cleanup warning
                exists = True
            if not exists:
                self.task_names.discard(name)
            else:
                errors.append(f"task {name}: exit code {result.code}")
        for name in sorted(self.service_names):
            try:
                result = self.api.run_capture(
                    "sc.exe", ("delete", name), _TIMEOUT
                )
            except Exception as exc:  # noqa: BLE001 - cleanup is best effort
                errors.append(f"service {name}: {exc}")
                continue
            if result.code == 0:
                self.service_names.discard(name)
            else:
                errors.append(f"service {name}: exit code {result.code}")
        for key in sorted(self.registry_keys):
            try:
                self.api.delete_registry_tree(key)
            except Exception as exc:  # noqa: BLE001 - cleanup is best effort
                errors.append(f"registry {key}: {exc}")
            else:
                self.registry_keys.discard(key)
        if not self.keep:
            try:
                _force_rmtree(self.sandbox)
            except OSError as exc:
                errors.append(f"sandbox {self.sandbox}: {exc}")
        if errors:
            self.add("cleanup", "FAIL", "; ".join(errors))
        elif self.keep:
            self.add("cleanup", "PASS", f"artifacts kept at {self.sandbox}")
        else:
            self.add("cleanup", "PASS", "all disposable objects removed")

    def _report(self) -> int:
        passed = sum(check.status == "PASS" for check in self.checks)
        skipped = sum(check.status == "SKIP" for check in self.checks)
        failed = sum(check.status == "FAIL" for check in self.checks)
        for check in self.checks:
            suffix = f" - {check.detail}" if check.detail else ""
            print(f"[{check.status}] {check.name}{suffix}")
        print(f"\n{passed} passed, {skipped} skipped, {failed} failed")
        if skipped:
            print("Skipped checks need an elevated terminal.")
        return 1 if failed else 0


def _make_tree(root: Path) -> int:
    """Create a realistic leftover tree and return its total file bytes."""
    nested = root / "nested"
    nested.mkdir(parents=True)
    (root / "alpha.txt").write_bytes(b"a" * 128)
    (nested / "beta.bin").write_bytes(bytes(range(64)))
    readonly = nested / "readonly.tmp"
    readonly.write_bytes(b"readonly-data")
    os.chmod(readonly, stat.S_IREAD)
    return 128 + 64 + len(b"readonly-data")


def _only_path(candidates, tree: Path):
    paths = [
        candidate
        for candidate in candidates
        if candidate.kind == "path"
        and os.path.normcase(os.path.normpath(candidate.target))
        == os.path.normcase(os.path.normpath(str(tree)))
    ]
    _assert(len(paths) == 1, f"expected one path candidate, got {len(paths)}")
    return paths[0]


def _only_registry(candidates, key: str):
    matches = [candidate for candidate in candidates if candidate.kind == "registry"]
    _assert(len(matches) == 1, f"expected one registry candidate, got {len(matches)}")
    _assert(
        os.path.normcase(matches[0].target) == os.path.normcase(key),
        "registry candidate has the wrong target",
    )
    return matches[0]


def _result_for(results, candidate_id: str):
    for result in results:
        if result.candidate_id == candidate_id:
            return result
    raise AssertionError(f"no result for {candidate_id}")


def _assert(condition: bool, message: str) -> None:
    if not condition:
        raise AssertionError(message)


def _key_tail(key: str) -> str:
    return key.rstrip("\\").rsplit("\\", 1)[-1]


def _decode_export(data: bytes) -> str:
    if data.startswith((b"\xff\xfe", b"\xfe\xff")):
        return data.decode("utf-16")
    try:
        return data.decode("utf-8")
    except UnicodeDecodeError:
        return data.decode("utf-16", "replace")


def pending_entry_matches(entry: str, target: Path | str) -> bool:
    """Compare a PendingFileRenameOperations entry with *target*."""
    text = entry.strip()
    if text.startswith("\\??\\"):
        text = text[4:]
    if not text:
        return False
    return os.path.normcase(os.path.normpath(text)) == os.path.normcase(
        os.path.normpath(str(target))
    )


def _pending_operations() -> tuple[str, ...]:
    path = r"SYSTEM\CurrentControlSet\Control\Session Manager"
    with winreg.OpenKey(
        winreg.HKEY_LOCAL_MACHINE, path, 0, winreg.KEY_READ
    ) as handle:
        try:
            value, _ = winreg.QueryValueEx(
                handle, "PendingFileRenameOperations"
            )
        except FileNotFoundError:
            return ()
    if isinstance(value, str):
        return (value,)
    return tuple(str(item) for item in value)


def _pending_contains(target: Path) -> bool:
    return any(
        pending_entry_matches(entry, target)
        for entry in _pending_operations()
    )


def filter_pending_entries(
    entries: tuple[str, ...], target: Path
) -> tuple[str, ...]:
    """Return *entries* without the source/destination pair for *target*."""
    kept: list[str] = []
    index = 0
    while index < len(entries):
        source = entries[index]
        has_destination = index + 1 < len(entries)
        if pending_entry_matches(source, target):
            index += 2 if has_destination else 1
            continue
        kept.append(source)
        if has_destination:
            kept.append(entries[index + 1])
        index += 2
    return tuple(kept)


def _cancel_reboot_delete(target: Path) -> None:
    path = r"SYSTEM\CurrentControlSet\Control\Session Manager"
    with winreg.OpenKey(
        winreg.HKEY_LOCAL_MACHINE,
        path,
        0,
        winreg.KEY_READ | winreg.KEY_WRITE,
    ) as handle:
        try:
            value, _ = winreg.QueryValueEx(
                handle, "PendingFileRenameOperations"
            )
        except FileNotFoundError:
            return
        if isinstance(value, str):
            entries = (value,)
        else:
            entries = tuple(str(item) for item in value)
        remaining = filter_pending_entries(entries, target)
        if remaining:
            winreg.SetValueEx(
                handle,
                "PendingFileRenameOperations",
                0,
                winreg.REG_MULTI_SZ,
                list(remaining),
            )
        else:
            winreg.DeleteValue(handle, "PendingFileRenameOperations")


def _force_rmtree(path: Path) -> None:
    def onerror(func, target, exc_info) -> None:
        try:
            os.chmod(target, stat.S_IWRITE)
            func(target)
        except OSError:
            return

    shutil.rmtree(path, onerror=onerror)
    if path.exists():
        raise OSError(f"could not remove {path}")


if __name__ == "__main__":
    raise SystemExit(main())
