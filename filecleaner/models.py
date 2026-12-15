"""Core catalog and execution data types.

These models are UI-agnostic: the Textual layer and any future CLI consume the
same objects. Catalog *data* lives in :mod:`filecleaner.catalog`.
"""

from __future__ import annotations

from dataclasses import dataclass, field
from datetime import datetime
from enum import Enum
from types import MappingProxyType
from typing import Mapping

from .disk import DiskSpace

# Exit codes shared by DISM and the uninstaller. 3010/1641 both mean the
# operation succeeded but Windows must restart; 1641 additionally means the
# installer already started that restart.
SUCCESS_EXIT_CODES = frozenset({0, 3010, 1641})
REBOOT_REQUIRED_CODES = frozenset({3010, 1641})
REBOOT_INITIATED_CODE = 1641


class Safety(str, Enum):
    """Risk level shown next to an option.

    Values map to the ``safety_*`` localization keys.
    """

    VERY_SAFE = "very_safe"
    SAFE = "safe"
    ADVANCED = "advanced"

    @property
    def label_key(self) -> str:
        return f"safety_{self.value}"


class OperationKind(str, Enum):
    """Kinds of work an option can request.

    Each kind is implemented by a handler in :mod:`filecleaner.engine`; the
    parameter names it accepts are enforced there.
    """

    CLEAR_FOLDER = "ClearFolder"
    DELETE_FILES = "DeleteFiles"
    DELETE_PATHS = "DeletePaths"
    EXPLORER_CACHE = "ExplorerCache"
    RECYCLE_BIN = "RecycleBin"
    REGISTRY_VALUES = "RegistryValues"
    SCHEDULED_TASK = "ScheduledTask"
    EVENT_LOGS = "EventLogs"
    DISM = "Dism"
    CLEANMGR = "Cleanmgr"
    DNS_CACHE = "DnsCache"
    CLIPBOARD = "Clipboard"
    TRIM_WORKING_SET = "TrimWorkingSet"
    EXTERNAL_SEQUENCE = "ExternalSequence"
    CATROOT2 = "Catroot2"


@dataclass(frozen=True)
class KindSpec:
    """Parameter contract for one operation kind."""

    required: frozenset[str]
    optional: frozenset[str] = frozenset()

    @property
    def allowed(self) -> frozenset[str]:
        return self.required | self.optional


KIND_SPECS: Mapping[OperationKind, KindSpec] = MappingProxyType(
    {
        OperationKind.CLEAR_FOLDER: KindSpec(
            required=frozenset({"Paths"}),
            optional=frozenset({"DeletePaths", "StopServices"}),
        ),
        OperationKind.DELETE_FILES: KindSpec(
            required=frozenset({"Paths"}),
            optional=frozenset({"DeletePaths", "StopServices"}),
        ),
        OperationKind.DELETE_PATHS: KindSpec(
            required=frozenset({"Paths"}),
            optional=frozenset({"DeleteFiles", "StopServices"}),
        ),
        OperationKind.EXPLORER_CACHE: KindSpec(required=frozenset({"Patterns"})),
        OperationKind.RECYCLE_BIN: KindSpec(required=frozenset()),
        OperationKind.REGISTRY_VALUES: KindSpec(required=frozenset({"Paths"})),
        OperationKind.SCHEDULED_TASK: KindSpec(required=frozenset({"TaskPath"})),
        OperationKind.EVENT_LOGS: KindSpec(required=frozenset({"Logs"})),
        OperationKind.DISM: KindSpec(required=frozenset({"Arguments"})),
        OperationKind.CLEANMGR: KindSpec(required=frozenset()),
        OperationKind.DNS_CACHE: KindSpec(required=frozenset()),
        OperationKind.CLIPBOARD: KindSpec(required=frozenset()),
        OperationKind.TRIM_WORKING_SET: KindSpec(required=frozenset()),
        OperationKind.EXTERNAL_SEQUENCE: KindSpec(required=frozenset({"Commands"})),
        OperationKind.CATROOT2: KindSpec(required=frozenset()),
    }
)


