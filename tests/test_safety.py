from __future__ import annotations

import os
import subprocess
from pathlib import Path

import pytest

from filecleaner import safety
from filecleaner.safety import (
    PathCheck,
    chain_contains_reparse,
    check_catalog_target,
    check_custom_folder,
    check_existing_directory,
    folder_depth,
    is_drive_root,
    same_or_under,
)

WINDOWS_ONLY = pytest.mark.skipif(os.name != "nt", reason="Windows path semantics")


@pytest.fixture()
def fake_profile(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> Path:
    """Point USERPROFILE at a disposable tree so protected paths are testable."""
    profile = tmp_path / "Users" / "tester"
    for name in ("Desktop", "Documents", "Downloads", "AppData", "AppData/Local"):
        (profile / name).mkdir(parents=True)
    monkeypatch.setenv("USERPROFILE", str(profile))
    return profile


def _make_junction(link: Path, target: Path) -> None:
    result = subprocess.run(
        ["cmd", "/c", "mklink", "/J", str(link), str(target)],
        capture_output=True,
        text=True,
    )
    if result.returncode != 0:
        pytest.skip(f"cannot create junction: {result.stderr.strip() or result.stdout.strip()}")


@WINDOWS_ONLY
def test_custom_folder_rejects_empty_and_blank() -> None:
    assert check_custom_folder("").error_key == "err_path_empty"
    assert check_custom_folder("   ").error_key == "err_path_empty"
    assert check_custom_folder('""').error_key == "err_path_empty"


@WINDOWS_ONLY
def test_custom_folder_strips_surrounding_quotes(tmp_path: Path) -> None:
    check = check_custom_folder(f'  "{tmp_path}"  ')
    assert check.ok, check.error_key
    assert check.path == str(tmp_path)


@WINDOWS_ONLY
@pytest.mark.parametrize("raw", ["C:\\bad\x01path", "C:\\bad\npath"])
def test_custom_folder_rejects_control_characters(raw: str) -> None:
    assert check_custom_folder(raw).error_key == "err_path_control"


@WINDOWS_ONLY
def test_custom_folder_rejects_wildcards(tmp_path: Path) -> None:
    assert check_custom_folder(str(tmp_path / "*")).error_key == "err_path_wildcard"
    assert check_custom_folder(str(tmp_path / "ca?he")).error_key == "err_path_wildcard"


@WINDOWS_ONLY
@pytest.mark.parametrize("raw", ["C:\\Temp\\..\\Windows", "..\\Temp"])
def test_custom_folder_rejects_traversal(raw: str) -> None:
    assert check_custom_folder(raw).error_key == "err_path_traversal"


@WINDOWS_ONLY
def test_custom_folder_rejects_relative_and_unc() -> None:
    assert check_custom_folder("Temp").error_key == "err_path_relative"
    assert check_custom_folder("\\\\server\\share").error_key == "err_path_unc"


@WINDOWS_ONLY
def test_custom_folder_rejects_drive_root() -> None:
    assert check_custom_folder(f"{os.environ['SystemDrive']}\\").error_key == "err_root_drive"


@WINDOWS_ONLY
def test_custom_folder_rejects_system_roots(fake_profile: Path) -> None:
    for root in safety.system_roots():
        check = check_custom_folder(str(Path(root) / "SomethingElse"))
        assert check.error_key == "err_system_path_fmt"
        assert check.error_args == (root,)


@WINDOWS_ONLY
def test_custom_folder_rejects_profile_folders(fake_profile: Path) -> None:
    for name in ("", "Desktop", "Documents", "AppData", "AppData/Local"):
        check = check_custom_folder(str(fake_profile / name) if name else str(fake_profile))
        assert check.error_key == "err_profile_path_fmt", name


@WINDOWS_ONLY
def test_custom_folder_requires_existing_directory(fake_profile: Path, tmp_path: Path) -> None:
    missing = tmp_path / "nope"
    check = check_custom_folder(str(missing))
    assert check.error_key == "err_path_not_found_fmt"
    assert check.error_args == (str(missing),)

    file_path = tmp_path / "file.txt"
    file_path.write_text("x", encoding="utf-8")
    assert check_custom_folder(str(file_path)).error_key == "err_path_not_found_fmt"


@WINDOWS_ONLY
def test_custom_folder_accepts_plain_directory(fake_profile: Path, tmp_path: Path) -> None:
    allowed = fake_profile / "Downloads" / "cache"
    allowed.mkdir()
    check = check_custom_folder(str(allowed))
    assert check.ok, check.error_key
    assert check.path == str(allowed)


@WINDOWS_ONLY
def test_custom_folder_rejects_junction_chain(fake_profile: Path, tmp_path: Path) -> None:
    target = tmp_path / "real"
    target.mkdir()
    junction = fake_profile / "Downloads" / "link"
    _make_junction(junction, target)
    nested = junction / "child"
    nested.mkdir()

    assert chain_contains_reparse(str(junction))
    assert chain_contains_reparse(str(nested))
    assert check_custom_folder(str(nested)).error_key == "err_path_reparse"


@WINDOWS_ONLY
def test_catalog_target_allows_wildcards_and_system_subtrees(tmp_path: Path) -> None:
    check = check_catalog_target(str(tmp_path / "*.chk"))
    assert check.ok, check.error_key
    assert check.path == os.path.normpath(str(tmp_path / "*.chk"))


@WINDOWS_ONLY
def test_catalog_target_rejects_drive_root_and_traversal(fake_profile: Path) -> None:
    assert check_catalog_target(f"{os.environ['SystemDrive']}\\").error_key == "err_root_drive"
    assert check_catalog_target("C:\\Temp\\..\\Windows").error_key == "err_path_traversal"
    assert check_catalog_target("Temp").error_key == "err_path_relative"
    assert check_catalog_target("\\\\server\\share").error_key == "err_path_unc"


@WINDOWS_ONLY
def test_catalog_target_rejects_protected_profile_dirs(fake_profile: Path) -> None:
    assert check_catalog_target(str(fake_profile / "Documents")).error_key == "err_profile_path_fmt"
    assert check_catalog_target(str(fake_profile)).error_key == "err_profile_path_fmt"


@WINDOWS_ONLY
def test_catalog_target_rejects_system_roots_but_allows_subfolders() -> None:
    for root in safety.system_roots():
        assert check_catalog_target(root).error_key == "err_system_path_fmt"
        assert check_catalog_target(root + os.sep).error_key == "err_system_path_fmt"
        subfolder = check_catalog_target(os.path.join(root, "Subfolder"))
        assert subfolder.ok, subfolder.error_key


@WINDOWS_ONLY
def test_catalog_target_missing_path_is_not_an_error(tmp_path: Path) -> None:
    check = check_catalog_target(str(tmp_path / "absent"))
    assert check.ok, check.error_key


@WINDOWS_ONLY
def test_catalog_target_expands_environment_variables(
    fake_profile: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    cache = fake_profile / "AppData" / "Local" / "Signed"
    cache.mkdir()
    monkeypatch.setenv("FC_TEST_CACHE", str(cache))
    check = check_catalog_target("%FC_TEST_CACHE%\\sub")
    assert check.ok, check.error_key
    assert check.path == os.path.normpath(str(cache / "sub"))


@WINDOWS_ONLY
def test_existing_directory_checks(fake_profile: Path, tmp_path: Path) -> None:
    assert check_existing_directory("").error_key == "err_folder_empty"
    assert check_existing_directory("relative").error_key == "err_absolute_required"
    assert check_existing_directory(str(tmp_path / "nope")).error_key == "err_folder_not_found_fmt"

    logs = fake_profile / "Downloads" / "logs"
    logs.mkdir()
    check = check_existing_directory(str(logs))
    assert check.ok, check.error_key
    assert check.path == str(logs)


@WINDOWS_ONLY
def test_same_or_under_is_case_insensitive_and_segment_aware() -> None:
    assert same_or_under("C:\\Temp\\Sub", "C:\\Temp")
    assert same_or_under("C:\\Temp", "c:\\temp")
    assert not same_or_under("C:\\Temporary", "C:\\Temp")
    assert not same_or_under("C:\\", "C:\\Temp")


@WINDOWS_ONLY
def test_is_drive_root() -> None:
    assert is_drive_root("C:\\")
    assert is_drive_root("c:")
    assert not is_drive_root("C:\\Temp")


@WINDOWS_ONLY
def test_folder_depth_counts_components_below_drive() -> None:
    assert folder_depth("C:\\") == 0
    assert folder_depth("C:\\Temp") == 1
    assert folder_depth("C:\\Temp\\App") == 2
    assert folder_depth("C:\\Temp\\App\\") == 2
    assert folder_depth("D:\\A\\B\\C") == 3


def test_path_check_defaults_to_success() -> None:
    assert PathCheck().ok
    failure = PathCheck(error_key="err_path_empty")
    assert not failure.ok
    assert failure.error_args == ()
