;=============================================================================
; ГЕНЕРАТОР КОДА
;=============================================================================

;=============================================================================
; Загрузка и запись
;=============================================================================

;-----------------------------------------------------------------------------
; Загрузить глобальную переменную
; Small-C: getmem(sym). CHAR - без знака, в отличие от Small-C.
;-----------------------------------------------------------------------------
getmem:             lxi h,2                       ; DE = sym
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    lxi h,sym_ident
                    dad d
                    push d
                    mov a,m
                    cpi id_pointer
                    jz @else
                    inx h
                    mov a,m
                    dcr a
                    jnz @else
                    lxi h,t_lda
                    call outs
                    call outstr
                    pop b
                    lxi h,t_char_loaded
                    jmp ol
@else:              lxi h,t_lhld
                    call outs
                    call outstr
                    pop d
                    jmp nl

;-----------------------------------------------------------------------------
; HL = адрес локальной переменной
; Small-C: getloc(sym).
;-----------------------------------------------------------------------------
getloc:             lxi h,t_lxi_h
                    call outs
                    lxi h,2                       ; DE = sym
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    lxi h,sym_offset
                    dad d
                    mov e,m
                    inx h
                    mov d,m
                    lhld sp
                    mov a,e
                    sub l
                    mov l,a
                    mov a,d
                    sbb h
                    mov h,a
                    push h
                    call outdec
                    pop h
                    lxi h,t_dad_sp
                    jmp ol

;-----------------------------------------------------------------------------
; Записать HL в глобальную переменную
; Small-C: putmem(sym).
;-----------------------------------------------------------------------------
putmem:             lxi h,2                       ; DE = sym
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    push d
                    lxi h,sym_ident
                    dad d
                    mov a,m
                    cpi id_pointer
                    jz @else
                    inx h
                    mov a,m
                    dcr a
                    jnz @else
                    lxi h,t_sta
                    jmp @done
@else:              lxi h,t_shld
@done:              call outs
                    call outstr
                    pop h
                    jmp nl

;-----------------------------------------------------------------------------
; Записать HL по адресу со стека
; Small-C: putstk(typeobj).
;-----------------------------------------------------------------------------
putstk:             call gen_pop
                    lxi h,2                       ; A = typeobj
                    dad sp
                    mov a,m
                    dcr a
                    jnz @skip
                    lxi h,t_store_char
                    jmp ol
@skip:              lxi h,t_store_int
                    jmp ol

;-----------------------------------------------------------------------------
; Загрузить объект по адресу HL
; Small-C: indirect(typeobj).
;-----------------------------------------------------------------------------
indirect:           lxi h,2                       ; A = typeobj
                    dad sp
                    mov a,m
                    dcr a
                    jnz @skip
                    lxi h,t_load_char
                    jmp ol
@skip:              lxi h,t_load_int
                    jmp ol

;=============================================================================
; Вызовы, переходы, стек
;=============================================================================

;-----------------------------------------------------------------------------
; CALL имя
; Small-C: call(sname).
;-----------------------------------------------------------------------------
gen_call:           lxi h,t_call
                    call outs
                    lxi h,2                       ; DE = sname
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    push d
                    call outstr
                    pop d
                    jmp nl

;-----------------------------------------------------------------------------
; Вызов по адресу на стеке
; Small-C: callstk.
;-----------------------------------------------------------------------------
callstk:            lhld sp
                    inx h
                    inx h
                    shld sp
                    lxi h,t_call_hl
                    jmp ol

;-----------------------------------------------------------------------------
; JMP Cn
; Small-C: jump(label).
;-----------------------------------------------------------------------------
gen_jump:           lxi h,t_jmp
                    call outs
                    lxi h,2                       ; DE = label
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    push d
                    call printlabel
                    pop d
                    jmp nl

;-----------------------------------------------------------------------------
; Переход, если HL = 0
; Small-C: testjump(label).
;-----------------------------------------------------------------------------
testjump:           lxi h,t_jz
                    call outs
                    lxi h,2                       ; DE = label
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    push d
                    call printlabel
                    pop d
                    jmp nl

