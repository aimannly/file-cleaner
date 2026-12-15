"""Filesystem removal primitives.

Safety rules baked in here:

* reparse points (junctions/symlinks) are removed as links and never followed,
  so a junction inside a cache folder cannot redirect a delete elsewhere;
* read-only files get one chmod retry, like PowerShell's ``-Force``;
* enumeration failures are reported as failures, never as "nothing to clean".
"""

from __future__ import annotations

import os
import stat
import sys
from dataclasses import dataclass, field

_FILE_ATTRIBUTE_REPARSE_POINT = 0x400
_ERROR_LIMIT = 5


@dataclass
class RemovalStats:
    """Counts collected while measuring or removing a path."""

    items: int = 0
    bytes: int = 0
    failed: int = 0
    errors: list[str] = field(default_factory=list)

    def add_error(self, message: str) -> None:
        self.failed += 1
        if len(self.errors) < _ERROR_LIMIT:
            self.errors.append(message)

    def merge(self, other: "RemovalStats") -> None:
        self.items += other.items
        self.bytes += other.bytes
        self.failed += other.failed
        for message in other.errors:
            if len(self.errors) >= _ERROR_LIMIT:
                break
            self.errors.append(message)


def _is_reparse(stat_result: os.stat_result) -> bool:
    return bool(
        getattr(stat_result, "st_file_attributes", 0) & _FILE_ATTRIBUTE_REPARSE_POINT
    ) or stat.S_ISLNK(stat_result.st_mode)


def _lstat(path: str) -> os.stat_result:
    return os.stat(path, follow_symlinks=False)


def _describe(path: str, exc: OSError) -> str:
    return f"{path}: {exc.strerror or exc}"


def _norm_path(path: str) -> str:
    return os.path.normcase(os.path.abspath(path))


def _runtime_path() -> str | None:
    """Return the PyInstaller one-file extraction root, when running frozen."""
    runtime = getattr(sys, "_MEIPASS", None)
    return _norm_path(str(runtime)) if runtime else None


def _within(path: str, root: str) -> bool:
    return path == root or path.startswith(root + os.sep)


def _inside_runtime(path: str) -> bool:
    runtime = _runtime_path()
    return runtime is not None and _within(_norm_path(path), runtime)


def measure(path: str) -> RemovalStats:
    """Count entries and bytes under *path* without following reparse points."""
    stats = RemovalStats()
    try:
        info = _lstat(path)
    except OSError as exc:
        stats.add_error(_describe(path, exc))
        return stats

    stats.items += 1
    if _is_reparse(info) or not stat.S_ISDIR(info.st_mode):
        if not _is_reparse(info):
            stats.bytes += info.st_size
        return stats

    try:
        with os.scandir(path) as entries:
            children = list(entries)
    except OSError as exc:
        stats.add_error(_describe(path, exc))
        return stats

    for entry in children:
        stats.merge(measure(entry.path))
    return stats


def remove(path: str, dry_run: bool) -> RemovalStats:
    """Remove *path* (recursively) or, in dry-run, measure what would go."""
    if _inside_runtime(path):
        stats = RemovalStats()
        stats.add_error(f"{path}: refusing to delete the running application bundle")
        return stats
    if dry_run:
        return measure(path)

    stats = RemovalStats()
    try:
        info = _lstat(path)
    except FileNotFoundError:
        stats.items = 0
        return stats
    except OSError as exc:
        stats.add_error(_describe(path, exc))
        return stats

    if _is_reparse(info) or not stat.S_ISDIR(info.st_mode):
        size = 0 if _is_reparse(info) else info.st_size
        try:
            _remove_link_or_file(path, is_dir=stat.S_ISDIR(info.st_mode))
        except OSError as exc:
            stats.add_error(_describe(path, exc))
            return stats
        stats.items = 1
        stats.bytes = size
        return stats

    try:
        with os.scandir(path) as entries:
            children = list(entries)
    except OSError as exc:
        stats.add_error(_describe(path, exc))
        return stats

    for entry in children:
        stats.merge(remove(entry.path, dry_run=False))

    try:
        _force_rmdir(path)
    except OSError as exc:
        stats.add_error(_describe(path, exc))
        return stats
    stats.items += 1
    return stats


def clear_folder(path: str, dry_run: bool) -> RemovalStats:
    """Delete the contents of *path*, keeping the folder itself."""
    stats = RemovalStats()
    try:
        info = _lstat(path)
    except OSError as exc:
        stats.add_error(_describe(path, exc))
        return stats
    if _is_reparse(info):
        stats.add_error(f"{path}: refusing to clear a reparse point")
        return stats
    if not stat.S_ISDIR(info.st_mode):
        stats.add_error(f"{path}: refusing to clear a non-directory")
        return stats
    if _inside_runtime(path):
        stats.add_error(f"{path}: refusing to clear the running application bundle")
        return stats

    try:
        with os.scandir(path) as entries:
            children = list(entries)
    except OSError as exc:
        stats.add_error(_describe(path, exc))
        return stats

    runtime = _runtime_path()
    for entry in children:
        if runtime is not None and _within(_norm_path(entry.path), runtime):
            continue
        stats.merge(remove(entry.path, dry_run=dry_run))
    return stats


def _remove_link_or_file(path: str, is_dir: bool) -> None:
    try:
        if is_dir:
            os.rmdir(path)
        else:
            os.unlink(path)
    except PermissionError:
        os.chmod(path, stat.S_IWRITE)
        if is_dir:
            os.rmdir(path)
        else:
            os.unlink(path)


def _force_rmdir(path: str) -> None:
    try:
        os.rmdir(path)
    except PermissionError:
        os.chmod(path, stat.S_IWRITE)
        os.rmdir(path)
