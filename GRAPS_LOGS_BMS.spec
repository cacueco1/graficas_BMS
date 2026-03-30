# -*- mode: python ; coding: utf-8 -*-
"""
PyInstaller spec for GRAPS_LOGS_BMS
Build with:  pyinstaller GRAPS_LOGS_BMS.spec
"""

import os
import sys
from PyInstaller.utils.hooks import collect_data_files, collect_submodules

block_cipher = None

# Project root
PROJECT = os.path.abspath(SPECPATH)

# Collect hidden imports that PyInstaller may miss
hidden = (
    collect_submodules("PySide6.QtQuick")
    + collect_submodules("PySide6.QtQml")
    + collect_submodules("pyqtgraph")
    + ["qtawesome", "markdown", "fitz", "pymupdf", "openpyxl"]
)

# Data files to bundle inside the exe (via _MEIPASS)
datas = [
    # QML UI
    (os.path.join(PROJECT, "src", "qml"), os.path.join("src", "qml")),
    # Python source packages (needed at runtime for imports)
    (os.path.join(PROJECT, "src", "__init__.py"), "src"),
    (os.path.join(PROJECT, "src", "managers"), os.path.join("src", "managers")),
    (os.path.join(PROJECT, "src", "i18n"), os.path.join("src", "i18n")),
    (os.path.join(PROJECT, "src", "graph_widget_provider.py"), "src"),
    (os.path.join(PROJECT, "src", "icon_provider.py"), "src"),
    # Notes folder with current .md files
    (os.path.join(PROJECT, "notes"), "notes"),
]

# Add qtawesome font files
datas += collect_data_files("qtawesome")

a = Analysis(
    [os.path.join(PROJECT, "main.py")],
    pathex=[PROJECT],
    binaries=[],
    datas=datas,
    hiddenimports=hidden,
    hookspath=[],
    hooksconfig={},
    runtime_hooks=[],
    excludes=["tkinter", "matplotlib", "scipy", "pandas", "IPython", "notebook"],
    win_no_prefer_redirects=False,
    win_private_assemblies=False,
    cipher=block_cipher,
    noarchive=False,
)

pyz = PYZ(a.pure, a.zipped_data, cipher=block_cipher)

exe = EXE(
    pyz,
    a.scripts,
    [],
    exclude_binaries=True,
    name="GRAPS_LOGS_BMS",
    debug=False,
    bootloader_ignore_signals=False,
    strip=False,
    upx=False,               # Disabled — UPX corrupts DLLs on target machines
    console=False,            # Production: no console window
    icon=None,                # Add .ico path here if desired
    contents_directory=".",   # Flat layout — no _internal/ subfolder
)

coll = COLLECT(
    exe,
    a.binaries,
    a.zipfiles,
    a.datas,
    strip=False,
    upx=False,                # Disabled — prevents DLL corruption
    upx_exclude=[],
    name="GRAPS_LOGS_BMS",
)
