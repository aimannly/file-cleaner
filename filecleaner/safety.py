"""Path validation for cleanup targets.

Pure validation: nothing here deletes, creates, or modifies files. Failures are
returned as localization keys (``err_*``) so the UI can render them in the
active language.

Two validation entry points exist because the catalog and the custom-folder
picker have different trust levels:

* :func:`check_custom_folder` handles free text typed by the user and is strict:
  no wildcards, no relative paths, no UNC, nothing inside protected system or
  profile folders.
* :func:`check_catalog_target` handles paths that ship inside reviewed catalog
  data. It allows wildcards and paths under ``%SystemRoot%`` (for example
  ``%SystemRoot%\\Prefetch``) but still rejects drive roots, protected profile
  folders, traversal, and reparse-point chains.
"""

from __future__ import annotations

import os
import re
import sys
from dataclasses import dataclass

_FILE_ATTRIBUTE_REPARSE_POINT = 0x400
# Shared by every module that validates user- or registry-supplied names.
CONTROL_CHARS = re.compile(r"[\x00-\x1f]")
_WILDCARD_CHARS = re.compile(r"[*?]")
_TRAVERSAL = re.compile(r"(^|[\\/])\.\.([\\/]|$)")
# Profile folders protected as exact Custom Folder targets; their subfolders
# (for example ``Downloads\cache``) stay allowed because ``_protected_reason``
# compares exact paths for ``profile_dirs()``. Leftover validation treats these
# subtrees as fully off-limits (see ``check_leftover_path``).
_PROFILE_TREES = (
    "Desktop",
    "Documents",
    "Downloads",
    "Pictures",
    "Videos",
    "Music",
    "OneDrive",
    "Favorites",
    "Saved Games",
    "Searches",
    "Links",
    "Contacts",
)

# AppData roots are only protected exactly (their subfolders are targetable),
# unlike ``_PROFILE_TREES``, so they live in their own tuple.
_APPDATA_TREES = (
    "AppData",
    os.path.join("AppData", "Local"),
    os.path.join("AppData", "Roaming"),
    os.path.join("AppData", "LocalLow"),
)

_PROFILE_SUBDIRS = _PROFILE_TREES + _APPDATA_TREES


@dataclass(frozen=True)
class PathCheck:
    """Result of a path validation.

    ``error_key`` is ``None`` on success. ``error_args`` feeds the ``{0}``
    placeholders of the localized message.
    """

    path: str | None = None
    error_key: str | None = None
    error_args: tuple[str, ...] = ()

    @property
    def ok(self) -> bool:
        return self.error_key is None


def _failure(key: str, *args: str) -> PathCheck:
    return PathCheck(error_key=key, error_args=args)


def path_key(path: str) -> str:
    """Case- and separator-insensitive comparison key for a filesystem path."""
    return os.path.normcase(os.path.normpath(path))


def _key(path: str) -> str:
    return path_key(path).rstrip("\\")


def same_or_under(path: str, root: str) -> bool:
    """True when *path* equals *root* or lives inside it (case-insensitive)."""
    left, right = _key(path), _key(root)
    return left == right or left.startswith(right + "\\")


def is_drive_root(path: str) -> bool:
    drive, tail = os.path.splitdrive(os.path.normpath(path))
    return bool(drive) and tail in ("", "\\")


def _is_reparse_point(path: str) -> bool:
    try:
        stat = os.stat(path, follow_symlinks=False)
    except OSError:
        return False
    return bool(getattr(stat, "st_file_attributes", 0) & _FILE_ATTRIBUTE_REPARSE_POINT)


def chain_contains_reparse(path: str) -> bool:
    """True when *path* or any parent below the drive root is a reparse point."""
    current = os.path.normpath(path)
    root = os.path.splitdrive(current)[0] + os.sep
    while True:
        if _key(current) == _key(root):
            return False
        if _is_reparse_point(current):
            return True
        parent = os.path.dirname(current)
        if not parent or _key(parent) == _key(current):
            return False
        current = parent


def system_roots() -> tuple[str, ...]:
    """Protected system directories (their whole subtree is off-limits to custom folders)."""
    names = ("SystemRoot", "ProgramFiles", "ProgramFiles(x86)", "ProgramData")
    roots = (os.environ.get(name) for name in names)
    return tuple(os.path.normpath(root) for root in roots if root)


