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

# Ruta de red donde se copia automáticamente la distribución
NETWORK_DIST = (
    r"\\Azucentfiles01.file.core.windows.net\volcpa01"
    r"\Grupos-F34\Aeroespacio\Proyectos\repos-git"
    r"\esa-tde-bms\dist_posprocesado"
)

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


def copy_to_network():
    """Copia la distribución a la carpeta de red compartida."""
    if not os.path.isdir(OUTPUT_DIR):
        print("  AVISO: No existe la carpeta de salida local. Saltando copia.")
        return False

    dest = os.path.join(NETWORK_DIST, "GRAPS_LOGS_BMS")

    # Verificar accesibilidad de la red
    if not os.path.isdir(NETWORK_DIST):
        print(f"  AVISO: No se puede acceder a la ruta de red:")
        print(f"         {NETWORK_DIST}")
        print("  La compilación local se completó correctamente.")
        print("  Copia la carpeta manualmente cuando tengas acceso a la red.")
        return False

    # Eliminar copia anterior si existe
    if os.path.isdir(dest):
        print(f"  Eliminando copia anterior en red ...")
        shutil.rmtree(dest, ignore_errors=True)

    print(f"  Copiando a: {dest}")
    print("  (esto puede tardar unos minutos por la red) ...")
    shutil.copytree(OUTPUT_DIR, dest)

    # Copiar el lanzador .bat junto a la carpeta (no dentro)
    bat_src = os.path.join(SCRIPT_DIR, "EJECUTAR_GRAPS.bat")
    if os.path.isfile(bat_src):
        bat_dest = os.path.join(NETWORK_DIST, "EJECUTAR_GRAPS.bat")
        shutil.copy2(bat_src, bat_dest)
        print(f"  Lanzador copiado: {bat_dest}")

    print("  Copia completada.")
    return True


def main():
    parser = argparse.ArgumentParser(description="Compila GRAPS_LOGS_BMS como .exe")
    parser.add_argument("--clean", action="store_true",
                        help="Limpia build/ y dist/ antes de compilar")

    parser.add_argument("--no-network", action="store_true",
                        help="No copiar la distribución a la carpeta de red")
    args = parser.parse_args()

    print("=" * 60)
    print("  GRAPS_LOGS_BMS — Build Script")
    print("=" * 60 + "\n")

    # 1. Requisitos
    print("[1/5] Verificando requisitos ...")
    check_prerequisites()
    print("  OK\n")

    # 2. Limpieza (opcional)
    if args.clean:
        print("[2/5] Limpiando compilaciones anteriores ...")
        clean_build()
    else:
        print("[2/5] Limpieza omitida (usar --clean para forzar)\n")

    # 3. Compilación
    print("[3/5] Compilando con PyInstaller ...")
    run_pyinstaller()
    print("\n  Compilación exitosa.\n")

    # 4. Carpetas de usuario
    print("[4/5] Creando carpetas de usuario ...")
    create_user_folders()

    # 5. Copia a red
    if not args.no_network:
        print("\n[5/5] Copiando distribución a carpeta de red ...")
        copy_to_network()
    else:
        print("\n[5/5] Copia a red omitida (--no-network)\n")

    print("\n" + "=" * 60)
    print(f"  EXE listo en: {OUTPUT_DIR}")
    print("  Ejecutable:   GRAPS_LOGS_BMS.exe")
    if not args.no_network:
        net_dest = os.path.join(NETWORK_DIST, "GRAPS_LOGS_BMS")
        print(f"  Copia red:    {net_dest}")
    print("=" * 60)


if __name__ == "__main__":
    main()
