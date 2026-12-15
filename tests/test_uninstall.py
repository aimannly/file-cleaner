from __future__ import annotations

import pytest

from filecleaner.system import AppxEntry, AppxScan, UninstallEntry, UninstallScan
from filecleaner.uninstall import (
    CommandParseError,
    InstalledProgram,
    UninstallError,
    enum_programs,
    parse_command,
    plan_uninstall,
    split_command_line,
)
from tests.support import FakeSystem


def _entry(
    key: str,
    values: dict[str, object],
    *,
    arch: str = "64",
    hive: str = "HKLM",
) -> UninstallEntry:
    return UninstallEntry(key=key, hive=hive, arch=arch, values=values)


def test_split_command_line_handles_quoted_path_with_spaces() -> None:
    parts = split_command_line(r'"C:\Program Files\Alpha\unins000.exe" /S')

    assert parts == (r"C:\Program Files\Alpha\unins000.exe", "/S")


def test_split_command_line_keeps_backslashes_before_quotes() -> None:
    parts = split_command_line(r'"C:\Alpha\\" /S')

    assert parts == ("C:\\Alpha\\", "/S")


def test_split_command_line_collapses_doubled_quotes() -> None:
    assert split_command_line('"a""b"') == ('a"b',)


def test_split_command_line_keeps_trailing_backslash() -> None:
    assert split_command_line("C:\\Alpha\\") == ("C:\\Alpha\\",)


def test_split_command_line_empty_input() -> None:
    assert split_command_line("   ") == ()


def test_split_command_line_rejects_control_characters() -> None:
    with pytest.raises(CommandParseError):
        split_command_line("cmd.exe\r\n/S")


def test_split_command_line_rejects_unbalanced_quote() -> None:
    with pytest.raises(CommandParseError):
        split_command_line('"C:\\Alpha')


def test_parse_command_returns_none_for_empty_string() -> None:
    assert parse_command("") is None
    assert parse_command(None) is None


def test_parse_command_splits_file_and_args() -> None:
    spec = parse_command('msiexec.exe /x {11111111-1111-1111-1111-111111111111}')

    assert spec is not None
    assert spec.file == "msiexec.exe"
    assert spec.args == ("/x", "{11111111-1111-1111-1111-111111111111}")


def test_enum_programs_merges_registry_and_appx_sorted() -> None:
    fake = FakeSystem()
    fake.elevated = True
    fake.uninstall_scan = UninstallScan(
        entries=(
            _entry(
                r"HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\{222}",
                {
                    "DisplayName": "Zeta Tool",
                    "Publisher": "Zeta",
                    "DisplayVersion": "2.0",
                    "EstimatedSize": 4096,
                },
            ),
            _entry(
                r"HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\{111}",
                {
                    "DisplayName": "alpha app",
                    "Publisher": "Alpha",
                    "InstallLocation": '"C:\\Program Files\\Alpha"',
                    "UninstallString": '"C:\\Program Files\\Alpha\\unins000.exe" /S',
                    "QuietUninstallString": '"C:\\Program Files\\Alpha\\unins000.exe" /S /Q',
                    "EstimatedSize": "1024",
                },
                arch="32",
                hive="HKCU",
            ),
            _entry(
                r"HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\{333}",
                {"Publisher": "No display name"},
            ),
        ),
        warnings=("HKLM: access denied",),
    )
    fake.appx_scan = AppxScan(
        entries=(
            AppxEntry(
                name="Microsoft.Beta",
                package_full_name="Microsoft.Beta_1.0_x64__abc",
                version="1.0.0.0",
                publisher="CN=Microsoft",
                install_location=r"C:\Program Files\WindowsApps\Beta",
            ),
        )
    )

    scan = enum_programs(fake)

    assert scan.elevated is True
    assert scan.warnings == ("HKLM: access denied",)
    assert [program.name for program in scan.programs] == [
        "alpha app",
        "Microsoft.Beta",
        "Zeta Tool",
    ]
    alpha, beta, zeta = scan.programs
    assert alpha.id.startswith("reg:")
    assert alpha.source == "registry"
    assert alpha.arch == "32"
    assert alpha.install_location == r"C:\Program Files\Alpha"
    assert alpha.estimated_size_kb == 1024
    assert alpha.uninstall_string.endswith("/S")
    assert beta.id == "appx:Microsoft.Beta_1.0_x64__abc"
    assert beta.source == "appx"
    assert zeta.estimated_size_kb == 4096
    assert fake.uninstall_reads == 1
    assert fake.appx_reads == 1


