# -*- mode: python ; coding: utf-8 -*-

from PyInstaller.utils.hooks import (
    collect_data_files,
    collect_submodules,
    copy_metadata,
)

# Textual lazy-loads widgets through importlib, so PyInstaller cannot see them
# from the imports alone. Driver modules are selected at runtime as well.
hiddenimports = (
    collect_submodules("textual.widgets")
    + collect_submodules("textual.drivers")
)

# Textual reads its own version through importlib.metadata at import time.
datas = collect_data_files("textual") + copy_metadata("textual")
datas.append(("filecleaner/ui/app.tcss", "filecleaner/ui"))


a = Analysis(
    ["app.py"],
    pathex=[],
    binaries=[],
    datas=datas,
    hiddenimports=hiddenimports,
    hookspath=[],
    hooksconfig={},
    runtime_hooks=[],
    excludes=[],
    noarchive=False,
    optimize=0,
)
pyz = PYZ(a.pure)

exe = EXE(
    pyz,
    a.scripts,
    a.binaries,
    a.datas,
    [],
    name="FileCleaner",
    debug=False,
    bootloader_ignore_signals=False,
    strip=False,
    # UPX can trip antivirus heuristics and slow one-file startup.
    upx=False,
    upx_exclude=[],
    runtime_tmpdir=None,
    console=True,
    disable_windowed_traceback=False,
    argv_emulation=False,
    target_arch=None,
    codesign_identity=None,
    entitlements_file=None,
)
