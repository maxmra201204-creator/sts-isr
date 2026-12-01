; =============================================================================
; tarifa.asm - Procedimiento modular de calculo de impuesto con tarifa progresiva
; Smart Tax System - CivicFlow Tech
;
; NASM, x86-64 Linux, convencion System V AMD64. No usa libc ni memoria global:
; todo lo recibe por parametros, asi que se puede llamar desde C, PHP (FFI),
; Python (ctypes) o desde otro programa en ensamblador, y con cualquier tarifa
; (mensual, anual, quincenal, o una futura) sin cambiar este archivo.
;
; Todos los montos son enteros en CENTAVOS (int64): no hay punto flotante.
;
; ---- Estructuras ------------------------------------------------------------
;
;   Tramo (renglon de la tarifa), 24 bytes:
;     +0   int64   limite_inferior   centavos  (0.01 -> 1)
;     +8   int64   cuota_fija        centavos
;     +16  uint32  tasa              centesimas de punto porcentual (1.92 % -> 192)
;     +20  uint32  (reservado, 0)
;
;   Resultado, 32 bytes:
;     +0   int64   impuesto          cuota_fija + marginal
;     +8   int64   excedente         base - limite_inferior
;     +16  int64   marginal          excedente * tasa / 10000, redondeado
;     +24  int32   renglon           indice del tramo (0 = primero), -1 si base < primer limite
;     +28  uint32  tasa              tasa del tramo aplicado
;
; ---- Procedimientos publicos ------------------------------------------------
;
;   int    tarifa_validar(const Tramo *t, size_t n)
;   int    tarifa_calcular(int64_t base, const Tramo *t, size_t n, Resultado *r)
;   size_t tarifa_lote(const int64_t *bases, size_t n, const Tramo *t, size_t nt,
;                      int64_t *impuestos)
;
; ---- Codigos de retorno -----------------------------------------------------
;   0 = correcto
;   1 = base negativa
;   2 = tarifa vacia (n = 0)
;   3 = limites inferiores no estan en orden creciente estricto
;   4 = tasa mayor que 100 % (10000) o limite/cuota negativos
; =============================================================================

default rel
section .text

global tarifa_validar, tarifa_calcular, tarifa_lote

%define TRAMO_LI     0
%define TRAMO_CUOTA  8
%define TRAMO_TASA   16
%define TAM_TRAMO    24

%define R_IMPUESTO   0
%define R_EXCEDENTE  8
%define R_MARGINAL   16
%define R_RENGLON    24
%define R_TASA       28

%define DIVISOR_TASA 10000          ; 100 % = 10000 centesimas de punto

; -----------------------------------------------------------------------------
; tarifa_validar(rdi = tabla, rsi = n) -> eax = codigo
; Revisa una sola vez la tarifa antes de usarla. tarifa_calcular supone que la
; tarifa es valida (asi no repite estas comprobaciones en cada calculo).
; -----------------------------------------------------------------------------
tarifa_validar:
        mov     eax, 2
        test    rsi, rsi
        jz      .fin                    ; tarifa vacia
        mov     r8, -1                  ; limite anterior: cualquier LI >= 0 es mayor
.renglon:
        mov     rcx, [rdi + TRAMO_LI]
        test    rcx, rcx
        js      .negativo               ; limite inferior negativo
        cmp     qword [rdi + TRAMO_CUOTA], 0
        jl      .negativo               ; cuota fija negativa
        cmp     dword [rdi + TRAMO_TASA], DIVISOR_TASA
        ja      .negativo               ; tasa > 100 %
        cmp     rcx, r8
        jle     .desordenada            ; debe ser estrictamente creciente
        mov     r8, rcx
        add     rdi, TAM_TRAMO
        dec     rsi
        jnz     .renglon
        xor     eax, eax                ; todo bien
.fin:   ret
.desordenada:
        mov     eax, 3
        ret
.negativo:
        mov     eax, 4
        ret

; -----------------------------------------------------------------------------
; tarifa_calcular(rdi = base, rsi = tabla, rdx = n, rcx = resultado) -> eax
;
; Algoritmo:
;   1. Busqueda binaria del ultimo renglon con limite_inferior <= base.
;      Con 11 renglones son a lo mas 4 comparaciones (log2 11 ~ 3.5).
;   2. excedente = base - limite_inferior
;   3. marginal  = (excedente * tasa + 5000) / 10000   redondeo a medio centavo
;      MUL deja el producto de 128 bits en RDX:RAX, y DIV divide esos 128 bits:
;      no hay desbordamiento posible aunque la base sea de billones de pesos.
;   4. impuesto  = cuota_fija + marginal
; -----------------------------------------------------------------------------
tarifa_calcular:
        test    rdx, rdx
        jz      .vacia
        test    rdi, rdi
        js      .negativa

        mov     r8, rdx                 ; r8 = n (rdx se usara en MUL/DIV)
        mov     r9, rcx                 ; r9 = puntero al resultado

        ; ---- 1. busqueda binaria: invariante LI[bajo] <= base < LI[alto] ----
        cmp     rdi, [rsi + TRAMO_LI]
        jl      .debajo                 ; base menor que el primer limite
        xor     r10d, r10d              ; bajo = 0
        mov     r11, r8                 ; alto = n