;-----------------------------------------------------------------------------
; Привести стек к глубине newsp
; Small-C: modstk(newsp). Выход: HL = newsp. Разность до 6 байтов набирается из
; INX SP и POP B или DCX SP и PUSH B, больше - через DAD SP.
;-----------------------------------------------------------------------------
modstk:             lxi h,2                       ; DE = newsp
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    lhld sp
                    mov a,e
                    sub l
                    mov l,a
                    mov a,d
                    sbb h
                    mov h,a
                    ora l
                    xchg
                    rz
                    mov a,d
                    ora a
                    jm @skip2
                    jnz @far
                    mov a,e
                    cpi 7
                    jnc @far
@loop:              cpi 2
                    jnc @skip
                    ora a
                    jz @done
                    lxi h,t_inx_sp
                    call ol
                    jmp @done
@skip:              push psw
                    lxi h,t_pop_b
                    call ol
                    pop psw
                    dcr a
                    dcr a
                    jmp @loop
@skip2:             mov a,d
                    inr a
                    jnz @far
                    mov a,e
                    cpi 0FAh
                    jc @far
@loop2:             cpi 0FFh
                    jnz @skip3
                    lxi h,t_dcx_sp
                    call ol
                    jmp @done
@skip3:             ora a
                    jz @done
                    push psw
                    lxi h,t_push_b
                    call ol
                    pop psw
                    inr a
                    inr a
                    jmp @loop2
@far:               push d
                    lxi h,t_xchg_lxi
                    call outs
                    call outdec
                    pop h
                    lxi h,t_set_sp
                    call ol
@done:              pop d                         ; HL = аргумент, стек не меняется
                    pop h
                    push h
                    dcx sp
                    dcx sp
                    ret

;-----------------------------------------------------------------------------
; Начало команды LXI H,
; Small-C: immed.
;-----------------------------------------------------------------------------
immed:              lxi h,t_immed
                    jmp outs

;-----------------------------------------------------------------------------
; PUSH H
; Small-C: push.
;-----------------------------------------------------------------------------
gen_push:           lhld sp
                    dcx h
                    dcx h
                    shld sp
                    lxi h,t_push_h
                    jmp ol

;-----------------------------------------------------------------------------
; POP D
; Small-C: pop.
;-----------------------------------------------------------------------------
gen_pop:            lhld sp
                    inx h
                    inx h
                    shld sp
                    lxi h,t_pop_d
                    jmp ol

;-----------------------------------------------------------------------------
; XTHL
; Small-C: swapstk.
;-----------------------------------------------------------------------------
swapstk:            lxi h,t_xthl
                    jmp ol

;-----------------------------------------------------------------------------
; DAD H
; Small-C: doublereg.
;-----------------------------------------------------------------------------
doublereg:          lxi h,t_dad_h
                    jmp ol

;-----------------------------------------------------------------------------
; RET
; Small-C: ret.
;-----------------------------------------------------------------------------
gen_ret:            lxi h,t_ret
                    jmp ol

;=============================================================================
; Операции: левый операнд в DE, правый в HL, результат в HL
;=============================================================================

;-----------------------------------------------------------------------------
; HL = DE + HL
;-----------------------------------------------------------------------------
gen_add:            lxi h,t_dad_d
                    jmp ol

;-----------------------------------------------------------------------------
; HL = DE - HL
;-----------------------------------------------------------------------------
gen_sub:            lxi h,t_sub
                    jmp ol

;-----------------------------------------------------------------------------
; HL = DE * HL
;-----------------------------------------------------------------------------
gen_mult:           lxi h,use_mult
                    mvi m,1
                    lxi h,t_call_cc1
                    jmp ol

;-----------------------------------------------------------------------------
; HL = DE / HL
;-----------------------------------------------------------------------------
gen_div:            lxi h,use_div
                    mvi m,1
                    lxi h,t_call_cc2
                    jmp ol

;-----------------------------------------------------------------------------
; HL = DE % HL
;-----------------------------------------------------------------------------
gen_mod:            lxi h,use_div
                    mvi m,1
                    lxi h,t_call_cc2
                    call ol
                    lxi h,t_xchg
                    jmp ol

;-----------------------------------------------------------------------------
; HL = DE | HL
;-----------------------------------------------------------------------------
gen_or:             lxi h,t_or
                    jmp ol

;-----------------------------------------------------------------------------
; HL = DE ^ HL
;-----------------------------------------------------------------------------
gen_xor:            lxi h,t_xor
                    jmp ol

