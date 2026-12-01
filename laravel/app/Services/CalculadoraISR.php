<?php

namespace App\Services;

use FFI;
use InvalidArgumentException;

/**
 * Servicio de Laravel que llama al procedimiento en ensamblador (libtarifa.so) por FFI.
 * Se registra como singleton para cargar la biblioteca una sola vez por proceso:
 *
 *   // app/Providers/AppServiceProvider.php
 *   $this->app->singleton(CalculadoraISR::class, fn () => new CalculadoraISR(config('isr.tarifa')));
 *
 * Uso: app(CalculadoraISR::class)->lote($basesEnCentavos)
 */
class CalculadoraISR
{
    private const CDEF = '
        typedef struct { int64_t limite_inferior; int64_t cuota_fija; uint32_t tasa; uint32_t reservado; } Tramo;
        typedef struct { int64_t impuesto; int64_t excedente; int64_t marginal; int32_t renglon; uint32_t tasa; } Resultado;
        int    tarifa_validar(const Tramo *t, size_t n);
        int    tarifa_calcular(int64_t base, const Tramo *t, size_t n, Resultado *r);
        size_t tarifa_lote(const int64_t *bases, size_t n, const Tramo *t, size_t nt, int64_t *impuestos);';

    private FFI $ffi;
    private FFI\CData $tabla;
    private int $n;

    /** @param list<array{int,int,int}> $tarifa renglones [limite_inferior, cuota_fija, tasa] (config/isr.php) */
    public function __construct(array $tarifa, ?string $biblioteca = null)
    {
        $this->ffi = FFI::cdef(self::CDEF, $biblioteca ?? config('isr.biblioteca'));
        $this->n = count($tarifa);
        $this->tabla = $this->ffi->new('Tramo['.max($this->n, 1).']');
        foreach (array_values($tarifa) as $i => [$li, $cuota, $tasa]) {
            $this->tabla[$i]->limite_inferior = $li;
            $this->tabla[$i]->cuota_fija = $cuota;
            $this->tabla[$i]->tasa = $tasa;
        }
        if (($codigo = $this->ffi->tarifa_validar($this->tabla, $this->n)) !== 0) {
            throw new InvalidArgumentException("Tarifa de ISR no valida (codigo {$codigo})");
        }
    }

    public function calcular(int $baseCentavos): array
    {
        $r = $this->ffi->new('Resultado');
        if (($codigo = $this->ffi->tarifa_calcular($baseCentavos, $this->tabla, $this->n, FFI::addr($r))) !== 0) {
            throw new InvalidArgumentException("Base no valida (codigo {$codigo})");
        }

        return ['impuesto' => $r->impuesto, 'excedente' => $r->excedente, 'marginal' => $r->marginal,
            'renglon' => $r->renglon + 1, 'tasa' => $r->tasa];
    }

    /** Una sola llamada al ensamblador para todas las bases (mucho mas rapido que una por una). */
    public function lote(array $bases): array
    {
        $n = count($bases);
        if ($n === 0) {
            return [];
        }
        $entrada = $this->ffi->new("int64_t[{$n}]");
        $salida = $this->ffi->new("int64_t[{$n}]");
        foreach (array_values($bases) as $i => $b) {
            $entrada[$i] = $b;
        }
        $this->ffi->tarifa_lote($entrada, $n, $this->tabla, $this->n, $salida);

        $impuestos = [];
        for ($i = 0; $i < $n; $i++) {
            $impuestos[] = $salida[$i];
        }

        return $impuestos;
    }
}
