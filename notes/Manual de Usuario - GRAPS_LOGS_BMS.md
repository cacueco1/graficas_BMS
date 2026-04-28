# Manual de Usuario — GRAPS_LOGS_BMS

## Índice

1. [Introducción](#introducción)
2. [Requisitos e Inicio](#requisitos-e-inicio)
3. [Interfaz General](#interfaz-general)
4. [Carga de Datos](#carga-de-datos)
5. [Barra Lateral — Gráficas](#barra-lateral--gráficas)
6. [Visualización de Gráficas](#visualización-de-gráficas)
7. [Formato 1553 ICD — Pestañas Especiales](#formato-1553-icd--pestañas-especiales)
8. [Análisis BMS (COM15)](#análisis-bms-com15)
9. [Tipos de Gráfica](#tipos-de-gráfica)
10. [Interacción con las Gráficas](#interacción-con-las-gráficas)
11. [Menú Contextual de Gráfica](#menú-contextual-de-gráfica)
12. [Timeline Multi-Gráfica](#timeline-multi-gráfica)
13. [Anotaciones: Marcadores y Umbrales](#anotaciones-marcadores-y-umbrales)
14. [Exportación de Datos e Imágenes](#exportación-de-datos-e-imágenes)
15. [Notas](#notas)
16. [Configuración](#configuración)
17. [Atajos de Teclado y Ratón](#atajos-de-teclado-y-ratón)

---

## Introducción

**GRAPS_LOGS_BMS** es una aplicación de escritorio para la visualización y análisis de logs de bus MIL-STD-1553, logs de comunicaciones serie (COM/MobaXterm) y archivos CSV genéricos de instrumentación. Permite cargar múltiples fuentes de datos, visualizar gráficas interactivas, tomar notas en Markdown y exportar resultados.

---

## Requisitos e Inicio

- **Sistema Operativo:** Windows 10/11
- **Resolución mínima:** 900 × 600 px (recomendada: 1280 × 800)
- **Inicio:** Ejecutar `GRAPS_LOGS_BMS.exe` (o `main.py` en entorno de desarrollo)
- La aplicación arranca con la ventana principal y una barra lateral a la izquierda

### Estructura de carpetas

| Carpeta  | Contenido                                       |
|----------|-------------------------------------------------|
| `logs/`  | Archivos de datos a analizar                    |
| `notes/` | Notas creadas por el usuario (Markdown, etc.)   |
| `data/`  | Configuración persistente (`settings.json`)     |

---

## Interfaz General

La ventana se divide en tres zonas principales:

```
┌──────────────┬───────────────────────────────  ──┐
│              │                                   │
│  Barra       │       Área de Gráficas            │
│  Lateral     │   (hasta 4 gráficas visibles)     │
│              │                                   │
│ · Gráficas   │                                   │
│ · Notas      │                                   │
│ · Ajustes    │                                   │
│              │                                   │
└──────────────┴──────────────────────────────  ───┘
```

1. **Barra lateral izquierda** — Lista de gráficas añadidas, acceso a Notas y Configuración.
2. **Área central** — Paneles de visualización de gráficas (1 a 4 simultáneamente).
3. **Barra de estado inferior** — Mensajes de confirmación, errores y estado de carga.

---

## Carga de Datos

### Añadir una gráfica

1. Pulsar el botón **"Añadir Gráfica"** en la barra lateral.
2. Se abre un diálogo con:
   - Un campo de texto para el **nombre** de la gráfica.
   - Un selector de archivo con botón de exploración.
   - Una lista rápida de archivos disponibles en la carpeta `logs/`.
   - Los archivos ya añadidos aparecen marcados como *"ya añadido"*.

### Formatos soportados

| Extensiones               | Formato detectado | Descripción                                        |
|---------------------------|-------------------|----------------------------------------------------|
| `.log`, `.RAW`, `.raw`    | **1553 ICD**      | Logs binarios de bus MIL-STD-1553                  |
| `.log` (COM14)            | **COM14**         | Logs de medidas Step-Current por celda             |
| `.log` (COM15)            | **COM15**         | Logs de monitorización BMS (SOH, balanceo, Q, recalibración) |
| `.csv`, `.txt`, `.xls`    | **CSV**           | Archivos CSV genéricos de instrumentación          |

> **Detección automática COM14/COM15:** La aplicación identifica el subtipo inspeccionando las líneas del log. Los archivos COM15 habilitan la pestaña de **Análisis BMS**.

El filtro del diálogo de archivos acepta: `*.log *.csv *.txt *.RAW *.raw *.XLS *.xls` y también *"Todos los archivos (*)"*.

> **Detección automática:** La aplicación detecta el formato del archivo (1553, COM o CSV) de forma automática analizando su contenido.

### Selección de columnas (CSV multi-columna)

Si el archivo CSV contiene múltiples columnas de datos:

- **Clic simple** en una columna → selecciona esa columna individual.
- **Ctrl + Clic** → selecciona varias columnas (hasta 4) para graficarlas juntas en la misma gráfica.

Aparece el mensaje: *"Este archivo contiene múltiples columnas de datos. Haz clic para seleccionar una columna, o usa Ctrl+Clic para seleccionar varias y graficarlas juntas."*

---

## Barra Lateral — Gráficas

### Lista de gráficas

Al añadir gráficas, aparecen en la barra lateral izquierda. Cada elemento muestra:

- **Nombre** de la gráfica (editable).
- **Estado** (Cargado / Error).
- Indicador visual de **selección** (resaltado de color).

### Seleccionar gráficas para visualizar

- **Clic** en una gráfica → la selecciona como única gráfica visible.
- **Ctrl + Clic** → añade o quita la gráfica de la selección múltiple (hasta 4 gráficas simultáneas).
- Si se intenta seleccionar más de 4, aparece el aviso: *"Máximo 4 gráficas seleccionadas"*.

### Menú contextual de la barra lateral

Clic derecho sobre una gráfica de la lista para acciones rápidas (renombrar, eliminar, etc.). También se puede eliminar una gráfica con el botón de papelera.

---

## Visualización de Gráficas

### Disposición multi-gráfica

Se pueden ver **hasta 4 gráficas** simultáneamente en el área central. La disposición se configura en **Ajustes**:

**2 Gráficas:**
- Lado a lado
- Apiladas (vertical)

**3 Gráficas:**
- 2 arriba + 1 abajo
- 1 arriba + 2 abajo
- 1 izquierda + 2 derecha
- 2 izquierda + 1 derecha
- 3 apiladas

**4 Gráficas:**
- Cuadrícula 2×2
- 4 apiladas
- 1 arriba + 3 abajo

### Cabecera de cada panel

Cada panel de gráfica muestra en su cabecera:
- **Número de orden** (badge numérico).
- **Nombre** de la gráfica.
- **Botón de recarga** (icono de sync).
- **Botón de quitar de la vista** (×), visible cuando hay más de una gráfica seleccionada.

---

## Formato 1553 ICD — Pestañas Especiales

Cuando se carga un archivo en formato **1553 ICD**, el panel muestra tres pestañas:

### Pestaña "Telemetría"

Muestra los datos decodificados del bus 1553:

- **Estadísticas generales:**
  - Registros totales
  - Duración
  - ΔT promedio / mínimo / máximo
  - Errores y Avisos
  - Cambios totales
  - Tipos de mensaje

- **Dashboard BMS (Batería):**
  - Tarjetas resumen: V avg (mV), I total (mA), T max (°C), SoC min (%), ΔV (mV)
  - Tabla de 24 módulos de batería con: Voltage, Current, Temperature, SoC, SOHC, SOHR
  - Fórmulas de conversión: `V=raw/15  I=(raw−32760)/9.1  T=(raw−19500)/0.65  SoC,SOHC,SOHR=byte/2.5`

- **Navegador de registros HK:**
  - Barra deslizante para navegar entre registros HK
  - Botones: ◀ Primero, ◀ Anterior, ▶ Siguiente, ▶ Último

### Pestaña "Datos Crudos"

Permite inspeccionar y buscar en el log bruto:

- **Barra de búsqueda:**
  - Placeholder: *"Buscar / Ir a línea..."*
  - Soporta búsqueda de texto (subcadena, insensible a mayúsculas) y salto a número de línea.
  - Botón `.*` para activar/desactivar regex.
  - Máximo 500 resultados mostrados.
  - Navegación entre resultados con botones ◀ / ▶ y contador "N de M".

- **Filtros por tipo de mensaje** (chips de colores):
  - **HK** — Housekeeping (cian)
  - **CMD** — Comandos (naranja)
  - **FB** — Feedback (púrpura)
  - **SYNC** — Sincronización (verde)
  - **OTHER** — Otros (gris)

- **Navegación de errores y avisos:**
  - **ERR** con contador — saltar entre errores
  - **WARN** con contador — saltar entre avisos
  - **🔖** con contador — saltar entre bookmarks

- **Opciones:**
  - **↩** Ajuste de línea (word wrap toggle)

### Pestaña "Gráficas"

Permite seleccionar columnas de datos para graficar:

- **Grupos de columnas organizados:**
  - Módulos Batería
  - Telemetría HK
  - HK Numérico
  - HK Estado / Flags
  - Feedback
  - Comandos
  - Datos Crudos

- **Botones de selección:**
  - **Todo** — Seleccionar todas las columnas
  - **Ninguno** — Deseleccionar todas
  - **Graficar** — Generar la gráfica con las columnas seleccionadas
  - **Limpiar** — Limpiar la gráfica actual

---

## Análisis BMS (COM15)

Cuando se carga un archivo **COM15**, el panel muestra tres pestañas: **Dashboard**, **Análisis COM15** y **Gráficas**. Esta sección describe el flujo completo de trabajo con datos BMS.

---

### 8.1 Dashboard BMS

El Dashboard es el punto de entrada para ingestar los logs en la base de datos SQLite interna.

#### Selección de carpeta y logs

1. Pulsar **"Seleccionar carpeta de logs"** → explorador de carpetas.
2. La aplicación escanea la carpeta buscando archivos `.log` compatibles con COM15.
3. Se muestra un diálogo con la lista de candidatos encontrados, indicando para cada uno si ya fue procesado anteriormente.
4. Marcar los logs deseados y pulsar **"Parsear seleccionados"** → los datos se insertan en la base de datos.
5. El panel muestra el progreso línea a línea y, al terminar, el total de filas insertadas por tabla.

> Una vez procesados los logs, la pestaña **Análisis COM15** se activa automáticamente con los datos disponibles.

#### Tarjetas de resumen (Dashboard)

El Dashboard muestra tarjetas con los valores más recientes de la batería:

| Tarjeta           | Contenido                                         |
|-------------------|---------------------------------------------------|
| SOH_R Batería     | Último SOH de Resistencia de toda la batería (%)  |
| SOH_C Batería     | Último SOH de Coulombios de toda la batería (%)   |
| Registros totales | Número total de filas en la tabla `soh`           |
| Logs procesados   | Número de archivos COM15 ya ingestados            |

#### Gráficas de resumen del Dashboard

| Gráfica                   | Descripción                                                   |
|---------------------------|---------------------------------------------------------------|
| SOH R y SOH C (batería)   | Evolución temporal de SOH_R (rojo) y SOH_C (azul) global     |
| Impedancia R+R0 (1-8)     | Tendencia de la impedancia total del primer grupo de celdas   |

Estas gráficas usan el componente reutilizable **LineChartCanvas** con eje X configurable (tiempo/ciclos).

---

### 8.2 Análisis COM15 — Panel principal

El panel de análisis está organizado en **7 familias de gráficas**. Seleccionar una familia en la barra superior carga automáticamente los datos y ajusta los controles disponibles.

#### Barra de familias

```
[ F1 SOH R y SOH C ]  [ F2 Impedancia R+R0 ]  [ F3 EOC/EOD Voltaje ]  [ F4 SOC EOC/EOD ]
[ F5 Balanceo C2C/P2C ]  [ F6 SOH Bateria ]  [ F7 Q SRAM/Recal ]
```

La familia activa se resalta con el color de acento. Al cambiar de familia:
- Se aplica automáticamente la sub-vista correcta.
- El selector **Tiempo / Ciclos** se oculta si la familia no lo requiere (ej. F5 Balanceo).
- El selector de **Grupo de celdas** se oculta si la familia trabaja sobre la batería completa (ej. F6).

#### Controles de contexto

| Control              | Valores              | Aplica a                         |
|----------------------|----------------------|----------------------------------|
| **Tiempo / Ciclos**  | Tiempo · Ciclos      | F1, F2, F3, F4, F6, F7           |
| **Grupo de celdas**  | 1-8 · 9-16 · 17-24   | F1, F2, F3, F4, F5, F7           |

> Cambiar el grupo recarga los datos del grupo seleccionado desde la base de datos.

#### Indicador SOH batería

En la cabecera del panel (familias F1 y F6) aparece el texto con el último valor registrado:
```
SOH batería: R=92.45%  C=88.10%
```

---

### 8.3 Descripción de cada familia

#### F1 — SOH R y SOH C por celda

Muestra la evolución del State of Health por celda para el grupo seleccionado.

- **Gráfica SOH_R (%):** Scatter de SOH de Resistencia por celda + línea de tendencia roja global.
- **Gráfica SOH_C (%):** Scatter de SOH de Coulombios por celda + línea de tendencia roja global.
- Cada celda del grupo se representa en un color distinto (hasta 8 colores cíclicos).
- El eje X puede ser timestamp absoluto o índice de ciclo.

#### F2 — Impedancia R+R0

Desglosa la impedancia interna de cada celda del grupo.

- **Gráfica R0 filtrada (mΩ):** Resistencia inicial por celda + trend.
- **Gráfica R filtrada (mΩ):** Resistencia incremental por celda + trend.
- **Gráfica R+R0 filtrada (mΩ):** Impedancia total por celda + trend.
- Rango Y típico: 90–125 mΩ (se ajusta automáticamente a los datos reales).

#### F3 — EOC/EOD Voltaje

Visualiza los eventos de fin de carga (EOC) y fin de descarga (EOD) detectados por el BMS.

- **Gráfica Tensión (mV):** Voltaje de celda en cada evento EOC (verde) y EOD (rojo) + líneas de tendencia.
- **Gráfica SOC (%):** SOC en el momento del evento EOC/EOD + tendencias.
- El contador de eventos `EOC (N) / EOD (N)` aparece en la leyenda de cada gráfica.
- Detección: transición de corriente coulómbica + → – para EOC; – → + para EOD.

#### F4 — SOC EOC/EOD

Correlación entre SOC y ciclos de carga/descarga.

- **Gráfica SOC Inicial / Final (%):** Scatter de SOC_inicial (sólido) y SOC_final (semitransparente) por celda. Marcadores superpuestos de eventos EOC (verde) y EOD (rojo).
- **Gráfica Q filtrada (C):** Capacidad Q filtrada por celda + tendencia global.

#### F5 — Balanceo C2C / P2C

Histogramas de operaciones de balanceo sobre las 24 celdas.

- **Histograma C2C:** Barras azules = celdas inyectadas; barras rojas = celdas que absorbieron (sinked). El grupo activo se resalta con mayor opacidad.
- **Histograma P2C:** Barras verdes con el conteo de inyecciones Pack-to-Cell por celda.
- **Fila de totales:** Muestra los acumulados para el grupo y para las 24 celdas:
  ```
  C2C Inj 1-8: 245  |  Total: 718     C2C Sink 1-8: 198  |  Total: 657     P2C Inj 1-8: 34  |  Total: 91
  ```
- No usa eje de tiempo; el selector Tiempo/Ciclos está oculto.

#### F6 — SOH Batería (global)

Vista de la salud de toda la batería en una sola gráfica.

- **Gráfica dual SOH_R + SOH_C:** Línea roja = SOH_R; línea azul = SOH_C. Rango Y fijo 35–100%. Líneas de tendencia de regresión lineal para cada serie.
- Leyenda con el último valor de cada indicador:
  ```
  ● SOH_R (92.1%)   ● SOH_C (88.4%)
  ```
- No usa selector de grupo (trabaja sobre toda la batería).

#### F7 — Q SRAM y Recalibración

Análisis de la capacidad almacenada en SRAM y eventos de recalibración.

- **Gráfica Q SRAM (C):** Scatter de Q filtrada por celda. Se superponen **marcas verticales en ámbar** en las posiciones temporales de cada evento de recalibración. Tendencia global en rojo.
- **Gráfica V celda en recalibración (mV):** Scatter del voltaje medido en cada evento de recalibración por celda + tendencia global.

---

### 8.4 Exportación de datos BMS

#### Exportar familia

El botón **"Exportar familia"** (en la fila de exportación) escribe a CSV únicamente las tablas relevantes para la familia activa:

| Familia | Tablas exportadas                          |
|---------|--------------------------------------------|
| F1      | `soh`, `cell_params`                       |
| F2      | `cell_params`                              |
| F3      | `soh`                                      |
| F4      | `soh`, `q_sram`                            |
| F5      | `balance_c2c`, `balance_p2c`               |
| F6      | `cell_params`                              |
| F7      | `soh`, `q_sram`, `recalibration`           |

Los archivos se guardan en `CSV_tables/<tabla>.csv` dentro de la carpeta del log.

Al finalizar, la barra de estado muestra:
```
✓ F5 Balanceo C2C/P2C → 2 tablas, 1453 filas
```

#### Exportar tabla individual

Junto al botón "Exportar familia" hay botones individuales para cada tabla disponible:
`cell_params` · `soh` · `balance_c2c` · `balance_p2c` · `recalibration` · `q_sram`

#### Formato de los CSV exportados

| Parámetro     | Valor                |
|---------------|----------------------|
| Separador     | `;` (punto y coma)   |
| Decimal       | `,` (coma)           |
| Codificación  | UTF-8                |
| Cabecera      | Nombres de columna en la primera fila |

---

### 8.5 Tablas de la base de datos BMS

Todos los datos parseados se almacenan en una base de datos SQLite local (`bms_data.db`) generada junto a la carpeta de logs.

| Tabla            | Contenido                                                       |
|------------------|-----------------------------------------------------------------|
| `reports`        | Registro de logs COM15 ya procesados (evita duplicados)         |
| `cell_params`    | Parámetros eléctricos por celda: R0, R, C, SOH_R, RBOL        |
| `soh`            | Instantáneas de SOH: SOH_R, SOH_C, Q, SOC, V0                 |
| `balance_c2c`    | Eventos Cell-to-Cell: celda inyectada, celda absorbente, voltajes, I_pack |
| `balance_p2c`    | Eventos Pack-to-Cell: celda inyectada, voltaje, I_pack         |
| `recalibration`  | Eventos de recalibración: V_cell, Vt_estim, SOC inicial/recalibrado |
| `q_sram`         | Escrituras de Q en SRAM por celda                              |
| `step_current`   | Medidas Step-Current de COM14 (I-V por celda)                  |

---

## Tipos de Gráfica

Desde el menú contextual (clic derecho) → **"Tipo de gráfica"**, se puede elegir entre 8 tipos:

| Tipo                    | Descripción                                                     |
|-------------------------|-----------------------------------------------------------------|
| **Línea continua**      | Línea sólida estándar (tipo por defecto)                        |
| **Puntos (Scatter)**    | Puntos individuales con línea de regresión                      |
| **Línea + Puntos**      | Línea con marcadores en cada punto de datos                     |
| **Barras**              | Gráfico de barras verticales                                    |
| **Área rellena**        | Área sombreada bajo la curva                                    |
| **Escalón (Step)**      | Estilo escalera / escalón                                       |
| **Media móvil**         | Línea de media móvil suavizada                                  |
| **Curva de tendencia**  | Ajuste polinómico / curva de tendencia                          |

El tipo seleccionado actualmente se indica con un marcador ● en el menú.

---

## Interacción con las Gráficas

### Zoom

- **Rueda del ratón** — Zoom in/out centrado en la posición del cursor.
- **Doble clic** — Restablecer zoom para ver todos los datos.
- Tooltip inferior: *"Scroll para zoom · Doble click para restablecer"*.

### Desplazamiento (Pan)

- **Arrastrar con clic izquierdo** — Mover la vista de la gráfica.

### Cruceta (Crosshair)

- Se activa/desactiva desde el menú contextual.
- Muestra líneas vertical y horizontal siguiendo al cursor.
- Indica las coordenadas X e Y del punto más cercano (con unidades si están disponibles).
- Modo **"Puntero libre"** — la cruceta sigue al ratón libremente.
- Modo **"Seguir gráfica"** — la cruceta se ajusta al punto de datos más cercano.

### Sync Zoom X

- Desde el menú contextual: **"🔗 Sync Zoom X"**.
- Cuando está activado, al hacer zoom en una gráfica, todas las gráficas visibles se sincronizan en el eje X.
- El texto cambia a *"🔗 Sync Zoom X (activado)"* cuando está activo.

### Eje X — Timestamp vs Segundos

- Desde el menú contextual: **"Eje X → Timestamp"** / **"Eje X → Segundos"**.
- Alterna entre mostrar marcas de tiempo absolutas o tiempo relativo en segundos.

### Pantalla completa

- Desde el menú contextual: **"Pantalla completa"**.
- La gráfica ocupa toda la ventana.
- Para salir: **"Salir de pantalla completa"** o tecla **Esc**.

---

## Menú Contextual de Gráfica

Al hacer **clic derecho** sobre una gráfica se muestra el menú con las siguientes opciones:

### Exportación

| Opción                            | Acción                                   |
|-----------------------------------|------------------------------------------|
| **Guardar como PNG**              | Exportar la gráfica como imagen PNG      |
| **Exportar datos CSV**            | Guardar los datos en formato CSV         |
| **Exportar todo decodificado (CSV)** | Exportar todos los datos decodificados (solo 1553) |
| **Copiar al portapapeles**        | Copiar la imagen al portapapeles del SO  |

### Análisis

| Opción                            | Acción                                                   |
|-----------------------------------|----------------------------------------------------------|
| **Análisis de datos**             | Muestra un panel con estadísticas (min, max, media, etc.) |
| **Resumen todos los parámetros**  | Resumen estadístico de todas las columnas                |

### Visualización

| Opción                             | Acción                                        |
|------------------------------------|-----------------------------------------------|
| **Restablecer zoom**               | Volver a la vista completa de todos los datos |
| **Eje X → Timestamp / Segundos**   | Cambiar formato del eje X                     |
| **Mostrar / Ocultar unidades**     | Mostrar u ocultar unidades en los ejes        |
| **Puntero libre / Seguir gráfica** | Modo de cruceta                               |
| **🔗 Sync Zoom X**                 | Sincronizar zoom horizontal entre gráficas    |
| **Pantalla completa**              | Expandir al tamaño completo de ventana        |

### Tipo de gráfica

| Opción                | Submenu con 8 tipos de gráfica |
|-----------------------|--------------------------------|
| **Tipo de gráfica →** | Línea continua, Puntos, Línea + Puntos, Barras, Área rellena, Escalón, Media móvil, Curva de tendencia |

### Anotaciones

| Opción                  | Acción                                |
|-------------------------|---------------------------------------|
| **Añadir marcador**     | Colocar un marcador en la posición X  |
| **Añadir umbral**       | Añadir una línea horizontal de umbral |
| **Borrar anotaciones**  | Eliminar todos los marcadores/umbrales|

### Gestión

| Opción                  | Acción                               |
|-------------------------|---------------------------------------|
| **Combinar con...**     | Submenu para combinar con otra gráfica |
| **Renombrar gráfica**   | Cambiar el nombre de la gráfica       |
| **Recargar datos**      | Re-leer el archivo de datos desde disco |
| **Quitar de la vista**  | Deseleccionar la gráfica (cuando hay más de una) |

---

## Timeline Multi-Gráfica

La función Timeline permite superponer varias gráficas del mismo tipo en una única línea temporal compartida.

### Activación

Desde la barra lateral, con la tecla **Alt** o **AltGr** pulsada al hacer clic en una gráfica:

| Tecla + Clic       | Modo                  | Descripción                                        |
|---------------------|-----------------------|----------------------------------------------------|
| **Alt + Clic**      | **Con huecos**        | Muestra los datos en su timestamp real; las zonas sin datos quedan vacías |
| **AltGr + Clic**    | **Consecutivo**       | Los datos se colocan uno después de otro sin huecos |

### Uso

1. **Initiar timeline:** Alt+Clic (o AltGr+Clic) sobre la primera gráfica en la barra lateral.
2. **Añadir gráficas:** Repetir Alt+Clic (o AltGr+Clic) sobre otras gráficas → se añaden al timeline.
3. **Visualización:** Las gráficas se muestran combinadas con separadores verticales entre segmentos. Un badge en la esquina inferior izquierda indica el modo activo y lista los segmentos con sus colores asignados.
4. **Cerrar timeline:** Clic derecho → **"Cerrar timeline"**, o pulsar el botón × en el badge del timeline.

### Badge del Timeline

Cuando el timeline está activo, aparece un badge semi-transparente en la esquina inferior izquierda que muestra:

- **Modo:** "Timeline (con huecos)" o "Timeline (consecutivo)"
- **Lista de segmentos** con un cuadrado de color identificativo para cada gráfica
- **Botón ×** para cerrar el timeline

---

## Anotaciones: Marcadores y Umbrales

### Marcadores

- **Añadir:** Menú contextual → **"Añadir marcador"**.
- Se coloca un marcador vertical en la posición X actual del cursor.
- Muestra la coordenada X en la etiqueta.

### Umbrales

- **Añadir:** Menú contextual → **"Añadir umbral"**.
- Se coloca una línea horizontal en el valor Y actual del cursor.
- Útil para marcar límites operativos o valores de referencia.

### Borrar anotaciones

- Menú contextual → **"Borrar anotaciones"** elimina todos los marcadores y umbrales de la gráfica actual.

---

## Exportación de Datos e Imágenes

### Guardar como PNG

1. Clic derecho sobre la gráfica → **"Guardar como PNG"**.
2. Se abre un diálogo para elegir nombre y ubicación.
3. La gráfica se exporta como imagen PNG.
4. Confirmación: *"Guardado correctamente"*.

### Exportar datos CSV

1. Clic derecho → **"Exportar datos CSV"**.
2. Se genera un archivo CSV con:
   - Cabecera: `# nombre_gráfica`
   - Nombres de columnas: `# x, serie1, serie2, ...`
   - Filas de datos: `valor_x, valor_y1, valor_y2, ...`

### Exportar todo decodificado (CSV)

- Solo disponible para datos **1553 ICD**.
- Exporta todos los datos decodificados en un único archivo CSV.

### Copiar al portapapeles

- Clic derecho → **"Copiar al portapapeles"**.
- Copia la imagen de la gráfica al portapapeles del sistema operativo.
- Confirmación: *"Copiado al portapapeles"*.

---

## Notas

El sistema de notas permite documentar observaciones sobre los datos analizados.

### Acceso

Pulsar la sección **"Notas"** en la barra lateral izquierda.

### Crear una nota

1. Pulsar **"Nueva nota"**.
2. Introducir el nombre en el campo *"Nombre de la nota"*.
3. Se crea un archivo Markdown con la plantilla:
   ```markdown
   # Nombre de la nota
   ## Subtitulo
   ```
4. Se abre directamente en el editor.

### Editar una nota

Pulsar sobre una nota en la lista para abrirla. Hay tres modos de visualización:

| Modo              | Descripción                                    |
|-------------------|------------------------------------------------|
| **Editar**        | Editor de texto con Markdown                   |
| **Vista previa**  | Renderizado HTML de la nota                    |
| **Ambas**         | Vista partida: editor a la izquierda, vista previa a la derecha |

El placeholder del editor indica: *"Escribe tu nota en Markdown..."*

### Guardar una nota

- Pulsar el botón **"Guardar"**.
- También se guarda automáticamente al cambiar de nota o perder el foco.
- Confirmación: *"Nota guardada"*.

### Renombrar una nota

- Clic derecho sobre la nota → **"Renombrar nota"**.

### Eliminar una nota

- Clic derecho sobre la nota → **"Eliminar nota"**.
- Se muestra un diálogo de confirmación antes de borrar.

### Tipos de archivo soportados

Las notas pueden ser de tipo:

| Extensión       | Badge mostrado |
|-----------------|----------------|
| `.md`           | MD             |
| `.txt`          | TXT            |
| `.json`         | JSON           |

Si no hay notas creadas, se muestra el mensaje: *"Sin notas. Crea una nueva."*

---

## Configuración

Acceder desde la sección **"Configuración"** (o **"Ajustes"**) en la barra lateral.

### Idioma

| Opción        | Descripción                                   |
|---------------|-----------------------------------------------|
| **Español**   | Interfaz en español (por defecto)             |
| **Inglés**    | Interfaz en inglés                            |

Todos los textos de la interfaz se traducen al cambiar de idioma.

### Tema

| Opción          | Descripción                      |
|-----------------|----------------------------------|
| **Modo Oscuro** | Fondo oscuro, texto claro        |
| **Modo Claro**  | Fondo claro, texto oscuro        |

### Color de acento

Un selector de color con 8 opciones predefinidas:

- Cian, Azul, Púrpura, Rosa, Rojo, Naranja, Amarillo, Verde

El color de acento se aplica a botones, resaltados y elementos interactivos de toda la interfaz.

### Disposición de gráficas

Configura cómo se organizan los paneles cuando hay múltiples gráficas seleccionadas:

**2 Gráficas:**
```
┌────┬────┐    ┌──────────┐
│    │    │    │          │
│ 1  │ 2  │    │    1     │
│    │    │    ├──────────┤
└────┴────┘    │    2     │
Lado a lado    └──────────┘
               Apiladas
```

**3 Gráficas:**
```
┌────┬────┐    ┌──────────┐    ┌────┬──────┐
│ 1  │ 2  │    │    1     │    │    │  2   │
├────┴────┤    ├────┬─────┤    │ 1  ├──────┤
│    3    │    │ 2  │  3  │    │    │  3   │
└─────────┘    └────┴─────┘    └────┴──────┘
2 arriba       1 arriba        1 izq +
+ 1 abajo      + 2 abajo       2 derecha
```

**4 Gráficas:**
```
┌────┬────┐    ┌──────────┐    ┌──────────┐
│ 1  │ 2  │    │    1     │    │    1     │
├────┼────┤    ├──────────┤    ├──┬──┬────┤
│ 3  │ 4  │    │    2     │    │ 2│ 3│ 4  │
└────┴────┘    ├──────────┤    └──┴──┴────┘
Cuadrícula     │    3     │    1 arriba
2×2            ├──────────┤    + 3 abajo
               │    4     │
               └──────────┘
               4 apiladas
```

### Persistencia

Todos los ajustes se guardan automáticamente en `data/settings.json` y se mantienen entre sesiones.

---

## Atajos de Teclado y Ratón

### Ratón

| Acción                     | Efecto                                            |
|----------------------------|---------------------------------------------------|
| **Clic** en barra lateral  | Seleccionar gráfica (única)                       |
| **Ctrl + Clic** en barra lateral | Añadir/quitar de selección múltiple (hasta 4) |
| **Alt + Clic** en barra lateral  | Añadir al timeline con huecos                |
| **AltGr + Clic** en barra lateral | Añadir al timeline consecutivo              |
| **Clic derecho** en gráfica | Abrir menú contextual                            |
| **Arrastrar** en gráfica   | Desplazamiento (pan)                              |
| **Rueda** en gráfica       | Zoom in / out                                     |
| **Doble clic** en gráfica  | Restablecer zoom                                  |

### Teclado

| Tecla               | Contexto            | Efecto                                |
|----------------------|---------------------|---------------------------------------|
| **Ctrl + Clic**     | Selección columnas CSV | Seleccionar múltiples columnas     |
| **Enter**           | Búsqueda Datos Crudos | Ejecutar búsqueda / Ir a línea     |
| **Esc**             | Pantalla completa   | Salir de pantalla completa            |

---

## Resolución de Problemas

| Problema                                        | Solución                                                                      |
|-------------------------------------------------|-------------------------------------------------------------------------------|
| No aparecen archivos en el diálogo              | Verificar que los archivos estén en la carpeta `logs/`                        |
| La gráfica no carga                             | Comprobar que el formato del archivo sea compatible                            |
| "Máximo 4 gráficas seleccionadas"               | Deseleccionar una gráfica antes de añadir otra                                |
| El timeline no se activa                        | Usar Alt+Clic o AltGr+Clic (no clic simple)                                  |
| Los datos no se actualizan                      | Usar "Recargar datos" desde el menú contextual                                |
| La pestaña Análisis COM15 está gris             | Es necesario parsear al menos un log COM15 desde el Dashboard BMS             |
| "Sin datos" en una familia de gráficas          | El log procesado no contiene ese tipo de evento; verificar que sea COM15      |
| El log aparece como "ya procesado" pero sin datos | Borrar la base de datos `bms_data.db` y volver a parsear                   |
| CSV exportado con comas en lugar de puntos      | Comportamiento esperado: el formato usa separador `;` y decimal `,` (europeo) |
| Q SRAM muestra marcas ámbar vacías              | No hay eventos de recalibración en el rango de celdas seleccionado            |

---

*Manual generado para GRAPS_LOGS_BMS v1.1 — Incluye módulo de Análisis BMS (COM15)*
