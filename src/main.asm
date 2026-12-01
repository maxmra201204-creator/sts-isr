; =============================================================================
; main.asm - Programa de prueba del procedimiento tarifa_calcular
; Smart Tax System - CivicFlow Tech        (Linux x86-64, sin libc)
;
;   ./isr < bases.txt            tarifa mensual 2026 (art. 96 LISR)
;   ./isr --anual < bases.txt    tarifa anual 2026
;
; Lee una base gravable por linea (pesos, hasta 2 decimales), llama al
; procedimiento modular y muestra el desglose del calculo en una tabla.
; Las lineas que no son un monto valido se reportan en la salida de errores.
;
; Modulos que usa:
;   tarifa.asm       tarifa_validar, tarifa_calcular  (el procedimiento)
;   tarifa_2026.asm  tarifa_mensual_2026, tarifa_anual_2026 (solo datos)
;   montos.asm       parsear_monto (reutilizado del proyecto de captura)
; =============================================================================

default rel
extern tarifa_validar, tarifa_calcular, parsear_monto
extern tarifa_mensual_2026, tarifa_mensual_2026_n
extern tarifa_anual_2026, tarifa_anual_2026_n

%define SYS_READ   0
%define SYS_WRITE  1
%define SYS_EXIT   60
%define MAX_ENTRADA (4 << 20)          ; 4 MiB de texto como maximo

section .bss
entrada:    resb MAX_ENTRADA
salida:     resb 65536 + 512
errores:    resb 65536 + 512
resultado:  resq 4                      ; Resultado de tarifa_calcular (32 bytes)
base:       resq 1
cursor:     resq 1
tabla:      resq 1                      ; tarifa elegida
ntabla:     resq 1
temp:       resb 32                     ; texto de un monto antes de alinearlo

section .rodata
op_anual:   db "--anual", 0
t_mensual:  db "Calculo de ISR 2026 - tarifa mensual (art. 96 LISR)", 10, 0
t_anual:    db "Calculo de ISR 2026 - tarifa anual", 10, 0
encab:      db "            Base  Renglon  Limite inferior       Excedente    Tasa      Marginal     Cuota fija            ISR", 10
            db "--------------------------------------------------------------------------------------------------------------", 10, 0
t_linea:    db "linea ", 0
t_novalido: db ": no es un monto valido (pesos, hasta 2 decimales, sin signo)", 10, 0
t_tarifa:   db "error: la tarifa no es valida (codigo ", 0
t_cierre:   db ")", 10, 0
t_grande:   db "error: la entrada supera 4 MiB", 10, 0
t_menor:    db "  debajo del primer renglon", 0

section .text
global _start

; ---- utilidades de texto ---------------------------------------------------
; r15 = posicion en 'salida', r14 = posicion en 'errores', r13 = inicio de linea

; pon_txt(rsi = cadena NUL, rdi = destino) -> rdi avanzado
pon_txt:
        mov     al, [rsi]
        test    al, al
        jz      .f
        mov     [rdi], al
        inc     rdi
        inc     rsi
        jmp     pon_txt
.f:     ret

; u64_txt(rax, rdi = destino) -> rdi avanzado; con comas si r8b = 1
u64_txt:
        lea     r9, [rsp - 8]           ; digitos en la zona roja, de derecha a izquierda
        mov     ecx, 10
        xor     r10d, r10d              ; digitos desde la ultima coma
.d:     test    r8b, r8b
        jz      .sin
        cmp     r10d, 3
        jne     .sin
        dec     r9
        mov     byte [r9], ','
        xor     r10d, r10d
.sin:   xor     edx, edx
        div     rcx
        add     dl, '0'
        dec     r9
        mov     [r9], dl
        inc     r10d
        test    rax, rax
        jnz     .d
.c:     mov     dl, [r9]
        mov     [rdi], dl
        inc     rdi
        inc     r9
        lea     rax, [rsp - 8]
        cmp     r9, rax
        jb      .c
        ret