;-----------------------------------------------------------------------------
; HL = DE & HL
;-----------------------------------------------------------------------------
gen_and:            lxi h,t_and
                    jmp ol

;-----------------------------------------------------------------------------
; HL = DE >> HL
;-----------------------------------------------------------------------------
gen_asr:            lxi h,use_asr
                    mvi m,1
                    lxi h,t_call_cc3
                    jmp ol

;-----------------------------------------------------------------------------
; HL = DE << HL
;-----------------------------------------------------------------------------
gen_asl:            lxi h,use_asl
                    mvi m,1
                    lxi h,t_call_cc4
                    jmp ol

;-----------------------------------------------------------------------------
; HL = -HL
;-----------------------------------------------------------------------------
gen_neg:            lxi h,t_neg
                    jmp ol

;-----------------------------------------------------------------------------
; HL += n: n команд INX H
; Аргументы: n.
;-----------------------------------------------------------------------------
gen_inc:            lxi h,2                       ; A = n
                    dad sp
                    mov a,m
@loop:              push psw
                    lxi h,t_inx_h
                    call ol
                    pop psw
                    dcr a
                    jnz @loop
                    ret

;-----------------------------------------------------------------------------
; HL -= n: n команд DCX H
; Аргументы: n.
;-----------------------------------------------------------------------------
gen_dec:            lxi h,2                       ; A = n
                    dad sp
                    mov a,m
@loop:              push psw
                    lxi h,t_dcx_h
                    call ol
                    pop psw
                    dcr a
                    jnz @loop
                    ret

;-----------------------------------------------------------------------------
; HL = DE == HL
;-----------------------------------------------------------------------------
gen_eq:             lxi h,use_eq
                    mvi m,1
                    lxi h,t_call_cc5
                    jmp ol

;-----------------------------------------------------------------------------
; HL = DE != HL
;-----------------------------------------------------------------------------
gen_ne:             lxi h,use_ne
                    mvi m,1
                    lxi h,t_call_cc6
                    jmp ol

;-----------------------------------------------------------------------------
; HL = DE < HL, со знаком
;-----------------------------------------------------------------------------
gen_lt:             lxi h,use_lt
                    mvi m,1
                    lxi h,t_call_cc7
                    jmp ol

;-----------------------------------------------------------------------------
; HL = DE <= HL, со знаком
;-----------------------------------------------------------------------------
gen_le:             lxi h,use_le
                    mvi m,1
                    lxi h,t_call_cc8
                    jmp ol

;-----------------------------------------------------------------------------
; HL = DE > HL, со знаком
;-----------------------------------------------------------------------------
gen_gt:             lxi h,use_gt
                    mvi m,1
                    lxi h,t_call_cc9
                    jmp ol

;-----------------------------------------------------------------------------
; HL = DE >= HL, со знаком
;-----------------------------------------------------------------------------
gen_ge:             lxi h,use_ge
                    mvi m,1
                    lxi h,t_call_cc10
                    jmp ol

;-----------------------------------------------------------------------------
; HL = DE < HL, без знака
;-----------------------------------------------------------------------------
gen_ult:            lxi h,use_ult
                    mvi m,1
                    lxi h,t_call_cc11
                    jmp ol

;-----------------------------------------------------------------------------
; HL = DE <= HL, без знака
;-----------------------------------------------------------------------------
gen_ule:            lxi h,use_ule
                    mvi m,1
                    lxi h,t_call_cc12
                    jmp ol

;-----------------------------------------------------------------------------
; HL = DE > HL, без знака
;-----------------------------------------------------------------------------
gen_ugt:            lxi h,use_ugt
                    mvi m,1
                    lxi h,t_call_cc13
                    jmp ol

;-----------------------------------------------------------------------------
; HL = DE >= HL, без знака
;-----------------------------------------------------------------------------
gen_uge:            lxi h,use_uge
                    mvi m,1
                    lxi h,t_call_cc14
                    jmp ol

;-----------------------------------------------------------------------------
; Вывести текст HL и конец строки
; Small-C: ol.
;-----------------------------------------------------------------------------
ol:                 call outs
                    jmp nl

;-----------------------------------------------------------------------------
; Символ C - в строку ассемблера
;-----------------------------------------------------------------------------
outc:               jmp cc_putc

