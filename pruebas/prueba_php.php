<?php
/** prueba_php.php - el procedimiento llamado desde PHP (FFI) contra una referencia en PHP puro. */
require __DIR__ . '/../php/CalculadoraISR.php';

function referencia(int $base, array $tabla): int
{
    if ($base < $tabla[0][0]) {
        return 0;
    }
    $r = 0;
    foreach ($tabla as $i => $t) {
        if ($t[0] <= $base) {
            $r = $i;
        }
    }
    [$li, $cuota, $tasa] = $tabla[$r];
    return $cuota + intdiv(($base - $li) * $tasa + 5000, 10000);
}

$mensual = [[1, 0, 192], [84460, 1622, 640], [716852, 42095, 1088], [1259803, 101168, 1600],
            [1464465, 133914, 1792], [1753365, 185684, 2136], [3536284, 566516, 2352],
            [5573669, 1045709, 3000], [10641051, 2565923, 3200], [14188067, 3700969, 3400],
            [42564200, 13348854, 3500]];
$fallas = $total = 0;
$revisar = function ($obtenido, $esperado, $caso) use (&$fallas, &$total) {
    $total++;
    if ($obtenido !== $esperado) {
        $fallas++;
        echo "FALLA $caso: " . json_encode($obtenido) . ' != ' . json_encode($esperado) . "\n";
    }
};

mt_srand(2026);
$calc = new CalculadoraISR('mensual');
$revisar($calc->calcular(1500000)['impuesto'], 140282, 'ejemplo $15,000');
$revisar($calc->calcular(4000000)['impuesto'], 675582, 'ejemplo $40,000');

// llamadas sueltas y por lote (bases hasta $10 millones; producto < 2^63 en PHP)
$bases = [];
for ($i = 0; $i < 50000; $i++) {
    $bases[] = mt_rand(0, 1000000000);
}
foreach (array_slice($bases, 0, 20000) as $b) {
    $revisar($calc->calcular($b)['impuesto'], referencia($b, $mensual), "calcular $b");
}
$lote = $calc->lote($bases);
foreach ($bases as $i => $b) {
    $revisar($lote[$i], referencia($b, $mensual), "lote $b");
}

// la misma tarifa pasada como arreglo (camino de una tarifa futura) da lo mismo
$propia = new CalculadoraISR($mensual);
$revisar($propia->lote(array_slice($bases, 0, 1000)), array_slice($lote, 0, 1000), 'tarifa propia');

// una tarifa desordenada se rechaza
try {
    new CalculadoraISR([[100, 0, 100], [50, 0, 200]]);
    $revisar('aceptada', 'rechazada', 'tarifa desordenada');
} catch (InvalidArgumentException $e) {
    $revisar($e->getMessage(), 'tarifa no valida (codigo 3)', 'tarifa desordenada');
}

echo number_format($total) . " verificaciones desde PHP, $fallas fallas\n";
exit($fallas ? 1 : 0);
