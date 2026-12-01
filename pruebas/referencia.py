"""referencia.py - calculo de ISR con tarifa progresiva en Python (enteros, centavos)."""

# Anexo 8 RMF 2026 (DOF 28/12/2025): (limite inferior, cuota fija, tasa en centesimas de punto)
MENSUAL_2026 = [(1, 0, 192), (84460, 1622, 640), (716852, 42095, 1088), (1259803, 101168, 1600),
                (1464465, 133914, 1792), (1753365, 185684, 2136), (3536284, 566516, 2352),
                (5573669, 1045709, 3000), (10641051, 2565923, 3200), (14188067, 3700969, 3400),
                (42564200, 13348854, 3500)]
ANUAL_2026 = [(1, 0, 192), (1013512, 19459, 640), (8602212, 505137, 1088), (15117620, 1214013, 1600),
              (17573567, 1606964, 1792), (21040370, 2228214, 2136), (42435398, 6798192, 2352),
              (66884015, 12548507, 3000), (127692599, 30791081, 3200), (170256798, 44411623, 3400),
              (510770393, 160186246, 3500)]

def calcular(base, tabla):
    """Devuelve (codigo, impuesto, excedente, marginal, renglon, tasa)."""
    if not tabla:
        return (2, 0, 0, 0, 0, 0)
    if base < 0:
        return (1, 0, 0, 0, 0, 0)
    if base < tabla[0][0]:
        return (0, 0, 0, 0, -1, 0)
    renglon = max(i for i, t in enumerate(tabla) if t[0] <= base)
    li, cuota, tasa = tabla[renglon]
    excedente = base - li
    marginal = (excedente * tasa + 5000) // 10000        # redondeo a medio centavo
    return (0, cuota + marginal, excedente, marginal, renglon, tasa)

def validar(tabla):
    if not tabla:
        return 2
    anterior = -1
    for li, cuota, tasa in tabla:
        if li < 0 or cuota < 0 or tasa > 10000:
            return 4
        if li <= anterior:
            return 3
        anterior = li
    return 0

def pesos(c):
    return f'${c // 100:,}.{c % 100:02d}'
