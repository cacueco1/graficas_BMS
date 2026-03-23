@echo off
setlocal enabledelayedexpansion
REM ============================================================
REM  GRAPS_LOGS_BMS - Lanzador desde red
REM  Copia la aplicacion a una carpeta local y la ejecuta.
REM  Windows no permite cargar DLLs directamente desde rutas UNC.
REM ============================================================

set "APP_NAME=GRAPS_LOGS_BMS"
set "LOCAL_DIR=%LOCALAPPDATA%\%APP_NAME%"

REM -- Ruta de red fija (no depende de %~dp0 que falla con UNC) --
set "NETWORK_DIR=\\Azucentfiles01.file.core.windows.net\volcpa01\Grupos-F34\Aeroespacio\Proyectos\repos-git\esa-tde-bms\dist_posprocesado\%APP_NAME%"

echo.
echo  ============================================================
echo   %APP_NAME% - Iniciando...
echo  ============================================================
echo.

REM Verificar que la carpeta de red existe
if not exist "%NETWORK_DIR%\%APP_NAME%.exe" (
    echo  ERROR: No se encuentra %APP_NAME%.exe en:
    echo         %NETWORK_DIR%
    echo.
    echo  Comprueba que tienes acceso a la unidad de red.
    pause
    exit /b 1
)

REM Comprobar si ya existe una copia local
if exist "%LOCAL_DIR%\%APP_NAME%.exe" (
    REM Comparar tamano del exe para detectar nueva version
    for %%A in ("%NETWORK_DIR%\%APP_NAME%.exe") do set "NET_SIZE=%%~zA"
    for %%A in ("%LOCAL_DIR%\%APP_NAME%.exe") do set "LOC_SIZE=%%~zA"
    if "!NET_SIZE!"=="!LOC_SIZE!" (
        echo  Version local actualizada. Iniciando directamente...
        goto :launch
    ) else (
        echo  Nueva version detectada. Actualizando...
    )
) else (
    echo  Primera ejecucion. Instalando en local...
)

echo.
echo  Copiando aplicacion a: %LOCAL_DIR%
echo  (esto puede tardar unos minutos la primera vez)
echo.

robocopy "%NETWORK_DIR%" "%LOCAL_DIR%" /MIR /NJH /NJS /NDL /NC /NS /NP
if !errorlevel! GEQ 8 (
    echo.
    echo  ERROR: Fallo al copiar archivos (codigo: !errorlevel!).
    echo  Comprueba permisos y espacio en disco.
    pause
    exit /b 1
)

echo.
echo  Copia completada.

:launch
echo  Ejecutando %APP_NAME%...
echo.
start "" "%LOCAL_DIR%\%APP_NAME%.exe"
endlocal
