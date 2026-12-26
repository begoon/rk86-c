;=============================================================================
; АССЕМБЛЕР «МИКРОН»
;=============================================================================

;-----------------------------------------------------------------------------
; Вход в компилятор
;-----------------------------------------------------------------------------
compiler:           jmp setup                     ; настройка, затем as_start

;-----------------------------------------------------------------------------
; Выбор вида трансляции: 1, 2 или 3
;-----------------------------------------------------------------------------
as_start:           lxi h,as_msg_title            ; «BEST-C COMPILER>»
                    call as_puts
                    call as_getkey
                    call as_putc
                    call as_crlf
                    sui '1'
                    jm mon_start                  ; меньше «1» - в Монитор
                    cpi 3
                    sta as_mode                   ; as_mode = 0, 1 или 2
                    jm as_init
                    lxi h,as_msg_what             ; ошибка: «???»
                    jmp as_abort

;-----------------------------------------------------------------------------
; Клавиша; СТР - в редактор
;-----------------------------------------------------------------------------
as_getkey:          call as_wait_key
                    mov c,a
                    cpi key_clear
                    jz as_to_editor
                    ret

;-----------------------------------------------------------------------------
; Напечатать строку, если это комментарий
;-----------------------------------------------------------------------------
as_list_comment:    cpi ';'
                    rnz
                    xra a
                    jmp as_print_line

;-----------------------------------------------------------------------------
; Подготовка к первому проходу
;-----------------------------------------------------------------------------
as_init:            call cc_init                  ; заодно узнать адреса таблиц
                    nop
                    xra a
as_symtab           equ $+1                       ; начало таблицы меток (операнд LXI H)
                    lxi h,8000h
                    mov m,a                       ; пустая таблица
                    sta as_org_seen
                    mov h,a
                    mov l,a
                    shld as_reloc
                    inr a
                    sta as_pass                   ; проход 1

;-----------------------------------------------------------------------------
; Начало прохода
; Адреса в операндах LXI H записывает cc_init.
;-----------------------------------------------------------------------------
as_code_limit       equ $+1                       ; предел объектного кода (операнд LXI H)
as_begin_pass:      lxi h,8000h
                    nop
                    nop
                    nop
as_origin           equ $+1                       ; адрес программы (операнд LXI H)
                    lxi h,7000h
                    shld as_pc
                    xra a
                    call as_clear_state           ; обнулить признаки

;-----------------------------------------------------------------------------
; Получить строку от компилятора и собрать её
;-----------------------------------------------------------------------------
as_next_line:       call as_resume                ; as_resume вернётся, когда готова строка в as_line
                    nop

;-----------------------------------------------------------------------------
; Собрать строку из as_line
; Сюда переходит cc_putc, накопив целую строку.
;-----------------------------------------------------------------------------
as_assemble_line:   lhld as_pc
                    shld as_line_pc
                    nop
                    nop
                    nop
                    nop
                    nop
                    nop
                    lxi h,as_line
                    mov a,m
                    cpi ';'
                    jz as_line_done
                    call as_get_name
                    cpi ':'                       ; после имени двоеточие - метка
                    jnz @not_colon
                    xra a
                    cmp c
                    jz as_err_label               ; двоеточие без имени
                    push h
                    call as_define_label          ; определить метку
                    pop h
                    call as_skip_spaces
                    ora a
                    jz as_line_done
                    cpi ';'
                    jz as_line_done
                    call as_get_name
@not_colon:         push h
                    call as_find_opcode           ; найти команду
                    pop h
                    call as_operand               ; первый операнд
                    push h
                    lxi h,as_op_table
                    lda as_op_class
                    mov e,a
                    mvi d,0
                    dad d
                    dad d
                    mov e,m
                    inx h
                    mov a,m                       ; его вид должен совпасть с таблицей
                    cmp c
                    jnz as_err_operand
                    lxi h,as_ops                  ; адрес обработчика
                    dad d
                    lxi d,as_line_done
                    xchg
                    xthl                          ; возврат из обработчика - на as_line_done
                    push d
                    lda as_value_hi               ; код регистра или пары, * 8
                    ret
as_line_done:       call as_list_line
                    lhld as_code_limit            ; предел памяти
                    xchg
                    lhld as_pc
                    call as_check_room
                    call as_key_status            ; нажата клавиша - пауза
                    cnz as_getkey
                    cpi 3                         ; F4 - прервать
                    jz compiler
                    jmp as_next_line

;-----------------------------------------------------------------------------
; Обработчики видов операндов
; Смещения от as_ops записаны в as_op_table.
; На входе A - код регистра или пары, сдвинутый на 3.
;-----------------------------------------------------------------------------
as_ops:             ori 40h                       ; MOV r1,r2
                    sta as_opcode
                    call as_comma_operand
