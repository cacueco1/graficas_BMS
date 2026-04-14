# Análisis de Aplicación BMS — sw-JM

## Resumen General

Aplicación de **adquisición, análisis y visualización de datos de un Battery Management System (BMS)** para un paquete de baterías de ion-litio de 24 celdas. Procesa logs de puertos serie, almacena datos en SQLite y genera gráficas analíticas.

**Archivos:**
| Archivo | Propósito |
|---|---|
| `HMI.py` | Interfaz gráfica (PyQt6) — punto de entrada |
| `BMS_SQLITE_DATABASE.py` | Adquisición de datos y gestión de base de datos SQLite |
| `Graphics.py` | Generación de gráficas con Matplotlib |

**Stack tecnológico:**
- Python + PyQt6 (GUI)
- SQLite3 (base de datos)
- Matplotlib (gráficas)
- Pandas / NumPy (procesamiento de datos)
- Compatible con empaquetado PyInstaller

---

## Arquitectura

```
HMI.py (GUI)
 ├── BMS_SQLITE_DATABASE.py
 │   ├── Acquire()        → Parsea logs → inserta en SQLite
 │   ├── DB()             → Crea esquema de BD
 │   └── export_csv()     → Exporta tablas a CSV
 └── Graphics.py
     └── graphic_bms()    → Lee BD → genera PNGs
```

La GUI lanza las operaciones en hilos de fondo (`QThread`) para no bloquear la interfaz.

---

## HMI.py — Interfaz Gráfica

### Ventana Principal (`VentanaPrincipal`)
- Título: "BMS DATA"
- Tamaño: 600×650 px
- Layout vertical con fondo de imagen (`Aytana.png`)

### Botones

| Botón | Acción |
|---|---|
| **Update** | Parsea archivos `.log` de COM14/COM15 y puebla la base de datos |
| **Graphics** | Genera todas las gráficas analíticas y las guarda como PNG |
| **Export to .CSV** | Abre diálogo de selección de tabla → exporta a CSV con `;` como separador |

### Consola
- `QPlainTextEdit` de solo lectura
- Captura `stdout` y `stderr` vía `EmittingStream` (signal `text_written`)
- Muestra progreso en tiempo real de las operaciones

### Diálogo de Exportación (`export_list_windows`)
- Lista seleccionable con las 8 tablas de la BD
- Botones OK/Cancel

### Ejecución en Background (`UpdateWorker`)
- Worker `QObject` movido a `QThread`
- Métodos: `run_database()`, `run_graphic()`, `run_table(option)`
- Signals: `finished`, `error`
- Diálogo modal `LoadingDialog` mientras se ejecuta

---

## BMS_SQLITE_DATABASE.py — Datos

### Hardware / Comunicación
- **COM14**: Datos de corriente escalonada (step current) → celdas individuales (V, I)
- **COM15**: Datos de monitorización → balanceo, SOH, recalibración, parámetros de celda

### Clase `Acquire` — Parseo de Logs

Lee archivos `.log` del directorio `Logs Moba/` y detecta patrones en cada línea:

| Patrón en log | Método | Datos extraídos |
|---|---|---|
| `C2C established` | `balance_function()` | Balanceo celda-a-celda: celda inyectada/sinked, voltajes, corriente pack |
| `P2C established` | `balance_p2c_function()` | Balanceo pack-a-celda: celda inyectada, voltaje, corriente |
| `RECALIBRATION` | `recalibration_function()` | V celda, Vt estimado, SOC recalibrado vs inicial |
| `Update parameters` | `cell_param_function()` | R0, R, C, SOH_R por celda (raw + filtrado) |
| `Obtained new Q` | `soh_function()` | Q_BOL, Q raw/filtrado, SOC, SOH_C, V0 |
| `Write new Q on SRAM` | `qsram_function()` | Q por celda escrito en SRAM |

Detección de duplicados: `detecting_report()` comprueba si el log ya fue procesado.

Backup automático de BD en `__init__()` via `shutil.copyfile()`.

### Clase `DB` — Esquema de Base de Datos

**Base de datos:** `bms_life_extension_2025.db`

| Tabla | Columnas principales | Propósito |
|---|---|---|
| `reports` | Name | Registro de logs COM15 procesados |
| `reports_stepcurrent` | Name | Registro de logs COM14 procesados |
| `balance` | Date, Hour, Cell_id_inj, V_injected_mV, Cell_id_sink, V_Sinked_mV, V_sink_sub_V_inj, Hour_balancing, Balacing_status, I_PACK_mA | Operaciones de balanceo C2C |
| `balance_p2c` | Date, Hour, Cell_id_inj, V_injected_mV, Hour_balancing, Balacing_status, I_PACK_mA | Operaciones de balanceo P2C |
| `cell_parame` | Date, Hour, Cell_ID, Raw/Filtered R0, R, C (mOhm/mF), SOH_R (%), RBOL | Parámetros de celda |
| `recalibration` | Date, Hour, Cell_ID, V_Cell_mV, Vt_Estim_mV, Recalibrated_SOC, Initial_SOC | Eventos de recalibración |
| `soh` | Date, Hour, Cell_ID, Q_BOL_C, Q raw/filtrado, SOC inicial/final, Coulombs, SOH_C, V_mV, Vt, VOC, V0 | State of Health completo |
| `q_initial_final` | Date, Hour, Q, Status | Valores Q inicial/final |
| `step_current` | Date, Hour, Cell_ID, Voltage_mV, Current_mA | Mediciones de corriente escalonada |
| `q_sram` | Date, Hour, Cell_ID, Q | Q almacenado en SRAM |

