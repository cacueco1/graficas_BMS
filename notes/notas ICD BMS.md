# ICD BMS - Documento de Referencia

## Introduccion

Este documento describe la estructura del ICD (Interface Control Document) del BMS (Battery Management System) tal y como se transmite por el bus MIL-STD-1553. La telemetria HK (Housekeeping) se envia desde el RT (Remote Terminal) hacia el BC (Bus Controller) en el Sub-Address 3 (SA3, Transmit), y contiene 9 Data Words de 16 bits cada una, formando un total de 144 bits.

---

## Estructura General del Bus 1553

El protocolo MIL-STD-1553 utiliza mensajes compuestos por:

- **Command Word**: contiene la direccion RT, el sub-address (SA) y la direccion de transferencia (T/R).
- **Data Words**: hasta 32 palabras de 16 bits por mensaje.
- **Status Word**: respuesta del RT indicando su estado.

En nuestro caso, el BMS actua como RT y responde a peticiones del BC con datos de telemetria y feedback.

---

## Mapa de Sub-Addresses (SA)

| SA | Direccion | Tipo | Descripcion |
|----|-----------|------|-------------|
| 2 | RT a BC (T) | Sync | Datos de sincronizacion |
| 3 | RT a BC (T) | HK | Telemetria Housekeeping (9 palabras) |
| 3 | BC a RT (R) | Raw | HK Telemetry (escritura) |
| 15-26 | BC a RT (R) | CMD | Bloques de comando (1 a 12) |
| 15-26 | RT a BC (T) | FB | Bloques de feedback (1 a 12) |

---

## Telemetria HK - Mapa de Bits (144 bits)

La telemetria HK ocupa 9 Data Words (DW0 a DW8). Los bits se extraen en orden LSB-first dentro de cada palabra, es decir, el bit 0 de la DW0 corresponde al offset 0 del mapa.

### Distribucion por Data Words

```
DW0 (bits 0-15):   Battery Status, Battery Domain, Reserved, Battery Errors (parcial)
DW1 (bits 16-31):  Battery Errors (continuacion), Reserved
DW2 (bits 32-47):  BMS Status, Balance Status, BMS Errors, Reserved
DW3 (bits 48-63):  Battery SoC, Battery SoH
DW4 (bits 64-79):  Rec. Charge Current, Cell SoC Dispersion
DW5 (bits 80-95):  Cell SoH Dispersion, Cell Temp Dispersion
DW6 (bits 96-111):  Reserved
DW7 (bits 112-127): Reserved
DW8 (bits 128-143): Reserved
```

### Tabla Completa de Campos HK

| Campo | Offset (bit) | Longitud | Tipo | Unidad | Descripcion |
|-------|-------------|----------|------|--------|-------------|
| Battery Status | 0 | 2 bits | enum | - | Estado de la bateria |
| Battery Domain | 2 | 2 bits | enum | - | Dominio operativo de la bateria |
| (Reserved) | 4-7 | 4 bits | - | - | Bits reservados |
| Err: Sngl Cell Over-Charge | 8 | 1 bit | flag | - | Error de sobrecarga en celda individual |
| Err: Multi Cell Over-Charge | 9 | 1 bit | flag | - | Error de sobrecarga en multiples celdas |
| Err: Sngl Cell Over-Discharge | 10 | 1 bit | flag | - | Error de sobredescarga en celda individual |
| Err: Multi Cell Over-Discharge | 11 | 1 bit | flag | - | Error de sobredescarga en multiples celdas |
| Err: Sngl Cell Over-Temp | 12 | 1 bit | flag | - | Sobretemperatura en celda individual |
| Err: Multi Cell Over-Temp | 13 | 1 bit | flag | - | Sobretemperatura en multiples celdas |
| Err: Cell Temp Critical | 14 | 1 bit | flag | - | Temperatura critica en celda |
| Err: Battery Over-Charge | 15 | 1 bit | flag | - | Sobrecarga a nivel de bateria |
| Err: Battery Over-Discharge | 16 | 1 bit | flag | - | Sobredescarga a nivel de bateria |
| Err: Sngl String Over-Current | 17 | 1 bit | flag | - | Sobrecorriente en string individual |
| Err: Multi String Over-Current | 18 | 1 bit | flag | - | Sobrecorriente en multiples strings |
| (Reserved) | 19-23 | 5 bits | - | - | Bits reservados |
| BMS Status | 24 | 3 bits | enum | - | Estado operativo del BMS |
| Balance Status | 27 | 2 bits | enum | - | Estado del sistema de balanceo |
| (Reserved) | 29-31 | 3 bits | - | - | Bits reservados |
| Err: Balance System | 32 | 1 bit | flag | - | Error en sistema de balanceo |
| Err: Battery Monitoring | 33 | 1 bit | flag | - | Error en monitorizacion de bateria |
| (Reserved) | 34-47 | 14 bits | - | - | Bits reservados |
| Battery SoC | 48 | 8 bits | numeric | % | Estado de carga (escala x0.5) |
| Battery SoH | 56 | 8 bits | numeric | % | Estado de salud (escala x0.5) |
| Rec. Charge Current | 64 | 8 bits | numeric | % | Corriente de carga recomendada (escala x0.5) |
| Cell SoC Dispersion | 72 | 8 bits | numeric | idx | Indice de dispersion SoC entre celdas |
| Cell SoH Dispersion | 80 | 8 bits | numeric | idx | Indice de dispersion SoH entre celdas |
| Cell Temp Dispersion | 88 | 8 bits | numeric | idx | Indice de dispersion de temperatura entre celdas |
| (Reserved) | 96-143 | 48 bits | - | - | Palabras DW6, DW7 y DW8 reservadas |

