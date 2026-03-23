# GRAPS_LOGS_BMS — Guía de Compilación

## Descripción

**GRAPS_LOGS_BMS** es una aplicación de escritorio para el análisis de logs del bus MIL-STD-1553 (Bus Monitor). Construida con **Python 3.13**, **PySide6/QML** y **PyQtGraph**.

Funcionalidades principales:
- Carga de logs en formato texto CoPilot (`.log`, `.txt`, `.XLS`), RAW hex (`.RAW`) y CSV
- Decodificación ICD de telemetría HK, batería (24 módulos × 5 palabras), feedback y comandos
- Gráficas interactivas con presets (Voltajes, Corrientes, Temperatura, SoC, SOHC, SOHR, HK Num., HK Estado)
- Dashboard BMS con gauges y sparklines
- Soporte para temas claro/oscuro
- Internacionalización (ES/EN)
- Notas en Markdown con vista previa

---

## Estructura del Proyecto

```
graficas/
├── main.py                         # Punto de entrada de la aplicación
├── GRAPS_LOGS_BMS.spec             # Archivo spec de PyInstaller
├── requirements.txt                # Dependencias Python
├── TDE BMS ICDs.xlsx               # Hoja de referencia ICD
│
├── src/                            # ── Código fuente (se empaqueta dentro del .exe) ──
│   ├── __init__.py
│   ├── graph_widget_provider.py    # Proveedor de widgets PyQtGraph para QML
│   ├── icon_provider.py            # Proveedor de iconos QtAwesome para QML
│   ├── managers/
│   │   ├── __init__.py
│   │   ├── graph_manager.py        # Carga, parseo y gestión de gráficas/logs 1553
│   │   ├── notes_manager.py        # Gestión de notas Markdown
│   │   ├── settings_manager.py     # Persistencia de ajustes (JSON)
│   │   ├── theme_manager.py        # Temas claro/oscuro
│   │   └── translation_manager.py  # Traducciones ES/EN
│   ├── i18n/
│   │   ├── __init__.py
│   │   └── translations.py         # Diccionario de cadenas traducidas
│   └── qml/
│       ├── Main.qml                # Interfaz principal QML
│       └── components/             # Componentes QML reutilizables
│
├── data/                           # ── Datos de usuario (NO se empaqueta) ──
│   ├── settings.json               # Configuración de la app
│   └── graphs_meta.json            # Metadatos de gráficas cargadas
│
├── logs/                           # ── Logs del usuario (NO se empaqueta) ──
│   └── (archivos .log, .txt, .XLS, .RAW, .csv)
│
├── notes/                          # ── Notas del usuario (NO se empaqueta) ──
│   └── (archivos .md)
│
└── create_exe/                     # ── Herramientas de compilación ──
    ├── build.py                    # Script automatizado de compilación
    └── BUILD_GUIDE.md              # Este archivo
```

### Arquitectura de rutas (frozen vs desarrollo)

| Variable    | Desarrollo (`python main.py`)       | Compilado (`.exe`)                        |
|-------------|--------------------------------------|-------------------------------------------|
| `BASE_DIR`  | Raíz del proyecto                    | `sys._MEIPASS` (directorio temporal)      |
| `EXE_DIR`   | Raíz del proyecto                    | Carpeta donde está el `.exe`              |

- **`BASE_DIR`** → Recursos empaquetados: `src/qml/`, `src/managers/`, `src/i18n/`, etc.
- **`EXE_DIR`** → Datos de usuario: `data/`, `logs/`, `notes/`

Esto permite que los usuarios coloquen logs y notas junto al ejecutable sin tocar los recursos internos.

---

## Requisitos Previos

### Python
- **Python 3.11 o superior** (probado con Python 3.13)
- Verificar: `python --version`

### Dependencias
Instalar con pip:
```bash
pip install -r requirements.txt
```

