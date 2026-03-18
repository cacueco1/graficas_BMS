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
