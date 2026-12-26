;=============================================================================
; НАСТРОЙКА И ИТОГИ
;=============================================================================

;-----------------------------------------------------------------------------
; Сообщения
;-----------------------------------------------------------------------------
m_title:            db 7
                    db "\r\n"
                    db "*SARATOV BEST-C COMPILER*\r\n"
                    db " sgu,fizika-1989\r\n"     ;  сгу,физика-1989
                    db " kowalenko d.i.\r\n"      ;  коваленко д.и.
                    db " werhnqq granica ozu - ",0 ;  верхняя граница озу -
m_change:           db "\r\n"
                    db "strukturu sistemy izmenqem ?  ( Y/N )",0 ; структуру системы изменяем ?  ( Y/N )
m_options:          db "ob'em programmy-",0       ; об'ем программы-
                    db "koli~estwo globalxnyh imen-",0 ; количество глобальных имен-
                    db "koli~estwo lokalxnyh imen-",0 ; количество локальных имен-
                    db "koli~estwo #DEFINE-",0    ; количество #DEFINE-
                    db "koli~estwo ciklow-",0     ; количество циклов-
                    db "ob'em tel dlq #DEFINE-",0 ; об'ем тел для #DEFINE-
                    db "ob'em tekstowogo bufera-",0 ; об'ем текстового буфера-
m_text:             db "\r\n"
                    db "si-tekst dawatx ?  ( Y/N )",0 ; си-текст давать ?  ( Y/N )
m_mode:             db "\r\n"
                    db "wwedite wid translqcii (1,2,3)\r\n",0 ; введите вид трансляции (1,2,3)
m_run:              db 7
                    db "\r\n"
                    db "programmu zapuskatx ?  ( Y/N )",0 ; программу запускать ?  ( Y/N )
m_rubout:           db 8
                    db " "
                    db 8,0

;-----------------------------------------------------------------------------
; Приветствие и настройка компилятора
;-----------------------------------------------------------------------------
setup:              lda mon_start+1
                    cpi 36h
                    mvi h,76h                     ; чужой Монитор: ОЗУ до 7600h
                    jnz @skip
                    lda mon_warm+2                ; Монитор РК: до его рабочей области
                    mov h,a
@skip:              mvi l,0
                    shld opt_ram_top
                    sphl
                    lxi h,m_title                 ; «*SARATOV BEST-C COMPILER* сгу,физика-1989...»
                    call as_puts
                    lhld opt_ram_top
                    mov a,h
                    call as_puthex
                    mov a,l
                    call as_puthex
                    lxi h,m_change                ; «структуру системы изменяем ?  ( Y/N )»
                    call as_puts
                    call ask_yes_no
                    mov a,b
                    ora a                         ; менять настройки?
                    jz @skip2
                    lxi h,m_options               ; «об'ем программы-»
                    shld sp                       ; указатель сообщений - в ячейке sp компилятора
                    lxi h,opt_code_size
                    call ask_number
                    lxi h,opt_globals
                    call ask_number
                    lxi h,opt_locals
                    call ask_number
                    lxi h,opt_macros
                    call ask_number
                    lxi h,opt_loops
                    call ask_number
                    lxi h,opt_macro_size
                    call ask_number
                    lxi h,opt_literals
                    call ask_number
@skip2:             lxi h,m_text                  ; «си-текст давать ?  ( Y/N )»
                    call as_puts
                    call ask_yes_no
                    mov a,b
                    sta opt_text
                    lxi h,m_mode                  ; «введите вид трансляции (1,2,3)»
                    call as_puts
                    jmp as_start

;-----------------------------------------------------------------------------
; Напечатать вопрос и старое значение, прочитать новое
; Вход: HL - адрес настройки. Пустой ответ оставляет старое значение.
;-----------------------------------------------------------------------------
ask_number:         push h
                    mvi c,cr
                    call as_putc
                    mvi c,lf
                    call as_putc
                    lhld sp
@loop:              mov a,m
                    inx h
                    ora a
                    jz @skip
                    mov c,a
                    call as_putc
                    jmp @loop
@skip:              shld sp
                    pop h
                    push h
                    mov e,m
                    inx h
                    mov d,m
                    xchg
                    call print_dec
                    mvi c,' '
                    call as_putc
                    lxi h,use_mult                ; цифры - в памяти будущих признаков use_...
                    mvi b,0