as_op_reg:          lda as_value                  ; операция с регистром в младших битах
as_op_none:         jmp as_emit                   ; команда без операндов
as_op_mvi:          ori 06h                       ; MVI r,n
                    sta as_opcode
                    call as_comma_operand
as_op_imm8:         mvi c,1                       ; команда с байтом
                    jmp as_emit_operand
as_op_lxi:          call as_pair_sp               ; LXI rp,nn
                    ori 01h
                    sta as_opcode
                    call as_comma_operand
as_op_addr:         mvi c,2                       ; команда с адресом
                    jmp as_emit_operand
as_op_pair:         call as_pair_sp               ; DAD, INX, DCX
as_op_inr:          jmp as_emit                   ; INR, DCR
as_op_push:         call as_pair_psw              ; PUSH, POP
                    jmp as_emit
as_op_stax:         call as_pair_bd               ; LDAX, STAX
                    jmp as_emit
as_op_rst:          lda as_value                  ; RST n
                    mov b,a
                    ani 07h
                    cmp b
                    jnz as_err_operand
                    rlc
                    rlc
                    rlc
                    jmp as_emit
as_op_ds:           lhld as_pc                    ; DS n
                    xchg
                    lhld as_value
                    dad d
                    shld as_pc
                    ret
as_op_equ:          lxi h,as_line                 ; EQU: метка в той же строке
                    call as_get_name
                    cpi ':'
                    jnz as_err_label
                    lhld as_value
                    shld as_line_pc               ; значение - вместо адреса строки
                    xchg
                    lda as_pass
                    dcr a
                    rnz                           ; на втором проходе всё уже сделано
                    lda as_line_errors
                    dcr a
                    rz
                    jm @skip
                    lxi d,-2                      ; операнд не определён
@skip:              lhld as_symbol_ptr
                    mov m,e
                    inx h
                    mov m,d
                    ret
as_op_db:           xchg                          ; DB, DW
                    lhld as_pc
                    ldax d
                    cpi '\''                      ; строка в апострофах
                    jnz @not_quote1
                    inx d
@loop:              ldax d
                    inx d
                    ora a
                    jz as_err_operand
                    cpi '\''
                    jz @else
                    mov m,a
                    inx h
                    jmp @loop
@not_quote1:        lda as_value
                    mov m,a
                    inx h
                    lda as_op_class               ; DB - один байт, DW - два
                    cpi cl_db
                    jz @else
                    lda as_value_hi
                    mov m,a
                    inx h
@else:              shld as_pc
                    xchg
                    call as_skip_spaces
                    ora a
                    rz
                    cpi ';'
                    rz
                    call as_comma_operand         ; следующий элемент
                    jmp as_op_db
as_op_org:          lda as_org_seen               ; ORG: действует только первый
                    ora a
                    rnz
                    inr a
                    sta as_org_seen
                    lhld as_origin                ; разность между адресом программы и местом в памяти
                    xchg
                    lhld as_value
                    call as_hl_minus_de
                    shld as_reloc
                    ret

;-----------------------------------------------------------------------------
; END и конец исходного текста
; Конец первого прохода - начать второй. Конец второго - таблица меток
; (вид трансляции 2) и итоги.
;-----------------------------------------------------------------------------
as_end:             call as_list_line
                    lxi h,as_pass
                    dcr m
                    jz as_begin_pass
                    lda as_mode
                    dcr a
                    jmp as_end_tail

;-----------------------------------------------------------------------------
; Напечатать таблицу меток: имя = адрес
;-----------------------------------------------------------------------------
as_print_symbols:   lhld as_symtab
@loop:              mvi b,6                       ; 6 символов имени
@loop2:             mov a,m
                    ora a
                    jz as_summary
                    mov c,a
                    call as_putc
                    dcr b
                    inx h
                    jnz @loop2
                    mvi c,'='
                    call as_putc
                    mvi c,' '
                    call as_putc
                    inx h
                    mov a,m
                    call as_print_hex
                    dcx h
                    mov a,m
                    call as_print_hex
                    inx h
                    inx h
                    lxi b,4*256+' '               ; 4 пробела до следующей
                    call as_print_n
                    jmp @loop

;-----------------------------------------------------------------------------
; Число ошибок и итоги
;-----------------------------------------------------------------------------
as_summary:         lxi h,as_msg_errors           ; «конец.ошибок:»
                    call as_puts
                    lda as_errors
                    call as_print_hex
                    call as_crlf
                    jmp finish

;-----------------------------------------------------------------------------
; Напечатать строку листинга, если это нужно
;-----------------------------------------------------------------------------
as_list_line:       lda as_mode
                    ora a                         ; вид 1 - полный листинг
                    jz as_list_full
                    lda opt_text
                    ora a                         ; иначе - только строки исходного текста
                    rz
                    lda as_line
                    jmp as_list_comment

