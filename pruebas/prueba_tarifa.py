"""prueba_tarifa.py - compara tarifa.asm (por ctypes) con referencia.py."""
import ctypes, os, random, sys
import referencia as ref

lib = ctypes.CDLL(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'libtarifa.so'))

class Tramo(ctypes.Structure):
    _fields_ = [('limite_inferior', ctypes.c_int64), ('cuota_fija', ctypes.c_int64),
                ('tasa', ctypes.c_uint32), ('reservado', ctypes.c_uint32)]

class Resultado(ctypes.Structure):
    _fields_ = [('impuesto', ctypes.c_int64), ('excedente', ctypes.c_int64), ('marginal', ctypes.c_int64),
                ('renglon', ctypes.c_int32), ('tasa', ctypes.c_uint32)]

assert ctypes.sizeof(Tramo) == 24 and ctypes.sizeof(Resultado) == 32
lib.tarifa_validar.argtypes = [ctypes.POINTER(Tramo), ctypes.c_size_t]
lib.tarifa_calcular.argtypes = [ctypes.c_int64, ctypes.POINTER(Tramo), ctypes.c_size_t, ctypes.POINTER(Resultado)]
lib.tarifa_lote.argtypes = [ctypes.POINTER(ctypes.c_int64), ctypes.c_size_t, ctypes.POINTER(Tramo),
                            ctypes.c_size_t, ctypes.POINTER(ctypes.c_int64)]
lib.tarifa_lote.restype = ctypes.c_size_t

def a_c(tabla):
    return (Tramo * max(len(tabla), 1))(*[Tramo(li, c, t, 0) for li, c, t in tabla])

total = fallas = 0
def revisar(nombre, obtenido, esperado, caso):
    global total, fallas
    total += 1
    if obtenido != esperado:
        fallas += 1
        if fallas <= 10:
            print(f'FALLA {nombre} {caso}: {obtenido} != {esperado}')

def asm(base, tabla_c, n):
    r = Resultado()
    cod = lib.tarifa_calcular(base, tabla_c, n, ctypes.byref(r))
    if cod:
        return (cod, 0, 0, 0, 0, 0)
    return (0, r.impuesto, r.excedente, r.marginal, r.renglon, r.tasa)

random.seed(2026)

# 1. Ejemplos publicados (Praxium, tarifa mensual 2026)
M = a_c(ref.MENSUAL_2026)
revisar('ejemplo $15,000', asm(1500000, M, 11)[1], 140282, 15000)
revisar('ejemplo $40,000', asm(4000000, M, 11)[1], 675582, 40000)

# 2. Las tarifas incluidas son validas; las tablas de datos coinciden con la referencia
mens = (Tramo * 11).in_dll(lib, 'tarifa_mensual_2026')
anual = (Tramo * 11).in_dll(lib, 'tarifa_anual_2026')
revisar('datos mensual', [(t.limite_inferior, t.cuota_fija, t.tasa) for t in mens], ref.MENSUAL_2026, '')
revisar('datos anual', [(t.limite_inferior, t.cuota_fija, t.tasa) for t in anual], ref.ANUAL_2026, '')
revisar('n mensual', ctypes.c_uint64.in_dll(lib, 'tarifa_mensual_2026_n').value, 11, '')
revisar('validar mensual', lib.tarifa_validar(mens, 11), 0, '')
revisar('validar anual', lib.tarifa_validar(anual, 11), 0, '')

# 2b. Continuidad: un centavo antes de cada limite, el impuesto ya casi es la cuota fija del
#     renglon siguiente (diferencia de a lo mas 1 centavo). Un error al capturar la tarifa
#     (un digito cambiado en un limite o una cuota) rompe esta propiedad.
for nombre, tabla in (('mensual', mens), ('anual', anual)):
    for i in range(1, 11):
        antes = asm(tabla[i].limite_inferior - 1, tabla, 11)[1]
        revisar(f'continuidad {nombre} renglon {i + 1}', abs(tabla[i].cuota_fija - antes) <= 1, True, antes)

# 3. Bases en cada limite, un centavo antes y despues, y aleatorias, en ambas tarifas
for nombre, tabla in (('mensual', ref.MENSUAL_2026), ('anual', ref.ANUAL_2026)):
    tc = a_c(tabla)
    bases = [-1, -2**63, 0, 2**63 - 1, 2**62]
    for li, _, _ in tabla:
        bases += [li - 1, li, li + 1]
    bases += [random.randint(0, 10**7 * 100) for _ in range(150_000)]
    bases += [random.randint(0, 2**63 - 1) for _ in range(20_000)]
    for b in bases:
        revisar(f'calcular {nombre}', asm(b, tc, len(tabla)), ref.calcular(b, tabla), b)

# 4. Tarifas aleatorias (otros periodos o tarifas futuras): el procedimiento no cambia
for _ in range(3000):
    n = random.randint(1, 40)
    lis = sorted(random.sample(range(0, 10**9), n))
    tabla = [(li, random.randint(0, 10**8), random.randint(0, 10000)) for li in lis]
    tc = a_c(tabla)
    revisar('validar aleatoria', lib.tarifa_validar(tc, n), 0, n)
    for _ in range(30):
        b = random.randint(-10, 11 * 10**8)
        revisar('calcular aleatoria', asm(b, tc, n), ref.calcular(b, tabla), (n, b))

# 5. tarifa_validar con tarifas defectuosas
casos = [[], [(5, 0, 100), (5, 0, 200)], [(5, 0, 100), (3, 0, 200)], [(1, 0, 10001)], [(-1, 0, 100)],
         [(1, -5, 100)], [(0, 0, 10000)], [(1, 0, 0), (2, 0, 10000)]]
for _ in range(2000):
    t = [(random.randint(-5, 50), random.randint(-5, 50), random.randint(9990, 10010)) for _ in range(random.randint(0, 6))]
    casos.append(t)
for t in casos:
    revisar('validar', lib.tarifa_validar(a_c(t), len(t)), ref.validar(t), t)

# 6. tarifa vacia en calcular
revisar('calcular vacia', asm(100, M, 0)[0], 2, '')

# 7. Lote: el mismo resultado que llamadas sueltas; las negativas dan -1
bases = [random.randint(-10**6, 10**9) for _ in range(100_000)]
arr = (ctypes.c_int64 * len(bases))(*bases)
out = (ctypes.c_int64 * len(bases))()
rech = lib.tarifa_lote(arr, len(bases), M, 11, out)
esperado = [ref.calcular(b, ref.MENSUAL_2026)[1] if b >= 0 else -1 for b in bases]
revisar('lote rechazadas', rech, sum(1 for b in bases if b < 0), '')
for i, (a, e) in enumerate(zip(out, esperado)):
    revisar('lote', a, e, bases[i])

print(f'{total:,} verificaciones, {fallas} fallas')
sys.exit(1 if fallas else 0)