### Clase `export_csv` — Exportación
- Exporta cualquier tabla a CSV
- Separador: `;` | Decimal: `,`
- Destino: `CSV_tables/{tabla}.csv`

---

## Graphics.py — Gráficas

### Clase `graphic_bms`

Genera automáticamente todas las gráficas y las guarda en `Graphics/` como PNG (18×14 pulgadas).

Backend: `matplotlib.use("Agg")` (sin ventana, renderizado a archivo).

### Gráficas Generadas

#### 1. SOH R — `soh_r()`

| Gráfica | Ejes | Archivo |
|---|---|---|
| SOH R vs Ciclos | X: ciclos, Y: SOH R (%) | `SOH_R_vs_Cycles.png` |
| SOH R vs Tiempo | X: datetime, Y: SOH R (%) | `SOH_R_vs_Time.png` |

#### 2. Impedancia por grupo de celdas (1-8, 9-16, 17-24)

| Gráfica | Ejes | Rango Y | Archivo |
|---|---|---|---|
| R+R0 vs Tiempo | X: datetime, Y: mOhm | 90-125 | `R+R0_vs_Time_{grupo}.png` |
| R+R0 vs Ciclos | X: ciclos, Y: mOhm | 90-125 | `R+R0_vs_Cycles_{grupo}.png` |

Incluyen **línea de tendencia lineal** (rojo).

#### 3. EOC/EOD — `eoc_eod()`

Detecta End-of-Charge (coulombs: + → −) y End-of-Discharge (coulombs: − → +) por grupo de celdas.

| Gráfica | Ejes | Archivo |
|---|---|---|
| EOC & EOD vs Tiempo | X: datetime, Y: V celda (mV) | `EOC&EOD_vs_Time_{grupo}.png` |
| EOC & EOD vs Ciclo | X: ciclo, Y: V celda (mV) | `EOC&EOD_vs_Cycle_{grupo}.png` |
| SOC (EOC) vs Tiempo | X: datetime, Y: SOC (%) | `SOC_vs_Time_{grupo}.png` |
| SOC (EOD) vs Ciclo | X: ciclo, Y: SOC (%) | `SOC_vs_Cycle_{grupo}.png` |

Todas con línea de tendencia lineal.

#### 4. SOH Resumen — `draw_soh()`

| Gráfica | Contenido | Rango Y | Archivo |
|---|---|---|---|
| SOH R & SOH C vs Tiempo | Rojo: SOH_R, Azul: SOH_C | 35-100% | `SOH_R_SOH_C_vs_Time.png` |
| SOH R & SOH C vs Ciclos | Rojo: SOH_R, Azul: SOH_C | 35-100% | `SOH_R_SOH_C_vs_Cycles.png` |

#### 5. Histogramas de Balanceo

| Gráfica | Contenido | Archivo |
|---|---|---|
| C2C Balancing | Barras azules (inyectado) + rojas (sinked) por celda 1-24 | `Draw_c2c_bar.png` |
| P2C Balancing | Barras azules (inyectado) por celda 1-24 | `Draw_p2c_bar.png` |

---

## Métricas del Sistema de Baterías

| Parámetro | Descripción |
|---|---|
| **24 celdas** | Paquete de baterías de ion-litio |
| **C2C** | Cell-to-Cell balancing (balanceo entre celdas) |
| **P2C** | Pack-to-Cell balancing (balanceo pack → celda) |
| **SOH** | State of Health — salud de la batería (%) |
| **SOC** | State of Charge — carga actual (%) |
| **R0, R** | Resistencias internas de celda (mΩ) |
| **C** | Capacitancia de celda (mF) |
| **Q** | Capacidad de celda (Coulombs) |
| **Q_BOL** | Capacidad Beginning-of-Life (referencia) |
| **V0, VOC** | Tensión en circuito abierto (mV) |
| **EOC/EOD** | End of Charge / End of Discharge |
| **RBOL** | Resistencia Beginning-of-Life |

---

## Flujo de Trabajo

```
1. Conectar hardware BMS (COM14 + COM15)
2. Los logs se generan en "Logs Moba/"
3. Pulsar "Update" → parsea logs → puebla SQLite
4. Pulsar "Graphics" → genera ~20 PNGs en "Graphics/"
5. Pulsar "Export to .CSV" → seleccionar tabla → CSV en "CSV_tables/"
```

---

## Dependencias

```
PyQt6
matplotlib
pandas
numpy
sqlite3 (stdlib)
```

## Estructura de Directorios Esperada

```
ROOT/
├── Codes/
│   ├── HMI.py
│   ├── Graphics.py
│   ├── BMS_SQLITE_DATABASE.py
│   ├── Aytana.png
│   └── bms_life_extension_2025.db
├── Logs Moba/
│   ├── *COM14*.log
│   └── *COM15*.log
├── Graphics/           (generado)
├── CSV_tables/         (generado)
└── Backup/             (generado)
```