;-----------------------------------------------------------------------------
; HL = HL - DE
;-----------------------------------------------------------------------------
as_hl_minus_de:     mov a,l
                    sub e
                    mov l,a
                    mov a,h
                    sbb d
                    mov h,a
                    ret

;-----------------------------------------------------------------------------
; Напечатать B раз символ C
;-----------------------------------------------------------------------------
as_print_n:         inr b
@loop:              dcr b
                    rz
                    call as_putc
                    jmp @loop

;-----------------------------------------------------------------------------
; Записать код операции as_opcode | A
;-----------------------------------------------------------------------------
as_emit:            mov b,a
                    lda as_opcode
                    ora b
                    lhld as_pc
as_emit_byte:       mov m,a
                    inx h
as_set_pc:          shld as_pc
                    ret

;-----------------------------------------------------------------------------
; Записать код операции и C байтов операнда
;-----------------------------------------------------------------------------
as_emit_operand:    lhld as_value
                    xchg
                    lhld as_pc
                    lda as_opcode
                    mov m,a
                    inx h
                    mov m,e
                    inx h
                    dcr c
                    jz as_set_pc
                    mov a,d
                    jmp as_emit_byte

;-----------------------------------------------------------------------------
; Пара B, D, H или SP
;-----------------------------------------------------------------------------
as_pair_sp:         cpi 8*8
as_pair_check:      jnz as_pair_bdh
                    mvi a,6*8
                    ret

;-----------------------------------------------------------------------------
; Пара B, D, H или PSW
;-----------------------------------------------------------------------------
as_pair_psw:        cpi 9*8
                    jmp as_pair_check

;-----------------------------------------------------------------------------
; Пара B, D или H
;-----------------------------------------------------------------------------
as_pair_bdh:        cpi 4*8
                    rz
as_pair_bd:         cpi 10h
                    rz
                    ora a
                    jnz as_err_operand
                    ret

;-----------------------------------------------------------------------------
; Ошибка 01: метка определена дважды
;-----------------------------------------------------------------------------
as_err_twice:       mvi b,1
                    jmp as_add_error

;-----------------------------------------------------------------------------
; Ошибка 02: метка не определена
; Выход: DE = FFFEh.
;-----------------------------------------------------------------------------
as_err_undefined:   mvi b,2
                    lxi d,-2
as_add_error:       push h
                    lxi h,as_line_errors
                    mov a,m
                    ora b
                    mov m,a
                    lxi h,as_errors
                    mov a,m                       ; счётчик ошибок - двоично-десятичный
                    inr a
                    daa
                    mov m,a
                    pop h
                    ret

;-----------------------------------------------------------------------------
; Ошибка 04: нет такой команды
;-----------------------------------------------------------------------------
as_err_opcode:      mvi b,4
                    jmp as_err_line

;-----------------------------------------------------------------------------
; Ошибка 08: неверный операнд
;-----------------------------------------------------------------------------
as_err_operand:     mvi b,8
                    jmp as_err_line

;-----------------------------------------------------------------------------
; Ошибка 10: пустая метка
;-----------------------------------------------------------------------------
as_err_label:       mvi b,16
as_err_line:        call as_add_error
                    jmp as_line_done

;-----------------------------------------------------------------------------
; Обнулить счётчик ошибок и признак работы компилятора
;-----------------------------------------------------------------------------
as_clear_state:     sta as_errors
                    sta as_active
                    ret

;-----------------------------------------------------------------------------
; Продолжить компилятор до следующей готовой строки
; Компилятор и ассемблер - сопрограммы. Первый раз компилятор вызывается с
; начала, дальше восстанавливаются его стек и регистры, сохранённые cc_putc.
;-----------------------------------------------------------------------------
as_resume:          lxi h,as_active
                    mov a,m
                    mvi m,1
                    ora a
                    jz @first                     ; начало прохода
                    lhld cc_stack
                    sphl                          ; вернуться в cc_putc
                    pop h
                    pop d
                    pop b
                    pop psw
                    ret
@first:             call cc_main
                    xra a                         ; весь текст скомпилирован
                    sta as_active
                    sta as_line_errors
                    sta as_line
                    mvi a,cl_org                  ; печатать как строку без кода
                    sta as_op_class
                    jmp as_end
                    ds 6                          ; не используется

;-----------------------------------------------------------------------------
; Прочитать имя, до 6 символов
; Вход: HL - текст. Выход: as_name, дополненное пробелами; C - длина;
; A - следующий символ; двоеточие пропущено.
;-----------------------------------------------------------------------------
as_get_name:        mvi c,6
                    lxi d,as_name
                    push d
                    mvi a,' '
@loop:              stax d
                    inx d
                    dcr c
                    jnz @loop
                    pop d
                    call as_skip_spaces
                    cpi '?'
                    rm
                    cpi 80h
                    rp