; monto_txt(rax = centavos >= 0) -> 'temp' con "$1,234.56", rcx = largo
monto_txt:
        lea     rdi, [temp]
        mov     byte [rdi], '$'
        inc     rdi
        xor     edx, edx
        mov     ecx, 100
        div     rcx                     ; rax = pesos, rdx = centavos
        push    rdx
        mov     r8b, 1
        call    u64_txt
        mov     byte [rdi], '.'
        pop     rax
        mov     cl, 10
        div     cl                      ; al = decenas, ah = unidades
        add     ax, '00'
        mov     [rdi + 1], ax
        lea     rcx, [rdi + 3]
        lea     rax, [temp]
        sub     rcx, rax
        ret

; tasa_txt(eax = centesimas) -> 'temp' con "21.36%", rcx = largo
tasa_txt:
        lea     rdi, [temp]
        xor     edx, edx
        mov     ecx, 100
        div     ecx                     ; eax = entero, edx = decimales
        push    rdx
        xor     r8d, r8d
        call    u64_txt
        mov     byte [rdi], '.'
        pop     rax
        mov     cl, 10
        div     cl
        add     ax, '00'
        mov     [rdi + 1], ax
        mov     byte [rdi + 3], '%'
        lea     rcx, [rdi + 4]
        lea     rax, [temp]
        sub     rcx, rax
        ret

; derecha(rcx = largo de 'temp', edx = columna final): alinea 'temp' a la derecha.
; Si el texto no cabe, lo separa con un espacio y la fila se recorre.
derecha:
        mov     rax, r15
        sub     rax, r13                ; columna actual
        add     rax, rcx
        cmp     rax, rdx
        jb      .esp                    ; cabe: se rellena hasta la columna
        cmp     r15, r13
        je      .copiar                 ; primera columna: sin espacio
        mov     byte [r15], ' '         ; no cabe: al menos un espacio de separacion
        inc     r15
        jmp     .copiar
.esp:   cmp     rax, rdx
        jae     .copiar
        mov     byte [r15], ' '
        inc     r15
        inc     rax
        jmp     .esp
.copiar:
        lea     rsi, [temp]
.c:     mov     al, [rsi]
        mov     [r15], al
        inc     r15
        inc     rsi
        dec     rcx
        jnz     .c
        ret

; vaciar(rsi = inicio, rdx = fin, edi = descriptor)
vaciar:
        sub     rdx, rsi
        jz      .nada
        mov     eax, SYS_WRITE
        syscall
.nada:  ret

; ---- programa principal ------------------------------------------------------
_start:
        ; 1. elegir la tarifa: el procedimiento no cambia, solo el puntero
        lea     rax, [tarifa_mensual_2026]
        mov     rbx, [tarifa_mensual_2026_n]
        lea     r12, [t_mensual]
        cmp     qword [rsp], 2          ; argc
        jb      .elegida
        mov     rsi, [rsp + 16]         ; argv[1]
        lea     rdi, [op_anual]
.cmp:   mov     cl, [rsi]
        cmp     cl, [rdi]
        jne     .elegida
        inc     rsi
        inc     rdi
        test    cl, cl
        jnz     .cmp
        lea     rax, [tarifa_anual_2026]
        mov     rbx, [tarifa_anual_2026_n]
        lea     r12, [t_anual]
.elegida:
        mov     [tabla], rax
        mov     [ntabla], rbx

        ; 2. validar la tarifa una sola vez
        mov     rdi, rax
        mov     rsi, rbx
        call    tarifa_validar
        test    eax, eax
        jnz     .tarifa_mala

        ; 3. leer toda la entrada
        lea     rbx, [entrada]
.leer:  mov     eax, SYS_READ
        xor     edi, edi
        mov     rsi, rbx
        lea     rdx, [entrada + MAX_ENTRADA]
        sub     rdx, rbx
        jz      .muy_grande
        syscall
        test    rax, rax
        jle     .leido
        add     rbx, rax
        jmp     .leer
.leido:
        mov     rbp, rbx                ; rbp = fin del texto
        lea     rax, [entrada]
        mov     [cursor], rax

        lea     r15, [salida]
        lea     r14, [errores]
        mov     rsi, r12
        mov     rdi, r15
        call    pon_txt
        lea     rsi, [encab]
        call    pon_txt
        mov     r15, rdi
        xor     r12d, r12d              ; numero de linea

        ; 4. una base por linea
