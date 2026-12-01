; =============================================================================
; montos.asm - Conversion de texto a monto en centavos
; Modulo REUTILIZADO sin cambios del proyecto de captura (sts-captura,
; src/captura.asm): la misma funcion valida los montos en los dos programas.
;
;   int parsear_monto(const char **p, const char *fin, int64_t *centavos)
;   codigos: 0 = correcto, 1 = caracter no valido, 2 = desbordamiento,
;            3 = mas de 2 decimales
; =============================================================================

default rel
section .text
global parsear_monto

; ---------------------------------------------------------------------------
; termina_campo: CF = 0 si r8 esta al final del buffer o en ',', '\n', '\r'
; (r8 = cursor, rsi = fin). Usa cl.
%macro VERIFICAR_FIN 1                   ; %1 = etiqueta de error
        cmp     r8, rsi
        jae     %%ok
        mov     cl, [r8]
        cmp     cl, ','
        je      %%ok
        cmp     cl, 10
        je      %%ok
        cmp     cl, 13
        je      %%ok
        jmp     %1
%%ok:
%endmacro

; parsear_monto(rdi=&p, rsi=fin, rdx=centavos) -> eax = codigo
; Monto no negativo con 0, 1 o 2 decimales: "1500", "1500.5", "1500.50".
; Se guarda como entero en centavos (sin punto flotante): 1500.5 -> 150050.
; IMUL con signo deja OF = 1 si el resultado no cabe en int64.
parsear_monto:
        mov     r8, [rdi]
        mov     r10, rdx
        xor     eax, eax                ; parte entera
        xor     r11d, r11d              ; digitos enteros
.entero:
        cmp     r8, rsi
        jae     .sin_decimales
        movzx   edx, byte [r8]
        sub     edx, '0'
        cmp     edx, 9
        ja      .punto
        imul    rax, rax, 10
        jo      .desborde
        add     rax, rdx
        jo      .desborde
        inc     r8
        inc     r11
        jmp     .entero
.punto:
        test    r11, r11
        jz      .invalido               ; ".50" o campo vacio
        cmp     byte [r8], '.'
        jne     .sin_decimales
        inc     r8
        imul    rax, rax, 100           ; pesos -> centavos
        jo      .desborde
        ; hasta 2 decimales
        xor     r9d, r9d                ; valor de los decimales
        xor     r11d, r11d              ; cuantos
.decimal:
        cmp     r8, rsi
        jae     .fin_decimales
        movzx   edx, byte [r8]
        sub     edx, '0'
        cmp     edx, 9
        ja      .fin_decimales
        cmp     r11d, 2
        je      .tres_decimales
        imul    r9d, r9d, 10
        add     r9d, edx
        inc     r8
        inc     r11d
        jmp     .decimal
.fin_decimales:
        test    r11d, r11d
        jz      .invalido               ; "15." sin decimales
        cmp     r11d, 1
        jne     .sumar
        imul    r9d, r9d, 10            ; "1500.5" -> 50 centavos
.sumar:
        add     rax, r9
        jo      .desborde
        jmp     .terminar
.sin_decimales:
        test    r11, r11
        jz      .invalido
        imul    rax, rax, 100
        jo      .desborde
.terminar:
        VERIFICAR_FIN .invalido
        mov     [r10], rax
        mov     [rdi], r8
        xor     eax, eax
        ret
.invalido:
        mov     eax, 1
        ret
.desborde:
        mov     eax, 2
        ret
.tres_decimales:
        mov     eax, 3
        ret

section .note.GNU-stack noalloc noexec nowrite progbits