@loop2:             mov b,a
                    mov a,c
                    cpi 6                         ; лишние символы отбрасываются
                    jz @skip
                    mov a,b
                    stax d
                    inx d
                    inr c
@skip:              inx h
                    mov a,m
                    cpi '0'
                    jm as_skip_spaces
                    cpi ':'
                    jz @is_colon
                    jm @loop2
                    cpi '?'
                    rm
                    cpi 80h
                    jm @loop2
                    ret
@is_colon:          inx h
                    ret

;-----------------------------------------------------------------------------
; Пропустить пробелы (табуляции развернул outbyte)
;-----------------------------------------------------------------------------
as_skip_spaces:     mov a,m
                    cpi ' '
                    rnz
                    inx h
                    jmp as_skip_spaces

;-----------------------------------------------------------------------------
; Определить метку из as_name
; Таблица упорядочена по именам, запись - 8 байтов: имя (6), адрес (2).
;-----------------------------------------------------------------------------
as_define_label:    call as_find_symbol
                    lda as_pass
                    dcr a                         ; проход 2: сверить адрес
                    jnz as_check_label
                    cmp c
                    jz as_mark_twice              ; A=0: имя уже есть
                    push h
                    push h
                    lxi b,8
@loop:              mov a,m                       ; найти конец таблицы
                    dad b
                    xthl
                    ora a
                    jnz @loop
                    pop b
                    pop d
@loop2:             mov a,m                       ; раздвинуть таблицу
                    stax b
                    call as_cmp_hl_de
                    dcx h
                    dcx b
                    jnz @loop2
                    inx h
                    lxi d,as_name
                    mvi c,6
@loop3:             ldax d
                    mov m,a
                    inx d
                    inx h
                    dcr c
                    jnz @loop3
                    shld as_symbol_ptr
                    push h
                    lhld as_pc
                    xchg
                    lhld as_reloc                 ; с учётом ORG
                    dad d
                    xchg
                    pop h
                    mov m,e
                    inx h
                    mov m,d
                    xchg
                    lxi h,-8                      ; не дошла ли таблица до стека
                    dad sp
                    xchg
as_check_room:      call as_cmp_hl_de
                    rc
                    lxi h,as_msg_no_room          ; «мало озу»
as_abort:           call as_puts
                    jmp compiler

;-----------------------------------------------------------------------------
; Сравнить HL и DE
;-----------------------------------------------------------------------------
as_cmp_hl_de:       mov a,h
                    cmp d
                    rnz
                    mov a,l
                    cmp e
                    ret

;-----------------------------------------------------------------------------
; Пометить метку как определённую дважды: адрес FFFFh
;-----------------------------------------------------------------------------
as_mark_twice:      dcr a
                    mov m,a
                    inx h
                    mov m,a
                    ret

;-----------------------------------------------------------------------------
; Проход 2: нет ли у метки пометки
;-----------------------------------------------------------------------------
as_check_label:     mov c,m
                    inx h
                    mov b,m
                    cmp b
                    rnz
                    cmp c
                    jz as_err_twice
                    dcr a
                    cmp c
                    jz as_err_undefined
                    ret

;-----------------------------------------------------------------------------
; DE = адрес метки as_name
;-----------------------------------------------------------------------------
as_lookup:          call as_find_symbol
                    jm as_err_undefined
                    mov e,m
                    inx h
                    mov d,m
                    ret

;-----------------------------------------------------------------------------
; Найти as_name в таблице меток
; Выход: Z - найдена, HL - на её адресе; M - нет, HL - куда вставить.
;-----------------------------------------------------------------------------
as_find_symbol:     lhld as_symtab
@loop:              mvi c,6
                    mov a,m
                    dcr a
                    rm
                    push h
                    lxi d,as_name
@loop2:             ldax d
                    cmp m
                    jz @skip
                    pop h
                    rm
                    lxi b,8
                    dad b
                    jmp @loop
@skip:              inx d
                    inx h
                    dcr c
                    jnz @loop2
                    pop d
                    ret

;-----------------------------------------------------------------------------
; Запятая и следующий операнд-выражение
;-----------------------------------------------------------------------------
as_comma_operand:   mov a,m
                    cpi ','
                    jnz as_err_operand
                    inx h
                    call as_operand
                    lda as_op_class
                    cpi cl_mov
                    jz @is_mov
                    dcr c
@is_mov:            dcr c
                    jnz as_err_operand
                    ret

;-----------------------------------------------------------------------------
; Разобрать операнд: регистр или выражение
; Выход: C - вид (0 - нет, 1 - регистр, 2 - выражение), as_value.
;-----------------------------------------------------------------------------
as_operand:         call as_get_name
                    xra a
                    sta as_more
                    sta as_value
                    sta as_value_hi
                    cmp c
                    jz as_expr_next
                    call as_find_register
                    cpi 1
                    jnz @skip                     ; A=1: имя регистра
                    mov c,a
                    call as_at_end
                    rz
                    jc as_err_operand