---

## Valores de Enumeraciones

### Battery Status (2 bits)

| Valor | Significado |
|-------|-------------|
| 0 | Nominal |
| 1 | Degraded |
| 2 | Alarm |
| 3 | Not Valid |

### Battery Domain (2 bits)

| Valor | Significado |
|-------|-------------|
| 0 | Charge |
| 1 | Discharge |
| 2 | Standby |
| 3 | Not Valid |

### BMS Status (3 bits)

| Valor | Significado |
|-------|-------------|
| 0 | Power ON |
| 1 | Standby |
| 2 | Operational |
| 3 | Maintenance |
| 4 | Self-Test |
| 5 | Safe |
| 7 | Not Valid |

### Balance Status (2 bits)

| Valor | Significado |
|-------|-------------|
| 0 | Inactive |
| 1 | Cell to Cell |
| 2 | Pack to Cell |
| 3 | Not Valid |

---

## Campos Numericos - Conversion

Los campos numericos se convierten aplicando la formula:

```
valor_real = (valor_crudo * escala) + bias
```

| Campo | Escala | Bias | Rango util | Valor invalido |
|-------|--------|------|------------|----------------|
| Battery SoC | 0.5 | 0 | 0 - 127% | 0xFF (raw) = invalido |
| Battery SoH | 0.5 | 0 | 0 - 127% | 0xFF (raw) = invalido |
| Rec. Charge Current | 0.5 | 0 | 0 - 127% | 0xFF (raw) = invalido |
| Cell SoC Dispersion | 1.0 | 0 | 0 - 255 | - |
| Cell SoH Dispersion | 1.0 | 0 | 0 - 255 | - |
| Cell Temp Dispersion | 1.0 | 0 | 0 - 255 | - |

Cuando un campo numerico contiene el valor 0xFF en crudo (255), el dato se considera no valido y la herramienta lo muestra como "Not Valid".

---

## Flags de Error

Todos los flags de error son campos de 1 bit:

- **0** = Sin error (OK)
- **1** = Error activo

Se agrupan en dos bloques:

### Errores de Bateria (bits 8-18)

Cubren condiciones de la bateria a nivel de celdas y strings: sobrecarga, sobredescarga, sobretemperatura y sobrecorriente. Tanto en variante "Single" (una celda/string afectado) como "Multi" (varios afectados).

### Errores de BMS (bits 32-33)

Cubren problemas internos del BMS: fallo en el sistema de balanceo y fallo en la monitorizacion.

---

## Mensajes de Comando (BC a RT)

Los comandos se envian por SA 15-26 (Receive). Cada bloque incluye una palabra de codigo seguida de datos. Los comandos definidos son:

### C00 - Set BMS Operation

Permite cambiar el modo operativo del BMS.

| Campo | Offset | Longitud | Tipo | Valores |
|-------|--------|----------|------|---------|
| BMS Op Mode | 0 | 3 bits | enum | 0=No Change, 1=Standby, 2=Operational, 3=Maintenance, 4=Self-Test, 5=Safe |
| Monitoring Sys | 4 | 2 bits | enum | 0=No Change, 1=Enable, 2=Disable, 3=Safe |
| Balancing Sys | 6 | 2 bits | enum | 0=No Change, 1=Enable, 2=Disable, 3=Safe |

### C01 - Set Cell Operation

Permite actuar sobre una celda individual.

| Campo | Offset | Longitud | Tipo | Valores |
|-------|--------|----------|------|---------|
| Cell Number | 0 | 16 bits | numeric | Numero de celda |
| Cell Balance | 16 | 2 bits | enum | 0=No Change, 1=Inhibit Balancing, 2=Override Inhibit, 3=Not Used |

---

## Mensajes de Feedback (RT a BC)

Los feedbacks se envian por SA 15-26 (Transmit). Cada bloque incluye una palabra de codigo y datos de respuesta.

### F16 (0x10) - Get BMS Info

| Campo | Offset | Longitud | Tipo |
|-------|--------|----------|------|
| BMS Status | 0 | 3 bits | enum |
| Balance Status | 3 | 2 bits | enum |
| Err: Balance System | 8 | 1 bit | flag |
| Err: Battery Monitoring | 9 | 1 bit | flag |

### F17 (0x11) - Get Battery Info