.linea:
        mov     rsi, [cursor]
        cmp     rsi, rbp
        jae     .fin
        inc     r12
        mov     al, [rsi]
        cmp     al, 10                  ; linea vacia
        je      .saltar
        cmp     al, 13
        je      .saltar
        lea     rdi, [cursor]
        mov     rsi, rbp
        lea     rdx, [base]
        call    parsear_monto
        test    eax, eax
        jnz     .invalido
        mov     rsi, [cursor]           ; despues del monto solo puede seguir el fin de linea
        cmp     rsi, rbp
        jae     .calcular
        cmp     byte [rsi], ','
        je      .invalido

.calcular:
        mov     rdi, [base]
        mov     rsi, [tabla]
        mov     rdx, [ntabla]
        lea     rcx, [resultado]
        call    tarifa_calcular         ; <-- el procedimiento modular
        mov     r13, r15                ; inicio de la fila
        mov     rax, [base]
        call    monto_txt
        mov     edx, 16
        call    derecha
        mov     eax, [resultado + 24]   ; renglon
        cmp     eax, -1
        je      .debajo
        inc     eax                     ; renglones numerados desde 1
        lea     rdi, [temp]
        xor     r8d, r8d
        call    u64_txt
        lea     rcx, [rdi]
        lea     rax, [temp]
        sub     rcx, rax
        mov     edx, 25
        call    derecha
        mov     rax, [base]
        sub     rax, [resultado + 8]    ; limite inferior = base - excedente
        call    monto_txt
        mov     edx, 42
        call    derecha
        mov     rax, [resultado + 8]
        call    monto_txt
        mov     edx, 58
        call    derecha
        mov     eax, [resultado + 28]
        call    tasa_txt
        mov     edx, 66
        call    derecha
        mov     rax, [resultado + 16]
        call    monto_txt
        mov     edx, 80
        call    derecha
        mov     rax, [resultado]
        sub     rax, [resultado + 16]   ; cuota fija = impuesto - marginal
        call    monto_txt
        mov     edx, 95
        call    derecha
        jmp     .isr
.debajo:
        lea     rsi, [t_menor]
        mov     rdi, r15
        call    pon_txt
        mov     r15, rdi
.isr:
        mov     rax, [resultado]
        call    monto_txt
        mov     edx, 110
        call    derecha
        mov     byte [r15], 10
        inc     r15
        lea     rax, [salida + 65536]
        cmp     r15, rax
        jb      .saltar
        lea     rsi, [salida]
        mov     rdx, r15
        mov     edi, 1
        call    vaciar
        lea     r15, [salida]
        jmp     .saltar

.invalido:
        mov     rdi, r14
        lea     rsi, [t_linea]
        call    pon_txt
        mov     rax, r12
        xor     r8d, r8d
        call    u64_txt
        lea     rsi, [t_novalido]
        call    pon_txt
        mov     r14, rdi
        lea     rax, [errores + 65536]
        cmp     r14, rax
        jb      .saltar
        lea     rsi, [errores]
        mov     rdx, r14
        mov     edi, 2
        call    vaciar
        lea     r14, [errores]

.saltar:                                ; avanzar al inicio de la siguiente linea
        mov     rsi, [cursor]
.busca: cmp     rsi, rbp
        jae     .fl
        cmp     byte [rsi], 10
        je      .salto
        inc     rsi
        jmp     .busca
.salto: inc     rsi
.fl:    mov     [cursor], rsi
        jmp     .linea

.fin:
        lea     rsi, [errores]
        mov     rdx, r14
        mov     edi, 2
        call    vaciar
        lea     rsi, [salida]
        mov     rdx, r15
        mov     edi, 1
        call    vaciar
        mov     eax, SYS_EXIT
        xor     edi, edi
        syscall

.tarifa_mala:
        mov     r12d, eax
        lea     rdi, [errores]
        lea     rsi, [t_tarifa]
        call    pon_txt
        mov     eax, r12d
        xor     r8d, r8d
        call    u64_txt
        lea     rsi, [t_cierre]
        call    pon_txt
        jmp     .fatal
.muy_grande:
        lea     rdi, [errores]
        lea     rsi, [t_grande]
        call    pon_txt
.fatal:
        mov     rdx, rdi
        lea     rsi, [errores]
        mov     edi, 2
        call    vaciar
        mov     eax, SYS_EXIT
        mov     edi, 1
        syscall

section .note.GNU-stack noalloc noexec nowrite progbits