@skip:              push h
                    call as_lookup
                    jmp as_add_term
as_expr_next:       call as_at_end
                    rz
                    cpi '+'
                    jz @is_plus
                    cpi '-'
                    jnz @not_minus
@is_plus:           sta as_more
                    inx h
@not_minus:         call as_term
                    inr c
                    jz as_err_operand
                    lda as_more
                    cpi '-'
                    jnz @not_minus2
                    xra a                         ; минус: DE = -DE
                    sub e
                    mov e,a
                    mvi a,0
                    sbb d
                    mov d,a
@not_minus2:        push h
as_add_term:        lhld as_value
                    dad d
                    shld as_value
                    pop h
                    call as_term
                    inr c
                    jnz as_err_operand
                    mvi c,2
                    jmp as_expr_next

;-----------------------------------------------------------------------------
; Z - конец операнда; C - лишний символ
;-----------------------------------------------------------------------------
as_at_end:          mov a,m
                    ora a
                    rz
                    cpi ','
                    rz
                    cpi ';'
                    rz
                    stc
                    ret

;-----------------------------------------------------------------------------
; A = 1, если as_name - регистр или пара
;-----------------------------------------------------------------------------
as_find_register:   push h
                    lxi h,as_registers
                    mov b,c
@loop:              lxi d,as_name
                    mov c,b
                    mov a,m
                    inx h
                    ora a
                    jz @skip
                    cmp c
                    jz @loop3
                    mov c,a
@loop2:             inx h
                    dcr c
                    jnz @loop2
                    inx h
                    jmp @loop
@loop3:             ldax d
                    inx d
                    cmp m
                    jnz @loop2
                    inx h
                    dcr c
                    jnz @loop3
                    mov a,m
                    sta as_value
                    rlc
                    rlc
                    rlc
                    sta as_value_hi
                    mvi a,1
@skip:              pop h
                    ret

;-----------------------------------------------------------------------------
; DE = слагаемое: число, символ, $ или метка
; Выход: C = FFh - слагаемого нет.
;-----------------------------------------------------------------------------
as_term:            call as_get_name
                    dcr c
                    jp @skip2                     ; имя
                    mov a,m
                    cpi '\''
                    jz @char
                    cpi '$'
                    jz @here
                    cpi '0'
                    rm
                    cpi ':'
                    rp
                    lxi d,as_name
                    mvi c,0
@loop:              sui '0'
                    stax d
                    inx d
                    inx h
                    mov a,m
                    cpi '0'
                    jm @else
                    cpi ':'
                    jm @loop
                    cpi 'A'
                    jm @else
                    inr c
                    cpi 'H'
                    jz @is_h                      ; шестнадцатеричное
                    cpi 'J'
                    jp as_err_operand
                    sui 7
                    jmp @loop
@else:              xra a
                    cmp c
                    jnz as_err_operand
                    mvi a,19h
                    jmp @done
@is_h:              inx h
                    mvi a,29h
@done:              stax d                        ; после цифр - основание + 19h
                    push h
                    lxi h,as_name
                    lxi d,0
                    sbi 19h
@loop2:             mov b,a                       ; перевод цифр в число
                    mov a,m
                    inx h
                    cpi 10h
                    jp @pop
                    mov c,a
                    mov a,b
                    ora a
                    mvi b,0
                    push h
                    mov h,d
                    mov l,e
                    dad h
                    dad h
                    jnz @skip                     ; NZ - шестнадцатеричное: x16, иначе x10
                    dad d
                    jmp @done2
@skip:              dad h
@done2:             dad h
                    dad b
                    xchg
                    pop h
                    jmp @loop2
@char:              mvi c,2
                    lda as_op_class
                    cpi cl_db
                    jnz @not_db                   ; в DB строку разбирает as_op_db
                    pop psw
                    ret
@not_db:            inx h                         ; один или два символа
                    mov e,m
                    inx h
                    mov d,m
@loop3:             mov a,m
                    inx h
                    ora a
                    jz as_err_operand
                    cpi '\''
                    jnz @loop3
                    ret
@skip2:             inr c
                    call as_find_register
                    cpi 1
                    jz as_err_operand
                    push h
                    call as_lookup
                    jmp @pop
@here:              inx h
                    push h
                    lhld as_line_pc
                    xchg
                    lhld as_reloc
                    dad d
                    xchg
@pop:               pop h
                    mvi c,2
                    ret

;-----------------------------------------------------------------------------
; Найти команду as_name
; Буквы 2 и 3 упакованы по 5 битов. У STAX и LDAX третья буква - X.
;-----------------------------------------------------------------------------
as_find_opcode:     lda as_name+3
                    cpi 'X'
                    jnz @not_x
                    sta as_name+2