| Campo | Offset | Longitud | Tipo |
|-------|--------|----------|------|
| Err: Sngl Cell Over-Charge | 0 | 1 bit | flag |
| Err: Multi Cell Over-Charge | 1 | 1 bit | flag |
| Err: Sngl Cell Over-Discharge | 2 | 1 bit | flag |
| Err: Multi Cell Over-Discharge | 3 | 1 bit | flag |
| Err: Sngl Cell Over-Temp | 4 | 1 bit | flag |
| Err: Multi Cell Over-Temp | 5 | 1 bit | flag |
| Err: Cell Temp Critical | 6 | 1 bit | flag |
| Err: Battery Over-Charge | 7 | 1 bit | flag |
| Err: Battery Over-Discharge | 8 | 1 bit | flag |
| Err: Sngl String Over-Current | 9 | 1 bit | flag |
| Err: Multi String Over-Current | 10 | 1 bit | flag |
| Battery SoC | 16 | 8 bits | numeric (x0.5, %) |
| Battery SoH | 24 | 8 bits | numeric (x0.5, %) |
| Rec. Charge Curr. | 32 | 8 bits | numeric (x0.5, %) |
| Battery Status | 40 | 2 bits | enum |
| Battery Domain | 42 | 2 bits | enum |

### F18 (0x12) - Get Cell Info

| Campo | Offset | Longitud | Tipo |
|-------|--------|----------|------|
| Cell Voltage | 0 | 16 bits | numeric (x0.5, mV) |
| Cell Current | 16 | 16 bits | numeric (x0.5, mA, bias=16384) |
| Cell Temperature | 32 | 16 bits | numeric (x0.5, grados C) |
| Cell SoC | 48 | 8 bits | numeric (x0.5, %) |
| Cell SoH | 56 | 8 bits | numeric (x0.5, %) |

### F20 (0x14) - Get Battery Advice

| Campo | Offset | Longitud | Tipo |
|-------|--------|----------|------|
| Rec. Charge Curr. | 0 | 8 bits | numeric (x0.5, %) |

---

## Orden de Bits (LSB-First)

La extraccion de bits en la herramienta sigue la convencion LSB-first:

```
Para una palabra de 16 bits con valor W:
  bit[n] = (W >> n) & 1
```

Esto significa que el bit 0 es el bit menos significativo de la palabra. Cuando un campo ocupa multiples bits (por ejemplo BMS Status = 3 bits en offset 24), el valor se extrae como:

```
valor = 0
for i in range(length):
    valor |= bit[offset + i] << i
```

Los bits en el mapa visual de la herramienta se muestran de izquierda a derecha como bit 0 (LSB) a bit 15 (MSB) dentro de cada palabra.

---

## Lectura del Mapa de Bits en la Herramienta

El mapa de bits de la herramienta muestra:

- **9 filas**: una por cada Data Word (DW0 a DW8)
- **16 columnas por fila**: un cuadrado por cada bit
- **Colores**: cada campo tiene un color unico asignado. Los bits reservados aparecen en gris oscuro.
- **Tooltip al pasar el raton**: muestra el nombre del campo, su valor decodificado, el tipo y el offset.
- **Leyenda inferior**: identifica cada color con su campo correspondiente.

Este mapa permite visualizar de un vistazo que parte de la trama 1553 corresponde a cada parametro, facilitando la depuracion y el analisis de los datos en tiempo real.

---

---

# Guia de la Aplicacion GRAPS LOGS BMS

## Vista General

La aplicacion analiza ficheros de log exportados desde CoPilot (Formatted Monitor Record Export, bus MIL-STD-1553). Al cargar un log 1553, automaticamente detecta el formato y ofrece dos pestanas de analisis:

| Pestana | Titulo | Funcion |
|---------|--------|---------|
| Tab 0 | **Telemetria** | Decodificacion ICD, sparklines, mapa de bits |
| Tab 1 | **Datos Crudos** | Visor del log original con coloreado, busqueda, filtros, marcadores y decodificacion inline |

Se puede hacer clic en la cabecera de cada pestana para cambiar entre ellas. Ambas estan sincronizadas: navegar en una actualiza la otra.

---

## Tab 0: Telemetria

### Panel de Resumen

Al cargar un log aparecen tarjetas de resumen en la parte superior:

- **Total de registros** — numero de records en el fichero
- **Duracion** — tiempo total del log (primer al ultimo timestamp)
- **Δt medio / min / max** — estadisticas del delta-time entre records consecutivos
- **Errores y Warnings** — contadores totales de registros con error o warning del bus
- **Cambios totales** — numero de veces que algun campo HK cambio de valor
- **Desglose por tipo de mensaje** — cuantos records son HK, CMD, FB, SYNC, etc.

### Navegador de Records HK

Un slider permite desplazarse por todos los records HK encontrados en el log:

- **Slider** — arrastra para moverse por la secuencia temporal
- **Botones** — Primero (⏮), Anterior (◀), Siguiente (▶), Ultimo (⏭)
- **Indicador** — muestra la posicion actual `N / Total`

Al mover el slider se actualiza:

1. La tabla de campos decodificados
2. Las sparklines
3. La posicion sincronizada en el tab de Datos Crudos

### Campos HK Decodificados

Cada campo del ICD se muestra como una tarjeta con:

| Elemento | Descripcion |
|----------|-------------|
| **Nombre** | Nombre del campo ICD |
| **Valor decodificado** | Con unidad si aplica (ej: `48.5 %`) |
| **Badge de tipo** | `NUM`, `ENUM` o `FLAG` |
| **Hex crudo** | Valor raw en hexadecimal (ej: `0x61`) |
| **Indicador de cambio** | Punto de color si el valor cambio respecto al record anterior |
| **Tooltip** | Al pasar el raton: tipo, escala, unidad, offset, palabra, valores posibles |