def profile_dirs() -> tuple[str, ...]:
    """User profile folders that may never be a cleanup target themselves."""
    home = os.environ.get("USERPROFILE")
    if not home:
        return ()
    home = os.path.normpath(home)
    users_root = os.path.dirname(home)
    candidates = [home, users_root]
    if users_root:
        candidates.append(os.path.join(users_root, "Public"))
        candidates.append(os.path.join(users_root, "Default"))
    candidates.extend(os.path.join(home, name) for name in _PROFILE_SUBDIRS)
    return tuple(candidates)


def _protected_reason(full_path: str) -> PathCheck | None:
    """Return a failure for drive roots, system roots, and profile folders."""
    if is_drive_root(full_path):
        return _failure("err_root_drive")
    for root in system_roots():
        if same_or_under(full_path, root):
            return _failure("err_system_path_fmt", root)
    target = _key(full_path)
    for item in profile_dirs():
        if target == _key(item):
            return _failure("err_profile_path_fmt", item)
    return None


def _exact_protected(full_path: str) -> PathCheck | None:
    """Reject a protected root itself but allow its subfolders.

    Used for leftover paths: ``%ProgramFiles%\\Vendor\\App`` is a legitimate
    install folder, while ``%ProgramFiles%`` itself must never be deleted.
    """
    target = _key(full_path)
    for root in system_roots():
        if target == _key(root):
            return _failure("err_system_path_fmt", root)
    for item in profile_dirs():
        if target == _key(item):
            return _failure("err_profile_path_fmt", item)
    return None


def _shared_tree_roots() -> tuple[str, ...]:
    """System-managed or shared trees that must never be deleted as leftovers."""
    roots: list[str] = []
    for name in ("ProgramFiles", "ProgramFiles(x86)"):
        base = os.environ.get(name)
        if not base:
            continue
        roots.append(os.path.join(base, "Common Files"))
        roots.append(os.path.join(base, "WindowsApps"))
    programdata = os.environ.get("ProgramData")
    if programdata:
        roots.append(os.path.join(programdata, "Package Cache"))
    home = os.environ.get("USERPROFILE")
    if home:
        roots.append(os.path.join(home, "AppData", "Local", "Packages"))
        roots.append(os.path.join(home, "AppData", "Local", "Package Cache"))
    return tuple(os.path.normpath(root) for root in roots if root)


def _temp_root(full_path: str) -> str | None:
    """Return the temp root when *full_path* is exactly it, else ``None``.

    Only the root is rejected: an installer running from ``%TEMP%`` must not
    offer the whole temp folder, while a specific subfolder is just another
    path and stays subject to the normal checks.
    """
    candidates = [os.environ.get("TEMP"), os.environ.get("TMP")]
    home = os.environ.get("USERPROFILE")
    if home:
        candidates.append(os.path.join(home, "AppData", "Local", "Temp"))
    target = _key(full_path)
    for value in candidates:
        if value and target == _key(os.path.normpath(value)):
            return os.path.normpath(value)
    return None


def _shared_reason(full_path: str) -> PathCheck | None:
    for root in _shared_tree_roots():
        if same_or_under(full_path, root):
            return _failure("err_leftover_shared_fmt", root)
    home = os.environ.get("USERPROFILE")
    if home:
        home = os.path.normpath(home)
        users_root = os.path.dirname(home)
        if (
            users_root
            and same_or_under(full_path, users_root)
            and not same_or_under(full_path, home)
        ):
            return _failure("err_leftover_other_profile_fmt", full_path)
    temp = _temp_root(full_path)
    if temp is not None:
        return _failure("err_leftover_temp_fmt", temp)
    return None


def _expand(text: str) -> str:
    return os.path.expandvars(text)


def _absolute_checks(expanded: str) -> PathCheck | None:
    if _TRAVERSAL.search(expanded):
        return _failure("err_path_traversal")
    if not os.path.isabs(expanded):
        return _failure("err_path_relative")
    if expanded.startswith("\\\\"):
        return _failure("err_path_unc")
    return None


def folder_depth(path: str) -> int:
    """Count path components below the drive root (``D:\\Temp`` is depth 1)."""
    _, tail = os.path.splitdrive(os.path.normpath(path))
    return sum(1 for part in tail.split(os.sep) if part)


