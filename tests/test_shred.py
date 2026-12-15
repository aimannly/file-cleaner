from __future__ import annotations

import os
import stat
from pathlib import Path

import pytest

from filecleaner.shred import overwrite_file, shred_tree

WINDOWS_ONLY = pytest.mark.skipif(os.name != "nt", reason="Windows file attributes")


def test_overwrite_file_replaces_content_and_keeps_size(tmp_path: Path) -> None:
    target = tmp_path / "secret.bin"
    original = b"\x00" * 4096
    target.write_bytes(original)

    size = overwrite_file(str(target), passes=1)

    assert size == len(original)
    assert target.stat().st_size == len(original)
    assert target.read_bytes() != original


def test_overwrite_file_rejects_zero_passes(tmp_path: Path) -> None:
    target = tmp_path / "file.bin"
    target.write_bytes(b"data")

    with pytest.raises(ValueError, match="at least 1"):
        overwrite_file(str(target), passes=0)


def test_overwrite_file_rejects_directories(tmp_path: Path) -> None:
    with pytest.raises(ValueError, match="not a regular file"):
        overwrite_file(str(tmp_path), passes=1)


def test_shred_tree_removes_nested_files_and_directories(tmp_path: Path) -> None:
    root = tmp_path / "leftovers"
    nested = root / "sub"
    nested.mkdir(parents=True)
    (root / "a.bin").write_bytes(b"a" * 10)
    (nested / "b.bin").write_bytes(b"b" * 20)

    stats = shred_tree(str(root), passes=2)

    assert not root.exists()
    assert stats.failed == 0
    assert stats.items == 4  # a.bin, sub, b.bin, root
    assert stats.bytes == 30


def test_shred_tree_missing_path_is_not_a_failure(tmp_path: Path) -> None:
    stats = shred_tree(str(tmp_path / "missing"), passes=1)

    assert stats.items == 0
    assert stats.failed == 0


def test_shred_tree_does_not_follow_links(tmp_path: Path) -> None:
    target = tmp_path / "outside.bin"
    target.write_bytes(b"keep me")
    root = tmp_path / "tree"
    root.mkdir()
    link = root / "link.bin"
    try:
        link.symlink_to(target)
    except (OSError, NotImplementedError):
        pytest.skip("symlink creation is not available")

    stats = shred_tree(str(root), passes=1)

    assert not root.exists()
    assert target.read_bytes() == b"keep me"
    assert stats.failed == 0


@WINDOWS_ONLY
def test_shred_tree_handles_read_only_file(tmp_path: Path) -> None:
    root = tmp_path / "readonly"
    root.mkdir()
    target = root / "locked.bin"
    target.write_bytes(b"x" * 8)
    os.chmod(target, stat.S_IREAD)

    stats = shred_tree(str(root), passes=1)

    assert not root.exists()
    assert stats.failed == 0
