"""Read-only disk space inspection.

The UI injects a provider with the same signature as :func:`read_disk_space`
so tests never depend on the real disk. Failures raise :class:`OSError` so
callers can show the real reason instead of a fake number.
"""

from __future__ import annotations

import os
import shutil
from dataclasses import dataclass


@dataclass(frozen=True)
class DiskSpace:
    """Disk usage snapshot for one drive."""

    total: int
    free: int
    used: int
    drive: str


def system_drive_root() -> str:
    """Root of the drive Windows is installed on (``C:\\`` by default)."""
    drive = os.environ.get("SystemDrive", "C:")
    return drive if drive.endswith(("\\", "/")) else drive + "\\"


def drive_root(path: str | os.PathLike[str]) -> str | None:
    """Drive root for *path* (``D:\\`` for ``D:\\Scratch``), or ``None``."""
    drive = os.path.splitdrive(os.fspath(path))[0]
    if not drive:
        return None
    return drive if drive.endswith(("\\", "/")) else drive + "\\"


def drive_label(root: str) -> str:
    """Short label such as ``C:`` for a drive root."""
    label = root.rstrip("\\/")
    return label or root


def read_disk_space(path: str | os.PathLike[str] | None = None) -> DiskSpace:
    """Read disk usage for *path* (default: the system drive).

    Raises :class:`OSError` when the drive or path cannot be inspected.
    """
    target = os.fspath(path) if path is not None else system_drive_root()
    usage = shutil.disk_usage(target)
    drive = os.path.splitdrive(os.path.abspath(target))[0] or target
    return DiskSpace(
        total=usage.total,
        free=usage.free,
        used=usage.used,
        drive=drive_label(drive),
    )
