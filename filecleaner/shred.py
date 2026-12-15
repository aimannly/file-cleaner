"""Best-effort file shredding for leftover cleanup.

Each regular file is overwritten with random bytes for the requested number of
passes, flushed to the OS, and only then deleted. This is not a guarantee:
SSDs, copy-on-write filesystems, journaling, and controller caches can keep old
blocks. The UI states this limitation instead of promising physical erasure.

Reparse points are removed as links and never followed, matching
:mod:`filecleaner.fsops`. A file whose overwrite fails is left in place and the
failure is reported.
"""

from __future__ import annotations

import os
import stat

from .fsops import RemovalStats

DEFAULT_SHRED_PASSES = 3
_CHUNK_SIZE = 1024 * 1024
_FILE_ATTRIBUTE_REPARSE_POINT = 0x400


def _is_reparse(info: os.stat_result) -> bool:
    return bool(
        getattr(info, "st_file_attributes", 0) & _FILE_ATTRIBUTE_REPARSE_POINT
    ) or stat.S_ISLNK(info.st_mode)


def _describe(path: str, exc: OSError) -> str:
    return f"{path}: {exc.strerror or exc}"


def overwrite_file(path: str, passes: int = DEFAULT_SHRED_PASSES) -> int:
    """Overwrite *path* in place *passes* times and return its byte size."""
    if passes < 1:
        raise ValueError("shred passes must be at least 1")

    info = os.stat(path, follow_symlinks=False)
    if not stat.S_ISREG(info.st_mode):
        raise ValueError(f"not a regular file: {path}")
    size = info.st_size
    if size == 0:
        return 0

    try:
        handle = open(path, "r+b", buffering=0)
    except PermissionError:
        os.chmod(path, stat.S_IWRITE)
        handle = open(path, "r+b", buffering=0)

    with handle:
        for _ in range(passes):
            handle.seek(0)
            remaining = size
            while remaining:
                block = os.urandom(min(_CHUNK_SIZE, remaining))
                written = handle.write(block)
                if written != len(block):
                    raise OSError(f"{path}: short write")
                remaining -= written
            handle.flush()
            os.fsync(handle.fileno())
    return size


def shred_tree(path: str, passes: int = DEFAULT_SHRED_PASSES) -> RemovalStats:
    """Shred every regular file under *path*, then remove the tree."""
    stats = RemovalStats()
    _shred(path, passes, stats)
    return stats


def _shred(path: str, passes: int, stats: RemovalStats) -> None:
    try:
        info = os.stat(path, follow_symlinks=False)
    except FileNotFoundError:
        return
    except OSError as exc:
        stats.add_error(_describe(path, exc))
        return

    if _is_reparse(info) or not stat.S_ISDIR(info.st_mode):
        if _is_reparse(info):
            _remove_link(path, is_dir=stat.S_ISDIR(info.st_mode), stats=stats)
            return
        if not stat.S_ISREG(info.st_mode):
            stats.add_error(f"{path}: unsupported file type")
            return
        try:
            size = overwrite_file(path, passes)
            os.unlink(path)
        except OSError as exc:
            stats.add_error(_describe(path, exc))
            return
        stats.items += 1
        stats.bytes += size
        return

    try:
        with os.scandir(path) as entries:
            children = list(entries)
    except OSError as exc:
        stats.add_error(_describe(path, exc))
        return

    for entry in children:
        _shred(entry.path, passes, stats)

    try:
        _force_rmdir(path)
    except OSError as exc:
        stats.add_error(_describe(path, exc))
        return
    stats.items += 1


def _remove_link(path: str, *, is_dir: bool, stats: RemovalStats) -> None:
    try:
        if is_dir:
            os.rmdir(path)
        else:
            os.unlink(path)
    except OSError as exc:
        stats.add_error(_describe(path, exc))
        return
    stats.items += 1


def _force_rmdir(path: str) -> None:
    try:
        os.rmdir(path)
    except PermissionError:
        os.chmod(path, stat.S_IWRITE)
        os.rmdir(path)