Contenido de `requirements.txt`:
| Paquete       | Versión mínima | Uso                              |
|---------------|---------------|----------------------------------|
| PySide6       | ≥ 6.5         | Framework UI (Qt6 + QML)         |
| pyqtgraph     | ≥ 0.13        | Gráficas interactivas            |
| numpy         | ≥ 1.24        | Cálculos numéricos               |
| qtawesome     | ≥ 1.0         | Iconos FontAwesome en QML        |
| markdown      | ≥ 3.4         | Renderizado de notas .md         |
| PyMuPDF       | ≥ 1.22        | (módulo `fitz`) Procesamiento PDF|
| openpyxl      | ≥ 3.1         | Lectura de archivos .xlsx (ICD)  |
| pyinstaller   | ≥ 5.0         | Generación del .exe              |

---

## Compilación

### Opción A: Script automatizado (recomendado)

```bash
cd create_exe
python build.py              # compilación normal (+ copia a red)
python build.py --clean      # limpia build/ y dist/ antes de compilar
python build.py --no-network  # compila sin copiar a la carpeta de red
python build.py --clean --no-network  # limpia + compila, solo local
```

El script realiza automáticamente:
1. Verifica que existan el `.spec` y todas las dependencias
2. (Opcional) Limpia carpetas `build/` y `dist/` anteriores
3. Ejecuta PyInstaller con el archivo `.spec`
4. Crea las carpetas `logs/`, `notes/` y `data/` dentro de la distribución
5. Copia la distribución completa a la carpeta de red compartida (omitible con `--no-network`)

### Opción B: Compilación manual

Desde la raíz del proyecto:
```bash
pyinstaller --noconfirm GRAPS_LOGS_BMS.spec
```

Después crear manualmente las carpetas de usuario:
```bash
mkdir dist\GRAPS_LOGS_BMS\logs
mkdir dist\GRAPS_LOGS_BMS\notes
mkdir dist\GRAPS_LOGS_BMS\data
```

---

## Resultado de la Compilación

```
dist/
└── GRAPS_LOGS_BMS/              # Carpeta de distribución
    ├── GRAPS_LOGS_BMS.exe       # Ejecutable principal
    ├── _internal/               # Librerías y recursos (PyInstaller)
    ├── data/                    # ← Configuración (settings.json, etc.)
    ├── logs/                    # ← El usuario pone aquí sus logs 1553
    └── notes/                   # ← Notas del usuario (.md)
```

> **Nota:** La carpeta `_internal/` es generada por PyInstaller y contiene las DLLs de Qt, Python embebido y los recursos empaquetados. No modificar.

---

## Distribución en Red

Al compilar, el script copia automáticamente el resultado a la carpeta compartida:

```
\\Azucentfiles01.file.core.windows.net\volcpa01\Grupos-F34\Aeroespacio\Proyectos\repos-git\esa-tde-bms\
├── posprocesado.git/          # Repositorio bare del código fuente
└── dist_posprocesado/         # Distribución compilada (ejecutable)
    └── GRAPS_LOGS_BMS/
        ├── GRAPS_LOGS_BMS.exe
        ├── _internal/
        ├── data/
        ├── logs/
        └── notes/
```

Cualquier usuario con acceso a la red puede ejecutar directamente desde ahí o copiar la carpeta `GRAPS_LOGS_BMS/` a su equipo.

> Si la red no está disponible en el momento de compilar, el script avisa pero no falla. Puedes copiar manualmente después o usar `--no-network` para omitir este paso.

---

## Archivo .spec — Detalle

El archivo `GRAPS_LOGS_BMS.spec` controla qué se empaqueta:

### Hidden Imports
PyInstaller no detecta automáticamente todas las dependencias. Se incluyen explícitamente:
- `PySide6.QtQuick.*`, `PySide6.QtQml.*` — Submódulos QML de Qt
- `pyqtgraph.*` — Todos los submódulos de gráficas
- `qtawesome` — Proveedor de iconos
- `markdown` — Renderizado Markdown
- `fitz`, `pymupdf` — PyMuPDF
- `openpyxl` — Lectura de Excel