def test_enum_programs_marks_system_components() -> None:
    fake = FakeSystem()
    fake.uninstall_scan = UninstallScan(
        entries=(
            _entry(
                r"HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\{444}",
                {"DisplayName": "Shared Runtime", "SystemComponent": 1},
            ),
        )
    )

    scan = enum_programs(fake)

    assert len(scan.programs) == 1
    assert scan.programs[0].system_component is True


def test_enum_programs_hides_framework_packages_and_tags_non_removable() -> None:
    fake = FakeSystem()
    fake.appx_scan = AppxScan(
        entries=(
            AppxEntry(
                name="Vendor.Framework",
                package_full_name="Vendor.Framework_1.0_x64__abc",
                is_framework=True,
                non_removable=True,
            ),
            AppxEntry(
                name="Vendor.Resources",
                package_full_name="Vendor.Resources_1.0_x64__abc",
                is_resource_package=True,
            ),
            AppxEntry(
                name="Vendor.SystemApp",
                package_full_name="Vendor.SystemApp_1.0_x64__abc",
                non_removable=True,
            ),
            AppxEntry(
                name="Vendor.Tool",
                package_full_name="Vendor.Tool_1.0_x64__abc",
            ),
        )
    )

    scan = enum_programs(fake)

    assert [program.name for program in scan.programs] == [
        "Vendor.SystemApp",
        "Vendor.Tool",
    ]
    assert scan.hidden_frameworks == 2
    assert scan.programs[0].system_component is True
    assert scan.programs[1].system_component is False


def test_enum_programs_reports_api_failures_as_warnings() -> None:
    fake = FakeSystem()
    fake.uninstall_error = RuntimeError("registry denied")
    fake.appx_error = RuntimeError("powershell missing")
    fake.elevated_error = RuntimeError("admin state unknown")

    scan = enum_programs(fake)

    assert scan.programs == ()
    assert scan.elevated is False
    assert any("registry denied" in warning for warning in scan.warnings)
    assert any("powershell missing" in warning for warning in scan.warnings)
    assert any("admin state unknown" in warning for warning in scan.warnings)


def test_enum_programs_reports_scan_warnings() -> None:
    fake = FakeSystem()
    fake.uninstall_scan = UninstallScan(warnings=("root unreadable",))
    fake.appx_scan = AppxScan(warnings=("bad json",))

    scan = enum_programs(fake)

    assert scan.warnings == ("root unreadable", "bad json")


_GUID = "{11111111-1111-1111-1111-111111111111}"
_UNINSTALL_KEY = (
    r"HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\{Alpha}"
)


def _program(
    uninstall: str = "",
    quiet: str = "",
    *,
    key: str = _UNINSTALL_KEY,
    source: str = "registry",
) -> InstalledProgram:
    identifier = (
        f"reg:{key}" if source == "registry" else "appx:Vendor.App_1.0_x64__abc"
    )
    return InstalledProgram(
        id=identifier,
        name="Alpha App",
        source=source,
        uninstall_string=uninstall,
        quiet_uninstall_string=quiet,
    )


def test_plan_uninstall_normalizes_msiexec_to_x_with_guid() -> None:
    plan = plan_uninstall(_program(f"msiexec.exe /x {_GUID}"))

    assert plan.file == "msiexec.exe"
    assert plan.args == ("/x", _GUID)
    assert plan.normalized is True
    assert plan.quiet is False
    assert plan.registry_key == _UNINSTALL_KEY
    assert plan.machine_wide is True
    assert plan.command_line == f"msiexec.exe /x {_GUID}"


def test_plan_uninstall_accepts_msiexec_joined_guid() -> None:
    plan = plan_uninstall(_program(f"msiexec.exe /x{_GUID}"))

    assert plan.args == ("/x", _GUID)
    assert plan.normalized is True


def test_plan_uninstall_keeps_plain_uninstaller_argv() -> None:
    plan = plan_uninstall(
        _program(r'"C:\Program Files\Alpha\unins000.exe" /S')
    )

    assert plan.file == r"C:\Program Files\Alpha\unins000.exe"
    assert plan.args == ("/S",)
    assert plan.normalized is False
    assert plan.machine_wide is True


def test_plan_uninstall_uses_quiet_string_when_normal_is_empty() -> None:
    plan = plan_uninstall(
        _program("", r'"C:\Alpha\unins.exe" /VERYSILENT')
    )

    assert plan.file == r"C:\Alpha\unins.exe"
    assert plan.args == ("/VERYSILENT",)
    assert plan.quiet is True