@not_x:             lda as_name
                    sui 'A'
                    jm as_err_opcode
                    mov e,a
                    mvi d,0
                    lxi h,as_letter_index
                    dad d                         ; команды на первую букву
                    mov e,m
                    inx h
                    mov a,m
                    sub e
                    jz as_err_opcode
                    mov c,a
                    push b
                    lxi h,as_opcodes
                    dad d
                    dad d
                    dad d
                    mvi c,' '
                    lda as_name+1
                    sub c
                    jz @skip
                    sub c
                    jm as_err_opcode
@skip:              rlc
                    rlc
                    rlc
                    mov b,a
                    lda as_name+2
                    sub c
                    jz @skip2
                    sub c
                    jm as_err_opcode
@skip2:             rrc
                    rrc
                    mov c,a
                    ani 07h
                    ora b
                    mov d,a
                    mov a,c
                    ani 0C0h
                    mov e,a
                    pop b
@loop:              mov a,m
                    inx h
                    cmp d
                    jnz @skip3
                    mov a,m
                    ani 0C0h
                    cmp e
                    jz @skip4
@skip3:             inx h
                    inx h
                    dcr c
                    jnz @loop
                    jmp as_err_opcode
@skip4:             mov a,m
                    ani 3Fh
                    sta as_op_class
                    inx h
                    mov a,m
                    sta as_opcode
                    ret
as_unused:          ds 2                          ; не используется

;-----------------------------------------------------------------------------
; Напечатать строку листинга
;-----------------------------------------------------------------------------
as_print_line:      sta as_more
as_list_full:       lda as_pass
                    dcr a
                    rz                            ; листинг печатается на втором проходе
                    call as_crlf
                    lda as_line_errors
                    ora a
                    jz @skip
                    call as_print_hex
                    mvi c,'*'
                    call as_putc
                    jmp @done
@skip:              lxi b,3*256+' '
                    call as_print_n
@done:              lxi d,as_line
                    ldax d
                    cpi ';'
                    lxi b,17*256+' '
                    jz @skip2
                    xra a
                    sta as_more
                    call as_print_code
@skip2:             xchg
                    call as_print_n
                    call as_puts
@loop:              lda as_more                   ; длинные DB занимают несколько строк
                    ora a
                    rz
                    call as_crlf
                    lxi b,3*256+' '
                    call as_print_n
                    call as_print_code
                    jmp @loop

;-----------------------------------------------------------------------------
; ВК и ПС
;-----------------------------------------------------------------------------
as_crlf:            mvi c,lf
                    call as_putc
                    mvi c,cr
                    jmp as_putc

;-----------------------------------------------------------------------------
; Напечатать адрес и до 4 байтов кода
; Выход: BC - сколько пробелов до текста, as_more - остались ли байты.
;-----------------------------------------------------------------------------
as_print_code:      lda as_op_class
                    cpi cl_org
                    rz
                    cpi cl_end
                    rz
                    lhld as_line_pc
                    cpi cl_equ
                    jz as_print_equ
                    push psw
                    push d
                    xchg
                    lhld as_reloc
                    dad d
                    call as_print_hex_word
                    xchg
                    pop d
                    pop psw
                    cpi cl_ds
                    jz @is_ds
                    mvi b,4
@loop:              lda as_pc
                    sub l
                    jz @skip
                    mov a,m
                    inx h
                    call as_print_hex
                    call as_putc
                    dcr b
                    jnz @loop
                    lda as_pc
                    sub l
                    shld as_line_pc
@skip:              sta as_more
                    mov a,b
                    rlc
                    add b
                    mov b,a
                    ret
@is_ds:             mvi c,'('                     ; DS: размер в скобках
                    call as_putc
                    mvi c,' '
                    call as_putc
                    lhld as_value
                    call as_print_hex_word
                    mvi c,')'
                    call as_putc
                    lxi b,4*256+' '
                    ret

;-----------------------------------------------------------------------------
; EQU: напечатать значение
;-----------------------------------------------------------------------------
as_print_equ:       mvi b,12
                    jmp as_print_hex_word

;-----------------------------------------------------------------------------
; Напечатать A в шестнадцатеричном виде
;-----------------------------------------------------------------------------
as_print_hex:       push b
                    call as_puthex
                    pop b
                    ret

;-----------------------------------------------------------------------------
; Напечатать HL и пробел (символ C)
;-----------------------------------------------------------------------------
as_print_hex_word:  mov a,h
                    call as_print_hex
                    mov a,l
                    call as_print_hex

;-----------------------------------------------------------------------------
; Символ C на экран
;-----------------------------------------------------------------------------
as_putc:            jmp mon_putc

;-----------------------------------------------------------------------------
; Ждать клавишу
;-----------------------------------------------------------------------------
as_wait_key:        jmp mon_getc