### Datos Empaquetados (datas)
| Origen                              | Destino en bundle      |
|--------------------------------------|------------------------|
| `src/qml/`                          | `src/qml/`             |
| `src/__init__.py`                   | `src/`                 |
| `src/managers/`                     | `src/managers/`        |
| `src/i18n/`                         | `src/i18n/`            |
| `src/graph_widget_provider.py`      | `src/`                 |
| `src/icon_provider.py`              | `src/`                 |
| Archivos de datos de `qtawesome`    | (automático)           |

### Exclusiones
Se excluyen módulos pesados innecesarios para reducir el tamaño del ejecutable:
- `tkinter`, `matplotlib`, `scipy`, `pandas`, `IPython`, `notebook`

### Configuración del EXE
- **Modo:** Carpeta (`COLLECT`), no archivo único
- **Consola:** Deshabilitada (`console=False`)
- **UPX:** Habilitado (`upx=True`) — comprime binarios si UPX está disponible
- **Icono:** No configurado (cambiar `icon=None` por la ruta a un `.ico` si se desea)

---

## Distribución

Para distribuir la aplicación:

1. Compilar con `build.py` (se copia automáticamente a la red) o con `pyinstaller`
2. Si se compiló con `--no-network` o manualmente, copiar `dist/GRAPS_LOGS_BMS/` al destino
3. Asegurarse de que existan las subcarpetas `logs/`, `notes/` y `data/`
4. El usuario ejecuta `GRAPS_LOGS_BMS.exe` y coloca sus archivos de log en `logs/`

### Carpeta de red
```
\\Azucentfiles01.file.core.windows.net\volcpa01\Grupos-F34\Aeroespacio\Proyectos\repos-git\esa-tde-bms\dist_posprocesado\
```
Contiene siempre la última versión compilada, accesible para todo el equipo.

### Formatos de log soportados
| Formato                | Extensiones          | Detección                                         |
|------------------------|----------------------|---------------------------------------------------|
| CoPilot texto formateado| `.log`, `.txt`, `.XLS` | Cabecera `"CoPilot -- Formatted Monitor Record Export"` |
| RAW hex                | `.RAW`, `.raw`       | Cabecera `"Version\tDataType\tRecordVersion"`     |
| CSV genérico           | `.csv`               | Detección automática de columnas                  |

> La detección de formato es **por contenido**, no por extensión. Un archivo `.XLS` de CoPilot se detecta correctamente como texto formateado.

---

## Fórmulas de Batería (referencia)

Los 24 módulos de batería se decodifican con estas fórmulas:

| Magnitud  | Fórmula                         | Unidad |
|-----------|----------------------------------|--------|
| Voltaje   | `raw / 15`                       | mV     |
| Corriente | `(raw − 32760) / 9.1`           | mA     |
| Temperatura| `(raw − 19500) / 0.65`          | °C     |
| SoC       | `byte_bajo / 2.5`               | %      |
| SOHC      | `byte_alto / 2.5`               | %      |
| SOHR      | `byte_alto / 2.5`               | %      |

---

## Solución de Problemas

| Problema | Solución |
|----------|----------|
| `ModuleNotFoundError` al compilar | Ejecutar `pip install -r requirements.txt` |
| `.exe` no arranca (sin error) | Compilar con `console=True` en el `.spec` para ver errores |
| Gráficas no aparecen | Verificar que `pyqtgraph` y `numpy` están instalados |
| Iconos no cargan | Verificar que `qtawesome` está instalado y sus data files se empaquetan |
| `toFixed` error al abrir XLS | Confirmar que se usa la versión con guarda `a.v_avg === undefined` |
| Tamaño del .exe muy grande | Los submódulos de PySide6 son pesados (~200 MB). Es normal. |
