"""Execute a validated uninstall plan and verify the registry afterwards.

The UI creates the restore point before calling :func:`execute_plan`. Both
helpers return results instead of raising so the caller can report failures
honestly. No elevation is attempted here; if Windows requires it, the process
fails with a clear message.
"""

from __future__ import annotations

import time
from dataclasses import dataclass

from .models import (
    REBOOT_INITIATED_CODE,
    REBOOT_REQUIRED_CODES,
    SUCCESS_EXIT_CODES,
)
from .restore import RestorePointProvider, RestorePointResult
from .system import SystemApi
from .uninstall import UninstallPlan

DEFAULT_UNINSTALL_TIMEOUT = 900.0


@dataclass(frozen=True)
class UninstallOutcome:
    """Result of one uninstaller process plus its registry check.

    ``error`` is reserved for launch/timeout failures; a process that ran but
    exited with a non-success code is reported through ``exit_code``/``stderr``.
    """

    ok: bool
    exit_code: int | None = None
    error: str = ""
    stdout: str = ""
    stderr: str = ""
    still_registered: bool | None = None
    registry_check_error: str = ""
    elevation_required: bool = False
    duration_seconds: float = 0.0
    reboot_required: bool = False
    reboot_initiated: bool = False


def attempt_restore(provider: RestorePointProvider) -> RestorePointResult:
    """Create a restore point, converting provider exceptions to a result."""
    try:
        return provider.create()
    except Exception as exc:  # noqa: BLE001 - a provider failure is a result
        return RestorePointResult(False, str(exc) or exc.__class__.__name__)


def execute_plan(
    plan: UninstallPlan,
    api: SystemApi,
    *,
    timeout: float = DEFAULT_UNINSTALL_TIMEOUT,
) -> UninstallOutcome:
    """Run *plan* without a shell, then check whether its registry key survived."""
    started = time.monotonic()
    try:
        result = api.run_capture(plan.file, plan.args, timeout)
    except Exception as exc:  # noqa: BLE001 - report launch/timeout failures
        elevation = getattr(exc, "winerror", None) == 740
        return UninstallOutcome(
            ok=False,
            error=str(exc) or exc.__class__.__name__,
            elevation_required=elevation,
            duration_seconds=max(time.monotonic() - started, 0.0),
        )

    still_registered: bool | None = None
    registry_check_error = ""
    if plan.registry_key:
        try:
            still_registered = api.registry_key_exists(plan.registry_key)
        except Exception as exc:  # noqa: BLE001 - unknown is not "removed"
            registry_check_error = str(exc) or exc.__class__.__name__

    # 3010 and 1641 mean the uninstaller succeeded but Windows must restart.
    # 1641 additionally means the installer already started that restart.
    reboot_required = result.code in REBOOT_REQUIRED_CODES
    reboot_initiated = result.code == REBOOT_INITIATED_CODE
    ok = (
        result.code in SUCCESS_EXIT_CODES
        and not registry_check_error
        and (still_registered is not True or reboot_required)
    )
    return UninstallOutcome(
        ok=ok,
        exit_code=result.code,
        stdout=result.stdout,
        stderr=result.stderr,
        still_registered=still_registered,
        registry_check_error=registry_check_error,
        duration_seconds=max(time.monotonic() - started, 0.0),
        reboot_required=reboot_required,
        reboot_initiated=reboot_initiated,
    )
