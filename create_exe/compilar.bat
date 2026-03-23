@echo off
chcp 65001 >nul
echo ============================================================
echo   GRAPS_LOGS_BMS - Compilacion
echo ============================================================
echo.

cd /d "c:\Users\joseaar\OneDrive - Cox\Escritorio\graficas"

echo [1/4] Limpiando compilaciones anteriores...
if exist build rmdir /s /q build
if exist dist rmdir /s /q dist
echo   OK
echo.

echo [2/4] Compilando con PyInstaller...
echo   (esto puede tardar varios minutos)
echo.
python -m PyInstaller --noconfirm GRAPS_LOGS_BMS.spec
if errorlevel 1 (
    echo.
    echo ERROR: La compilacion fallo.
    pause
    exit /b 1
)
echo.
echo   Compilacion exitosa.
echo.

echo [3/4] Creando carpetas de usuario...
if not exist "dist\GRAPS_LOGS_BMS\logs" mkdir "dist\GRAPS_LOGS_BMS\logs"
if not exist "dist\GRAPS_LOGS_BMS\notes" mkdir "dist\GRAPS_LOGS_BMS\notes"
if not exist "dist\GRAPS_LOGS_BMS\data" mkdir "dist\GRAPS_LOGS_BMS\data"
echo   OK
echo.

echo [4/4] Copiando a carpeta de red...
set "NETWORK=\\Azucentfiles01.file.core.windows.net\volcpa01\Grupos-F34\Aeroespacio\Proyectos\repos-git\esa-tde-bms\dist_posprocesado"
if exist "%NETWORK%" (
    echo   Destino: %NETWORK%\GRAPS_LOGS_BMS
    robocopy "dist\GRAPS_LOGS_BMS" "%NETWORK%\GRAPS_LOGS_BMS" /MIR /NFL /NDL /NJH /NJS /nc /ns /np
    if exist "create_exe\EJECUTAR_GRAPS.bat" (
        copy /y "create_exe\EJECUTAR_GRAPS.bat" "%NETWORK%\EJECUTAR_GRAPS.bat" >nul
    )
    echo   Copia completada.
) else (
    echo   AVISO: No se puede acceder a la ruta de red.
    echo   Copia la carpeta dist\GRAPS_LOGS_BMS manualmente.
)
echo.

echo ============================================================
echo   EXE listo en: dist\GRAPS_LOGS_BMS\GRAPS_LOGS_BMS.exe
echo ============================================================
pause
