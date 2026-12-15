from __future__ import annotations

import os
import stat
import subprocess
import sys
from pathlib import Path

import pytest

from filecleaner.fsops import clear_folder, measure, remove


def _make_junction(link: Path, target: Path) -> None:
    result = subprocess.run(
        ["cmd", "/c", "mklink", "/J", str(link), str(target)],
        capture_output=True,
        text=True,
    )
    if result.returncode != 0:
        pytest.skip(f"cannot create junction: {result.stderr.strip() or result.stdout.strip()}")


@pytest.fixture()
def tree(tmp_path: Path) -> Path:
    folder = tmp_path / "cache"
    (folder / "sub").mkdir(parents=True)
    (folder / "a.tmp").write_bytes(b"a" * 10)
    (folder / "sub" / "b.bin").write_bytes(b"b" * 90)
    return folder


def test_measure_counts_entries_and_bytes(tree: Path) -> None:
    stats = measure(str(tree))
    assert stats.items == 4  # cache, a.tmp, sub, b.bin
    assert stats.bytes == 100
    assert stats.failed == 0
    assert stats.errors == []


def test_measure_missing_path_is_empty_without_failure(tmp_path: Path) -> None:
    stats = measure(str(tmp_path / "nope"))
    assert stats.failed == 0
    assert stats.items == 0
    assert stats.errors == []


def test_remove_missing_path_is_empty_in_dry_and_real(tmp_path: Path) -> None:
    for dry_run in (True, False):
        stats = remove(str(tmp_path / "nope"), dry_run=dry_run)
        assert stats.failed == 0
        assert stats.items == 0


def _build_deep_tree(root: Path, depth: int) -> Path:
    root.mkdir()
    current = root
    for _ in range(depth):
        current = current / "d"
        current.mkdir()
    (current / "leaf.tmp").write_bytes(b"x")
    return root


def test_measure_and_remove_handle_deep_tree_without_recursion(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    monkeypatch.chdir(tmp_path)
    root = _build_deep_tree(Path("deep"), depth=80)

    previous = sys.getrecursionlimit()
    sys.setrecursionlimit(80)
    try:
        measured = measure(str(root))
        removed = remove(str(root), dry_run=False)
    finally:
        sys.setrecursionlimit(previous)

    assert measured.failed == 0
    assert measured.items == removed.items
    assert removed.failed == 0
    assert not root.exists()


def test_remove_dry_run_does_not_change_anything(tree: Path) -> None:
    stats = remove(str(tree), dry_run=True)
    assert stats.items == 4
    assert stats.bytes == 100
    assert tree.exists()
    assert (tree / "a.tmp").exists()
    assert (tree / "sub" / "b.bin").exists()


def test_remove_deletes_tree(tree: Path) -> None:
    stats = remove(str(tree), dry_run=False)
    assert stats.items == 4
    assert stats.bytes == 100
    assert stats.failed == 0
    assert not tree.exists()


def test_clear_folder_keeps_folder_itself(tree: Path) -> None:
    stats = clear_folder(str(tree), dry_run=False)
    assert stats.items == 3  # a.tmp, sub, b.bin
    assert stats.bytes == 100
    assert tree.is_dir()
    assert list(tree.iterdir()) == []


def test_remove_read_only_file(tree: Path) -> None:
    target = tree / "a.tmp"
    os.chmod(target, stat.S_IREAD)
    stats = remove(str(target), dry_run=False)
    assert stats.failed == 0
    assert not target.exists()


def test_junction_is_removed_without_following(tree: Path, tmp_path: Path) -> None:
    outside = tmp_path / "outside"
    outside.mkdir()
    precious = outside / "precious.txt"
    precious.write_text("keep me", encoding="utf-8")
    _make_junction(tree / "link", outside)

    stats = clear_folder(str(tree), dry_run=False)
    assert stats.failed == 0
    assert precious.exists()
    assert not (tree / "link").exists()


def test_measure_does_not_follow_junction(tree: Path, tmp_path: Path) -> None:
    outside = tmp_path / "outside"
    outside.mkdir()
    (outside / "precious.txt").write_bytes(b"x" * 500)
    _make_junction(tree / "link", outside)

    stats = measure(str(tree))
    assert stats.items == 5  # cache, a.tmp, sub, b.bin, link
    assert stats.bytes == 100


def test_clear_folder_skips_pyinstaller_runtime(
    monkeypatch: pytest.MonkeyPatch, tree: Path
) -> None:
    runtime = tree / "_MEI12345"
    runtime.mkdir()
    (runtime / "app.tcss").write_text("keep", encoding="utf-8")
    monkeypatch.setattr(
        "filecleaner.fsops.sys._MEIPASS", str(runtime), raising=False
    )

    dry = clear_folder(str(tree), dry_run=True)
    assert dry.failed == 0
    assert dry.items == 3  # a.tmp, sub, b.bin; the runtime bundle is skipped
    assert runtime.is_dir()

    stats = clear_folder(str(tree), dry_run=False)
    assert stats.failed == 0
    assert stats.items == 3
    assert (runtime / "app.tcss").exists()
    assert not (tree / "a.tmp").exists()


def test_clear_folder_skips_nested_pyinstaller_runtime(
    monkeypatch: pytest.MonkeyPatch, tree: Path
) -> None:
    runtime = tree / "sub" / "_MEI12345"
    runtime.mkdir()
    (runtime / "python312.dll").write_bytes(b"keep")
    monkeypatch.setattr(
        "filecleaner.fsops.sys._MEIPASS", str(runtime), raising=False
    )

    stats = clear_folder(str(tree), dry_run=False)

    assert (runtime / "python312.dll").exists()
    assert not (tree / "a.tmp").exists()
    assert not (tree / "sub" / "b.bin").exists()
    # The sub folder cannot be removed while the protected runtime remains.
    assert stats.failed == 1
    assert stats.items == 2


def test_clear_folder_refuses_runtime_root(
    monkeypatch: pytest.MonkeyPatch, tree: Path
) -> None:
    monkeypatch.setattr(
        "filecleaner.fsops.sys._MEIPASS", str(tree), raising=False
    )

    stats = clear_folder(str(tree), dry_run=False)

    assert stats.failed == 1
    assert stats.items == 0
    assert (tree / "a.tmp").exists()
    assert (tree / "sub" / "b.bin").exists()


def test_clear_folder_refuses_reparse_root(tree: Path, tmp_path: Path) -> None:
    link = tmp_path / "cache-link"
    _make_junction(link, tree)

    stats = clear_folder(str(link), dry_run=False)

    assert stats.failed == 1
    assert "reparse" in stats.errors[0]
    assert (tree / "a.tmp").exists()
    assert (tree / "sub" / "b.bin").exists()


def test_clear_folder_refuses_file_root(tree: Path) -> None:
    stats = clear_folder(str(tree / "a.tmp"), dry_run=False)

    assert stats.failed == 1
    assert (tree / "a.tmp").exists()


def test_enumeration_error_is_reported(monkeypatch: pytest.MonkeyPatch, tree: Path) -> None:
    real_scandir = os.scandir

    def guarded(path):
        if os.path.normcase(str(path)) == os.path.normcase(str(tree)):
            raise PermissionError(13, "Access is denied", str(path))
        return real_scandir(path)

    monkeypatch.setattr("filecleaner.fsops.os.scandir", guarded)
    stats = clear_folder(str(tree), dry_run=True)
    assert stats.failed == 1
    assert stats.items == 0
    assert "Access is denied" in stats.errors[0]
