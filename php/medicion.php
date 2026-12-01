<?php
/** medicion.php - 1 millon de calculos: PHP puro, FFI llamada por llamada y FFI por lote. */
require __DIR__ . '/CalculadoraISR.php';
$t = [[1, 0, 192], [84460, 1622, 640], [716852, 42095, 1088], [1259803, 101168, 1600],
      [1464465, 133914, 1792], [1753365, 185684, 2136], [3536284, 566516, 2352],
      [5573669, 1045709, 3000], [10641051, 2565923, 3200], [14188067, 3700969, 3400],
      [42564200, 13348854, 3500]];
// PHP puro con la misma busqueda binaria que el procedimiento
function isr_php(int $b, array $t): int
{
    if ($b < $t[0][0]) return 0;
    $lo = 0; $hi = count($t);
    while ($hi - $lo > 1) {
        $m = ($lo + $hi) >> 1;
        if ($b < $t[$m][0]) $hi = $m; else $lo = $m;
    }
    return $t[$lo][1] + intdiv(($b - $t[$lo][0]) * $t[$lo][2] + 5000, 10000);
}
mt_srand(7);
$n = 1000000;
$bases = [];
for ($i = 0; $i < $n; $i++) $bases[] = mt_rand(0, 20000000);
$calc = new CalculadoraISR();

$a = hrtime(true); $s1 = 0; foreach ($bases as $b) $s1 += isr_php($b, $t); $t1 = (hrtime(true) - $a) / 1e9;
$a = hrtime(true); $s2 = 0; foreach ($bases as $b) $s2 += $calc->calcular($b)['impuesto']; $t2 = (hrtime(true) - $a) / 1e9;
$a = hrtime(true); $s3 = array_sum($calc->lote($bases)); $t3 = (hrtime(true) - $a) / 1e9;

printf("%-40s %10s %14s\n", '1,000,000 de calculos de ISR', 'tiempo', 'por calculo');
echo str_repeat('-', 66), "\n";
printf("%-40s %8.3f s %11.0f ns\n", 'PHP puro (busqueda binaria)', $t1, $t1 / $n * 1e9);
printf("%-40s %8.3f s %11.0f ns\n", 'FFI, una llamada por base', $t2, $t2 / $n * 1e9);
printf("%-40s %8.3f s %11.0f ns\n", 'FFI, una llamada para todo el lote', $t3, $t3 / $n * 1e9);
printf("Sumas iguales: %s\n", ($s1 === $s2 && $s2 === $s3) ? 'si' : 'NO');
