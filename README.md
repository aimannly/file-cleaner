<h1 align="center">File Cleaner</h1>

<p align="center">
  <strong>A safe, transparent Windows junk-file cleaner with a terminal UI.</strong>
</p>

<p align="center">
  <a href="https://github.com/aimannly/file-cleaner/actions/workflows/ci.yml"><img src="https://github.com/aimannly/file-cleaner/actions/workflows/ci.yml/badge.svg?branch=main" alt="CI status"></a>
  <a href="https://github.com/aimannly/file-cleaner/releases/latest"><img src="https://img.shields.io/github/v/release/aimannly/file-cleaner?display_name=tag" alt="Latest release"></a>
  <a href="https://github.com/aimannly/file-cleaner/releases/tag/v1.2.4"><img src="https://img.shields.io/badge/version-1.2.4-blue.svg" alt="Version 1.2.4"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue.svg" alt="MIT license"></a>
  <a href="pyproject.toml"><img src="https://img.shields.io/badge/python-3.12%2B-blue.svg" alt="Python 3.12 or newer"></a>
  <img src="https://img.shields.io/badge/platform-Windows-0078D6.svg" alt="Windows">
</p>

<p align="center">
  <strong>English</strong> ·
  <a href="README.id.md">Bahasa Indonesia</a> ·
  <a href="README.vi.md">Tiếng Việt</a> ·
  <a href="README.fr.md">Français</a> ·
  <a href="README.es.md">Español</a> ·
  <a href="README.ko.md">한국어</a>
</p>

<p align="center">
  <img src="images/01-main-100x30.png" alt="File Cleaner main screen" width="900">
</p>