;-----------------------------------------------------------------------------
; Нажата ли клавиша
;-----------------------------------------------------------------------------
as_key_status:      jmp mon_kbhit

;-----------------------------------------------------------------------------
; A в шестнадцатеричном виде
;-----------------------------------------------------------------------------
as_puthex:          jmp mon_puthex

;-----------------------------------------------------------------------------
; Строка (HL) до нуля
;-----------------------------------------------------------------------------
as_puts:            jmp mon_puts

;-----------------------------------------------------------------------------
; В редактор
;-----------------------------------------------------------------------------
as_to_editor:       jmp ed_main

;-----------------------------------------------------------------------------
; Виды операндов, номер - cl_...
; Смещение обработчика от as_ops, вид первого операнда (0 - нет, 1 - регистр,
; 2 - выражение)
;-----------------------------------------------------------------------------
as_op_table:        db as_op_none-as_ops,0        ; cl_none
                    db as_op_reg-as_ops,1         ; cl_reg
                    db as_op_inr-as_ops,1         ; cl_inr
                    db as_ops-as_ops,1            ; cl_mov
                    db as_op_imm8-as_ops,2        ; cl_imm8
                    db as_op_mvi-as_ops,1         ; cl_mvi
                    db as_op_addr-as_ops,2        ; cl_addr
                    db as_op_pair-as_ops,1        ; cl_pair
                    db as_op_push-as_ops,1        ; cl_push
                    db as_op_stax-as_ops,1        ; cl_stax
                    db as_op_lxi-as_ops,1         ; cl_lxi
                    db as_op_rst-as_ops,2         ; cl_rst
                    db as_op_org-as_ops,2         ; cl_org
                    db as_end-as_ops,0            ; cl_end
                    db as_op_db-as_ops,2          ; cl_db
                    db as_op_db-as_ops,2          ; cl_dw
                    db as_op_ds-as_ops,2          ; cl_ds
                    db as_op_equ-as_ops,2         ; cl_equ

;-----------------------------------------------------------------------------
; Регистры и пары: длина имени, имя, код
;-----------------------------------------------------------------------------
as_registers:       db 1,'A',7
                    db 1,'B',0
                    db 1,'C',1
                    db 1,'D',2
                    db 1,'E',3
                    db 1,'H',4
                    db 1,'L',5
                    db 1,'M',6
                    db 2,'SP',8
                    db 3,'PSW',9
                    db 0

;-----------------------------------------------------------------------------
; Номер первой команды на каждую букву, от A до Z, и общее число
;-----------------------------------------------------------------------------
as_letter_index:    db 0,6,6,19,27,30,30,30,31    ; ABCDEFGHI
                    db 34,44,44,48,50,51,55,58,58 ; JKLMNOPQR
                    db 72,81,81,81,81,81,85,85,85 ; STUVWXYZ - конец