**Codificacion de colores de valores:**

- Flags activos (`YES`) → rojo
- Flags inactivos (`no`) → verde
- Enumeraciones → cian
- Numericos → blanco

### Sparklines

Cada campo muestra una mini-grafica temporal (sparkline) que representa la evolucion de su valor a lo largo de todo el log. Una linea vertical indica la posicion actual del slider.

### Mapa de Bits (Bit-Map)

Panel expandible (boton dorado) que muestra la estructura a nivel de bits de la trama HK:

- **9 filas** — una por Data Word (DW0 a DW8)
- **16 celdas por fila** — un cuadrado por bit, coloreado por campo
- **Bits reservados** — en gris oscuro
- **Hover** — tooltip con nombre del campo, offset, valor del bit, valor decodificado
- **Leyenda** — correspondencia entre colores y nombres de campos
- **Se carga bajo demanda** — solo se renderiza al expandir el panel para no afectar al rendimiento

---

## Tab 1: Datos Crudos (Raw Log)

### Cabecera

La barra superior muestra:

- **Icono y titulo** — "Datos Crudos"
- **Campo de busqueda** — busca texto en el log o salta a una linea:
  - Escribir un numero y pulsar **Enter** → salta a esa linea
  - Escribir texto y pulsar **Enter** → busca coincidencias
- **Navegacion de resultados** — flechas ▲/▼ para saltar entre coincidencias, contador `N/Total`
- **Indicador de posicion** — `Linea N / Total`
- **Badge de record HK** — si la linea actual pertenece a un record HK, muestra el numero y timestamp

### Barra de Herramientas (Toolbar)

Segunda fila con controles de filtro y navegacion:

#### Chips de Filtro por Tipo de Mensaje

5 botones togglables, cada uno con su color y contador:

| Chip | Color | Que filtra |
|------|-------|------------|
| **HK** | Cian (#06b6d4) | Telemetria Housekeeping |
| **CMD** | Ambar (#f59e0b) | Bloques de Comando |
| **FB** | Violeta (#8b5cf6) | Bloques de Feedback |
| **SYNC** | Verde (#10b981) | Datos de Sincronizacion |
| **OTHER** | Gris (#94a3b8) | Otros tipos no clasificados |

- Click en un chip → activa/desactiva ese tipo
- Los records del tipo desactivado se atenuan al 15% de opacidad
- Los chips muestran el conteo de records de cada tipo

#### Navegacion de Errores

- **◀ ERR N ▶** — muestra el numero total de errores. Click en las flechas salta al error anterior/siguiente (con wrap-around)

#### Navegacion de Warnings

- **◀ WARN N ▶** — igual que errores pero para warnings

#### Navegacion de Marcadores (Bookmarks)

- **◀ 🔖 N ▶** — muestra el numero de lineas marcadas. Click en las flechas salta al marcador anterior/siguiente

### Lista de Lineas

Cada linea del log se presenta con:

1. **Indicador lateral izquierdo** — barra de 3px:
   - Cian si es la linea seleccionada
   - Rojo si pertenece a un record con error
   - Naranja si pertenece a un record con warning

2. **Numero de linea** — azul si esta marcada (bookmark)

3. **Icono de marcador** — 🔖 si la linea tiene un bookmark

4. **Badge de tipo** — solo en lineas de inicio de record:
   - `HK` (cian), `CMD` (ambar), `FB` (violeta), `SYNC` (verde)

5. **Indicador de expansion** — ▸ (colapsado) / ▾ (expandido) para records

6. **Texto del log** — con coloreado sintactico:

| Tipo de linea | Color | Ejemplo |
|---------------|-------|---------|
| Record | Azul (#60a5fa) | `Record: 42` |
| Timestamp | Verde (#4ade80) | `T= 00:000:12:34:56.789` |
| Delta time | Verde claro (#86efac) | `dT= 00:000:00:00:01.000` |
| Mensaje | Violeta (#c084fc) | `Msg: BC-RT Transfer` |
| Bus/Warn/Err | Gris/Ambar/Rojo | `Bus: A  Warn: n/a  Err: n/a` |
| Command Word | Ambar (#fbbf24) | `\| Cwd1 1C66 (03,T,03,06)` |
| Data words | Cian (#22d3ee) | `0x0000 0x0061 0x0000...` |
| Header | Gris | `CoPilot -- Formatted...` |
| Separador | Gris tenue | `---`, `===`, lineas vacias |

### Interacciones

| Accion | Resultado |
|--------|-----------|
| **Click en cualquier linea** | Selecciona la linea; si es inicio de record, expande/colapsa el panel de decodificacion |
| **Doble click** | Activa/desactiva el marcador 🔖 en esa linea |
| **Click en linea HK** | Sincroniza el tab de Telemetria al record HK correspondiente |

### Panel de Decodificacion Inline

Al hacer click en una linea de inicio de record se abre un panel expandible debajo que muestra:

- **Numero de record y timestamp** — en azul y verde
- **Badge del nombre del mensaje** — ej: "HK Telemetry", "BMS Info", "Set BMS Operation"
- **Command Word** — RT, SA, T/R, WC en ambar
- **Indicadores de error/warning** — en rojo/ambar si aplica
- **Data words hex** — todos los datos crudos en cian
- **Campos ICD decodificados** — tabla con:
  - Nombre del campo
  - Valor decodificado (flags en rojo/verde, enums en violeta, numericos en cian)
  - Raw hex
  - Tipo de campo

Este panel funciona para **todos los tipos de mensaje**: HK, Feedback (F16-F20) y Comandos (C00-C01), decodificando los campos correspondientes segun el ICD.

---

## Sincronizacion entre Pestanas

Las dos pestanas estan enlazadas bidireccionalmente:

- **Telemetria → Datos Crudos**: al mover el slider HK, el raw log se posiciona en la linea del record correspondiente
- **Datos Crudos → Telemetria**: al hacer click en una linea perteneciente a un record HK, el slider y los campos decodificados se actualizan

Esto permite analizar un dato sospechoso en la telemetria decodificada y verificarlo inmediatamente en los datos crudos originales, o viceversa.

---

## Atajos de Teclado

| Atajo | Accion |
|-------|--------|
| **Ctrl+Click** (sidebar) | Seleccion multiple de graficas (hasta 4) |
| **Ctrl+Click** (selector columnas) | Toggle de columna individual |
| **Ctrl+S** (editor de notas) | Guardar nota actual |
| **Doble click** (grafica) | Reset del zoom |
| **Doble click** (linea raw log) | Toggle marcador 🔖 |
| **Boton central raton** (grafica) | Arrastrar para hacer pan |
| **Rueda del raton** (grafica) | Zoom in/out centrado en cursor |
| **Enter** (campo busqueda raw log) | Ejecutar busqueda o salto a linea |

---

## Flujo de Trabajo Recomendado

### 1. Carga y Vision General

1. Abrir la aplicacion y hacer click en **+** para anadir un log
2. Seleccionar el fichero `.log` exportado desde CoPilot
3. Revisar las **tarjetas de resumen** (Tab Telemetria): errores, warnings, duracion
4. Mirar el **desglose por tipo de mensaje** para ver cuantos HK, CMD, FB hay

### 2. Analisis de Telemetria HK

1. Usar el **slider** para navegar por los records HK
2. Observar las **sparklines** para identificar patrones o saltos anomalos
3. Revisar los campos con **indicador de cambio** (punto coloreado) para detectar transiciones
4. Expandir el **mapa de bits** para verificar la estructura a nivel de bit

### 3. Investigacion de Anomalias en Datos Crudos

1. Cambiar al tab **Datos Crudos**
2. Usar los botones **◀ ERR ▶** para navegar directamente a los records con error
3. Expandir el record (click) para ver la decodificacion ICD completa
4. Comparar con los datos crudos hex para verificar la decodificacion
5. Usar los **filtros** para aislar solo un tipo de mensaje (ej: desactivar todo excepto CMD)

### 4. Trazabilidad Cruzada

1. En el tab Telemetria, encontrar un campo sospechoso
2. Notar el numero de record y timestamp
3. Cambiar al tab Datos Crudos — automaticamente posicionado en la linea correcta
4. Expandir el record para ver los datos hex originales
5. Marcar la linea con **doble click** (🔖) para referencia futura

### 5. Documentacion

1. Abrir las **Notas** desde la barra lateral
2. Crear una nueva nota o editar esta existente
3. Anotar hallazgos, numeros de record, capturas de pantalla, observaciones
4. Las notas se guardan automaticamente y persisten entre sesiones

---
---

# Formato RAW del Bus 1553 — Estructura a Nivel de Palabra

## Introduccion

Ademas del formato de texto formateado ("CoPilot Formatted Monitor Record Export"), la herramienta soporta ficheros **RAW** exportados desde CoPilot. Estos contienen los datos brutos tal como se capturan en el bus MIL-STD-1553, en formato tabulado hexadecimal, y permiten un analisis mas detallado del protocolo a nivel de palabra.

---

## Estructura del Fichero RAW

El fichero RAW es un TSV (Tab-Separated Values) con 3 lineas de cabecera seguidas de una linea por cada mensaje capturado en el bus.

### Cabeceras

| Linea | Contenido |
|-------|-----------|
| 1 | Nombres de campos del fichero (`Version`, `DataType`, `RecordVersion`, ...) |
| 2 | Valores de campos del fichero (metadatos generales) |
| 3 | Nombres de columnas de los records (`DataCount`, `TimeTagLow`, `TimeTagHigh`, ...) |

### Columnas de Datos (por record)

Cada linea de datos contiene las siguientes columnas separadas por tabuladores:

| Col | Indice | Campo | Tipo | Descripcion |
|-----|--------|-------|------|-------------|
| 0 | `cols[0]` | RecordType | hex | Tipo de registro |
| 1 | `cols[1]` | TimeTagLow | hex | 32 bits bajos del timestamp (microsegundos) |
| 2 | `cols[2]` | TimeTagHigh | hex | 32 bits altos del timestamp (microsegundos) |
| 3 | `cols[3]` | (reservado) | hex | — |
| 4 | `cols[4]` | (reservado) | hex | — |
| 5 | `cols[5]` | DataCount | hex | Numero de Data Words en este mensaje |
| 6 | `cols[6]` | (reservado) | hex | — |
| 7 | `cols[7]` | **CWD1** | hex | **Command Word 1** (palabra de comando) |
| 8 | `cols[8]` | CWD2 / STS | hex | Command Word 2 o Status Word |
| 9-11 | `cols[9-11]` | (reservados) | hex | — |
| 12+ | `cols[12..12+N]` | **Data Words** | hex | Hasta 32 palabras de datos (N = DataCount) |

### Reconstruccion del Timestamp

El timestamp completo se obtiene combinando los dos campos de 32 bits:

```python
time_us = (TimeTagHigh << 32) | TimeTagLow
```

El resultado esta en **microsegundos**. Para convertir a formato legible:

```python
total_s  = time_us / 1_000_000
days     = int(total_s // 86400)
hours    = int((total_s % 86400) // 3600)
minutes  = int((total_s % 3600) // 60)
seconds  = int(total_s % 60)
micros   = int(time_us % 1_000_000)
# Formato: DDD:HH:MM:SS,uuuuuu
```

---

## Command Word (CWD1) — Decodificacion

La Command Word (16 bits) del MIL-STD-1553 se codifica asi:

```
Bit:  15  14  13  12  11  10   9   8   7   6   5   4   3   2   1   0
     [── RT Address ──] [T/R] [── Sub-Address ──] [── Word Count ──]
      bits 15-11          bit 10    bits 9-5          bits 4-0
```

### Extraccion de Campos

```python
cwd1 = int(cols[7], 16)    # valor hex de la Command Word

rt  = (cwd1 >> 11) & 0x1F  # RT Address (0-30, 31 = broadcast)
tr  = (cwd1 >> 10) & 0x01  # T/R bit: 1 = Transmit (RT→BC), 0 = Receive (BC→RT)
sa  = (cwd1 >> 5)  & 0x1F  # Sub-Address (0-31)
wc  = cwd1 & 0x1F          # Word Count (0 = 32 palabras)
if wc == 0:
    wc = 32
```

### Significado del bit T/R

| T/R | Valor | Direccion | Significado |
|-----|-------|-----------|-------------|
| **T** | 1 | RT → BC | El RT **transmite** datos al BC (respuesta/feedback) |
| **R** | 0 | BC → RT | El BC **envia** datos al RT (comando/escritura) |

### Ejemplo de Decodificacion

```
CWD1 = 0x1C66

Binario: 0001 1100 0110 0110
         ^^^^^ ^  ^^^^^ ^^^^^
         RT=3  T  SA=3  WC=6

→ RT 03, Transmit, SA 03, 6 palabras
→ Este es el mensaje HK Telemetry (SA3, T) con 6 data words
```

Otro ejemplo:

```
CWD1 = 0x0FE0

Binario: 0000 1111 1110 0000
         ^^^^^ ^  ^^^^^ ^^^^^
         RT=1  T  SA=31 WC=0(=32)

→ RT 01, Transmit, SA 31, 32 palabras
```

---

## Tipos de Mensaje segun SA y T/R

La combinacion de Sub-Address y bit T/R determina el tipo de mensaje:

| SA | T/R | Tipo | Nombre en ICD |
|----|-----|------|---------------|
| 2 | T | SYNC | Datos de sincronizacion |
| 3 | T | HK | HK Telemetry (9 DW, telemetria housekeeping) |
| 3 | R | RAW | HK Telemetry escritura (BC→RT) |
| 15 | R | CMD | Command Block 1 |
| 16 | R | CMD | Command Block 2 |
| 17 | R | CMD | Command Block 3 |
| 18 | R | CMD | Command Block 4 |
| 19-26 | R | CMD | Command Blocks 5-12 |
| 15 | T | FB | Feedback Block 1 |
| 16 | T | FB | Feedback Block 2 |
| 17 | T | FB | Feedback Block 3 |
| 18 | T | FB | Feedback Block 4 |
| 19-26 | T | FB | Feedback Blocks 5-12 |

---

## Mensajes Multi-Bloque: Feedback F19 (Get All Cell Info)

### Concepto

El mensaje F19 (codigo `0x0013`) es un **feedback multi-bloque** que transporta la informacion de las **24 celdas/modulos de bateria**. Como un solo mensaje 1553 acepta maximo 32 Data Words, los datos se reparten en 4 Sub-Addresses consecutivos (SA15 a SA18), cada uno con 32 palabras.

### Estructura del Ciclo Multi-Bloque

| SA | T/R | Contenido | Palabras |
|----|-----|-----------|----------|
| SA15 | T | `[Code Word]` + 31 Data Words | 32 |
| SA16 | T | 32 Data Words | 32 |
| SA17 | T | 32 Data Words | 32 |
| SA18 | T | 32 Data Words | 32 |
| | | **Total** | **128** |

- La primera palabra de SA15 es el **Code Word** (`0x0013`) que identifica el tipo de feedback
- Las 127 palabras restantes forman el payload de datos

### Identificacion en el RAW

Para detectar un ciclo F19 completo en el fichero RAW:

```python
cwd1 = int(cols[7], 16)
sa   = (cwd1 >> 5) & 0x1F
tr   = (cwd1 >> 10) & 1

# Buscar SA15 con Transmit y code word 0x0013
if tr == 1 and sa == 15:
    words = [int(cols[12+j], 16) for j in range(32)]
    if words[0] == 0x0013:     # ← Code Word F19
        cycle = {15: words}    # Inicio del ciclo

# Acumular SA16, SA17, SA18
elif tr == 1 and sa in (16, 17, 18):
    cycle[sa] = words

# Ciclo completo cuando tenemos las 4 SAs
if len(cycle) == 4:
    # Ensamblar payload (omitir code word de SA15)
    payload = cycle[15][1:] + cycle[16] + cycle[17] + cycle[18]
    # payload = 31 + 32 + 32 + 32 = 127 palabras
```

### Distribucion del Payload

```
Payload total: 127 palabras
 - 24 modulos × 5 palabras = 120 palabras de datos
 - 7 palabras de padding (ceros al final de SA18)
```

Las 7 palabras finales del payload siempre son `0x0000` (padding). Solo las primeras 120 son datos utiles.

---

## Modulos de Bateria — Decodificacion de las 5 Palabras

Cada modulo de bateria ocupa **5 palabras consecutivas** dentro del payload ensamblado:

```
Modulo N (N = 0..23):
  offset = N * 5

  Word 0: Voltage       (16 bits, palabra completa)
  Word 1: Current       (16 bits, palabra completa)
  Word 2: Temperature   (16 bits, palabra completa)
  Word 3: SoC + SOHC    (byte bajo = SoC, byte alto = SOHC)
  Word 4: SOHR + pad    (byte alto = SOHR, byte bajo = padding)
```

### Distribucion de Bytes en Words 3 y 4

```
Word 3 = 0xHHLL
  LL (bits 0-7)  = SoC raw    → State of Charge
  HH (bits 8-15) = SOHC raw   → State of Health (Cell)

Word 4 = 0xHHLL
  HH (bits 8-15) = SOHR raw   → State of Health (Resistance)
  LL (bits 0-7)  = Padding (no usado)
```

### Formulas de Conversion

Las formulas de conversion de valores raw a unidades fisicas son:

| Parametro | Formula | Unidad | Rango tipico |
|-----------|---------|--------|--------------|
| **Voltage** | `raw / 15` | mV | 2000-4500 mV (~2.0-4.5 V por celda) |
| **Current** | `(raw - 32760) / 9.1` | mA | -3500 a +3500 mA |
| **Temperature** | `(raw - 19500) / 0.65` | °C | -10 a +60 °C |
| **SoC** | `byte_bajo / 2.5` | % | 0 - 100% |
| **SOHC** | `byte_alto / 2.5` | % | 0 - 100% |
| **SOHR** | `byte_alto / 2.5` | % | 0 - 100% |

### Ejemplo Numerico

Para un modulo con las palabras: `0xE9A6  0x8017  0x4C6C  0x6464  0x6400`

```
Voltage:     0xE9A6 = 59814 → 59814 / 15       = 3987.6 mV (3.99 V)
Current:     0x8017 = 32791 → (32791 - 32760) / 9.1 = 3.4 mA
Temperature: 0x4C6C = 19564 → (19564 - 19500) / 0.65 = 98.5 °C
SoC:         byte bajo de 0x6464 = 0x64 = 100 → 100 / 2.5 = 40.0%
SOHC:        byte alto de 0x6464 = 0x64 = 100 → 100 / 2.5 = 40.0%
SOHR:        byte alto de 0x6400 = 0x64 = 100 → 100 / 2.5 = 40.0%
```

### Tabla de Modulos (24 modulos)

Los 24 modulos se distribuyen secuencialmente en el payload:

| Modulo | Offset en payload | SA de origen (aproximado) |
|--------|-------------------|---------------------------|
| 1-6 | 0-29 | SA15 (tras code word) |
| 7-12 | 30-59 | SA15 (2 ultimas) + SA16 |
| 13-18 | 60-89 | SA16 (ultimas) + SA17 |
| 19-24 | 90-119 | SA17 (ultimas) + SA18 |
| (padding) | 120-126 | SA18 (7 ceros finales) |

Notar que los modulos **cruzan los limites entre SAs**, por lo que es imprescindible ensamblar el payload completo antes de extraer los datos por modulo.

---

## Consistencia y Validacion

### Verificaciones de Integridad

Al analizar un ciclo multi-bloque se pueden aplicar las siguientes comprobaciones:

1. **Conteo de palabras**: cada SA debe reportar exactamente 32 palabras (DataCount = 0x20)
2. **Code Word**: la primera palabra de SA15 debe ser `0x0013`
3. **Padding**: las ultimas 7 palabras del payload deben ser `0x0000`
4. **Rango de tension**: todos los modulos deben tener voltajes en el rango 2000-4500 mV (celdas de litio)
5. **Rango de temperatura**: los valores deben estar en rango fisicamente razonable (-40 a +80 °C)
6. **SoC/SoH**: los porcentajes deben estar entre 0% y 100% (raw 0-250, excepto 0xFF = invalido)
7. **Coherencia entre modulos**: los 24 modulos de una misma bateria deben tener tensiones similares (dispersion tipica < 100 mV)

### Evolucion Temporal

Comparando ciclos F19 a lo largo del log se puede obtener:

- **Evolucion de tension** por celda
- **Curva de corriente** (carga/descarga)
- **Perfil termico** durante operacion
- **Degradacion de SoH** entre sesiones

---

## Otros Mensajes de Feedback (Bloque Unico)

Ademas del F19 multi-bloque, existen feedbacks de bloque unico con su propio code word:

### Identificacion del Tipo de Feedback

La primera Data Word de cualquier feedback es el **Code Word** que identifica el mensaje:

| Code Word | Hex | Nombre | Palabras de Datos |
|-----------|-----|--------|-------------------|
| 0x0010 | 10 | F16 - Get BMS Info | 1 |
| 0x0011 | 11 | F17 - Get Battery Info | 3 |
| 0x0012 | 12 | F18 - Get Cell Info | 4 |
| 0x0013 | 13 | F19 - Get All Cell Info | 127 (multi-bloque) |
| 0x0014 | 14 | F20 - Get Battery Advice | 1 |

### Decodificacion en el RAW

Para feedbacks de bloque unico:

```python
cwd1 = int(cols[7], 16)
sa   = (cwd1 >> 5) & 0x1F
tr   = (cwd1 >> 10) & 1

if tr == 1:  # Transmit = Feedback
    words = [int(cols[12+j], 16) for j in range(dc)]
    code = words[0]           # Primera palabra = Code Word
    data = words[1:]          # Resto = datos del feedback

    if code == 0x0010:        # F16 - Get BMS Info
        bms_status = data[0] & 0x07
        balance_status = (data[0] >> 3) & 0x03
        # ...

    elif code == 0x0011:      # F17 - Get Battery Info
        errors = data[0]      # 11 flags de error
        soc = ((data[1] >> 0) & 0xFF) * 0.5   # %
        soh = ((data[1] >> 8) & 0xFF) * 0.5   # %
        # ...
```

---

## Mensajes de Comando en el RAW

Los mensajes de comando (BC→RT, bit T/R = 0) se identifican por:

1. **T/R = 0** (Receive): el BC envia datos al RT
2. **SA 15-26**: Sub-Addresses reservados para comandos
3. **Code Word**: primera Data Word identifica el tipo de comando

### Identificacion del Tipo de Comando

| Code Word | Hex | Nombre | Palabras de Datos |
|-----------|-----|--------|-------------------|
| 0x0000 | 00 | C00 - Set BMS Operation | 1 |
| 0x0001 | 01 | C01 - Set Cell Operation | 2 |

### Decodificacion en el RAW

```python
cwd1 = int(cols[7], 16)
sa   = (cwd1 >> 5) & 0x1F
tr   = (cwd1 >> 10) & 1

if tr == 0 and sa in range(15, 27):  # Receive = Command
    words = [int(cols[12+j], 16) for j in range(dc)]
    code = words[0]           # Primera palabra = Code Word
    data = words[1:]          # Resto = datos del comando

    if code == 0x0000:        # C00 - Set BMS Operation
        bms_op = data[0] & 0x07             # bits 0-2
        monitoring = (data[0] >> 4) & 0x03  # bits 4-5
        balancing = (data[0] >> 6) & 0x03   # bits 6-7

    elif code == 0x0001:      # C01 - Set Cell Operation
        cell_number = data[0]               # 16 bits
        cell_balance = (data[1]) & 0x03     # bits 0-1
```

---

## Secuencia Tipica de Mensajes en el Bus

Un ciclo completo del bus suele seguir esta secuencia:

```
1. SYNC     (SA2, T)   → Sincronizacion
2. HK       (SA3, T)   → Telemetria Housekeeping (9 palabras)
3. CMD      (SA15, R)  → Comando del BC al RT
4. FB SA15  (SA15, T)  → Feedback bloque 1 (incluye code word 0x0013)
5. FB SA16  (SA16, T)  → Feedback bloque 2
6. FB SA17  (SA17, T)  → Feedback bloque 3
7. FB SA18  (SA18, T)  → Feedback bloque 4
   (los 4 feedbacks forman un ciclo F19 completo)
8. Repeat...
```

El periodo tipico de un ciclo completo es del orden de milisegundos. La herramienta calcula automaticamente las estadisticas de delta-time entre records consecutivos.

---

## Resumen de Formulas

| Parametro | Formula | Fuente | Unidad |
|-----------|---------|--------|--------|
| Voltage (celda) | `raw / 15` | F19 Word 0 | mV |
| Current | `(raw - 32760) / 9.1` | F19 Word 1 | mA |
| Temperature | `(raw - 19500) / 0.65` | F19 Word 2 | °C |
| SoC | `lo_byte / 2.5` | F19 Word 3 bajo | % |
| SOHC | `hi_byte / 2.5` | F19 Word 3 alto | % |
| SOHR | `hi_byte / 2.5` | F19 Word 4 alto | % |
| Battery SoC (HK) | `raw_byte * 0.5` | HK DW3 bajo | % |
| Battery SoH (HK) | `raw_byte * 0.5` | HK DW3 alto | % |
| Rec. Charge Curr (HK) | `raw_byte * 0.5` | HK DW4 bajo | % |

Nota: las formulas del F19 (multi-bloque) difieren de las del HK porque representan datos a nivel de **celda individual** con mayor resolucion, mientras que el HK reporta datos a nivel de **bateria global**.
