# File Cleaner

A Windows junk-file cleaner with a terminal UI built on
[Textual](https://textual.textualize.io/) and Python 3.12+.

The cleanup engine is plain Python; the Textual layer only renders state and
collects confirmation. Dry-run, explicit confirmation, System Restore points,
and honest reports are built in.

## Screenshots

| Main (100x30) | Theme picker | Custom folders |
| --- | --- | --- |
| ![Main screen](images/01-main-100x30.png) | ![Theme picker](images/02-theme-picker-100x30.png) | ![Custom folders](images/03-custom-folders-100x30.png) |

| Run summary | Active-run confirmation | Main (60x20) | Too small (50x16) |
| --- | --- | --- | --- |
| ![Run summary](images/04-run-summary-100x30.png) | ![Active-run confirmation](images/05-active-confirm-100x30.png) | ![Main at 60x20](images/06-main-60x20.png) | ![Terminal too small](images/07-too-small-50x16.png) |

The `images/` folder also holds the source `.svg` for each screenshot.

## Requirements

- Windows 10 or 11
- Python 3.12 or newer
- PyInstaller 6.22 or newer (optional, only to build the executable)
- A terminal of at least 60x20 cells (the UI shows a blocking message below that)

## Install

```powershell
python -m venv .venv
.\.venv\Scripts\Activate.ps1
python -m pip install -e ".[dev]"
```

`textual` is the only runtime dependency. `pytest` is installed through the
`dev` extra.

## Run

```powershell
python app.py
# or, after installing the package:
file-cleaner
# or:
python -m filecleaner
```

Preferences (language, theme, saved selection profiles) are stored in
`%LOCALAPPDATA%\FileCleaner\prefs.json`. Reports are written to
`%LOCALAPPDATA%\FileCleaner\reports`.

## Build a Windows executable

PyInstaller is optional and only needed for the standalone build:

```powershell
python -m pip install -e ".[build]"
.\build.ps1
```

`build.ps1` runs `FileCleaner.spec` and writes `dist\FileCleaner.exe`, a single
console executable of about 13 MB. The spec bundles `filecleaner/ui/app.tcss`,
Textual's data files and metadata, and Textual's lazy-loaded widget and driver
modules. The executable is unsigned, so Windows SmartScreen may warn on first
launch. The CI workflow builds the same spec for `v*` tags.

## Keys

| Key | Action |
| --- | --- |
| `Up` / `Down` | Move in the focused list |
| `Tab` | Switch focus between panes |
| `Space` / `Enter` | Toggle the highlighted option |
| `P` | Apply a preset |
| `M` | Selection profiles (apply, save, delete) |
| `L` | Switch language (Indonesian / English) |
| `T` | Choose a theme (live preview) |
| `A` | Add a custom folder |
| `Del` | Remove the highlighted custom folder |
| `D` | Review and start a **Dry-Run** |
| `R` | Review and start a **real run** |
| `?` | Help overlay (Esc, ? or Q to close) |
| `Q` | Quit |
| `Esc` | Back / cancel |

On the run summary and result screen:

| Key | Action |
| --- | --- |
| `S` | Scan size (read-only) before running |
| `Enter` | Start (or continue after a dialog) |
| `O` | Open the reports folder (after a completed run) |
| `?` | Help overlay |

The main-screen footer shows the system drive's free space, and the run summary
shows the system drive plus any drives that contain custom folders. Results show
the before/after snapshot and the free-space change.

## Cleanup flow

1. Select catalog options and/or add custom folders.
2. Press `D` to preview. Dry-run reports what would be removed without deleting
   anything.
3. Press `R` for a real run. You must acknowledge the permanent-deletion warning.
4. If Advanced options are selected, type the requested confirmation token.
5. A System Restore point is created before deletion and verified. If creation
   fails, cleanup stops unless you explicitly acknowledge continuing without it.
6. Results and reports are shown when the run finishes.

Custom folders remove the **contents** of the folder, not the folder itself.
Paths are validated before they enter the list: absolute paths only, no
wildcards or `..`, no UNC paths, no protected system/profile folders, and no
junction/symlink chains. A top-level folder such as `D:\Temp` requires an extra
acknowledgement. Custom folders stay in the current session unless you save the
selection as a profile with `M`; saved profiles re-validate their folders when
loaded.

## Profiles

Press `M` to manage named selections. A profile stores the selected catalog
options and the custom-folder list (validated again on load). `Enter` applies the
highlighted profile, `S` saves the current selection under a name (1-40
characters; an existing name asks before overwriting), `Del` deletes the
highlighted profile after confirmation, and `Esc` closes the dialog. Profiles
are stored in `prefs.json`; invalid entries are dropped with a warning instead
of breaking startup.

## Reports

Each completed run writes UTF-8 `.txt`, `.csv`, `.json`, and `.html` reports
into the reports folder. The HTML report is standalone with inline CSS and no
scripts, and every dynamic value is HTML-escaped. Press `O` on the result screen
to open the reports folder (created if missing). A report-write failure is shown
in the result screen but never hides the cleanup results. Failed targets,
skipped targets, and restore-point problems are recorded honestly instead of
being reported as success.

## Safety model

- Dry-run is read-only.
- A real run requires an explicit checkbox acknowledgement.
- Advanced options require a typed confirmation token.
- Restore-point creation is attempted and verified before deletion.
- No elevation/UAC prompt is triggered by the app. Options that need
  Administrator rights fail with an error (for example, access denied) instead
  of silently pretending to succeed.
- User-supplied folder paths are never interpolated into a shell command.
- Tests use temporary folders and fake service/system/restore-point providers;
  they never delete real user data.

Some catalog targets may report `Access is denied` when the app is not elevated
(for example `C:\Windows\Prefetch`). That is expected and is reported as a
failure, not as an empty target.

## Development

```powershell
# Run the whole test suite
.\.venv\Scripts\python.exe -m pytest -q

# Compile-check the package and tools
.\.venv\Scripts\python.exe -m compileall -q filecleaner tests tools app.py
```

The test suite covers catalog fidelity, path validation, engine dry-run/real
execution with fakes, size scans, disk snapshots, report formats (including
HTML), preferences and profiles, localization, selection logic, and headless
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
version tags, and manual dispatch. Pushing a `v*` tag also builds
`FileCleaner.exe` from `FileCleaner.spec` with PyInstaller and attaches
`FileCleaner-windows-x64.zip` to the GitHub Release.

## Project layout

```
app.py                  Launcher (delegates to filecleaner.__main__:main)
FileCleaner.spec        PyInstaller spec for the standalone executable
build.ps1               Local one-file build wrapper
tools/                  Manual rehearsal tools (not part of the package)
filecleaner/
  __main__.py           Console entry point (file-cleaner / python -m filecleaner)
  catalog.py            52 options, 8 categories, presets
  models.py             Plan/report/result dataclasses
  disk.py               Read-only disk space inspection
  safety.py             Path validation and protected-root checks
  engine/               Pure-Python execution engine (run_plan, estimate_plan)
  report.py             TXT/CSV/JSON/HTML report rendering
  restore.py            Restore point provider (PowerShell-backed on Windows)
  prefs.py              JSON preferences and selection profiles
  i18n.py               Indonesian/English strings and catalog text
  ui/                   Textual screens, dialogs, help, profiles, theme, TCSS
tests/                  Pytest suite (fixtures and fakes only)
```

## Limitations

- Windows-only runtime behavior. The UI imports on other platforms, but
  Windows-specific cleanup operations are unavailable there.
- System Restore points require System Protection to be enabled and usually
  Administrator rights. Failure is surfaced and requires acknowledgement before
  continuing.
- Some system cleanup options require an elevated terminal.
- The packaged `FileCleaner.exe` is built from `FileCleaner.spec` on
  `windows-latest` for each `v*` tag and attached to the GitHub Release. The
  same spec can be built locally with `build.ps1`.