;-----------------------------------------------------------------------------
; Добавить в программу использованные подпрограммы CC1..CC16
; Со знаковым сравнением идёт и беззнаковое: CC7 продолжается в CC11 и т. д.,
; поэтому отдельно CC11 уже не нужна.
;-----------------------------------------------------------------------------
dumprt:             lda use_mult
                    ora a
                    jz @skip
                    lxi h,rt_mult
                    call ol
@skip:              lda use_div
                    ora a
                    jz @skip2
                    mvi a,1
                    sta use_cmp
                    lxi h,rt_div
                    call ol
@skip2:             lda use_asr
                    ora a
                    jz @skip3
                    mvi a,1
                    sta use_cmp
                    lxi h,rt_asr
                    call ol
@skip3:             lda use_asl
                    ora a
                    jz @skip4
                    lxi h,rt_asl
                    call ol
@skip4:             lda use_eq
                    ora a
                    jz @skip5
                    mvi a,1
                    sta use_cmp
                    lxi h,rt_eq
                    call ol
@skip5:             lda use_ne
                    ora a
                    jz @skip6
                    mvi a,1
                    sta use_cmp
                    lxi h,rt_ne
                    call ol
@skip6:             lda use_lt
                    ora a
                    jz @skip7
                    xra a
                    sta use_ult
                    mvi a,1
                    sta use_cmp
                    lxi h,rt_lt
                    call ol
@skip7:             lda use_le
                    ora a
                    jz @skip8
                    xra a
                    sta use_ule
                    mvi a,1
                    sta use_cmp
                    lxi h,rt_le
                    call ol
@skip8:             lda use_gt
                    ora a
                    jz @skip9
                    xra a
                    sta use_ugt
                    mvi a,1
                    sta use_cmp
                    lxi h,rt_gt
                    call ol
@skip9:             lda use_ge
                    ora a
                    jz @skip10
                    xra a
                    sta use_uge
                    mvi a,1
                    sta use_cmp
                    lxi h,rt_ge
                    call ol
@skip10:            lda use_ult
                    ora a
                    jz @skip11
                    mvi a,1
                    sta use_cmp
                    lxi h,rt_ult
                    call ol
@skip11:            lda use_ule
                    ora a
                    jz @skip12
                    mvi a,1
                    sta use_cmp
                    lxi h,rt_ule
                    call ol
@skip12:            lda use_ugt
                    ora a
                    jz @skip13
                    mvi a,1
                    sta use_cmp
                    lxi h,rt_ugt
                    call ol
@skip13:            lda use_uge
                    ora a
                    jz @skip14
                    mvi a,1
                    sta use_cmp
                    lxi h,rt_uge
                    call ol
@skip14:            lda use_cmp                   ; общее сравнение CC15
                    ora a
                    jz @skip15
                    lxi h,rt_cmp
                    call ol
@skip15:            lxi h,use_mult                ; CC16 нужна умножению и делению
                    xra a
                    cmp m
                    jnz @skip16
                    inx h
                    cmp m
                    rz
@skip16:            lxi h,rt_sign
                    jmp ol

;-----------------------------------------------------------------------------
; Символ C - в as_line; готовую строку собрать
; Вход: на стеке вызвавшего outbyte. По ВК стек и регистры компилятора
; запоминаются, и управление получает ассемблер; as_resume вернёт его сюда.
;-----------------------------------------------------------------------------
cc_putc:            push h
                    lhld out_ptr
                    mov a,c
                    cpi lf                        ; ПС не нужен
                    jz @loop
                    cpi cr
                    jz @is_cr
                    mov m,a
                    inx h
                    shld out_ptr
@loop:              pop h
                    ret
@is_cr:             mvi m,0
                    mov a,l
                    lxi h,as_line
                    shld out_ptr
                    cpi LOW(as_line)              ; пустая строка?
                    jz @loop
                    pop h
                    push psw                      ; регистры останутся на стеке компилятора
                    push b
                    push d
                    push h
                    lxi h,0
                    dad sp
                    shld cc_stack
                    xra a
                    sta as_line_errors
                    jmp as_assemble_line
out_ptr:            dw as_line                     ; место в as_line
cc_stack:           dw 0                          ; стек компилятора, пока работает ассемблер