.buscar:
        mov     rax, r11
        sub     rax, r10
        cmp     rax, 1
        jbe     .encontrado             ; quedo un solo renglon: bajo
        shr     rax, 1                  ; mitad del intervalo (SHR 1 = / 2)
        add     rax, r10                ; medio = bajo + (alto - bajo) / 2
        imul    rcx, rax, TAM_TRAMO     ; desplazamiento del renglon medio
        cmp     rdi, [rsi + rcx + TRAMO_LI]
        jl      .izquierda
        mov     r10, rax                ; LI[medio] <= base: bajo = medio
        jmp     .buscar
.izquierda:
        mov     r11, rax                ; base < LI[medio]: alto = medio
        jmp     .buscar

.encontrado:
        imul    rcx, r10, TAM_TRAMO
        add     rsi, rcx                ; rsi -> renglon aplicado
        mov     [r9 + R_RENGLON], r10d
        mov     eax, [rsi + TRAMO_TASA]
        mov     [r9 + R_TASA], eax

        ; ---- 2. excedente ---------------------------------------------------
        mov     rax, rdi
        sub     rax, [rsi + TRAMO_LI]
        mov     [r9 + R_EXCEDENTE], rax

        ; ---- 3. marginal con producto de 128 bits y redondeo ----------------
        mov     ecx, [rsi + TRAMO_TASA]
        mul     rcx                     ; rdx:rax = excedente * tasa
        add     rax, DIVISOR_TASA / 2   ; + 0.5 en la escala de la division
        adc     rdx, 0                  ; el acarreo pasa a la parte alta
        mov     ecx, DIVISOR_TASA
        div     rcx                     ; rax = cociente redondeado
        mov     [r9 + R_MARGINAL], rax

        ; ---- 4. impuesto ------------------------------------------------------
        add     rax, [rsi + TRAMO_CUOTA]
        mov     [r9 + R_IMPUESTO], rax
        xor     eax, eax
        ret

.debajo:                                ; base por debajo del primer renglon
        xor     eax, eax
        mov     [r9 + R_IMPUESTO], rax
        mov     [r9 + R_EXCEDENTE], rax
        mov     [r9 + R_MARGINAL], rax
        mov     [r9 + R_TASA], eax
        mov     dword [r9 + R_RENGLON], -1
        ret
.negativa:
        mov     eax, 1
        ret
.vacia:
        mov     eax, 2
        ret

; -----------------------------------------------------------------------------
; tarifa_lote(rdi = bases, rsi = n, rdx = tabla, rcx = nt, r8 = impuestos) -> rax
; Calcula n impuestos en una sola llamada (util desde PHP FFI, donde cada
; llamada cuesta mas que el calculo). Reutiliza tarifa_calcular; una base
; negativa produce impuesto -1. Devuelve cuantas bases fueron rechazadas.
; -----------------------------------------------------------------------------
tarifa_lote:
        push    rbx
        push    rbp
        push    r12
        push    r13
        push    r14
        push    r15
        sub     rsp, 40                 ; 32 bytes de Resultado + alineacion a 16
        mov     rbx, rdi                ; bases
        mov     rbp, rsi                ; contador
        mov     r12, rdx                ; tabla
        mov     r13, rcx                ; nt
        mov     r14, r8                 ; impuestos
        xor     r15d, r15d              ; rechazadas
.siguiente:
        test    rbp, rbp
        jz      .listo
        mov     rdi, [rbx]
        mov     rsi, r12
        mov     rdx, r13
        mov     rcx, rsp
        call    tarifa_calcular
        mov     rdx, [rsp + R_IMPUESTO]
        test    eax, eax
        jz      .guardar
        mov     rdx, -1                 ; base rechazada
        inc     r15
.guardar:
        mov     [r14], rdx
        add     rbx, 8
        add     r14, 8
        dec     rbp
        jmp     .siguiente
.listo:
        mov     rax, r15
        add     rsp, 40
        pop     r15
        pop     r14
        pop     r13
        pop     r12
        pop     rbp
        pop     rbx
        ret

section .note.GNU-stack noalloc noexec nowrite progbits
