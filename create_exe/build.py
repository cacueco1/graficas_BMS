# -*- coding: utf-8 -*-
"""
GRAPS_LOGS_BMS — Script de compilación
=======================================
Genera el ejecutable (.exe) usando PyInstaller y prepara
la carpeta de distribución con las subcarpetas necesarias.

Uso:
    python build.py            # compilación normal
    python build.py --clean    # limpia build/ y dist/ antes de compilar
"""

import os
import sys
import shutil
import subprocess
import argparse

# ── Rutas ────────────────────────────────────────────────
SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
PROJECT_DIR = os.path.dirname(SCRIPT_DIR)          # raíz del proyecto (un nivel arriba)
SPEC_FILE = os.path.join(PROJECT_DIR, "GRAPS_LOGS_BMS.spec")
BUILD_DIR = os.path.join(PROJECT_DIR, "build")
DIST_DIR = os.path.join(PROJECT_DIR, "dist")
OUTPUT_DIR = os.path.join(DIST_DIR, "GRAPS_LOGS_BMS")

# Carpetas de usuario que deben existir junto al .exe
USER_FOLDERS = ["logs", "notes", "data"]


def check_prerequisites():
    """Verifica que existan el spec y las dependencias básicas."""
    if not os.path.isfile(SPEC_FILE):
        sys.exit(f"ERROR: No se encontró el archivo spec: {SPEC_FILE}")

    try:
        import PyInstaller  # noqa: F401
    except ImportError:
        sys.exit(
            "ERROR: PyInstaller no está instalado.\n"
            "Instálalo con:  pip install pyinstaller"
        )

    # Verificar dependencias principales
    deps = ["PySide6", "pyqtgraph", "numpy", "qtawesome", "markdown", "fitz", "openpyxl"]
    missing = []
    for dep in deps:
        try:
            __import__(dep)
        except ImportError:
            missing.append(dep)
    if missing:
        sys.exit(
            "ERROR: Faltan dependencias: " + ", ".join(missing) + "\n"
            "Instálalas con:  pip install -r requirements.txt"
        )


def clean_build():
    """Elimina las carpetas build/ y dist/ previas."""
    for folder in [BUILD_DIR, DIST_DIR]:
        if os.path.isdir(folder):
            print(f"  Eliminando {folder} ...")
            shutil.rmtree(folder, ignore_errors=True)
    print("  Limpieza completada.\n")


def run_pyinstaller():
    """Ejecuta PyInstaller con el archivo .spec."""
    cmd = [
        sys.executable, "-m", "PyInstaller",
        "--noconfirm",
        SPEC_FILE,
    ]
    print(f"  Ejecutando: {' '.join(cmd)}\n")
    result = subprocess.run(cmd, cwd=PROJECT_DIR)
    if result.returncode != 0:
        sys.exit(f"\nERROR: PyInstaller terminó con código {result.returncode}")


def create_user_folders():
    """Crea las carpetas de usuario (logs/, notes/, data/) junto al .exe."""
    for name in USER_FOLDERS:
        path = os.path.join(OUTPUT_DIR, name)
        os.makedirs(path, exist_ok=True)
        print(f"  Creada: {path}")


def main():
    parser = argparse.ArgumentParser(description="Compila GRAPS_LOGS_BMS como .exe")
    parser.add_argument("--clean", action="store_true",
                        help="Limpia build/ y dist/ antes de compilar")
    args = parser.parse_args()

    print("=" * 60)
    print("  GRAPS_LOGS_BMS — Build Script")
    print("=" * 60 + "\n")

    # 1. Requisitos
    print("[1/4] Verificando requisitos ...")
    check_prerequisites()
    print("  OK\n")

    # 2. Limpieza (opcional)
    if args.clean:
        print("[2/4] Limpiando compilaciones anteriores ...")
        clean_build()
    else:
        print("[2/4] Limpieza omitida (usar --clean para forzar)\n")

    # 3. Compilación
    print("[3/4] Compilando con PyInstaller ...")
    run_pyinstaller()
    print("\n  Compilación exitosa.\n")

    # 4. Carpetas de usuario
    print("[4/4] Creando carpetas de usuario ...")
    create_user_folders()

    print("\n" + "=" * 60)
    print(f"  EXE listo en: {OUTPUT_DIR}")
    print("  Ejecutable:   GRAPS_LOGS_BMS.exe")
    print("=" * 60)


if __name__ == "__main__":
    main()
