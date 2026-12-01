; =============================================================================
; tarifa_2026.asm - Tarifas de ISR 2026 como DATOS (sin codigo)
; Fuente: Anexo 8 de la Resolucion Miscelanea Fiscal 2026 (DOF 28/12/2025),
; tarifas mensual (art. 96 LISR) y anual de personas fisicas.
;
; Para una tarifa nueva basta con agregar otro archivo como este y enlazarlo:
; tarifa.asm no cambia. Formato de cada renglon (24 bytes, ver tarifa.asm):
;   dq limite_inferior_centavos, dq cuota_fija_centavos, dd tasa_centesimas, dd 0
; =============================================================================

section .rodata
global tarifa_mensual_2026, tarifa_mensual_2026_n
global tarifa_anual_2026, tarifa_anual_2026_n

; Un renglon: limite inferior y cuota fija en centavos, tasa en centesimas de punto
%macro TRAMO 3
        dq      %1, %2
        dd      %3, 0
%endmacro

align 8
; Tarifa mensual 2026 (pagos provisionales y retenciones, art. 96 LISR)
tarifa_mensual_2026:
;               limite inf.  cuota fija   tasa    ; en pesos y %
        TRAMO            1,         0,  192   ;           0.01           0.00   1.92 %
        TRAMO        84460,      1622,  640   ;         844.60          16.22   6.40 %
        TRAMO       716852,     42095, 1088   ;       7,168.52         420.95  10.88 %
        TRAMO      1259803,    101168, 1600   ;      12,598.03       1,011.68  16.00 %
        TRAMO      1464465,    133914, 1792   ;      14,644.65       1,339.14  17.92 %
        TRAMO      1753365,    185684, 2136   ;      17,533.65       1,856.84  21.36 %
        TRAMO      3536284,    566516, 2352   ;      35,362.84       5,665.16  23.52 %
        TRAMO      5573669,   1045709, 3000   ;      55,736.69      10,457.09  30.00 %
        TRAMO     10641051,   2565923, 3200   ;     106,410.51      25,659.23  32.00 %
        TRAMO     14188067,   3700969, 3400   ;     141,880.67      37,009.69  34.00 %
        TRAMO     42564200,  13348854, 3500   ;     425,642.00     133,488.54  35.00 %
tarifa_mensual_2026_n:  dq 11

align 8
; Tarifa anual 2026 (calculo del impuesto del ejercicio)
tarifa_anual_2026:
;               limite inf.  cuota fija   tasa    ; en pesos y %
        TRAMO            1,         0,  192   ;           0.01           0.00   1.92 %
        TRAMO      1013512,     19459,  640   ;      10,135.12         194.59   6.40 %
        TRAMO      8602212,    505137, 1088   ;      86,022.12       5,051.37  10.88 %
        TRAMO     15117620,   1214013, 1600   ;     151,176.20      12,140.13  16.00 %
        TRAMO     17573567,   1606964, 1792   ;     175,735.67      16,069.64  17.92 %
        TRAMO     21040370,   2228214, 2136   ;     210,403.70      22,282.14  21.36 %
        TRAMO     42435398,   6798192, 2352   ;     424,353.98      67,981.92  23.52 %
        TRAMO     66884015,  12548507, 3000   ;     668,840.15     125,485.07  30.00 %
        TRAMO    127692599,  30791081, 3200   ;   1,276,925.99     307,910.81  32.00 %
        TRAMO    170256798,  44411623, 3400   ;   1,702,567.98     444,116.23  34.00 %
        TRAMO    510770393, 160186246, 3500   ;   5,107,703.93   1,601,862.46  35.00 %
tarifa_anual_2026_n:  dq 11

section .note.GNU-stack noalloc noexec nowrite progbits
