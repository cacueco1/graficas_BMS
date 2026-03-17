# Graph Viewer

Aplicación moderna de visualización de gráficas con Python, QML y PyQtGraph.

## Características

- **Interfaz moderna** con QML y barra lateral
- **Modo claro/oscuro** con cambio instantáneo
- **Bilingüe** (Español / Inglés)
- **Persistencia** - Las gráficas se mantienen al cerrar la aplicación
- **Importación de logs** - Soporte CSV con formato `x,y` por línea
- **PyInstaller** - Preparado para generar ejecutable

## Estructura del Proyecto

```
graficas/
├── main.py                     # Punto de entrada
├── requirements.txt            # Dependencias
├── graph_viewer.spec           # Configuración PyInstaller
├── .gitignore
├── data/
│   └── settings.json           # Configuración persistente
├── logs/                       # ← Coloca tus archivos de log aquí
│   ├── .gitkeep
│   └── sample.csv              # Ejemplo de log
├── src/
│   ├── graph_widget_provider.py
│   ├── qml/
│   │   └── Main.qml            # Interfaz QML principal
│   ├── i18n/
│   │   └── translations.py     # Traducciones ES/EN
│   ├── managers/
│   │   ├── settings_manager.py # Persistencia de ajustes
│   │   ├── theme_manager.py    # Temas claro/oscuro
│   │   ├── graph_manager.py    # Gestión de gráficas
│   │   └── translation_manager.py
│   └── assets/
│       └── icons/
└── venv/                       # Entorno virtual
```

## Inicio Rápido

```bash
# Activar entorno virtual
.\venv\Scripts\Activate.ps1

# Ejecutar la aplicación
python main.py
```

## Formato de Logs

Archivos CSV con formato:
```
# Comentarios con #
x_value, y_value
0, 1.5
1, 2.3
...
```

## Generar Ejecutable

```bash
pyinstaller graph_viewer.spec
```

El ejecutable se generará en `dist/GraphViewer/`.
