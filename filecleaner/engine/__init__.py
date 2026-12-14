"""Cleanup orchestration: turns a plan into verified results.

The engine is independent of Textual. It never guesses: every option produces
at least one :class:`TargetResult`, and unknown kinds fail loudly instead of
reporting success.
"""

from __future__ import annotations

from dataclasses import dataclass
from datetime import datetime
from typing import Callable

from ..catalog import get_option
from ..models import (
    CUSTOM_FOLDER_ID,
    CleanupPlan,
    OperationKind,
    OptionResult,
    RunMode,
    RunReport,
)
from ..services import ServiceController, default_controller
from ..system import SystemApi, default_api
from . import filesystem, system_ops

__all__ = ["Environment", "ProgressEvent", "estimate_plan", "run_plan"]


@dataclass
class Environment:
    """Injectable collaborators; tests replace the service and system APIs."""

    services: ServiceController | None = None
    system: SystemApi | None = None

    def service_controller(self) -> ServiceController:
        if self.services is None:
            self.services = default_controller()
        return self.services

    def system_api(self) -> SystemApi:
        if self.system is None:
            self.system = default_api()
        return self.system


@dataclass(frozen=True)
class ProgressEvent:
    """Emitted after each scheduled task finishes."""

    completed: int
    total: int
    option_id: str


_FILESYSTEM_KINDS = frozenset(
    {
        OperationKind.CLEAR_FOLDER,
        OperationKind.DELETE_FILES,
        OperationKind.DELETE_PATHS,
    }
)


def run_plan(
    plan: CleanupPlan,
    mode: RunMode,
    env: Environment | None = None,
    on_progress: Callable[[ProgressEvent], None] | None = None,
) -> RunReport:
    """Execute *plan* in *mode* and return the full report."""
    environment = env or Environment()
    started_at = datetime.now()
    option_results: list[OptionResult] = []

    total = len(plan.option_ids) + (1 if plan.custom_folders else 0)
    completed = 0

    for option_id in plan.option_ids:
        option = get_option(option_id)
        if option.action.kind in _FILESYSTEM_KINDS:
            targets = filesystem.run_path_option(option, mode, environment)
        else:
            targets = (system_ops.run_system_option(option, mode, environment),)
        option_results.append(OptionResult(option_id, targets))
        completed += 1
        if on_progress is not None:
            on_progress(ProgressEvent(completed, total, option_id))

    if plan.custom_folders:
        targets = filesystem.run_custom_folders(plan.custom_folders, mode)
        option_results.append(OptionResult(CUSTOM_FOLDER_ID, targets))
        completed += 1
        if on_progress is not None:
            on_progress(ProgressEvent(completed, total, CUSTOM_FOLDER_ID))

    return RunReport(
        mode=mode,
        started_at=started_at,
        finished_at=datetime.now(),
        options=tuple(option_results),
    )


def estimate_plan(
    plan: CleanupPlan,
    env: Environment | None = None,
    on_progress: Callable[[ProgressEvent], None] | None = None,
) -> RunReport:
    """Read-only size estimate for *plan*.

    Delegates to :func:`run_plan` in :attr:`RunMode.DRY`: nothing is deleted,
    services are not touched, and no restore point is created.
    """
    return run_plan(plan, RunMode.DRY, env=env, on_progress=on_progress)