@loop2:             call as_wait_key
                    cpi cr
                    jz @is_cr
                    cpi key_left
                    jz @skip2
                    cpi ' '                       ; пробел - выход в Монитор
                    jz mon_start
                    cpi key_clear
                    jz as_to_editor
                    mvi c,bell
                    cpi '0'
                    jc @else
                    cpi ':'
                    jnc @else
                    mov c,a
                    mov a,b                       ; не больше 5 цифр
                    cpi 5
                    jz @loop2
                    inr b
                    mov m,c
                    inx h
@else:              call as_putc
                    jmp @loop2
@skip2:             mov a,b
                    ora a
                    jz @loop2
                    push h
                    lxi h,m_rubout
                    call as_puts
                    pop h
                    dcr b
                    dcx h
                    jmp @loop2
@is_cr:             mov a,b
                    ora a
                    jz @skip4
                    mvi m,0
                    lxi d,0
                    lxi h,use_mult
@loop3:             mov a,m
                    ora a
                    jz @skip3
                    push h
                    xchg
                    dad h
                    mov d,h
                    mov e,l
                    dad h
                    dad h
                    dad d
                    sui '0'
                    mov e,a
                    mvi d,0
                    dad d
                    xchg
                    pop h
                    inx h
                    jmp @loop3
@skip3:             pop h
                    mov m,e
                    inx h
                    mov m,d
                    ret
@skip4:             pop h
                    ret

;-----------------------------------------------------------------------------
; Напечатать HL в десятичном виде
; Повторяет outdec, но печатает на экран.
;-----------------------------------------------------------------------------
print_dec:          lxi d,0
                    lxi b,16*256
@loop:              dad h
                    mov a,e
                    adc a
                    daa
                    mov e,a
                    mov a,d
                    adc a
                    daa
                    mov d,a
                    mov a,c
                    adc a
                    daa
                    mov c,a
                    dcr b
                    jnz @loop
                    mvi b,0
                    mov a,c
                    call print_bcd
                    mov a,d
                    call print_bcd
                    mov a,e
                    call print_bcd
                    mov a,b
                    ora a
                    rnz
                    mvi c,'0'
                    jmp as_putc

;-----------------------------------------------------------------------------
; Две цифры A без ведущих нулей
;-----------------------------------------------------------------------------
print_bcd:          push psw
                    rrc
                    rrc
                    rrc
                    rrc
                    call @skip
                    pop psw
@skip:              ani 0Fh
                    mov c,a
                    ora b
                    rz
                    mvi a,'0'
                    add c
                    mov c,a
                    inr b
                    jmp as_putc

;-----------------------------------------------------------------------------
; Итоги и запуск программы
; Печатаются границы программы вместе с данными и, если она собиралась для
; другого адреса (ORG), - место в памяти.
;-----------------------------------------------------------------------------
finish:             lhld as_origin
                    mvi c,'-'
                    call as_print_hex_word
                    lhld as_pc
                    dcx h
                    mvi c,'/'
                    call as_print_hex_word
                    lhld as_reloc
                    xchg
                    lhld as_origin
                    dad d
                    mvi c,'-'
                    call as_print_hex_word
                    lhld as_pc
                    dcx h
                    dad d
                    mvi c,' '
                    call as_print_hex_word
                    lhld as_reloc
                    mov a,h                       ; с ORG запускать нельзя
                    ora l
                    jnz compiler
                    lxi h,m_run                   ; «программу запускать ?  ( Y/N )»
                    call as_puts
                    call ask_yes_no
                    mov a,b
                    ora a
                    jz compiler
                    lhld as_origin
                    pchl                          ; запуск

;-----------------------------------------------------------------------------
; Звонок и повтор вопроса
;-----------------------------------------------------------------------------
ask_again:          mvi c,bell
                    call as_putc

;-----------------------------------------------------------------------------
; Ответ Y (B = 1) или N (B = 0)
;-----------------------------------------------------------------------------
ask_yes_no:         call as_wait_key
                    cpi key_clear
                    jz as_to_editor
                    cpi ' '
                    jz mon_start
                    cpi 'Y'
                    mvi b,1
                    jz @skip
                    cpi 'N'
                    jnz ask_again
                    dcr b
@skip:              mov c,a
                    jmp as_putc

;-----------------------------------------------------------------------------
; Продолжение as_end
;-----------------------------------------------------------------------------
as_end_tail:        jnz as_summary                ; виды 1 и 3 - без таблицы меток
                    mvi c,cr
                    call as_putc
                    mvi c,lf
                    call as_putc
                    jmp as_print_symbols