File Cleaner is a Windows cleanup tool built with Python and
[Textual](https://textual.textualize.io/). It removes temporary files, caches,
and logs; uninstalls programs through validated commands; cleans up what
uninstallers leave behind; and finds orphaned services and scheduled tasks.
Every destructive action is guarded by a dry-run, explicit confirmation,
System Restore points, and reports that never present a failure as a success.

> [!WARNING]
> File Cleaner deletes files and registry keys permanently. Start with a
> dry-run, read the summary carefully, and keep backups of anything important.

## Table of contents

- [What's new in v1.2.4](#whats-new-in-v124)
- [Features](#features)
- [Screenshots](#screenshots)
- [Requirements](#requirements)
- [Install](#install)
  - [Standalone executable](#standalone-executable)
  - [From source](#from-source)
- [Usage](#usage)
- [Keyboard shortcuts](#keyboard-shortcuts)
- [Cleanup flow](#cleanup-flow)
- [Programs, leftovers, and orphaned services](#programs-leftovers-and-orphaned-services)
- [Safety model](#safety-model)
- [Reports](#reports)
- [Build a standalone executable](#build-a-standalone-executable)
- [Development](#development)
- [Project layout](#project-layout)
- [Limitations](#limitations)
- [Contributing](#contributing)
- [License](#license)

## What's new in v1.2.4

Version 1.2.4 is a safety-hardening release:

- **Catroot2 aborts when the service will not stop.** If `cryptsvc` exists but
  cannot be stopped or queried, the `catroot2` rename is cancelled with a clear
  error; services stopped by the run are still restored.
- **Explorer cache deletion is fail-closed.** If Explorer is running and cannot
  be closed, no cache files are deleted; the option fails instead of producing
  partial results.
- **Nested PyInstaller runtimes are protected.** The running `_MEIPASS` bundle
  is checked at every node of recursive removal, so a `_MEI...` folder nested
  below the target is never deleted.
- **Fewer false orphan positives.** Services and tasks are treated as orphans
  only when their executable is definitely missing; access errors, offline
  drives, and unresolved account-specific variables are skipped as
  unverifiable instead of being offered for deletion.
- **System roots are not catalog targets.** Exact matches for Windows, Program
  Files, and ProgramData are rejected by `check_catalog_target()`; legitimate
  subfolders remain allowed.
- **Clearer profile-folder documentation.** The Custom Folder rules for profile
  subfolders are now documented accurately; behavior is unchanged.

The standalone executable and release archive are built from tag `v1.2.4`, and
the archive contains only `FileCleaner.exe`.

## Features

**Cleanup**

- **52 reviewed targets across 8 categories**, with 4 presets for common cases.
- **Dry-run first.** Press `D` to see exactly what would be removed without
  touching a single file.
- **No accidental deletion.** A real run requires an explicit acknowledgement,
  and advanced options require a typed confirmation token.
- **System Restore points** are created and verified before destructive work.
  If creation fails, cleanup stops unless you explicitly accept the risk.
- **Validated custom folders.** Absolute paths only, no wildcards, no `..`, no
  UNC paths, no protected system or profile folders, and no junction/symlink
  chains.
- **Selection profiles** save and restore your selection; folders are
  re-validated when a profile is loaded.
- **Read-only size scan** before a run, plus free-space changes in the results.
- **Honest reports** in TXT, CSV, JSON, and standalone HTML.

**Programs, leftovers, and orphans**

- **Installed-programs browser** (`U`) for registry and Appx entries, with
  filtering, refresh, and a dry-run uninstall preview.
- **Validated uninstall commands.** `UninstallString` is parsed into an argument
  vector using Windows quoting rules — without a shell — and MSI commands are
  normalized to `msiexec /x {GUID}`.
- **Leftover cleanup** after an uninstall: install folders and the uninstall
  registry key, with a `.reg` backup before any key is deleted.
- **Best-effort 3-pass shredding** for leftover files, with its limitations
  stated in the UI.
- **Delete on next restart** through `MoveFileExW` for files that are still
  locked.
- **Orphaned services and tasks** (`O`): services and scheduled tasks whose
  target executable is definitely missing, cleaned up with `.reg`/`.xml`
  backups and post-delete verification. Unverifiable targets are skipped.
- **Backup before delete.** Every destructive step exports its registry key or
  task XML first and aborts before the first deletion if a backup fails.

**Terminal UI**

- **Themes** with live preview.
- **Indonesian and English** interface (`L`).
- **Help overlay** (`?`) listing every shortcut.
- **Minimum-size guard** with a readable message below 60x20 cells.

## Screenshots

| Main (100x30) | Theme picker | Custom folders |
| --- | --- | --- |
| ![Main screen](images/01-main-100x30.png) | ![Theme picker](images/02-theme-picker-100x30.png) | ![Custom folders](images/03-custom-folders-100x30.png) |

| Dry-run summary | Active-run confirmation | Main (60x20) | Too small (50x16) |
| --- | --- | --- | --- |
| ![Dry-run summary](images/04-run-summary-100x30.png) | ![Active-run confirmation](images/05-active-confirm-100x30.png) | ![Main at 60x20](images/06-main-60x20.png) | ![Terminal too small](images/07-too-small-50x16.png) |

## Requirements

- Windows 10 or 11.
- A terminal of at least 60x20 cells; the UI shows a blocking message below
  that size.
- **Standalone executable:** no Python installation required.
- **From source:** Python 3.12 or newer and `textual` (installed automatically).
- **Administrator access** is recommended for system-wide targets, program
  uninstalls, and service/task cleanup. File Cleaner never elevates itself; it
  reports an error instead.
- PyInstaller 6.22 or newer, only to build the executable.

## Install

### Standalone executable

1. Open the [v1.2.4 release](https://github.com/aimannly/file-cleaner/releases/tag/v1.2.4)
   (or the [latest release](https://github.com/aimannly/file-cleaner/releases/latest)).
2. Download `FileCleaner-windows-x64.zip` and extract `FileCleaner.exe`.
3. Run it from Windows Terminal, PowerShell, or another terminal.

The current release is v1.2.4; run `FileCleaner.exe --version` to confirm. The
archive contains only the executable (about 14 MB). It is unsigned, so Windows
SmartScreen may warn on first launch: choose **More info → Run anyway**.

### From source

```powershell
git clone https://github.com/aimannly/file-cleaner.git
cd file-cleaner
python -m venv .venv
.\.venv\Scripts\Activate.ps1
python -m pip install -e ".[dev]"
```

`textual` is the only runtime dependency; `pytest` is installed through the
`dev` extra.

## Usage

```powershell
python app.py
# or, after installing the package:
file-cleaner
# or:
python -m filecleaner
```

Preferences (language, theme, saved profiles) are stored in
`%LOCALAPPDATA%\FileCleaner\prefs.json`. Reports and registry/task backups are
written under `%LOCALAPPDATA%\FileCleaner\reports`.

## Keyboard shortcuts

**Main screen**

| Key | Action |
| --- | --- |
| `Up` / `Down` | Move in the focused list |
| `Tab` | Switch focus between panes |
| `Space` / `Enter` | Toggle the highlighted option |
| `P` | Apply a selection preset |
| `M` | Selection profiles (apply, save, delete) |
| `U` | Installed programs |
| `O` | Orphaned services and tasks |
| `L` | Switch language (Indonesian / English) |
| `T` | Choose a theme (live preview) |
| `A` | Add a custom folder |
| `Del` | Remove the highlighted custom folder |
| `D` | Review and start a **dry-run** |
| `R` | Review and start a **real run** |
| `?` | Help overlay (close with `Esc`, `?`, or `Q`) |
| `Q` | Quit |
| `Esc` | Back / cancel |

**Run summary and results**

| Key | Action |
| --- | --- |
| `S` | Scan size (read-only) before running |
| `Enter` | Start, or continue after a dialog |
| `O` | Open the reports folder after a completed run |
| `?` | Help overlay |

**Installed programs**

| Key | Action |
| --- | --- |
| `Enter` | Open the selected program's uninstall preview |
| `F` | Focus the name/publisher filter |
| `R` | Rescan installed programs |
| `Esc` | Back |
| `?` | Help overlay |

In the uninstall preview nothing runs before confirmation. After a successful
uninstall, press `L` to scan for leftovers.

**Program leftovers**

| Key | Action |
| --- | --- |
| `Space` | Select or deselect an item |
| `X` | Enable or disable 3-pass shredding for the selected folder |
| `B` | Schedule selected files for deletion at the next restart |
| `D` | Delete the selected items |
| `R` | Rescan |
| `Esc` | Back |
| `?` | Help overlay |

**Orphaned services and tasks**

| Key | Action |
| --- | --- |
| `Space` | Select or deselect an item |
| `D` | Delete the selected services/tasks |
| `R` | Rescan |
| `Esc` | Back |
| `?` | Help overlay |

The main-screen footer shows the system drive's free space. The run summary
adds any drives that contain custom folders, and results show the before/after
snapshot and the free-space change.

## Cleanup flow

1. Select catalog options and/or add custom folders.
2. Press `D` to preview. The dry-run reports what would be removed without
   deleting anything.
3. Press `R` for a real run. You must acknowledge the permanent-deletion
   warning.
4. If advanced options are selected, type the requested confirmation token.
5. A System Restore point is created and verified before deletion. If creation
   fails, cleanup stops unless you explicitly accept continuing without it.
6. If an option needs a service stopped, that happens just before its deletion.
   A service that cannot be stopped makes the option fail without touching its
   files, and services already stopped are restarted.
7. Results and reports are shown when the run finishes.

Custom folders remove the **contents** of the folder, not the folder itself. A
top-level folder such as `D:\Temp` requires an extra acknowledgement. Custom
folders stay in the current session unless you save the selection as a profile
with `M`.

## Programs, leftovers, and orphaned services

### Installed programs

Press `U` to browse what the registry and Appx report. Registry entries open a
dry-run preview with the parsed command, publisher, version, size, and install
location. MSI commands are shown as `msiexec /x {GUID}`. The uninstaller runs
only after explicit confirmation, and a System Restore point is attempted
first; if it fails, you are asked before continuing.

After the uninstaller exits, File Cleaner verifies whether the registry entry is
still present and reports the exit code honestly, including the Windows
restart-required codes (3010 and 1641). Appx removal is not available yet;
Appx entries are listed for information only.

### Program leftovers

After a successful uninstall, press `L` to scan the install folder and the
uninstall registry key that the program left behind. Select what you want to
remove, then:

- `X` enables **3-pass shredding** for folder items. Shredding overwrites and
  flushes each file before deleting it, but it cannot guarantee physical erasure
  on SSDs, copy-on-write filesystems, or journaling/controller caches.
- `B` schedules regular files for deletion at the next restart with
  `MoveFileExW`. Folders and registry keys cannot be scheduled this way.
- `D` deletes the selected items. Every selected registry key is exported to a
  `.reg` file first; if any backup or re-validation fails, **nothing is
  deleted**. A restore point is attempted before deletion.

### Orphaned services and tasks

Press `O` to scan services and scheduled tasks whose target executable (or, for
shared `svchost` services, whose service DLL) is definitely missing. The scan
is read-only. Targets that cannot be verified — due to access errors, offline
drives, or unresolved account-specific variables — are skipped instead of being
listed as orphans.

Selected items are backed up before deletion: a `.reg` export for a service key
and task XML for a scheduled task. If one backup fails, no item is deleted.
Services are removed with `sc.exe delete`, tasks with `schtasks /Delete /F`, and
the result is verified afterwards. Task XML backups are UTF-16 with a BOM, the
format Task Scheduler accepts through `schtasks /Create /XML`.

Service and task deletion requires an elevated terminal. Without it, File
Cleaner shows a warning and reports the failure instead of pretending to
succeed.

## Safety model

- Dry-run is read-only.
- A real run requires an explicit acknowledgement.
- Advanced options require a typed confirmation token.
- System Restore point creation is attempted and verified before deletion.
- Registry keys and task XML are exported before deletion, and a failed backup
  aborts the whole operation before anything is removed.
- The app never triggers an elevation/UAC prompt. Options that need
  Administrator rights fail with an error instead of silently pretending to
  succeed.
- A failed service stop skips that option's deletion and restarts services that
  were already stopped; a missing service is only a warning.
- Reparse points (junctions/symlinks) are removed as links and never followed,
  so they cannot redirect a delete elsewhere.
- Recursive removal checks every node against the running PyInstaller runtime,
  so the app cannot delete its own active files.
- Exact Windows, Program Files, and ProgramData roots are rejected as catalog
  targets; valid subfolders remain allowed.
- Read-only files get one permission retry, like PowerShell's `-Force`.
- User-supplied folder paths are never interpolated into a shell command.
- Tests use temporary folders and fake system/service/restore-point providers;
  they never delete real user data.

Some catalog targets may report `Access is denied` when the app is not elevated
(for example `C:\Windows\Prefetch`). That is expected and is reported as a
failure, not as an empty target.

## Reports

Each completed cleanup run writes UTF-8 `.txt`, `.csv`, `.json`, and `.html`
reports into the reports folder. The HTML report is standalone with inline CSS
and no scripts, and every dynamic value is HTML-escaped. Press `O` on the result
screen to open the reports folder.

A report-write failure is shown in the result screen but never hides the cleanup
results. Failed targets, skipped targets, and restore-point problems are
recorded honestly instead of being reported as success.

## Build a standalone executable

PyInstaller is optional and only needed for the standalone build:

```powershell
python -m pip install -e ".[build]"
.\build.ps1
```

`build.ps1` runs `FileCleaner.spec` and writes `dist\FileCleaner.exe`. The spec
bundles `filecleaner/ui/app.tcss`, Textual's data files and metadata, and
Textual's lazy-loaded widget and driver modules. The executable is unsigned, so
Windows SmartScreen may warn on first launch.

The CI workflow builds the same spec on `windows-latest` for every `v*` tag and
attaches `FileCleaner-windows-x64.zip` — containing only `FileCleaner.exe` — to
the GitHub Release.

## Development

```powershell
# Run the whole test suite
.\.venv\Scripts\python.exe -m pytest -q

# Compile-check the package and tools
.\.venv\Scripts\python.exe -m compileall -q filecleaner tests tools app.py
```

The test suite covers catalog fidelity, path validation, engine dry-run and real
execution with fakes, size scans, disk snapshots, report formats (including
HTML), preferences and profiles, localization, selection logic, uninstall
planning and verification, leftover and orphan cleanup, shredding, and headless
Textual screens (`App.run_test`).

The destructive M3/M4 rehearsal is a manual tool, not part of pytest. It only
touches objects it creates itself: a temporary folder tree, a unique `HKCU`
uninstall key, and a disposable scheduled task. It removes them again, including
on failure:

```powershell
.\.venv\Scripts\python.exe tools\rehearsal_m3_m4.py --yes
```

Add `--keep` to inspect the sandbox and backups. Without an elevated terminal
the service and reboot-delete checks are reported as skipped. Read the tool's
docstring before running it.

GitHub Actions (`.github/workflows/ci.yml`) runs the test suite and byte-compile
check on Windows with Python 3.12 and 3.13 for pushes to `main`, pull requests,
version tags, and manual dispatch.

## Project layout

```
app.py                  Launcher (delegates to filecleaner.__main__:main)
FileCleaner.spec        PyInstaller spec for the standalone executable
build.ps1               Local one-file build wrapper
tools/                  Manual rehearsal tools (not part of the package)
filecleaner/
  __main__.py           Console entry point (file-cleaner / python -m filecleaner)
  catalog.py            52 options, 8 categories, 4 presets
  selection.py          Selection state shared by the UI and the engine
  models.py             Plan/report/result dataclasses
  disk.py               Read-only disk space inspection
  safety.py             Path validation and protected-root checks
  fsops.py              Removal primitives (reparse points, read-only retry)
  shred.py              Best-effort overwrite-then-delete
  services.py           Service control used while a cache folder is unlocked
  restore.py            Restore point provider (PowerShell-backed on Windows)
  engine/               Pure-Python execution engine (run_plan, estimate_plan)
  report.py             TXT/CSV/JSON/HTML report rendering
  prefs.py              JSON preferences and selection profiles
  i18n.py               Indonesian/English strings and catalog text
  uninstall.py          Program discovery and validated uninstall plans
  uninstaller.py        Executes plans and verifies the registry afterwards
  leftovers.py          Leftover scan, backup, shred, delete, reboot scheduling
  orphans.py            Orphaned service/task scan, backup, delete, verification
  system.py             Windows API behind an injectable interface
  ui/                   Textual screens, dialogs, help, themes, TCSS
tests/                  Pytest suite (fixtures and fakes only)
images/                 README screenshots (PNG)
```

## Limitations

- Windows-only runtime behavior. The UI imports on other platforms, but
  Windows-specific cleanup operations are unavailable there.
- Appx uninstall is not available yet; Appx packages are listed for information
  only.
- System Restore points require System Protection to be enabled and usually
  Administrator rights. Failure is surfaced and requires acknowledgement before
  continuing.
- Service/task cleanup and some system targets require an elevated terminal.
  File Cleaner never elevates itself.
- Shredding is best-effort. SSDs, copy-on-write filesystems, journaling, and
  controller caches can keep old blocks.
- The standalone `FileCleaner.exe` is unsigned, so SmartScreen may warn on first
  launch.

## Contributing

Issues and pull requests are welcome. Please keep the test suite green, use fake
system providers in tests, and never commit build outputs or local-only files.
Run `pytest -q` and the byte-compile check before opening a pull request.

## License

[MIT](LICENSE) © 2026 mantly.

File Cleaner is provided as-is, without warranty. You are responsible for what
you delete — review the dry-run and keep backups.
