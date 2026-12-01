# sts-isr

Procedimiento modular en ensamblador x86-64 (NASM) que calcula el ISR con una tarifa
progresiva, para **Smart Tax System** de CivicFlow Tech.

El procedimiento recibe la tarifa como parámetro: la misma rutina calcula con la tarifa
mensual, la anual o una tarifa futura, sin cambiar ni volver a ensamblar el código.

| Archivo | Contenido |
|---|---|
| `src/tarifa.asm` | **El procedimiento:** `tarifa_validar`, `tarifa_calcular`, `tarifa_lote` |
| `src/tarifa_2026.asm` | Tarifas mensual y anual 2026 (Anexo 8 RMF 2026), solo datos |
| `src/montos.asm` | `parsear_monto`, reutilizado sin cambios del proyecto sts-captura |
| `src/main.asm` | Programa `isr`: lee bases y muestra el desglose del cálculo |
| `php/CalculadoraISR.php` | Puente PHP FFI (cálculo suelto y por lote, tarifa propia) |
| `laravel/` | Servicio `App\Services\CalculadoraISR` y `config/isr.php` con la tarifa |
| `pruebas/` | Referencias en Python y PHP; 535,113 + 70,004 verificaciones |

## Interfaz (System V AMD64)

```c
typedef struct { int64_t limite_inferior; int64_t cuota_fija; uint32_t tasa; uint32_t reservado; } Tramo;   // 24 bytes
typedef struct { int64_t impuesto; int64_t excedente; int64_t marginal; int32_t renglon; uint32_t tasa; } Resultado; // 32 bytes

int    tarifa_validar(const Tramo *t, size_t n);
int    tarifa_calcular(int64_t base, const Tramo *t, size_t n, Resultado *r);
size_t tarifa_lote(const int64_t *bases, size_t n, const Tramo *t, size_t nt, int64_t *impuestos);
```

Montos en centavos (`int64`), tasas en centésimas de punto porcentual (21.36 % = 2136).
Códigos: 0 correcto, 1 base negativa, 2 tarifa vacía, 3 límites desordenados, 4 tasa > 100 % o valores negativos.

## Uso

```sh
make                         # isr y libtarifa.so
./isr < datos/bases.txt      # tarifa mensual
./isr --anual < datos/bases_anuales.txt
make test                    # salidas exactas + pruebas en Python y PHP
make medir                   # PHP puro contra FFI
```

## Docker

```sh
docker build -t sts/isr .    # ensambla y ejecuta make test
docker run --rm sts/isr      # cálculo mensual de ejemplo
```
