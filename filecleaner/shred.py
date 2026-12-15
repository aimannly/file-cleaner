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

from .fsops import (
    RemovalStats,
    _describe,
    _force_rmdir,
    _is_reparse,
    _remove_link_or_file,
)

DEFAULT_SHRED_PASSES = 3
_CHUNK_SIZE = 1024 * 1024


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
    stack: list[tuple[str, bool]] = [(path, False)]
    while stack:
        current, expanded = stack.pop()
        try:
            info = os.stat(current, follow_symlinks=False)
        except FileNotFoundError:
            continue
        except OSError as exc:
            stats.add_error(_describe(current, exc))
            continue

        if _is_reparse(info) or not stat.S_ISDIR(info.st_mode):
            if _is_reparse(info):
                _remove_link(current, is_dir=stat.S_ISDIR(info.st_mode), stats=stats)
                continue
            if not stat.S_ISREG(info.st_mode):
                stats.add_error(f"{current}: unsupported file type")
                continue
            try:
                size = overwrite_file(current, passes)
                os.unlink(current)
            except OSError as exc:
                stats.add_error(_describe(current, exc))
                continue
            stats.items += 1
            stats.bytes += size
            continue

        if expanded:
            try:
                _force_rmdir(current)
            except OSError as exc:
                stats.add_error(_describe(current, exc))
                continue
            stats.items += 1
            continue

        try:
            with os.scandir(current) as entries:
                children = list(entries)
        except OSError as exc:
            stats.add_error(_describe(current, exc))
            continue
        stack.append((current, True))
        stack.extend((entry.path, False) for entry in children)


def _remove_link(path: str, *, is_dir: bool, stats: RemovalStats) -> None:
    """Remove a reparse point; retries once after clearing read-only."""
    try:
        _remove_link_or_file(path, is_dir)
    except OSError as exc:
        stats.add_error(_describe(path, exc))
        return
    stats.items += 1
