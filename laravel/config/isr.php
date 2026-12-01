<?php

/*
 * Tarifa de ISR como CONFIGURACION: cuando el SAT publique una tarifa nueva
 * (Anexo 8 de la RMF) solo se cambia este archivo; el procedimiento en
 * ensamblador no se toca ni se vuelve a compilar.
 *
 * Renglones: [limite inferior en centavos, cuota fija en centavos, tasa en centesimas de punto]
 * Fuente: Anexo 8 RMF 2026 (DOF 28/12/2025), tarifa mensual del art. 96 LISR.
 */
return [
    'biblioteca' => env('ISR_BIBLIOTECA', base_path('bin/libtarifa.so')),
    'tarifa' => [
        [1, 0, 192],
        [84460, 1622, 640],
        [716852, 42095, 1088],
        [1259803, 101168, 1600],
        [1464465, 133914, 1792],
        [1753365, 185684, 2136],
        [3536284, 566516, 2352],
        [5573669, 1045709, 3000],
        [10641051, 2565923, 3200],
        [14188067, 3700969, 3400],
        [42564200, 13348854, 3500],
    ],
];
