from __future__ import annotations

import json
import subprocess

import pytest

import filecleaner.system as system


def test_appx_packages_parses_framework_and_system_flags(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    payload = json.dumps(
        [
            {
                "Name": "Vendor.Tool",
                "PackageFullName": "Vendor.Tool_1.0_x64__abc",
                "Version": "1.0.0.0",
                "Publisher": "CN=Vendor",
                "InstallLocation": r"C:\Program Files\WindowsApps\Vendor.Tool",
                "IsFramework": False,
                "IsResourcePackage": False,
                "NonRemovable": False,
            },
            {
                "Name": "Vendor.Framework",
                "PackageFullName": "Vendor.Framework_1.0_x64__abc",
                "IsFramework": True,
                "NonRemovable": True,
            },
        ]
    )
    completed = subprocess.CompletedProcess(
        args=[], returncode=0, stdout=payload, stderr=""
    )
    monkeypatch.setattr(
        system, "_run_powershell_capture", lambda script, timeout: completed
    )

    scan = system.WindowsSystemApi().appx_packages()

    assert scan.warnings == ()
    assert len(scan.entries) == 2
    tool, framework = scan.entries
    assert tool.is_framework is False
    assert tool.non_removable is False
    assert framework.is_framework is True
    assert framework.non_removable is True
    assert framework.is_resource_package is False
