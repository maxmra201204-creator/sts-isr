"""esperado.py - salidas esperadas de ./isr calculadas con referencia.py (independiente del ensamblador)."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import referencia as ref

FINES = [16, 25, 42, 58, 66, 80, 95, 110]
TITULOS = ['Base', 'Renglon', 'Limite inferior', 'Excedente', 'Tasa', 'Marginal', 'Cuota fija', 'ISR']

def fila(celdas):
    linea = ''
    for fin, c in zip(FINES, celdas):
        if c is None:
            continue
        if len(linea) + len(c) < fin:
            linea += ' ' * (fin - len(linea) - len(c)) + c
        else:
            linea += (' ' if linea else '') + c
    return linea

def parsear(t):
    """Mismas reglas que parsear_monto: digitos, '.' opcional con 1 o 2 decimales."""
    e, _, d = t.partition('.')
    if not e.isdigit() or not e.isascii() or ('.' in t and (not d.isdigit() or len(d) > 2)):
        return None
    return int(e) * 100 + (int(d) * (10 if len(d) == 1 else 1) if d else 0)

def generar(entrada, tabla, titulo):
    salida = [titulo, fila(TITULOS), '-' * 110]
    errores = []
    for n, t in enumerate(open(entrada).read().split('\n')[:-1], 1):
        t = t.rstrip('\r')
        if t == '':
            continue
        b = parsear(t)
        if b is None:
            errores.append(f'linea {n}: no es un monto valido (pesos, hasta 2 decimales, sin signo)')
            continue
        _, isr, exc, marg, r, tasa = ref.calcular(b, tabla)
        if r == -1:
            salida.append(fila([ref.pesos(b)]) + '  debajo del primer renglon' + ' ' * 0)
            linea = salida.pop()
            salida.append(linea + ' ' * (110 - len(linea) - len(ref.pesos(isr))) + ref.pesos(isr))
            continue
        li, cuota, _ = tabla[r]
        salida.append(fila([ref.pesos(b), str(r + 1), ref.pesos(li), ref.pesos(exc),
                            f'{tasa // 100}.{tasa % 100:02d}%', ref.pesos(marg), ref.pesos(cuota), ref.pesos(isr)]))
    return '\n'.join(salida) + '\n', ''.join(e + '\n' for e in errores)

s, e = generar('datos/bases.txt', ref.MENSUAL_2026, 'Calculo de ISR 2026 - tarifa mensual (art. 96 LISR)')
open('datos/salida_esperada_mensual.txt', 'w').write(s)
open('datos/salida_esperada_errores.txt', 'w').write(e)
s, _ = generar('datos/bases_anuales.txt', ref.ANUAL_2026, 'Calculo de ISR 2026 - tarifa anual')
open('datos/salida_esperada_anual.txt', 'w').write(s)