@dataclass(frozen=True)
class ActionSpec:
    """What an option does, expressed as a kind plus kind-specific parameters.

    Every parameter value is a tuple of strings, or a tuple of mappings for
    structured parameters such as ``Commands``; scalar catalog values are
    normalized to one-element tuples.
    """

    kind: OperationKind
    params: Mapping[str, object] = field(default_factory=dict)

    def __post_init__(self) -> None:
        object.__setattr__(self, "params", MappingProxyType(dict(self.params)))

    def values(self, name: str) -> tuple[str, ...]:
        """Return parameter *name* as a tuple of strings (empty when absent)."""
        raw = self.params.get(name)
        if raw is None:
            return ()
        if isinstance(raw, str):
            return (raw,)
        return tuple(raw)  # type: ignore[arg-type]


@dataclass(frozen=True)
class Option:
    """A single cleanup option in the catalog."""

    id: str
    name: str
    description: str
    safety: Safety
    presets: tuple[str, ...]
    action: ActionSpec


@dataclass(frozen=True)
class Category:
    """A sidebar group of options."""

    id: str
    title: str
    options: tuple[Option, ...]


@dataclass(frozen=True)
class Preset:
    """A named quick-selection shortcut."""

    id: str
    name_key: str
    description_key: str


class RunMode(str, Enum):
    """Whether a run only previews or actually deletes."""

    DRY = "dry"
    REAL = "real"


class Outcome(str, Enum):
    """Per-target result; values map to the ``status_*`` localization keys."""

    OK = "ok"
    DRY = "dry"
    SKIPPED = "skipped"
    FAILED = "failed"

    @property
    def label_key(self) -> str:
        return f"status_{self.value}"


CUSTOM_FOLDER_ID = "custom_folder"


@dataclass(frozen=True)
class CleanupPlan:
    """What the user asked to run."""

    option_ids: tuple[str, ...] = ()
    custom_folders: tuple[str, ...] = ()


@dataclass(frozen=True)
class TargetResult:
    """Result for one option (or one custom folder).

    ``errors`` and ``warnings`` hold already-formatted raw messages; the
    ``message_key``/``message_args`` pair is for localized explanations such as
    "target not found" or "blocked by safety check".
    """

    option_id: str
    target: str
    outcome: Outcome
    items: int = 0
    bytes: int = 0
    failed: int = 0
    missing: int = 0
    errors: tuple[str, ...] = ()
    warnings: tuple[str, ...] = ()
    message_key: str | None = None
    message_args: tuple[str, ...] = ()


@dataclass(frozen=True)
class OptionResult:
    """All target results belonging to one option."""

    option_id: str
    targets: tuple[TargetResult, ...]

    @property
    def outcome(self) -> Outcome:
        outcomes = {target.outcome for target in self.targets}
        for candidate in (Outcome.FAILED, Outcome.DRY, Outcome.OK):
            if candidate in outcomes:
                return candidate
        return Outcome.SKIPPED

    @property
    def items(self) -> int:
        return sum(target.items for target in self.targets)

    @property
    def bytes(self) -> int:
        return sum(target.bytes for target in self.targets)

    @property
    def failed(self) -> int:
        return sum(target.failed for target in self.targets)

    @property
    def missing(self) -> int:
        return sum(target.missing for target in self.targets)

    @property
    def errors(self) -> tuple[str, ...]:
        return tuple(error for target in self.targets for error in target.errors)

    @property
    def warnings(self) -> tuple[str, ...]:
        return tuple(warning for target in self.targets for warning in target.warnings)


@dataclass(frozen=True)
class RunReport:
    """Complete result of a cleanup run."""

    mode: RunMode
    started_at: datetime
    finished_at: datetime
    options: tuple[OptionResult, ...]
    warnings: tuple[str, ...] = ()
    disk_before: DiskSpace | None = None
    disk_after: DiskSpace | None = None

    @property
    def duration_seconds(self) -> float:
        return max((self.finished_at - self.started_at).total_seconds(), 0.0)

    @property
    def items(self) -> int:
        return sum(option.items for option in self.options)

    @property
    def bytes(self) -> int:
        return sum(option.bytes for option in self.options)

    def count(self, outcome: Outcome) -> int:
        return sum(1 for option in self.options if option.outcome is outcome)