def check_custom_folder(raw: str) -> PathCheck:
    """Validate a folder typed by the user for the custom-folder list."""
    text = (raw or "").strip().strip('"').strip()
    if not text:
        return _failure("err_path_empty")
    if CONTROL_CHARS.search(text):
        return _failure("err_path_control")

    expanded = _expand(text)
    if _WILDCARD_CHARS.search(expanded):
        return _failure("err_path_wildcard")
    failure = _absolute_checks(expanded)
    if failure is not None:
        return failure

    try:
        full = os.path.normpath(expanded)
    except OSError as exc:
        return _failure("err_path_invalid_fmt", str(exc))

    failure = _protected_reason(full)
    if failure is not None:
        return failure

    if not os.path.isdir(full):
        return _failure("err_path_not_found_fmt", full)
    if chain_contains_reparse(full):
        return _failure("err_path_reparse")
    return PathCheck(path=full)


def check_catalog_target(raw: str) -> PathCheck:
    """Validate a catalog path (wildcards allowed, system subtrees allowed)."""
    text = (raw or "").strip()
    if not text:
        return _failure("err_path_empty")

    expanded = _expand(text)
    failure = _absolute_checks(expanded)
    if failure is not None:
        return failure

    try:
        full = os.path.normpath(expanded)
    except OSError as exc:
        return _failure("err_path_invalid_fmt", str(exc))

    if is_drive_root(full):
        return _failure("err_root_drive")
    target = _key(full)
    for root in system_roots():
        if target == _key(root):
            return _failure("err_system_path_fmt", root)
    for item in profile_dirs():
        if target == _key(item):
            return _failure("err_profile_path_fmt", item)
    if chain_contains_reparse(full):
        return _failure("err_path_reparse")
    return PathCheck(path=full)


def check_existing_directory(raw: str) -> PathCheck:
    """Lighter check used for output locations such as the log folder."""
    text = (raw or "").strip().strip('"').strip()
    if not text:
        return _failure("err_folder_empty")

    expanded = _expand(text)
    if not os.path.isabs(expanded):
        return _failure("err_absolute_required")
    try:
        full = os.path.normpath(expanded)
    except OSError as exc:
        return _failure("err_path_invalid_fmt", str(exc))
    if not os.path.isdir(full):
        return _failure("err_folder_not_found_fmt", full)
    return PathCheck(path=full)


def _own_executable_inside(path: str) -> bool:
    executable = sys.executable
    if not executable:
        return False
    return same_or_under(executable, path)


def check_leftover_path(raw: str) -> PathCheck:
    """Validate an install folder proposed as an uninstall leftover.

    Unlike :func:`check_custom_folder`, subfolders of ``Program Files`` and
    ``AppData`` are allowed because installers legitimately place programs
    there. Drive roots, system roots themselves, the whole ``%SystemRoot%``
    tree, sensitive profile folders, reparse chains, and any folder containing
    the running File Cleaner executable are rejected.
    """
    text = (raw or "").strip().strip('"').strip()
    if not text:
        return _failure("err_path_empty")
    if CONTROL_CHARS.search(text):
        return _failure("err_path_control")

    expanded = _expand(text)
    if _WILDCARD_CHARS.search(expanded):
        return _failure("err_path_wildcard")
    failure = _absolute_checks(expanded)
    if failure is not None:
        return failure

    try:
        full = os.path.normpath(expanded)
    except OSError as exc:
        return _failure("err_path_invalid_fmt", str(exc))

    if is_drive_root(full):
        return _failure("err_root_drive")
    failure = _exact_protected(full)
    if failure is not None:
        return failure

    windows = os.environ.get("SystemRoot")
    if windows and same_or_under(full, windows):
        return _failure("err_leftover_windows_fmt", os.path.normpath(windows))

    home = os.environ.get("USERPROFILE")
    if home:
        home = os.path.normpath(home)
        for name in _PROFILE_TREES:
            root = os.path.join(home, name)
            if same_or_under(full, root):
                return _failure("err_leftover_profile_fmt", root)
        for name in _APPDATA_TREES:
            root = os.path.join(home, name)
            if _key(full) == _key(root):
                return _failure("err_leftover_profile_fmt", root)

    if _own_executable_inside(full):
        return _failure("err_leftover_own_app")
    failure = _shared_reason(full)
    if failure is not None:
        return failure
    if chain_contains_reparse(full):
        return _failure("err_path_reparse")
    return PathCheck(path=full)
