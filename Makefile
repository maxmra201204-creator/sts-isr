# Makefile - Procedimiento modular de calculo de ISR (Smart Tax System)
ASFLAGS = -f elf64 -g -F dwarf

all: isr libtarifa.so

%.o: src/%.asm
	nasm $(ASFLAGS) $< -o $@ -l $*.lst

# Programa de prueba: procedimiento + tarifas + parser de montos (sin libc)
isr: main.o tarifa.o tarifa_2026.o montos.o
	ld -z noexecstack $^ -o $@

# Biblioteca compartida: el mismo procedimiento para PHP (FFI) y Python (ctypes)
libtarifa.so: tarifa.o tarifa_2026.o
	ld -shared -z noexecstack $^ -o $@

test: isr libtarifa.so
	./isr < datos/bases.txt > salida_mensual.txt 2> salida_errores.txt
	diff -u datos/salida_esperada_mensual.txt salida_mensual.txt
	diff -u datos/salida_esperada_errores.txt salida_errores.txt
	./isr --anual < datos/bases_anuales.txt > salida_anual.txt
	diff -u datos/salida_esperada_anual.txt salida_anual.txt
	python3 pruebas/prueba_tarifa.py
	php pruebas/prueba_php.php

clean:
	rm -f *.o *.lst *.so isr salida_*.txt
	rm -rf pruebas/__pycache__

.PHONY: all test clean

# Mediciones: PHP puro contra FFI (una llamada por base y por lote)
medir: libtarifa.so
	php php/medicion.php

.PHONY: medir
