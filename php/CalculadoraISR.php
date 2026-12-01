<?php
/**
 * CalculadoraISR.php - puente PHP FFI hacia el procedimiento en ensamblador (libtarifa.so).
 *
 *   $calc = new CalculadoraISR();                    // tarifa mensual 2026
 *   $r = $calc->calcular(1500000);                   // base en centavos ($15,000.00)
 *   $r['impuesto'];                                  // 140282 ($1,402.82)
 *   $calc->lote([1500000, 4000000]);                 // una sola llamada para muchas bases
 *
 * Requiere la extension FFI (incluida en PHP 7.4+; en la linea de comandos esta activa).
 */
final class CalculadoraISR
{
    private const CDEF = '
        typedef struct { int64_t limite_inferior; int64_t cuota_fija; uint32_t tasa; uint32_t reservado; } Tramo;
        typedef struct { int64_t impuesto; int64_t excedente; int64_t marginal; int32_t renglon; uint32_t tasa; } Resultado;
        int    tarifa_validar(const Tramo *t, size_t n);
        int    tarifa_calcular(int64_t base, const Tramo *t, size_t n, Resultado *r);
        size_t tarifa_lote(const int64_t *bases, size_t n, const Tramo *t, size_t nt, int64_t *impuestos);
        extern Tramo tarifa_mensual_2026[11];
        extern Tramo tarifa_anual_2026[11];';

    private FFI $ffi;
    private FFI\CData $tabla;
    private int $n;

    /**
     * @param string|array $tarifa 'mensual', 'anual' o una tarifa propia:
     *        lista de [limite_inferior, cuota_fija, tasa] en centavos y centesimas de punto.
     */
    public function __construct(string|array $tarifa = 'mensual', ?string $biblioteca = null)
    {
        $this->ffi = FFI::cdef(self::CDEF, $biblioteca ?? __DIR__ . '/../libtarifa.so');
        if (is_string($tarifa)) {
            $this->tabla = match ($tarifa) {
                'mensual' => $this->ffi->tarifa_mensual_2026,
                'anual' => $this->ffi->tarifa_anual_2026,
                default => throw new InvalidArgumentException("tarifa desconocida: $tarifa"),
            };
            $this->n = 11;
        } else {
            // Tarifa nueva (otro anio, otro periodo): se arma en memoria; el procedimiento no cambia
            $this->n = count($tarifa);
            $this->tabla = $this->ffi->new("Tramo[" . max($this->n, 1) . "]");
            foreach (array_values($tarifa) as $i => [$li, $cuota, $tasa]) {
                $this->tabla[$i]->limite_inferior = $li;
                $this->tabla[$i]->cuota_fija = $cuota;
                $this->tabla[$i]->tasa = $tasa;
            }
        }
        $codigo = $this->ffi->tarifa_validar($this->tabla, $this->n);
        if ($codigo !== 0) {
            throw new InvalidArgumentException("tarifa no valida (codigo $codigo)");
        }
    }

    /** @return array{impuesto:int, excedente:int, marginal:int, renglon:int, tasa:int} */
    public function calcular(int $baseCentavos): array
    {
        $r = $this->ffi->new('Resultado');
        $codigo = $this->ffi->tarifa_calcular($baseCentavos, $this->tabla, $this->n, FFI::addr($r));
        if ($codigo !== 0) {
            throw new InvalidArgumentException("base no valida (codigo $codigo)");
        }
        return ['impuesto' => $r->impuesto, 'excedente' => $r->excedente, 'marginal' => $r->marginal,
                'renglon' => $r->renglon, 'tasa' => $r->tasa];
    }

    /** @param list<int> $bases en centavos  @return list<int> impuestos (-1 si la base es negativa) */
    public function lote(array $bases): array
    {
        $n = count($bases);
        if ($n === 0) {
            return [];
        }
        $entrada = $this->ffi->new("int64_t[$n]");
        $salida = $this->ffi->new("int64_t[$n]");
        foreach ($bases as $i => $b) {
            $entrada[$i] = $b;
        }
        $this->ffi->tarifa_lote($entrada, $n, $this->tabla, $this->n, $salida);
        $res = [];
        for ($i = 0; $i < $n; $i++) {
            $res[] = $salida[$i];
        }
        return $res;
    }
}
