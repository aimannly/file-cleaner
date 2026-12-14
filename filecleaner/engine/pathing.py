"""Path pattern resolution shared by filesystem and shell-cache handlers."""

from __future__ import annotations

import glob
import os
from typing import Iterable


def resolve_pattern(pattern: str) -> list[str]:
    """Expand environment variables and glob wildcards; empty when nothing matches."""
    expanded = os.path.expandvars(pattern.strip())
    if not expanded:
        return []
    if glob.has_magic(expanded):
        return sorted(glob.glob(expanded, include_hidden=True))
    return [expanded] if os.path.lexists(expanded) else []


def dedupe(paths: Iterable[str]) -> list[str]:
    """Drop duplicates and normalize separators, preserving order."""
    seen: set[str] = set()
    unique: list[str] = []
    for path in paths:
        key = os.path.normcase(os.path.normpath(path))
        if key in seen:
            continue
        seen.add(key)
        unique.append(os.path.normpath(path))
    return unique
