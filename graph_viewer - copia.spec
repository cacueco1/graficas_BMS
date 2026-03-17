# -*- mode: python ; coding: utf-8 -*-
"""
PyInstaller spec file for Graph Viewer application.
Run: pyinstaller graph_viewer.spec
"""

import os

block_cipher = None
BASE_DIR = os.path.dirname(os.path.abspath(SPEC))

a = Analysis(
    [os.path.join(BASE_DIR, 'main.py')],
    pathex=[BASE_DIR],
    binaries=[],
    datas=[
        (os.path.join(BASE_DIR, 'src', 'qml'), os.path.join('src', 'qml')),
        (os.path.join(BASE_DIR, 'src', 'i18n'), os.path.join('src', 'i18n')),
        (os.path.join(BASE_DIR, 'src', 'assets'), os.path.join('src', 'assets')),
        (os.path.join(BASE_DIR, 'data'), 'data'),
        (os.path.join(BASE_DIR, 'logs'), 'logs'),
    ],
    hiddenimports=[
        'PySide6.QtQuick',
        'PySide6.QtQml',
        'PySide6.QtWidgets',
        'PySide6.QtCore',
        'PySide6.QtGui',
        'pyqtgraph',
        'numpy',
    ],
    hookspath=[],
    hooksconfig={},
    runtime_hooks=[],
    excludes=[],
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
    name='GraphViewer',
    debug=False,
    bootloader_ignore_signals=False,
    strip=False,
    upx=True,
    console=False,  # Set to True for debugging
    icon=None,      # Add .ico file path here for custom icon
)

coll = COLLECT(
    exe,
    a.binaries,
    a.zipfiles,
    a.datas,
    strip=False,
    upx=True,
    upx_exclude=[],
    name='GraphViewer',
)