def test_plan_uninstall_expands_known_environment_variables(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    monkeypatch.setenv("FileCleanerAlpha", r"C:\Program Files\Alpha")

    plan = plan_uninstall(
        _program(r'"%FileCleanerAlpha%\unins.exe" /S')
    )

    assert plan.file == r"C:\Program Files\Alpha\unins.exe"
    assert plan.args == ("/S",)
    assert plan.raw == r'"C:\Program Files\Alpha\unins.exe" /S'


def test_plan_uninstall_falls_back_to_quiet_string_when_normal_is_unsafe() -> None:
    plan = plan_uninstall(
        _program(
            r"C:\Alpha\uninstall.cmd",
            r'"C:\Alpha\unins.exe" /VERYSILENT',
        )
    )

    assert plan.file == r"C:\Alpha\unins.exe"
    assert plan.args == ("/VERYSILENT",)
    assert plan.quiet is True


def test_plan_uninstall_reports_both_candidates_when_both_fail() -> None:
    with pytest.raises(UninstallError) as error:
        plan_uninstall(
            _program(
                r'"C:\Alpha\unins.exe" & calc.exe',
                r'"C:\Alpha\unins.exe" | more',
            )
        )

    message = str(error.value)
    assert "UninstallString rejected" in message
    assert "QuietUninstallString rejected" in message


def test_plan_uninstall_rejects_missing_commands() -> None:
    with pytest.raises(UninstallError, match="no uninstall command"):
        plan_uninstall(_program())


def test_plan_uninstall_rejects_appx_programs() -> None:
    with pytest.raises(UninstallError, match="Appx"):
        plan_uninstall(_program(source="appx"))


def test_plan_uninstall_rejects_shell_hosts() -> None:
    with pytest.raises(UninstallError, match="shell host"):
        plan_uninstall(_program(r"cmd.exe /c C:\Alpha\unins000.exe /S"))

    with pytest.raises(UninstallError, match="shell host"):
        plan_uninstall(_program("powershell.exe -Command Remove-Item C:\\Alpha"))


def test_plan_uninstall_rejects_shell_metacharacters() -> None:
    with pytest.raises(UninstallError, match="metacharacter"):
        plan_uninstall(_program(r'"C:\Alpha\unins.exe" /S & calc.exe'))

    with pytest.raises(UninstallError, match="metacharacter"):
        plan_uninstall(_program(r'"C:\Alpha\unins.exe" /S | more'))

    with pytest.raises(UninstallError, match="metacharacter"):
        plan_uninstall(
            _program(r'"C:\Alpha\unins.exe" %FILE_CLEANER_UNKNOWN%')
        )


def test_plan_uninstall_rejects_control_characters() -> None:
    with pytest.raises(CommandParseError):
        plan_uninstall(_program('"C:\\Alpha\\unins.exe"\r\n/S'))


def test_plan_uninstall_rejects_script_files() -> None:
    with pytest.raises(UninstallError, match="unsupported"):
        plan_uninstall(_program(r"C:\Alpha\uninstall.cmd"))

    with pytest.raises(UninstallError, match="unsupported"):
        plan_uninstall(_program(r"C:\Alpha\uninstall.msi"))


def test_plan_uninstall_normalizes_msiexec_maintenance_flag() -> None:
    # Real uninstall keys often use /I{GUID}; the maintenance dialog is the
    # registered uninstall entry, so the plan runs /x instead.
    plan = plan_uninstall(_program(f"msiexec.exe /i {_GUID}"))

    assert plan.file == "msiexec.exe"
    assert plan.args == ("/x", _GUID)
    assert plan.normalized is True

    joined = plan_uninstall(_program(f"MsiExec.exe /I{_GUID}"))
    assert joined.args == ("/x", _GUID)


def test_plan_uninstall_rejects_msiexec_without_guid() -> None:
    with pytest.raises(UninstallError, match="no product GUID"):
        plan_uninstall(_program("msiexec.exe /x"))

    with pytest.raises(UninstallError, match="no /x product GUID"):
        plan_uninstall(_program("msiexec.exe /package"))


def test_plan_uninstall_marks_hkcu_entries_as_user_scope() -> None:
    plan = plan_uninstall(
        _program(
            r'"C:\Alpha\unins.exe"',
            key=r"HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\Alpha",
        )
    )

    assert plan.machine_wide is False