;-----------------------------------------------------------------------------
; Команды: буквы 2 и 3 (по 5 битов), вид операндов (6 битов), код операции
;-----------------------------------------------------------------------------
as_opcodes:         db 1Ah,40h+cl_imm8,0CEh       ; ACI
                    db 20h,0C0h+cl_reg,88h        ; ADC
                    db 21h,cl_reg,80h             ; ADD
                    db 22h,40h+cl_imm8,0C6h       ; ADI
                    db 70h,40h+cl_reg,0A0h        ; ANA
                    db 72h,40h+cl_imm8,0E6h       ; ANI
                    db 0Bh,cl_addr,0CDh           ; CALL
                    db 18h,cl_addr,0DCh           ; CC
                    db 68h,cl_addr,0FCh           ; CM
                    db 68h,40h+cl_none,2Fh        ; CMA
                    db 68h,0C0h+cl_none,3Fh       ; CMC
                    db 6Ch,cl_reg,0B8h            ; CMP
                    db 70h,0C0h+cl_addr,0D4h      ; CNC
                    db 76h,80h+cl_addr,0C4h       ; CNZ
                    db 80h,cl_addr,0F4h           ; CP
                    db 81h,40h+cl_addr,0ECh       ; CPE
                    db 82h,40h+cl_imm8,0FEh       ; CPI
                    db 83h,0C0h+cl_addr,0E4h      ; CPO
                    db 0D0h,cl_addr,0CCh          ; CZ
                    db 08h,40h+cl_none,27h        ; DAA
                    db 09h,cl_pair,09h            ; DAD
                    db 1Ch,80h+cl_inr,05h         ; DCR
                    db 1Eh,cl_pair,0Bh            ; DCX
                    db 48h,cl_none,0F3h           ; DI
                    db 10h,cl_db,00h              ; DB
                    db 0B8h,cl_dw,00h             ; DW
                    db 98h,cl_ds,00h              ; DS
                    db 48h,cl_none,0FBh           ; EI
                    db 71h,cl_end,00h             ; END
                    db 8Dh,40h+cl_equ,00h         ; EQU
                    db 65h,cl_none,76h            ; HLT
                    db 70h,cl_imm8,0DBh           ; IN
                    db 74h,80h+cl_inr,04h         ; INR
                    db 76h,cl_pair,03h            ; INX
                    db 18h,cl_addr,0DAh           ; JC
                    db 68h,cl_addr,0FAh           ; JM
                    db 6Ch,cl_addr,0C3h           ; JMP
                    db 00h,cl_addr,0C3h           ; J
                    db 70h,0C0h+cl_addr,0D2h      ; JNC
                    db 76h,80h+cl_addr,0C2h       ; JNZ
                    db 80h,cl_addr,0F2h           ; JP
                    db 81h,40h+cl_addr,0EAh       ; JPE
                    db 83h,0C0h+cl_addr,0E2h      ; JPO
                    db 0D0h,cl_addr,0CAh          ; JZ
                    db 20h,40h+cl_addr,3Ah        ; LDA
                    db 26h,cl_stax,0Ah            ; LDAX
                    db 43h,cl_addr,2Ah            ; LHLD
                    db 0C2h,40h+cl_lxi,01h        ; LXI
                    db 0B2h,40h+cl_mvi,06h        ; MVI
                    db 7Dh,80h+cl_mov,40h         ; MOV
                    db 7Ch,cl_none,00h            ; NOP
                    db 90h,40h+cl_reg,0B0h        ; ORA
                    db 92h,40h+cl_imm8,0F6h       ; ORI
                    db 0ADh,cl_imm8,0D3h          ; OUT
                    db 91h,0C0h+cl_org,00h        ; ORG
                    db 1Ah,cl_none,0E9h           ; PCHL
                    db 7Ch,cl_push,0C1h           ; POP
                    db 0ACh,0C0h+cl_push,0C5h     ; PUSH
                    db 0Bh,cl_none,17h            ; RAL
                    db 0Ch,80h+cl_none,1Fh        ; RAR
                    db 60h,0C0h+cl_none,07h       ; RLC
                    db 90h,0C0h+cl_none,0Fh       ; RRC
                    db 2Dh,cl_none,0C9h           ; RET
                    db 18h,cl_none,0D8h           ; RC
                    db 70h,0C0h+cl_none,0D0h      ; RNC
                    db 0D0h,cl_none,0C8h          ; RZ
                    db 76h,80h+cl_none,0C0h       ; RNZ
                    db 80h,cl_none,0F0h           ; RP
                    db 68h,cl_none,0F8h           ; RM
                    db 81h,40h+cl_none,0E8h       ; RPE
                    db 83h,0C0h+cl_none,0E0h      ; RPO
                    db 9Dh,cl_rst,0C7h            ; RST
                    db 10h,80h+cl_reg,98h         ; SBB
                    db 12h,40h+cl_imm8,0DEh       ; SBI
                    db 43h,cl_addr,22h            ; SHLD
                    db 82h,cl_none,0F9h           ; SPHL
                    db 0A0h,40h+cl_addr,32h       ; STA
                    db 0A6h,cl_stax,02h           ; STAX
                    db 0A0h,0C0h+cl_none,37h      ; STC
                    db 0A8h,80h+cl_reg,90h        ; SUB
                    db 0AAh,40h+cl_imm8,0D6h      ; SUI
                    db 1Ah,cl_none,0EBh           ; XCHG
                    db 90h,40h+cl_reg,0A8h        ; XRA
                    db 92h,40h+cl_imm8,0EEh       ; XRI
                    db 0A2h,cl_none,0E3h          ; XTHL
as_msg_errors:      db "\r\n"
                    db "konec.o{ibok:",0          ; конец.ошибок:
as_msg_title:       db "BEST-C COMPILER\r\n"
                    db ">",0
as_msg_what:        db "???",0
as_msg_no_room:     db "malo ozu",0               ; мало озу

;-----------------------------------------------------------------------------
; Рабочая область редактора и ассемблера: имена - в defs.asm
; В файле здесь мусор: строки «BEST-C  COMPILER»
;-----------------------------------------------------------------------------
workspace:          db "BEST-C  COMPILER"
                    db "BEST-C  COMPILER"
                    db "BEST-C  COMPILER"
                    db "BEST-C  COMPILER"
                    db "BEST-C  COMPILER"
                    db "BEST-C  COMPILER"
                    db "BEST-C  COMPILER"
                    db "BEST-C  COMPILER"
                    db "BEST-C  COMPILER"
                    db "BEST-C  COMPILER"
                    db "BEST-C  COMPILER"
                    db "BEST-C  COMPILER"
                    db "BEST-C  COMPILER"
                    db "BEST-C  COMPILER"
                    db "BEST-C  COMPILER"
                    db "BEST-C  COMPILER"
