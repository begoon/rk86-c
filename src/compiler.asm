;=============================================================================
; КОМПИЛЯТОР
;=============================================================================

;=============================================================================
; Главная программа
;=============================================================================

;-----------------------------------------------------------------------------
; Один проход компиляции
; Small-C: main. Вызывается из as_resume на каждом проходе ассемблера, то есть
; исходный текст компилируется дважды.
;-----------------------------------------------------------------------------
cc_main:            call cc_init
                    call header
                    call dumprt                   ; библиотека CC1..CC16
                    call dumplib                  ; GETCHAR, PUTCHAR, строки
                    jmp dumpglbs                  ; глобальные переменные

;-----------------------------------------------------------------------------
; Обнулить переменные и разметить память после исходного текста
; Подряд идут: текст, объектный код, глобальные имена, локальные имена, тела
; и имена #DEFINE, циклы, строки, таблица меток ассемблера, стек.
;-----------------------------------------------------------------------------
cc_init:            lxi h,cc_vars                 ; обнулить от cc_vars до glb_start
                    lxi d,glb_start
                    mvi b,0
@loop:              mov m,b
                    inx h
                    call cmp_hl_de
                    jnz @loop
                    lhld opt_text_start
                    shld text_pos
                    mvi a,0FFh
@loop2:             cmp m                         ; конец исходного текста - 0FFh
                    inx h
                    jnz @loop2
                    shld as_origin                ; программа ляжет сразу за текстом
                    xchg
                    lhld opt_code_size
                    dad d
                    shld as_code_limit
                    shld glb_start
                    shld glbptr
                    xchg
                    lhld opt_globals
                    call mul15                    ; x15, размер записи таблицы имён
                    dad d
                    shld glb_end
                    lxi d,sym_size
                    dad d
                    shld loc_start
                    shld locptr
                    xchg
                    lhld opt_locals
                    call mul15
                    dad d
                    shld loc_end
                    lxi d,sym_size                ; пустая запись между таблицами
                    dad d
                    shld mac_text_start
                    shld mac_text_ptr
                    xchg
                    lhld opt_macro_size
                    dad d
                    shld mac_text_end
                    inx h
                    shld mac_ptrs_start
                    shld mac_ptrs_ptr
                    xchg
                    lhld opt_macros
                    dad h
                    xchg
                    dad d
                    shld mac_ptrs_end
                    inx h
                    inx h
                    shld mac_names_start
                    shld mac_names_ptr
                    xchg
                    mov b,h                       ; 10 байтов на имя #DEFINE
                    mov c,l
                    dad h
                    dad h
                    dad b
                    lxi b,10
                    dad b
                    dad d
                    shld wq
                    shld wqptr
                    xchg
                    lhld opt_loops
                    mov b,h
                    mov c,l
                    dad h                         ; на цикл отводится 3 байта, хотя запись - 6
                    dad b
                    dad d
                    shld wq_end
                    lxi d,6
                    dad d
                    shld litq
                    xchg
                    lhld opt_literals
                    dad d
                    inx h
                    shld as_symtab
                    shld symtab_end
                    xchg
                    lhld as_code_limit
                    call cmp_hl_de
                    jnc no_memory                 ; таблицы налезли на код
                    lxi h,0100h                   ; запас 256 байтов до вершины стека
                    dad d
                    xchg
                    lhld opt_ram_top
                    call cmp_hl_de
                    jc no_memory
                    ret

;-----------------------------------------------------------------------------
; Начало программы, затем разбор текста
; LXI SP,... / CALL MAIN / JMP 0F800H
;-----------------------------------------------------------------------------
header:             lxi h,t_lxi_sp
                    call outs
                    lhld opt_ram_top
                    push h
                    call outdec
                    pop b
                    lxi h,t_call_main
                    call outs
                    call kill
                    call blanks

;-----------------------------------------------------------------------------
; Внешние описания до конца текста
; Small-C: parse. #INCLUDE нет.
;-----------------------------------------------------------------------------
parse:              lda eof
                    ora a
                    rnz
                    lxi h,s_char                  ; «CHAR»
                    push h
                    lxi h,4
                    push h
                    call amatch
                    pop b
                    pop b
                    jz @skip
                    lxi h,ty_char
                    jmp @declare
@skip:              lxi h,s_int                   ; «INT»
                    push h
                    lxi h,3
                    push h
                    call amatch
                    pop b
                    pop b
                    jz @skip2
                    lxi h,ty_int
@declare:           push h
                    call declglb
                    pop b
                    call ns
                    jmp @next
@skip2:             lxi h,s_asm                   ; «#ASM»
                    call match
                    jz @no_asm
                    call doasm
                    jmp @next
@no_asm:            lxi h,s_define                ; «#DEFINE»
                    call match
                    jz @no_define
                    call addmac
                    jmp @next
@no_define:         call newfunc
@next:              call blanks
                    jmp parse

;=============================================================================
; Функции
;=============================================================================

;-----------------------------------------------------------------------------
; Описание функции
; Small-C: newfunc. Аргументы сразу заносятся в таблицу локальных имён, поэтому
; описывать их можно в любом порядке (в Small-C 1.1 - только в том же).
; На стеке: +0 argtop, +2 ptr, +4 n.
;-----------------------------------------------------------------------------
newfunc:            lxi h,-14                     ; место для локальных переменных
                    dad sp
                    sphl
                    lxi h,4                       ; &n
                    dad sp
                    push h
                    call symname
                    pop b
                    mov a,h
                    ora l
                    jnz @ok
                    lxi h,e_function              ; «неправильное описание функции»
                    call error
                    call kill
@exit:              lxi h,14                      ; освободить стек
                    dad sp
                    sphl
                    ret
@ok:                lxi h,4                       ; &n
                    dad sp
                    push h
                    call findglb
                    xthl
                    lxi h,4                       ; &ptr
                    dad sp
                    pop d
                    mov m,e
                    inx h
                    mov m,d
                    mov a,d
                    ora e
                    jz @skip
                    lxi h,sym_ident
                    dad d
                    mov a,m
                    cpi id_function
                    jz @is_function
@redefined:         lxi h,4                       ; имя уже занято
                    dad sp
                    push h
                    call multidef
                    pop b
                    jmp @done
@is_function:       inx h                         ; поле sym_offset: 4 - тело функции уже было
                    inx h
                    inx h
                    mov a,m
                    cpi 4
                    jz @redefined
                    mvi m,4
                    jmp @done
@skip:              lxi h,4                       ; &n
                    dad sp
                    push h
                    lxi h,id_function
                    push h
                    lxi d,ty_int
                    push d
                    push h
                    call addglb
                    lxi h,8                       ; освободить стек
                    dad sp
                    sphl
@done:              lxi h,s_lpar                  ; «(»
                    call match
                    jnz @has_lpar
                    lxi h,e_open_paren            ; нет «(»
                    call error
@has_lpar:          lxi h,4                       ; ИМЯ:
                    dad sp
                    push h
                    call outstr
                    pop b
                    mvi c,':'
                    call outbyte
                    call nl
                    lhld loc_start
                    shld locptr
                    lxi h,0                       ; номер аргумента
                    shld argstk
@loop:              lxi h,s_rpar                  ; «)»
                    call match
                    jnz @has_rpar
                    lxi h,4                       ; &n
                    dad sp
                    push h
                    call symname
                    pop b
                    mov a,h
                    ora l
                    jz @skip3
                    lxi h,4                       ; &n
                    dad sp
                    push h
                    call findloc
                    pop b
                    mov a,h
                    ora l
                    jz @skip2
                    lxi h,4                       ; &n
                    dad sp
                    push h
                    call multidef
                    pop b
                    jmp @ok2
@skip2:             lxi h,4                       ; &n
                    dad sp
                    push h
                    lxi h,0                       ; тип станет известен в getarg
                    push h
                    push h
                    lhld argstk
                    push h
                    call addloc
                    lxi h,8                       ; освободить стек
                    dad sp
                    sphl
                    lhld argstk
                    inx h
                    inx h
                    shld argstk
                    jmp @ok2
@skip3:             lxi h,e_arg_name              ; «неправильное имя аргумента»
                    call error
                    call junk
@ok2:               call blanks
                    lhld lptr
                    push h
                    lxi h,s_rpar                  ; «)»
                    push h
                    call streq
                    pop b
                    pop b
                    mov a,h
                    ora l
                    jnz @ok3
                    lxi h,s_comma                 ; «,»
                    call match
                    jnz @ok3
                    lxi h,e_comma                 ; «отсутствует ,»
                    call error
@ok3:               call endst
                    mov a,h
                    ora l
                    jz @loop
@has_rpar:          lxi h,0                       ; sp = 0
                    shld sp
                    lhld argstk
                    pop b
                    push h
@loop2:             lhld argstk                   ; все аргументы описаны?
                    mov a,h
                    ora l
                    jz @skip5
                    lxi h,s_char                  ; «CHAR»
                    push h
                    lxi h,4
                    push h
                    call amatch
                    pop b
                    pop b
                    jz @skip4
                    lxi h,ty_char
@arg_type:          push h                        ; описания типов
                    lxi h,2                       ; DE = argtop
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    push d
                    call getarg
                    pop b
                    pop b
                    call ns
                    jmp @loop2
@skip4:             lxi h,s_int                   ; «INT»
                    push h
                    lxi h,3
                    push h
                    call amatch
                    pop b
                    pop b
                    lxi h,ty_int
                    jnz @arg_type
                    lxi h,e_arg_count             ; число описаний не совпало
                    call error
@skip5:             xra a
                    sta lastst
                    call statement                ; тело функции
                    cpi st_return                 ; закончилось на RETURN - код выхода уже есть
                    jz @is_return
                    lxi h,0
                    push h
                    call modstk
                    pop b
                    call gen_ret
@is_return:         lxi h,0
                    shld sp
                    lhld loc_start
                    shld locptr
                    jmp @exit

;-----------------------------------------------------------------------------
; Описание типа аргументов
; Small-C: getarg(t). Второй аргумент добавлен: общий размер аргументов.
; На стеке: +0 sym, +2 n, +12 ofs, +14 found, +16 ident.
;-----------------------------------------------------------------------------
getarg:             lxi h,-18                     ; место для локальных переменных
                    dad sp
                    sphl
@loop:              lhld argstk
                    mov a,h
                    ora l
                    jnz @skip
@exit:              lxi h,18                      ; освободить стек
                    dad sp
                    sphl
                    ret
@skip:              lxi h,s_star                  ; «*»
                    call match
                    jz @no_star
                    lxi h,16                      ; «*»: указатель
                    dad sp
                    mvi m,id_pointer
                    inx h
                    mvi m,0
                    jmp @done
@no_star:           lxi h,16                      ; ident = id_variable
                    dad sp
                    mvi m,id_variable
                    inx h
                    mvi m,0
@done:              lxi h,2                       ; &n
                    dad sp
                    push h
                    call symname
                    pop b
                    xchg
                    lxi h,14                      ; found = DE
                    dad sp
                    mov m,e
                    inx h
                    mov m,d
                    mov a,d
                    ora e
                    cz illname
                    lxi h,s_lbracket              ; «[»
                    call match
                    jz @no_lbracket
@loop2:             call inbyte                   ; пропустить всё до «]»
                    mov a,h
                    ora a
                    jnz @skip2
                    mov a,l
                    cpi ']'
                    jz @is_rbracket
@skip2:             call endst
                    mov a,h
                    ora l
                    jz @loop2
@is_rbracket:       lxi h,16                      ; массив-аргумент - тоже указатель
                    dad sp
                    mvi m,id_pointer
                    inx h
                    mvi m,0
@no_lbracket:       lxi h,14                      ; found = 0?
                    dad sp
                    mov a,m
                    inx h
                    ora m
                    jz @skip3
                    lxi h,2                       ; &n
                    dad sp
                    push h
                    call findloc
                    pop b
                    pop b
                    push h
                    mov a,h
                    ora l
                    jz @ok
                    lxi d,sym_ident
                    dad d
                    xchg
                    lxi h,16                      ; вид имени
                    dad sp
                    mov a,m
                    stax d
                    inx d
                    lxi h,22                      ; тип
                    dad sp
                    mov a,m
                    stax d
                    pop d
                    push d
                    lxi h,sym_offset
                    dad d
                    mov a,m
                    lxi h,20                      ; &argtop
                    dad sp
                    sub m
                    mov e,a                       ; смещение от вершины: argtop - ofs + 2
                    inx h
                    mov a,m
                    sbi 0
                    cma
                    mov d,a
                    mov a,e
                    cma
                    mov e,a
                    inx d
                    pop b
                    push b
                    lxi h,sym_offset+1
                    dad b
                    mov h,m
                    mvi l,0
                    dad d
                    xchg
                    lxi h,12                      ; ofs = DE
                    dad sp
                    mov m,e
                    inx h
                    mov m,d
                    pop b
                    push b
                    lxi h,sym_offset
                    dad b
                    mov m,e
                    inx h
                    mov m,d
                    jmp @ok
@skip3:             lxi h,e_no_arg                ; «отсутствует имя аргумента»
                    call error
@ok:                lhld argstk
                    dcx h
                    dcx h
                    shld argstk
                    call endst
                    mov a,h
                    ora l
                    jnz @exit
                    lxi h,s_comma                 ; «,»
                    call match
                    jnz @loop
                    lxi h,e_comma                 ; «отсутствует ,»
                    call error
                    jmp @loop

;=============================================================================
; Операторы
;=============================================================================

;-----------------------------------------------------------------------------
; Разобрать оператор
; Small-C: statement. Выход: A - вид последнего оператора (st_...).
; Описания допустимы только до первого оператора функции: проверяет declloc.
;-----------------------------------------------------------------------------
statement:          call blanks
                    lda eof
                    ora a
                    lda lastst
                    rnz
                    lxi h,s_char                  ; «CHAR»
                    push h
                    lxi h,4
                    push h
                    call amatch
                    pop b
                    pop b
                    jz @skip
                    lxi h,ty_char
@declare:           push h
                    call declloc
                    pop b
                    call ns
                    jmp @done
@skip:              lxi h,s_int                   ; «INT»
                    push h
                    lxi h,3
                    push h
                    call amatch
                    pop b
                    pop b
                    lxi h,ty_int
                    jnz @declare
                    lxi h,s_begin                 ; «[[» вместо «{»
                    call match
                    jz @no_begin
                    call compound
                    jmp @done
@no_begin:          cma
                    sta lastst                    ; признак «описания кончились»
                    lxi h,s_if                    ; «IF»
                    push h
                    lxi h,2
                    push h
                    call amatch
                    pop b
                    pop b
                    jz @skip2
                    call doif
                    mvi a,st_if
                    jmp @set
@skip2:             lxi h,s_while                 ; «WHILE»
                    push h
                    lxi h,5
                    push h
                    call amatch
                    pop b
                    pop b
                    jz @skip3
                    call dowhile
                    mvi a,st_while
                    jmp @set
@skip3:             lxi h,s_return                ; «RETURN»
                    push h
                    lxi h,6
                    push h
                    call amatch
                    pop b
                    pop b
                    jz @skip4
                    call doreturn
                    call ns
                    mvi a,st_return
                    jmp @set
@skip4:             lxi h,s_break                 ; «BREAK»
                    push h
                    lxi h,5
                    push h
                    call amatch
                    pop b
                    pop b
                    jz @skip5
                    call dobreak
                    call ns
                    mvi a,st_break
                    jmp @set
@skip5:             lxi h,s_continue              ; «CONTINUE»
                    push h
                    lxi h,8
                    push h
                    call amatch
                    pop b
                    pop b
                    jz @skip6
                    call docont
                    call ns
                    mvi a,st_continue
                    jmp @set
@skip6:             lxi h,s_semicolon             ; «;»
                    call match
                    jnz @done
                    lxi h,s_asm                   ; «#ASM»
                    call match
                    jz @no_asm
                    call doasm
                    mvi a,st_asm
                    jmp @set
@no_asm:            call expression
                    call ns
                    mvi a,st_expression
@set:               sta lastst
@done:              lda lastst
                    ret

;-----------------------------------------------------------------------------
; Составной оператор [[ ... ]]
; Small-C: compound.
;-----------------------------------------------------------------------------
compound:           lxi h,s_end                   ; «]]»
                    call match
                    rnz
                    lda eof
                    ora a
                    rnz
                    call statement
                    jmp compound

;-----------------------------------------------------------------------------
; IF (...) ... ELSE ...
; Small-C: doif.
; На стеке: +0 label_end, +2 label_else, +4 stmt, +6 level.
;-----------------------------------------------------------------------------
doif:               lhld locptr
                    push h
                    push h
                    push h
                    call getlabel
                    pop d
                    push h
                    push h
                    call test
                    call statement
                    lxi h,4                       ; stmt = A
                    dad sp
                    mov m,a
                    inx h
                    inx h
                    mov e,m
                    inx h
                    mov d,m
                    xchg
                    shld locptr
                    lxi h,s_else                  ; ELSE есть?
                    push h
                    lxi h,4
                    push h
                    call amatch
                    pop b
                    pop b
                    jnz @skip
                    lxi h,2                       ; DE = label_else
@finish:            dad sp
                    mov e,m
                    inx h
                    mov d,m
                    mov a,d                       ; после ELSE переход был не нужен?
                    ora e
                    jz @exit
                    push d
                    call printlabel
                    pop b
                    mvi c,':'
                    call outbyte
                    call nl
@exit:              lxi h,8                       ; освободить стек
                    dad sp
                    sphl
                    ret
@skip:              pop h
                    lxi h,0
                    push h
                    lxi h,4                       ; A = stmt
                    dad sp
                    mov a,m
                    cpi st_return
                    jc @skip2                     ; после RETURN, BREAK, CONTINUE обходить ELSE не надо
                    cpi st_asm
                    jc @skip3
@skip2:             call getlabel
                    pop b
                    push h
                    push h
                    call gen_jump
                    pop b
@skip3:             lxi h,2                       ; DE = label_else
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    push d
                    call printlabel
                    pop b
                    mvi c,':'
                    call outbyte
                    call nl
                    call statement
                    lxi h,6                       ; DE = level
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    xchg
                    shld locptr
                    lxi h,0
                    jmp @finish

;-----------------------------------------------------------------------------
; WHILE (...) ...
; Small-C: dowhile. Глубина стека в запись цикла не входит: внутри функции она
; между операторами не меняется.
; На стеке: +0 level, +2 label_loop, +4 label_exit.
;-----------------------------------------------------------------------------
dowhile:            lxi h,-6                      ; место для локальных переменных
                    dad sp
                    sphl
                    lhld locptr
                    xchg
                    lxi h,0                       ; level = DE
                    dad sp
                    mov m,e
                    inx h
                    mov m,d
                    inx h
                    push h
                    call getlabel
                    xchg
                    pop h
                    mov m,e
                    inx h
                    mov m,d
                    inx h
                    push h
                    call getlabel
                    xchg
                    pop h
                    mov m,e
                    inx h
                    mov m,d
                    lxi h,0                       ; &level
                    dad sp
                    push h
                    call addwhile
                    pop b
                    lxi h,2                       ; DE = label_loop
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    push d
                    call printlabel
                    pop b
                    mvi c,':'
                    call outbyte
                    call nl
                    lxi h,4                       ; DE = label_exit
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    push d
                    call test
                    pop b
                    call statement
                    cpi st_return
                    jc @skip                      ; не нужен переход назад после RETURN, BREAK, CONTINUE
                    cpi st_asm
                    jc @skip2
@skip:              lxi h,2                       ; DE = label_loop
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    push d
                    call gen_jump
                    pop b
@skip2:             lxi h,4                       ; DE = label_exit
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    push d
                    call printlabel
                    pop b
                    mvi c,':'
                    call outbyte
                    call nl
                    pop h
                    shld locptr
                    pop h
                    pop h
                    call readwhile
                    mov a,h
                    ora l
                    rz
                    shld wqptr
                    ret

;-----------------------------------------------------------------------------
; RETURN [выражение]
; Small-C: doreturn.
;-----------------------------------------------------------------------------
doreturn:           call endst
                    mov a,h
                    ora l
                    cz expression
                    lxi h,0                       ; снять со стека локальные переменные
                    push h
                    call modstk
                    pop b
                    jmp gen_ret

;-----------------------------------------------------------------------------
; BREAK
; Small-C: dobreak.
;-----------------------------------------------------------------------------
dobreak:            lxi h,4
                    shld tmp
jump_loop:          call readwhile
                    mov a,h
                    ora l
                    rz
                    xchg
                    lhld tmp
                    dad d
                    mov e,m
                    inx h
                    mov d,m
                    push d
                    call gen_jump
                    pop b
                    ret

;-----------------------------------------------------------------------------
; CONTINUE
; Small-C: docont.
;-----------------------------------------------------------------------------
docont:             lxi h,2
                    shld tmp
                    jmp jump_loop

;-----------------------------------------------------------------------------
; #ASM ... #ENDASM: строки уходят в ассемблер как есть
; Small-C: doasm.
;-----------------------------------------------------------------------------
doasm:              mvi a,1
                    sta in_asm
@loop:              call inline
                    lxi h,s_endasm                ; «#ENDASM»
                    call match
                    jnz @else
                    lda eof
                    ora a
                    jnz @else
                    lxi h,line
                    push h
                    call outstr
                    pop b
                    call nl
                    jmp @loop
@else:              call kill
                    xra a
                    sta in_asm
                    ret

;=============================================================================
; Выражения
;=============================================================================

;-----------------------------------------------------------------------------
; Выражение, результат в HL
; Small-C: expression. lval - два слова: адрес записи имени и тип объекта, адрес
; которого лежит в HL (0 - объект доступен по имени).
; На стеке: +0 lval.
;-----------------------------------------------------------------------------
expression:         push h
                    push h
                    lxi h,0                       ; &lval
                    dad sp
                    push h
                    call heir1
                    pop b
                    mov a,h
                    ora l
                    jz @loaded
                    lxi h,0                       ; &lval
                    dad sp
                    push h
                    call rvalue
                    pop b
@loaded:            pop h
                    pop h
                    ret

;=============================================================================
; Операции по старшинству, от присваивания до скобок
;=============================================================================

;-----------------------------------------------------------------------------
; Присваивание
; Small-C: heir1. Выход всех heir: HL = 1, если результат - адрес (lvalue).
; На стеке: +0 lval2, +4 k.
;-----------------------------------------------------------------------------
heir1:              lxi h,-6                      ; место для локальных переменных
                    dad sp
                    sphl
                    lxi h,8                       ; DE = lval
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    push d
                    call heir2
                    pop b
                    xchg
                    lxi h,4                       ; k = DE
                    dad sp
                    mov m,e
                    inx h
                    mov m,d
                    lxi h,s_assign                ; «=»
                    call match
                    jz heir_ret_k
                    lxi h,4                       ; k = 0?
                    dad sp
                    mov a,m
                    inx h
                    ora m
                    jnz @skip
                    call needlval                 ; слева не lvalue
                    jmp heir_ret0
@skip:              lxi h,8                       ; DE = lval
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    inx d
                    inx d
                    xchg
                    mov a,m
                    inx h
                    ora m
                    cnz gen_push
                    lxi h,0                       ; &lval2
                    dad sp
                    push h
                    call heir1
                    pop b
                    mov a,h
                    ora l
                    jz @loaded
                    lxi h,0                       ; &lval2
                    dad sp
                    push h
                    call rvalue
                    pop b
@loaded:            lxi h,8                       ; DE = lval
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    push d
                    call store
                    pop b
heir_ret0:          lxi d,0                       ; общий выход: результат в HL - не адрес
                    jmp heir_leave
heir_ret_k:         lxi h,4                       ; общий выход: операции не было, вернуть k
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
heir_leave:         lxi h,6                       ; освободить стек
                    dad sp
                    sphl
                    xchg
                    ret

;-----------------------------------------------------------------------------
; ИЛИ: «!», а не «|»
; Small-C: heir2. В КОИ-7 на месте «|» стоит буква Э.
; Аргументы: lval.
; На стеке: +0 lval2, +4 k.
;-----------------------------------------------------------------------------
heir2:              lxi h,-6                      ; место для локальных переменных
                    dad sp
                    sphl
                    lxi h,8                       ; DE = lval
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    push d
                    call heir3
                    pop b
                    xchg
                    lxi h,4                       ; k = DE
                    dad sp
                    mov m,e
                    inx h
                    mov m,d
                    call blanks
                    lhld lptr
                    mov a,m
                    cpi '!'
                    jnz heir_ret_k
                    lxi h,4                       ; k = 0?
                    dad sp
                    mov a,m
                    inx h
                    ora m
                    jz @loop
                    lxi h,8                       ; DE = lval
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    push d
                    call rvalue
                    pop b
@loop:              lxi h,s_or                    ; «!»
                    call match
                    jz heir_ret0
                    call gen_push
                    lxi h,0                       ; &lval2
                    dad sp
                    push h
                    call heir3
                    pop b
                    mov a,h
                    ora l
                    jz @loaded
                    lxi h,0                       ; &lval2
                    dad sp
                    push h
                    call rvalue
                    pop b
@loaded:            call gen_pop
                    call gen_or
                    jmp @loop

;-----------------------------------------------------------------------------
; Исключающее ИЛИ: ^
; Small-C: heir3.
; Аргументы: lval.
; На стеке: +0 lval2, +4 k.
;-----------------------------------------------------------------------------
heir3:              lxi h,-6                      ; место для локальных переменных
                    dad sp
                    sphl
                    lxi h,8                       ; DE = lval
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    push d
                    call heir4
                    pop b
                    xchg
                    lxi h,4                       ; k = DE
                    dad sp
                    mov m,e
                    inx h
                    mov m,d
                    call blanks
                    lhld lptr
                    mov a,m
                    cpi '^'
                    jnz heir_ret_k
                    lxi h,4                       ; k = 0?
                    dad sp
                    mov a,m
                    inx h
                    ora m
                    jz @loop
                    lxi h,8                       ; DE = lval
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    push d
                    call rvalue
                    pop b
@loop:              lxi h,s_xor                   ; «^»
                    call match
                    jz heir_ret0
                    call gen_push
                    lxi h,0                       ; &lval2
                    dad sp
                    push h
                    call heir4
                    pop b
                    mov a,h
                    ora l
                    jz @loaded
                    lxi h,0                       ; &lval2
                    dad sp
                    push h
                    call rvalue
                    pop b
@loaded:            call gen_pop
                    call gen_xor
                    jmp @loop

;-----------------------------------------------------------------------------
; И: &
; Small-C: heir4.
; Аргументы: lval.
; На стеке: +0 lval2, +4 k.
;-----------------------------------------------------------------------------
heir4:              lxi h,-6                      ; место для локальных переменных
                    dad sp
                    sphl
                    lxi h,8                       ; DE = lval
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    push d
                    call heir5
                    pop b
                    xchg
                    lxi h,4                       ; k = DE
                    dad sp
                    mov m,e
                    inx h
                    mov m,d
                    call blanks
                    lhld lptr
                    mov a,m
                    cpi '&'
                    jnz heir_ret_k
                    lxi h,4                       ; k = 0?
                    dad sp
                    mov a,m
                    inx h
                    ora m
                    jz @loop
                    lxi h,8                       ; DE = lval
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    push d
                    call rvalue
                    pop b
@loop:              lxi h,s_and                   ; «&»
                    call match
                    jz heir_ret0
                    call gen_push
                    lxi h,0                       ; &lval2
                    dad sp
                    push h
                    call heir5
                    pop b
                    mov a,h
                    ora l
                    jz @loaded
                    lxi h,0                       ; &lval2
                    dad sp
                    push h
                    call rvalue
                    pop b
@loaded:            call gen_pop
                    call gen_and
                    jmp @loop

;-----------------------------------------------------------------------------
; == и !=
; Small-C: heir5.
; Аргументы: lval.
; На стеке: +0 lval2, +4 k.
;-----------------------------------------------------------------------------
heir5:              lxi h,-6                      ; место для локальных переменных
                    dad sp
                    sphl
                    lxi h,8                       ; DE = lval
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    push d
                    call heir6
                    pop b
                    xchg
                    lxi h,4                       ; k = DE
                    dad sp
                    mov m,e
                    inx h
                    mov m,d
                    call blanks
                    lhld lptr_next
                    mov a,m
                    cpi '='
                    jnz heir_ret_k
                    lhld lptr
                    mov a,m
                    cpi '='
                    jz @is_eq
                    cpi '!'
                    jnz heir_ret_k
@is_eq:             lxi h,4                       ; k = 0?
                    dad sp
                    mov a,m
                    inx h
                    ora m
                    jz @loop
                    lxi h,8                       ; DE = lval
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    push d
                    call rvalue
                    pop b
@loop:              lxi h,s_eq                    ; «==»
                    call match
                    jz @no_eq
                    call gen_push
                    lxi h,0                       ; &lval2
                    dad sp
                    push h
                    call heir6
                    pop b
                    mov a,h
                    ora l
                    jz @loaded
                    lxi h,0                       ; &lval2
                    dad sp
                    push h
                    call rvalue
                    pop b
@loaded:            call gen_pop
                    call gen_eq
                    jmp @loop
@no_eq:             lxi h,s_ne                    ; «!=»
                    call match
                    jz heir_ret0
                    call gen_push
                    lxi h,0                       ; &lval2
                    dad sp
                    push h
                    call heir6
                    pop b
                    mov a,h
                    ora l
                    jz @loaded2
                    lxi h,0                       ; &lval2
                    dad sp
                    push h
                    call rvalue
                    pop b
@loaded2:           call gen_pop
                    call gen_ne
                    jmp @loop

;-----------------------------------------------------------------------------
; <= >= < >
; Small-C: heir6. Если один из операндов - указатель, сравнение беззнаковое.
; Аргументы: lval.
; На стеке: +0 lval2, +4 k.
;-----------------------------------------------------------------------------
heir6:              lxi h,-6                      ; место для локальных переменных
                    dad sp
                    sphl
                    lxi h,8                       ; DE = lval
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    push d
                    call heir7
                    pop b
                    xchg
                    lxi h,4                       ; k = DE
                    dad sp
                    mov m,e
                    inx h
                    mov m,d
                    call blanks
                    lhld lptr
                    mov a,m
                    cpi '<'
                    jz @is_lt
                    cpi '>'
                    jnz heir_ret_k
@is_lt:             lhld lptr_next                ; << и >> здесь не разбираются
                    mov a,m
                    cpi '<'
                    jz heir_ret_k
                    cpi '>'
                    jz heir_ret_k
                    lxi h,4                       ; k = 0?
                    dad sp
                    mov a,m
                    inx h
                    ora m
                    jz heir6_loop
                    lxi h,8                       ; DE = lval
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    push d
                    call rvalue
                    pop b
heir6_loop:         lxi h,s_le                    ; «<=»
                    call match
                    jz @no_le
                    call gen_push
                    lxi h,0                       ; &lval2
                    dad sp
                    push h
                    call heir7
                    pop b
                    mov a,h
                    ora l
                    jz @loaded
                    lxi h,0                       ; &lval2
                    dad sp
                    push h
                    call rvalue
                    pop b
@loaded:            call gen_pop
                    lxi h,8                       ; DE = lval[0]
                    call load_lval
                    mov a,d
                    ora e
                    jz @else
                    lxi h,sym_ident
                    dad d
                    mov a,m
                    cpi id_pointer
                    jnz @else
                    call gen_ule
                    jmp heir6_loop
@else:              lxi h,0                       ; DE = lval2
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    mov a,d
                    ora e
                    jz @else2
                    lxi h,sym_ident
                    dad d
                    mov a,m
                    cpi id_pointer
                    jnz @else2
                    call gen_ule
                    jmp heir6_loop
@else2:             call gen_le
                    jmp heir6_loop
@no_le:             lxi h,s_ge                    ; «>=»
                    call match
                    jz @no_ge
                    call gen_push
                    lxi h,0                       ; &lval2
                    dad sp
                    push h
                    call heir7
                    pop b
                    mov a,h
                    ora l
                    jz @loaded2
                    lxi h,0                       ; &lval2
                    dad sp
                    push h
                    call rvalue
                    pop b
@loaded2:           call gen_pop
                    lxi h,8                       ; DE = lval[0]
                    call load_lval
                    mov a,d
                    ora e
                    jz @else3
                    lxi h,sym_ident
                    dad d
                    mov a,m
                    cpi id_pointer
                    jnz @else3
                    call gen_uge
                    jmp heir6_loop
@else3:             lxi h,0                       ; DE = lval2
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    mov a,d
                    ora e
                    jz @else4
                    lxi h,sym_ident
                    dad d
                    mov a,m
                    cpi id_pointer
                    jnz @else4
                    call gen_uge
                    jmp heir6_loop
@else4:             call gen_ge
                    jmp heir6_loop
@no_ge:             lhld lptr
                    push h
                    lxi h,s_lt                    ; «<»
                    push h
                    call streq
                    pop b
                    pop b
                    mov a,h
                    ora l
                    jz @else7
                    lhld lptr
                    push h
                    lxi h,s_shl                   ; «<<»
                    push h
                    call streq
                    pop b
                    pop b
                    mov a,h
                    ora l
                    jnz @else7
                    call inbyte
                    call gen_push
                    lxi h,0                       ; &lval2
                    dad sp
                    push h
                    call heir7
                    pop b
                    mov a,h
                    ora l
                    jz @loaded3
                    lxi h,0                       ; &lval2
                    dad sp
                    push h
                    call rvalue
                    pop b
@loaded3:           call gen_pop
                    lxi h,8                       ; DE = lval[0]
                    call load_lval
                    mov a,d
                    ora e
                    jz @else5
                    lxi h,sym_ident
                    dad d
                    mov a,m
                    cpi id_pointer
                    jnz @else5
                    call gen_ult
                    jmp heir6_loop
@else5:             lxi h,0                       ; DE = lval2
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    mov a,d
                    ora e
                    jz @else6
                    lxi h,sym_ident
                    dad d
                    mov a,m
                    cpi id_pointer
                    jnz @else6
                    call gen_ult
                    jmp heir6_loop
@else6:             call gen_lt
                    jmp heir6_loop
@else7:             lhld lptr
                    push h
                    lxi h,s_gt                    ; «>»
                    push h
                    call streq
                    pop b
                    pop b
                    mov a,h
                    ora l
                    jz heir_ret0
                    lhld lptr
                    push h
                    lxi h,s_shr                   ; «>>»
                    push h
                    call streq
                    pop b
                    pop b
                    mov a,h
                    ora l
                    jnz heir_ret0
                    call inbyte
                    call gen_push
                    lxi h,0                       ; &lval2
                    dad sp
                    push h
                    call heir7
                    pop b
                    mov a,h
                    ora l
                    jz @loaded4
                    lxi h,0                       ; &lval2
                    dad sp
                    push h
                    call rvalue
                    pop b
@loaded4:           call gen_pop
                    lxi h,8                       ; DE = lval[0]
                    call load_lval
                    mov a,d
                    ora e
                    jz @else8
                    lxi h,sym_ident
                    dad d
                    mov a,m
                    cpi id_pointer
                    jnz @else8
                    call gen_ugt
                    jmp heir6_loop
@else8:             lxi h,0                       ; DE = lval2
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    mov a,d
                    ora e
                    jz @else9
                    lxi h,sym_ident
                    dad d
                    mov a,m
                    cpi id_pointer
                    jnz @else9
                    call gen_ugt
                    jmp heir6_loop
@else9:             call gen_gt
                    jmp heir6_loop

;-----------------------------------------------------------------------------
; Сдвиги >> и <<
; Small-C: heir7.
; Аргументы: lval.
; На стеке: +0 lval2, +4 k.
;-----------------------------------------------------------------------------
heir7:              lxi h,-6                      ; место для локальных переменных
                    dad sp
                    sphl
                    lxi h,8                       ; DE = lval
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    push d
                    call heir8
                    pop b
                    xchg
                    lxi h,4                       ; k = DE
                    dad sp
                    mov m,e
                    inx h
                    mov m,d
                    call blanks
                    lhld lptr
                    push h
                    lxi h,s_shr                   ; «>>»
                    push h
                    call streq
                    pop b
                    pop b
                    mov a,h
                    ora l
                    jnz @skip
                    lhld lptr
                    push h
                    lxi h,s_shl                   ; «<<»
                    push h
                    call streq
                    pop b
                    pop b
                    mov a,h
                    ora l
                    jz heir_ret_k
@skip:              lxi h,4                       ; k = 0?
                    dad sp
                    mov a,m
                    inx h
                    ora m
                    jz @loop
                    lxi h,8                       ; DE = lval
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    push d
                    call rvalue
                    pop b
@loop:              lxi h,s_shr                   ; «>>»
                    call match
                    jz @no_shr
                    call gen_push
                    lxi h,0                       ; &lval2
                    dad sp
                    push h
                    call heir8
                    pop b
                    mov a,h
                    ora l
                    jz @loaded
                    lxi h,0                       ; &lval2
                    dad sp
                    push h
                    call rvalue
                    pop b
@loaded:            call gen_pop
                    call gen_asr
                    jmp @loop
@no_shr:            lxi h,s_shl                   ; «<<»
                    call match
                    jz heir_ret0
                    call gen_push
                    lxi h,0                       ; &lval2
                    dad sp
                    push h
                    call heir8
                    pop b
                    mov a,h
                    ora l
                    jz @loaded2
                    lxi h,0                       ; &lval2
                    dad sp
                    push h
                    call rvalue
                    pop b
@loaded2:           call gen_pop
                    call gen_asl
                    jmp @loop

;-----------------------------------------------------------------------------
; Сложение и вычитание
; Small-C: heir8. Число, прибавляемое к указателю на INT, удваивается. Добавлено
; удвоение левого операнда сложения, когда указатель стоит справа.
; Аргументы: lval.
; На стеке: +0 lval2, +4 k.
;-----------------------------------------------------------------------------
heir8:              lxi h,-6                      ; место для локальных переменных
                    dad sp
                    sphl
                    lxi h,8                       ; DE = lval
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    push d
                    call heir9
                    pop b
                    xchg
                    lxi h,4                       ; k = DE
                    dad sp
                    mov m,e
                    inx h
                    mov m,d
                    call blanks
                    lhld lptr
                    mov a,m
                    cpi '+'
                    jz @is_plus
                    cpi '-'
                    jnz heir_ret_k
@is_plus:           lxi h,4                       ; k = 0?
                    dad sp
                    mov a,m
                    inx h
                    ora m
                    jz @loop
                    lxi h,8                       ; DE = lval
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    push d
                    call rvalue
                    pop b
@loop:              lxi h,s_plus                  ; «+»
                    call match
                    jz @no_plus
                    call gen_push
                    lxi h,0                       ; &lval2
                    dad sp
                    push h
                    call heir9
                    pop b
                    mov a,h
                    ora l
                    jz @loaded
                    lxi h,0                       ; &lval2
                    dad sp
                    push h
                    call rvalue
                    pop b
@loaded:            lxi h,8                       ; DE = lval[0]
                    call load_lval
                    mov a,d
                    ora e
                    jz @else
                    lxi h,sym_ident
                    dad d
                    mov a,m
                    cpi id_pointer
                    jnz @else
                    inx h
                    mov a,m
                    cpi ty_int
                    jnz @else
                    call doublereg                ; справа число, слева указатель на INT
@else:              call gen_pop
                    call gen_add
                    pop h
                    push h
                    mov a,h
                    ora l
                    jz @loop
                    lxi d,sym_ident
                    dad d
                    mov a,m
                    cpi id_pointer
                    jnz @loop
                    inx h
                    mov a,m
                    cpi ty_int
                    jnz @loop
                    call gen_add                  ; слева число, справа указатель на INT: прибавить его дважды
                    jmp @loop
@no_plus:           lxi h,s_minus                 ; «-»
                    call match
                    jz heir_ret0
                    call gen_push
                    lxi h,0                       ; &lval2
                    dad sp
                    push h
                    call heir9
                    pop b
                    mov a,h
                    ora l
                    jz @loaded2
                    lxi h,0                       ; &lval2
                    dad sp
                    push h
                    call rvalue
                    pop b
@loaded2:           pop h
                    push h
                    mov a,h
                    ora l
                    jz @else2
                    lxi d,sym_ident
                    dad d
                    mov a,m
                    cpi id_pointer
                    jnz @else2
                    inx h
                    mov a,m
                    cpi ty_int
                    jz @else3                     ; разность двух указателей на INT не масштабируется
@else2:             lxi h,8                       ; DE = lval[0]
                    call load_lval
                    mov a,d
                    ora e
                    jz @else3
                    lxi h,sym_ident
                    dad d
                    mov a,m
                    cpi id_pointer
                    jnz @else3
                    inx h
                    mov a,m
                    cpi ty_int
                    jnz @else3
                    call doublereg
@else3:             call gen_pop
                    call gen_sub
                    jmp @loop

;-----------------------------------------------------------------------------
; Умножение, деление и остаток
; Small-C: heir9. Ошибка Small-C 1.1 исправлена: справа от «*» вызывается
; heir10, а не heir9, и 100/10*2 считается слева направо.
; Аргументы: lval.
; На стеке: +0 lval2, +4 k.
;-----------------------------------------------------------------------------
heir9:              lxi h,-6                      ; место для локальных переменных
                    dad sp
                    sphl
                    lxi h,8                       ; DE = lval
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    push d
                    call heir10
                    pop b
                    xchg
                    lxi h,4                       ; k = DE
                    dad sp
                    mov m,e
                    inx h
                    mov m,d
                    call blanks
                    lhld lptr
                    mov a,m
                    cpi '*'
                    jz @else
                    cpi '/'
                    jz @else
                    cpi '%'
                    jnz heir_ret_k
@else:              lxi h,4                       ; k = 0?
                    dad sp
                    mov a,m
                    inx h
                    ora m
                    jz @loop
                    lxi h,8                       ; DE = lval
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    push d
                    call rvalue
                    pop b
@loop:              lxi h,s_mul                   ; «*»
                    call match
                    jz @no_mul
                    call gen_push
                    lxi h,0                       ; &lval2
                    dad sp
                    push h
                    call heir10
                    pop b
                    mov a,h
                    ora l
                    jz @loaded
                    lxi h,0                       ; &lval2
                    dad sp
                    push h
                    call rvalue
                    pop b
@loaded:            call gen_pop
                    call gen_mult
                    jmp @loop
@no_mul:            lxi h,s_div                   ; «/»
                    call match
                    jz @no_div
                    call gen_push
                    lxi h,0                       ; &lval2
                    dad sp
                    push h
                    call heir10
                    pop b
                    mov a,h
                    ora l
                    jz @loaded2
                    lxi h,0                       ; &lval2
                    dad sp
                    push h
                    call rvalue
                    pop b
@loaded2:           call gen_pop
                    call gen_div
                    jmp @loop
@no_div:            lxi h,s_mod                   ; «%»
                    call match
                    jz heir_ret0
                    call gen_push
                    lxi h,0                       ; &lval2
                    dad sp
                    push h
                    call heir10
                    pop b
                    mov a,h
                    ora l
                    jz @loaded3
                    lxi h,0                       ; &lval2
                    dad sp
                    push h
                    call rvalue
                    pop b
@loaded3:           call gen_pop
                    call gen_mod
                    jmp @loop

;-----------------------------------------------------------------------------
; Унарные операции: ++ -- - * &
; Small-C: heir10. Логического «!» и «~» нет и там.
; Аргументы: lval.
; На стеке: +0 k.
;-----------------------------------------------------------------------------
heir10:             push h
                    lxi h,s_inc                   ; «++»
                    call match
                    jz @no_inc
                    lxi h,4                       ; DE = lval
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    push d
                    call heir10
                    pop b
                    pop b
                    push h
                    mov a,h
                    ora l
                    jnz @skip
                    call needlval
                    lxi h,0
                    pop d
                    ret
@skip:              lxi h,4                       ; DE = lval
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    xchg
                    inx h
                    inx h
                    mov a,m
                    inx h
                    ora m
                    cnz gen_push
                    lxi h,4                       ; DE = lval
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    push d
                    call rvalue
                    pop d
                    lxi h,4                       ; DE = lval[0]
                    call load_lval
                    lxi h,sym_ident
                    dad d
                    mov a,m
                    cpi id_pointer
                    jnz @else
                    inx h
                    mov a,m
                    cpi ty_int
                    jnz @else
                    lxi h,2                       ; указатель на INT меняется на 2
                    push h
                    call gen_inc
                    pop b
                    jmp @done
@else:              lxi h,1
                    push h
                    call gen_inc
                    pop b
@done:              lxi h,4                       ; DE = lval
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    push d
                    call store
                    pop b
                    lxi h,0
                    pop d
                    ret
@no_inc:            lxi h,s_dec                   ; «--»
                    call match
                    jz @no_dec
                    lxi h,4                       ; DE = lval
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    push d
                    call heir10
                    pop b
                    pop b
                    push h
                    mov a,h
                    ora l
                    jnz @skip2
                    call needlval
                    lxi h,0
                    pop d
                    ret
@skip2:             lxi h,4                       ; DE = lval
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    xchg
                    inx h
                    inx h
                    mov a,m
                    inx h
                    ora m
                    cnz gen_push
                    lxi h,4                       ; DE = lval
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    push d
                    call rvalue
                    pop b
                    lxi h,4                       ; DE = lval[0]
                    call load_lval
                    lxi h,sym_ident
                    dad d
                    mov a,m
                    cpi id_pointer
                    jnz @else2
                    inx h
                    mov a,m
                    cpi ty_int
                    jnz @else2
                    lxi h,2
                    push h
                    call gen_dec
                    pop b
                    jmp @done2
@else2:             lxi h,1
                    push h
                    call gen_dec
                    pop h
@done2:             lxi h,4                       ; DE = lval
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    push d
                    call store
                    pop b
                    lxi h,0
                    pop d
                    ret
@no_dec:            lxi h,s_minus                 ; «-»
                    call match
                    jz @no_minus
                    lxi h,4                       ; DE = lval
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    push d
                    call heir10
                    pop d
                    pop d
                    push h
                    mov a,h
                    ora l
                    jz @loaded
                    lxi h,4                       ; DE = lval
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    push d
                    call rvalue
                    pop b
@loaded:            call gen_neg
                    lxi h,0
                    pop d
                    ret
@no_minus:          lxi h,s_mul                   ; «*»
                    call match
                    jz @no_mul
                    lxi h,4                       ; DE = lval
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    push d
                    call heir10
                    pop b
                    pop b
                    push h
                    mov a,h
                    ora l
                    jz @loaded2
                    lxi h,4                       ; DE = lval
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    push d
                    call rvalue
                    pop b
@loaded2:           lxi h,4                       ; DE = lval[0]
                    call load_lval                ; *указатель: тип объекта - INT или тип указателя
                    inx h
                    mvi m,ty_int
                    inx h
                    mvi m,0
                    mov a,d
                    ora e
                    jz @skip3
                    push h
                    lxi h,sym_type
                    dad d
                    mov a,m
                    pop h
                    dcx h
                    mov m,a
@skip3:             lxi h,4                       ; DE = lval
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    xchg
                    xra a
                    mov m,a
                    inx h
                    mov m,a
                    lxi h,1
                    pop d
                    ret
@no_mul:            lxi h,s_and                   ; «&»
                    call match
                    jz @no_and
                    lxi h,4                       ; DE = lval
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    push d
                    call heir10
                    pop b
                    pop b
                    push h
                    mov a,h
                    ora l
                    jnz @ok
                    lxi h,e_address               ; у выражения нет адреса
                    call error
                    lxi h,0
                    pop d
                    ret
@ok:                lxi h,4                       ; DE = lval
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    xchg
                    inx h
                    inx h
                    mov a,m
                    inx h
                    ora m
                    jz @skip4
                    lxi h,0
                    pop d
                    ret
@skip4:             call immed
                    lxi h,4                       ; DE = lval[0]
                    call load_lval
                    inx h
                    push h
                    push d
                    push d
                    call outstr
                    pop b
                    call nl
                    pop d
                    lxi h,sym_type
                    dad d
                    mov a,m
                    pop h
                    mov m,a
                    inx h
                    mvi m,0
                    lxi h,0
                    pop d
                    ret
@no_and:            lxi h,4                       ; DE = lval
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    push d
                    call heir11
                    pop b
                    pop b
                    push h
                    lxi h,s_inc                   ; после операнда
                    call match
                    jz @no_inc2
                    xra a                         ; tmp = 0: постфиксный ++, не 0: --
                    sta tmp
@postfix:           pop h
                    push h
                    mov a,h
                    ora l
                    jnz @skip5
                    call needlval
                    lxi h,0
                    pop d
                    ret
@skip5:             lxi h,4                       ; DE = lval
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    xchg
                    inx h
                    inx h
                    mov a,m
                    inx h
                    ora m
                    cnz gen_push
                    lxi h,4                       ; DE = lval
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    push d
                    call rvalue
                    pop d
                    lxi h,4                       ; DE = lval[0]
                    call load_lval
                    lxi h,sym_ident
                    dad d
                    push h
                    mov a,m
                    cpi id_pointer
                    jnz @else3
                    inx h
                    mov a,m
                    cpi ty_int
                    jnz @else3
                    lxi h,2
                    jmp @done3
@else3:             lxi h,1
@done3:             push h
                    lda tmp
                    ora a
                    jnz @skip6
                    call gen_inc                  ; изменить
                    jmp @done4
@skip6:             call gen_dec
@done4:             pop b
                    lxi h,6                       ; DE = lval
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    push d
                    call store
                    pop d
                    pop h
                    mov a,m
                    cpi id_pointer
                    jnz @else4
                    inx h
                    mov a,m
                    cpi ty_int
                    jnz @else4
                    lxi h,2
                    jmp @done5
@else4:             lxi h,1
@done5:             push h
                    lda tmp
                    ora a
                    jnz @skip7
                    call gen_dec                  ; вернуть в HL прежнее значение
                    jmp @done6
@skip7:             call gen_inc
@done6:             pop b
                    lxi h,0
                    pop d
                    ret
@no_inc2:           lxi h,s_dec                   ; «--»
                    call match
                    jz @no_dec2
                    sta tmp
                    jmp @postfix
@no_dec2:           pop h
                    ret

;-----------------------------------------------------------------------------
; Индексы и вызовы функций
; Small-C: heir11.
; Аргументы: lval.
; На стеке: +0 ptr, +2 k.
;-----------------------------------------------------------------------------
heir11:             lxi h,2                       ; DE = lval
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    push d
                    call primary
                    xthl
                    lxi h,4                       ; DE = lval[0]
                    call load_lval
                    push d
                    call blanks
                    lhld lptr
                    mov a,m
                    cpi '['
                    jz @loop
                    cpi '('
                    jnz @not_lpar
@loop:              lxi h,s_lbracket              ; «[»
                    call match
                    jz @no_lbracket
                    pop h
                    push h
                    mov a,h
                    ora l
                    jnz @skip
                    lxi h,e_type                  ; у выражения нет имени - индексировать нельзя
                    call error
                    call junk
                    lxi h,s_rbracket              ; «]»
                    push h
                    call needbrack
                    pop d
@loop2:             pop h
                    pop h
                    lxi h,0
                    ret
@skip:              pop d
                    push d
                    lxi h,sym_ident
                    dad d
                    mov a,m
                    cpi id_pointer
                    jnz @not_pointer
                    lxi h,6                       ; DE = lval
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    push d
                    call rvalue
                    pop d
                    jmp @ok
@not_pointer:       cpi id_array
                    jz @ok
                    lxi h,e_type                  ; «несоответствует тип переменной»
                    call error
                    lxi h,2                       ; &k
                    dad sp
                    xra a
                    mov m,a
                    inx h
                    mov m,a
@ok:                call gen_push
                    call expression
                    lxi h,s_rbracket              ; «]»
                    push h
                    call needbrack
                    pop d
                    pop d
                    push d
                    lxi h,sym_type
                    dad d
                    mov a,m
                    sta tmp
                    cpi ty_int
                    jnz @not_int
                    call doublereg                ; индекс массива INT - в байты
@not_int:           call gen_pop
                    call gen_add
                    lxi h,6                       ; DE = lval
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    xchg
                    xra a
                    mov m,a
                    inx h
                    mov m,a
                    inx h
                    lda tmp
                    mov m,a
                    inx h
                    mvi m,0
                    lxi h,2                       ; k = 1
                    dad sp
                    mvi m,1
                    inx h
                    mvi m,0
                    jmp @loop
@no_lbracket:       lxi h,s_lpar                  ; «(»
                    call match
                    jz @else
                    pop h
                    push h
                    mov a,h
                    ora l
                    jnz @skip2
                    lxi h,0
                    push h
                    call callfunction             ; вызов по адресу в HL
                    pop b
                    jmp @done
@skip2:             pop d
                    push d
                    lxi h,sym_ident
                    dad d
                    mov a,m
                    cpi id_function
                    jz @is_function
                    lxi h,6                       ; DE = lval
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    push d
                    call rvalue
                    pop d
                    lxi h,0
                    push h
                    call callfunction             ; вызов через переменную
                    pop h
                    jmp @done
@is_function:       pop h
                    push h
                    push h
                    call callfunction             ; вызов по имени
                    pop h
@done:              lxi h,6                       ; DE = lval
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    xchg
                    xra a
                    mov m,a
                    inx h
                    mov m,a
                    lxi h,2                       ; k = A
                    dad sp
                    mov m,a
                    inx h
                    mov m,a
                    jmp @loop
@not_lpar:          pop h
                    push h
                    mov a,h
                    ora l
                    jz @else
                    lxi d,sym_ident
                    dad d
                    mov a,m
                    cpi id_function
                    jnz @else
                    call immed                    ; имя функции без скобок - её адрес
                    pop h
                    push h
                    push h
                    call outstr
                    pop h
                    call nl
                    jmp @loop2
@else:              pop h
                    pop h
                    ret

;-----------------------------------------------------------------------------
; Скобки, имя или число
; Small-C: primary. Неизвестное имя считается функцией.
; Аргументы: lval.
; На стеке: +0 num, +2 num2, +4 sname, +14 ptr.
;-----------------------------------------------------------------------------
primary:            lxi h,-16                     ; место для локальных переменных
                    dad sp
                    sphl
                    lxi h,s_lpar                  ; «(»
                    call match
                    jz @no_lpar
                    lxi h,18                      ; DE = lval
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    push d
                    call heir1
                    pop d
                    pop d
                    push h
                    lxi h,s_rpar                  ; «)»
                    push h
                    call needbrack
                    pop h
                    pop d
                    push d
                    jmp @leave
@no_lpar:           lxi h,4                       ; &sname
                    dad sp
                    push h
                    call symname
                    pop d
                    mov a,h
                    ora l
                    jz @skip2
                    lxi h,4                       ; &sname
                    dad sp
                    push h
                    call findloc
                    pop d
                    xchg
                    lxi h,14                      ; ptr = DE
                    dad sp
                    mov m,e
                    inx h
                    mov m,d
                    mov a,d
                    ora e
                    jz @skip
                    push d
                    call getloc
                    pop d
                    lxi h,18                      ; DE = lval
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    lxi h,14                      ; BC = ptr
                    dad sp
                    mov c,m
                    inx h
                    mov b,m
                    xchg
                    mov m,c
                    inx h
                    mov m,b                       ; lval[0] = ptr
                    inx h
                    xchg
                    lxi h,sym_type
                    dad b
                    mov a,m
                    stax d
                    inx d
                    xra a
                    stax d
                    dcx h
                    mov a,m
                    shld tmp
                    cpi id_pointer
                    jnz @not_pointer
                    dcx d                         ; значение указателя - INT
                    mvi a,ty_int
                    stax d
@not_pointer:       mov a,m
                    cpi id_array
                    jnz @ret1
@ret0:              lxi d,0
@leave:             lxi h,16                      ; освободить стек
                    dad sp
                    sphl
                    xchg
                    ret
@ret1:              lxi d,1
                    jmp @leave
@skip:              lxi h,4                       ; &sname
                    dad sp
                    push h
                    call findglb
                    pop d
                    xchg
                    lxi h,14                      ; ptr = DE
                    dad sp
                    mov m,e
                    inx h
                    mov m,d
                    mov a,d
                    ora e
                    jz @else
                    lxi h,sym_ident
                    dad d
                    shld tmp
                    mov a,m
                    cpi id_function
                    jz @else
                    lxi h,18                      ; DE = lval
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    lxi h,14                      ; A = ptr
                    dad sp
                    mov a,m
                    stax d
                    inx h
                    inx d
                    mov a,m
                    stax d
                    inx d
                    xra a
                    stax d
                    inx d
                    stax d
                    lhld tmp
                    mov a,m
                    cpi id_array
                    jnz @ret1
                    call immed
                    lxi h,14                      ; LXI H,имя
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    push d
                    call outstr
                    pop d
                    call nl
                    lhld tmp
                    inx h
                    mov a,m
                    lxi h,18                      ; DE = lval
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    xchg
                    inx h
                    inx h
                    mov m,a
                    inx h
                    mvi m,0
                    jmp @ret0
@else:              lxi h,4                       ; &sname
                    dad sp
                    push h
                    lxi h,id_function
                    push h
                    lxi h,ty_int
                    push h
                    lxi h,0
                    push h
                    call addglb
                    xchg
                    lxi h,8                       ; освободить стек
                    dad sp
                    sphl
                    lxi h,18                      ; BC = lval
                    dad sp
                    mov c,m
                    inx h
                    mov b,m
                    mov a,e
                    stax b
                    inx b
                    mov a,d
                    stax b
                    inx b
                    xra a
                    stax b
                    inx b
                    stax b
                    jmp @ret0
@skip2:             lxi h,2                       ; &num2
                    dad sp
                    push h
                    call constant
                    pop d
                    mov a,h
                    ora l
                    jz @skip3
                    lxi h,18                      ; DE = lval
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    xra a
                    stax d
                    inx d
                    stax d
                    inx d
                    stax d
                    inx d
                    stax d
                    jmp @ret0
@skip3:             lxi h,e_expression            ; «неправильное выражение»
                    call error
                    call immed
                    lxi h,0
                    push h
                    call outdec
                    pop h
                    call nl
                    call junk
                    jmp @ret0

;-----------------------------------------------------------------------------
; Вызов функции
; Small-C: callfunction. ptr = 0 - адрес функции в HL.
; Аргументы: ptr.
; На стеке: +0 nargs.
;-----------------------------------------------------------------------------
callfunction:       lxi h,0
                    push h
                    call blanks
                    lxi h,4                       ; ptr = 0?
                    dad sp
                    mov a,m
                    inx h
                    ora m
                    cz gen_push                   ; адрес функции - на стек, под аргументы
@loop:              lhld lptr
                    mov a,m
                    cpi ')'
                    jz @else
                    call endst
                    mov a,h
                    ora l
                    jnz @else
                    call expression
                    lxi h,4                       ; ptr = 0?
                    dad sp
                    mov a,m
                    inx h
                    ora m
                    cz swapstk                    ; адрес функции снова в HL
                    call gen_push
                    pop h
                    inx h
                    inx h
                    push h
                    lxi h,s_comma                 ; «,»
                    call match
                    jnz @loop
@else:              lxi h,s_rpar                  ; «)»
                    push h
                    call needbrack
                    pop b
                    lxi h,4                       ; DE = ptr
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    mov a,d
                    ora e
                    jz @skip
                    inx d
                    push d
                    call gen_call
                    pop d
                    jmp @done
@skip:              call callstk
@done:              lhld sp
                    pop d
                    dad d                         ; убрать аргументы
                    push h
                    call modstk
                    pop b
                    shld sp
                    ret

;=============================================================================
; Описания
;=============================================================================

;-----------------------------------------------------------------------------
; Описание глобальных имён
; Small-C: declglb(typ).
; На стеке: +0 sname, +10 ident, +12 size.
;-----------------------------------------------------------------------------
declglb:            lxi h,-14                     ; место для локальных переменных
                    dad sp
                    sphl
declglb_next:       call endst
                    mov a,h
                    ora l
                    jz declglb_name
decl_exit:          lxi h,14                      ; освободить стек
                    dad sp
                    sphl
                    ret
declglb_name:       lxi h,12                      ; размер 1
                    dad sp
                    mvi m,1
                    inx h
                    mvi m,0
                    lxi h,s_star                  ; «*»
                    call match
                    jz @no_star
                    lxi d,id_pointer
                    jmp @done
@no_star:           lxi d,id_variable
@done:              lxi h,10                      ; ident = DE
                    dad sp
                    mov m,e
                    inx h
                    mov m,d
                    lxi h,0                       ; &sname
                    dad sp
                    push h
                    call symname
                    pop b
                    mov a,h
                    ora l
                    push psw
                    cz illname
                    pop psw
                    jz decl_exit
                    lxi h,0                       ; &sname
                    dad sp
                    push h
                    call findglb
                    pop b
                    mov a,h
                    ora l
                    jz @skip
                    lxi h,0                       ; &sname
                    dad sp
                    push h
                    call multidef
                    pop b
@skip:              lxi h,s_lbracket              ; «[»
                    call match
                    jz @no_lbracket
                    call needsub
                    xchg
                    lxi h,12                      ; &size
                    dad sp
                    mov a,d
                    ora e
                    jz @skip2
                    mov m,e
                    inx h
                    mov m,d
                    lxi d,id_array                ; массив
                    jmp @done2
@skip2:             lxi d,id_pointer              ; «[]» - указатель
@done2:             lxi h,10                      ; ident = DE
                    dad sp
                    mov m,e
                    inx h
                    mov m,d
@no_lbracket:       lxi h,0                       ; &sname
                    dad sp
                    push h
                    lxi h,12                      ; DE = ident
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    push d
                    lxi h,20                      ; DE = typ
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    push d
                    lxi h,18                      ; DE = size
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    push d
                    call addglb
                    lxi h,8                       ; освободить стек
                    dad sp
                    sphl
                    lxi h,s_comma                 ; «,»
                    call match
                    jz decl_exit
                    jmp declglb_next

;-----------------------------------------------------------------------------
; Описание локальных имён
; Small-C: declloc(typ). Место на стеке отводится один раз на всю строку описаний.
; На стеке: +0 sname, +10 ident, +12 size.
;-----------------------------------------------------------------------------
declloc:            lxi h,-14                     ; место для локальных переменных
                    dad sp
                    sphl
                    lxi h,0
                    shld decl_size
                    lda lastst
                    ora a
                    lxi h,e_decl_place            ; «INT и CHAR должны быть в начале функции»
                    cnz error                     ; описание после первого оператора - ошибка
@loop:              call endst
                    mov a,h
                    ora l
                    jnz @else
                    lxi h,s_star                  ; «*»
                    call match
                    jz @no_star
                    lxi d,id_pointer
                    jmp @done
@no_star:           lxi d,id_variable
@done:              lxi h,10                      ; ident = DE
                    dad sp
                    mov m,e
                    inx h
                    mov m,d
                    lxi h,0                       ; &sname
                    dad sp
                    push h
                    call symname
                    pop b
                    mov a,h
                    ora l
                    push psw
                    cz illname
                    pop psw
                    jz @else
                    lxi h,0                       ; &sname
                    dad sp
                    push h
                    call findloc
                    pop d
                    mov a,h
                    ora l
                    jz @skip
                    lxi h,0                       ; то же имя уже есть
                    dad sp
                    push h
                    call multidef
                    pop b
@skip:              lxi h,s_lbracket              ; «[»
                    call match
                    jz @no_lbracket
                    call needsub
                    xchg
                    lxi h,12                      ; size = DE
                    dad sp
                    mov m,e
                    inx h
                    mov m,d
                    mov a,d
                    ora e
                    jz @skip2
                    lxi h,10                      ; ident = id_array
                    dad sp
                    mvi m,id_array
                    inx h
                    mvi m,0
                    lxi h,16                      ; A = typ
                    dad sp
                    mov a,m
                    cpi ty_int
                    jnz @allocate
                    inx h
                    mov a,m
                    ora a
                    jnz @allocate
                    lxi h,12                      ; DE = size
                    dad sp
                    mov e,m
                    inx h                         ; элементы INT - по 2 байта
                    mov d,m
                    xchg
                    dad h
                    xchg
                    mov m,d
                    dcx h
                    mov m,e
                    jmp @allocate
@skip2:             lxi h,10                      ; ident = id_pointer
                    dad sp
                    mvi m,id_pointer
                    inx h
                    mvi m,0
                    lxi h,12                      ; size = 2
                    dad sp
                    mvi m,2
                    inx h
                    mvi m,0
                    jmp @allocate
@no_lbracket:       lxi h,16                      ; DE = typ
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    lxi h,1
                    call cmp_hl_de
                    jnz @skip3
                    lxi h,10                      ; DE = ident
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    lxi h,id_pointer
                    call cmp_hl_de
                    lxi d,1
                    jnz @skip4
@skip3:             lxi d,2
@skip4:             lxi h,12                      ; size = DE
                    dad sp
                    mov m,e
                    inx h
                    mov m,d
@allocate:          lxi h,12                      ; A = size
                    dad sp
                    mov a,m
                    cma
                    mov e,a
                    inx h
                    mov a,m
                    cma
                    mov d,a                       ; sp -= size
                    inx d
                    lhld sp
                    dad d
                    shld sp
                    lhld decl_size                ; а команды стека - один раз в конце
                    dad d
                    shld decl_size
                    lxi h,0                       ; &sname
                    dad sp
                    push h
                    lxi h,12                      ; DE = ident
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    push d
                    lxi h,20                      ; DE = typ
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    push d
                    lhld sp
                    push h
                    call addloc
                    lxi h,8                       ; освободить стек
                    dad sp
                    sphl
                    lxi h,s_comma                 ; «,»
                    call match
                    jnz @loop
@else:              lhld decl_size
                    xchg
                    lhld sp
                    dad d
                    push h
                    call modstk                   ; PUSH B или LXI H / DAD SP / SPHL
                    pop b
                    jmp decl_exit

;=============================================================================
; Таблицы имён
;=============================================================================

;-----------------------------------------------------------------------------
; Добавить глобальное имя
; Small-C: addglb(sname,id,typ,value). Выход: адрес записи или 0.
;-----------------------------------------------------------------------------
addglb:             lxi h,8                       ; DE = sname
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    push d
                    call findglb
                    pop b
                    shld cptr
                    mov a,h
                    ora l
                    jnz ret_cptr
                    lhld glb_end
                    xchg
                    lhld glbptr
                    call cmp_hl_de
                    jc @ok
                    lxi h,e_globals_full          ; «таблица глобальных имен переполнена»
                    call error
                    lxi h,0
                    ret
@ok:                lhld glbptr
                    shld cptr
                    xchg
                    lxi h,8                       ; BC = sname
                    dad sp
                    mov c,m
                    inx h
                    mov b,m
@loop:              ldax b
                    stax d
                    inx d
                    inx b
                    ora a
                    jnz @loop
                    lhld cptr
                    xchg
                    lxi h,sym_ident
                    dad d
                    xchg
                    lxi h,6                       ; A = id
                    dad sp
                    mov a,m
                    stax d
                    inx d
                    dcx h
                    dcx h
                    mov a,m
                    stax d
                    inx d
                    mvi a,1                       ; sym_storage = 1: глобальная
                    stax d
                    inx d
                    dcx h
                    dcx h
                    mov a,m
                    stax d
                    inx d
                    inx h
                    mov a,m
                    stax d
                    lhld glbptr
                    lxi d,sym_size
                    dad d
                    shld glbptr
ret_cptr:           lhld cptr
                    ret

;-----------------------------------------------------------------------------
; Найти глобальное имя
; Small-C: findglb. Имя хранится с длиной в первом байте.
; Аргументы: sname.
; На стеке: +0 ptr.
;-----------------------------------------------------------------------------
findglb:            lhld glb_start
                    push h
                    lhld glbptr
                    shld find_end
find_name:          lhld find_end
                    pop d
                    call cmp_hl_de
                    lxi h,0
                    rz
                    push d
                    ldax d
                    lxi h,4                       ; DE = sname
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    xchg
                    cmp m                         ; сначала сравнить длины
                    jnz @else
                    lxi h,4                       ; DE = sname
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    push d
                    lxi h,2                       ; DE = ptr
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    push d
                    call streq
                    pop b
                    pop b
                    mov a,h
                    ora l
                    jz @else
                    pop h
                    ret
@else:              pop h
                    lxi d,sym_size
                    dad d
                    push h
                    jmp find_name

;-----------------------------------------------------------------------------
; Добавить локальное имя
; Small-C: addloc(sname,id,typ,value).
;-----------------------------------------------------------------------------
addloc:             lxi h,8                       ; DE = sname
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    push d
                    call findloc
                    pop b
                    shld cptr
                    mov a,h
                    ora l
                    jnz ret_cptr
                    lhld loc_end
                    xchg
                    lhld locptr
                    call cmp_hl_de
                    jc @ok
                    lxi h,e_locals_full           ; «таблица локальных имен переполнена»
                    call error
                    lxi h,0
                    ret
@ok:                lhld locptr
                    shld cptr
                    xchg
                    lxi h,8                       ; BC = sname
                    dad sp
                    mov c,m
                    inx h
                    mov b,m
@loop:              ldax b
                    stax d
                    inx d
                    inx b
                    ora a
                    jnz @loop
                    lhld cptr
                    xchg
                    lxi h,sym_ident
                    dad d
                    xchg
                    lxi h,6                       ; A = id
                    dad sp
                    mov a,m
                    stax d
                    inx d
                    dcx h
                    dcx h
                    mov a,m
                    stax d
                    inx d
                    mvi a,2                       ; sym_storage = 2: на стеке
                    stax d
                    inx d
                    dcx h
                    dcx h
                    mov a,m
                    stax d
                    inx d
                    inx h
                    mov a,m
                    stax d
                    lhld locptr
                    lxi d,sym_size
                    dad d
                    shld locptr
                    jmp ret_cptr

;-----------------------------------------------------------------------------
; Найти локальное имя
; Small-C: findloc.
; Аргументы: sname.
; На стеке: +0 ptr.
;-----------------------------------------------------------------------------
findloc:            lhld loc_start
                    push h
                    lhld locptr
                    shld find_end
                    jmp find_name

;-----------------------------------------------------------------------------
; #DEFINE имя текст
; Small-C: addmac. Имена и тела хранятся раздельно.
; На стеке: +0 dst, +2 src, +4 sname.
;-----------------------------------------------------------------------------
addmac:             lxi h,-14                     ; место для локальных переменных
                    dad sp
                    sphl
                    lxi h,4                       ; &sname
                    dad sp
                    push h
                    call symname
                    pop b
                    mov a,h
                    ora l
                    jnz @skip
                    call illname
                    call kill
                    jmp @exit
@skip:              lxi h,4                       ; &sname
                    dad sp
                    xchg
                    lxi h,2                       ; src = DE
                    dad sp
                    mov m,e
                    inx h
                    mov m,d
                    lhld mac_names_ptr
                    pop d
                    push h
                    lhld mac_ptrs_end
                    xchg
                    lhld mac_ptrs_ptr
                    call cmp_hl_de
                    jnc @skip2
                    lxi h,0                       ; DE = dst
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    inx h
                    mov c,m
                    inx h
                    mov b,m
@loop:              ldax b
                    stax d
                    inx b
                    inx d
                    ora a
                    jnz @loop
                    lhld mac_text_ptr
                    xchg
                    lhld mac_ptrs_ptr
                    mov m,e                       ; адрес тела
                    inx h
                    mov m,d
                    inx h
                    shld mac_ptrs_ptr
                    lhld mac_names_ptr
                    lxi d,10
                    dad d
                    shld mac_names_ptr
                    jmp @loop2
@skip2:             lxi h,e_macros_full           ; «макро-таблица имен переполнена»
                    call error
@loop2:             lhld lptr
                    mov a,m
                    cpi ' '
                    jnz @loop3
                    call gch
                    jmp @loop2
@loop3:             lhld mac_text_end             ; переписать тело до конца строки
                    xchg
                    lhld mac_text_ptr
                    call cmp_hl_de
                    jz @skip3
                    push h
                    call gch
                    mov a,l
                    pop h
                    mov m,a
                    inx h
                    shld mac_text_ptr
                    ora a
                    jnz @loop3
                    jmp @exit
@skip3:             lxi h,e_macro_text_full       ; «макро-таблица тел переполнена»
                    call error
                    lhld mac_text_ptr
                    mvi m,0
@loop4:             call gch                      ; пропустить остаток
                    ora a
                    jnz @loop4
@exit:              lxi h,14                      ; освободить стек
                    dad sp
                    sphl
                    ret

;-----------------------------------------------------------------------------
; Найти #DEFINE
; Small-C: findmac. Выход: адрес тела или 0.
; Аргументы: sname.
; На стеке: +0 name, +2 entry.
;-----------------------------------------------------------------------------
findmac:            lhld mac_ptrs_start
                    push h
                    lhld mac_names_start
                    push h
@loop:              lxi h,2                       ; DE = entry
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    lhld mac_ptrs_ptr
                    xchg
                    call cmp_hl_de
                    lxi d,0
                    jnc @skip
                    lxi h,6                       ; DE = sname
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    ldax d
                    lxi h,0                       ; DE = name
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    xchg
                    cmp m
                    jnz @else
                    lxi h,6                       ; DE = sname
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    push d
                    lxi h,2                       ; DE = name
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    push d
                    call streq
                    pop b
                    pop b
                    mov a,h
                    ora l
                    jz @else
                    lxi h,2                       ; DE = entry
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    xchg
                    mov e,m
                    inx h
                    mov d,m
@skip:              pop h
                    pop h
                    xchg
                    ret
@else:              pop h
                    lxi d,10
                    dad d
                    push h
                    lxi h,2                       ; DE = entry
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    inx d
                    inx d
                    mov m,d
                    dcx h
                    mov m,e
                    jmp @loop

;-----------------------------------------------------------------------------
; Запомнить цикл
; Small-C: addwhile(ptr).
;-----------------------------------------------------------------------------
addwhile:           lhld wqptr
                    xchg
                    lhld wq_end
                    call cmp_hl_de
                    jnc @ok
                    lxi h,e_loops_full            ; «слишком много циклов»
                    jmp error
@ok:                mvi b,6
                    lxi h,2                       ; DE = ptr
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    lhld wqptr
@loop:              ldax d
                    mov m,a
                    inx h
                    inx d
                    dcr b
                    jnz @loop
                    shld wqptr
                    ret

;-----------------------------------------------------------------------------
; HL = запись внутреннего цикла или 0
; Small-C: readwhile.
;-----------------------------------------------------------------------------
readwhile:          lhld wqptr
                    xchg
                    lhld wq
                    call cmp_hl_de
                    jnz @ok
                    lxi h,e_no_loop               ; «активных циклов нет»
                    call error
                    lxi h,0
                    ret
@ok:                lhld wqptr
                    lxi d,-6
                    dad d
                    ret

;-----------------------------------------------------------------------------
; HL = номер новой метки
; Small-C: getlabel.
;-----------------------------------------------------------------------------
getlabel:           lhld nxtlab
                    inx h
                    shld nxtlab
                    ret

;=============================================================================
; Лексический разбор
;=============================================================================

;-----------------------------------------------------------------------------
; Прочитать имя
; Small-C: symname. Значащих символов 8. Выход: HL = 1 - имя есть.
; Аргументы: sname.
; На стеке: +0 k.
;-----------------------------------------------------------------------------
symname:            call blanks
                    lhld lptr
                    mov a,m
                    call alpha
                    lxi h,0
                    rz
                    inx h
                    push h
@loop:              lhld lptr
                    mov a,m
                    call an
                    jz @skip
                    call gch
                    mov c,l
                    pop h
                    push h
                    inx h
                    mov a,l
                    cpi 10                        ; не больше 8 символов
                    jnc @loop
                    pop d
                    push h
                    dcx h
                    mov a,c
                    xchg
                    lxi h,4                       ; BC = sname
                    dad sp
                    mov c,m
                    inx h
                    mov b,m
                    xchg
                    dad b
                    mov m,a
                    jmp @loop
@skip:              lxi h,4                       ; DE = sname
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    pop h
                    push h
                    dad d
                    mvi m,0
                    pop h
                    dcx h
                    mov a,l
                    stax d                        ; длина - в первый байт
                    lxi h,1
                    ret

;-----------------------------------------------------------------------------
; Прочитать число со знаком
; Small-C: number(val). Только десятичные.
;-----------------------------------------------------------------------------
number:             mvi c,0
@loop:              push b
                    lxi h,s_plus                  ; «+»
                    call match
                    pop b
                    jnz @loop
                    push b
                    lxi h,s_minus                 ; «-»
                    call match
                    pop b
                    jz @skip
                    mov a,c
                    cma
                    mov c,a
                    jmp @loop
@skip:              mov a,c
                    sta minus
                    lhld lptr
                    mov a,m
                    call numeric
                    lxi h,0
                    rz
                    push h
@loop2:             lhld lptr
                    mov a,m
                    call numeric
                    jz @skip2
                    call inbyte
                    mov a,l
                    sui '0'
                    mov c,a
                    mvi b,0
                    pop h
                    dad h                         ; x10
                    mov d,h
                    mov e,l
                    dad h
                    dad h
                    dad d
                    dad b
                    push h
                    jmp @loop2
@skip2:             pop b
                    lda minus
                    ora a
                    jp @skip3
                    mov a,b
                    cma
                    mov b,a
                    mov a,c
                    cma
                    mov c,a
                    inx b
@skip3:             lxi h,2                       ; DE = val
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    xchg
                    mov m,c
                    inx h
                    mov m,b
                    lxi h,1
                    ret

;-----------------------------------------------------------------------------
; Константа: число, символ или строка
; Small-C: constant(val).
;-----------------------------------------------------------------------------
constant:           lxi h,2                       ; DE = val
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    push d
                    xchg
                    shld const_val
                    call number
                    pop b
                    mov a,h
                    ora l
                    jz @skip
                    call immed
                    jmp @done
@skip:              lhld const_val
                    push h
                    call pstr
                    pop b
                    mov a,h
                    ora l
                    jz @skip2
                    call immed
                    jmp @done
@skip2:             lhld const_val
                    push h
                    call qstr
                    pop d
                    mov a,h
                    ora l
                    rz
                    call immed                    ; C0+смещение: строка в буфере литералов
                    lxi h,0
                    push h
                    call printlabel
                    pop b
                    mvi c,'+'
                    call outbyte
@done:              lhld const_val
                    mov e,m
                    inx h
                    mov d,m
                    push d
                    call outdec
                    pop b
                    call nl
                    lxi h,1
                    ret

;-----------------------------------------------------------------------------
; Символ в апострофах
; Small-C: pstr. Только один символ. После «\»: N - 0Ah, T - 1Bh (АР2, а не
; табуляция), B - 08h, R - 0Dh, F - 0Ch, C - 1Fh, 0 - 00h.
;-----------------------------------------------------------------------------
pstr:               lxi h,s_quote1                ; «'»
                    call match
                    rz
                    call gch
                    mov a,l
                    mov c,l
                    cpi '\\'
                    jnz @else
                    call gch
                    mov a,l
                    mvi c,lf
                    cpi 'N'
                    jz @else
                    mvi c,1Bh
                    cpi 'T'
                    jz @else
                    mvi c,8
                    cpi 'B'
                    jz @else
                    mvi c,cr
                    cpi 'R'
                    jz @else
                    mvi c,0Ch
                    cpi 'F'
                    jz @else
                    mvi c,1Fh
                    cpi 'C'
                    jz @else
                    mvi c,'\\'
                    cmp c
                    jz @else
                    mvi c,0
                    cpi '0'
                    jz @else
                    mov c,a
@else:              push b
                    lxi h,s_quote1                ; «'»
                    call match
                    pop b
                    rz
                    lxi h,2                       ; DE = val
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    xchg
                    mov m,c
                    inx h
                    mvi m,0
                    lxi h,1
                    ret

;-----------------------------------------------------------------------------
; Строка в кавычках
; Small-C: qstr. «\» в строках не обрабатывается.
; Аргументы: val.
;-----------------------------------------------------------------------------
qstr:               lxi h,s_quote2                ; «"»
                    call match
                    rz
                    lxi h,2                       ; DE = val
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    lhld litptr
                    xchg
                    mov m,e
                    inx h
                    mov m,d
@loop:              lhld lptr
                    mov a,m
                    cpi '"'
                    jz @else
                    ora a
                    jz @else
                    lhld opt_literals
                    xchg
                    lhld litptr
                    call cmp_hl_de
                    jc @skip
                    lxi h,e_literals_full         ; «строчный буфер переполнен»
                    call error
@loop2:             lxi h,s_quote2                ; «"»
                    call match
                    jnz @has_quote2
                    call gch
                    mov a,l
                    ora a
                    jnz @loop2
@has_quote2:        lxi h,1
                    ret
@skip:              call gch
                    mov c,l
                    lhld litptr
                    inx h
                    shld litptr
                    dcx h
                    xchg
                    lhld litq
                    dad d
                    mov m,c
                    jmp @loop
@else:              call gch
                    lhld litptr
                    inx h
                    shld litptr
                    dcx h
                    xchg
                    lhld litq
                    dad d
                    mvi m,0
                    lxi h,1
                    ret

;-----------------------------------------------------------------------------
; Начинается ли str1 со str2
; Small-C: streq(str1,str2). Выход: HL - длина str2 или 0.
;-----------------------------------------------------------------------------
streq:              lxi h,2                       ; DE = str2
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    inx h
                    xchg
                    shld str2
                    xchg
                    mov e,m
                    inx h
                    mov d,m
                    xchg
                    shld str1
                    lxi b,0
@loop:              lhld str2
                    mov a,m
                    ora a
                    mov h,b
                    mov l,c
                    rz
                    lhld str1
                    mov a,m
                    lhld str2
                    cmp m
                    jz @skip
                    lxi h,0
                    ret
@skip:              inx b
                    lhld str1
                    inx h
                    shld str1
                    lhld str2
                    inx h
                    shld str2
                    jmp @loop

;-----------------------------------------------------------------------------
; Сравнить слова целиком
; Small-C: astreq(str1,str2,len).
;-----------------------------------------------------------------------------
astreq:             lxi h,2                       ; BC = len
                    dad sp
                    mov c,m
                    inx h
                    mov b,m
                    inx h
                    mov e,m
                    inx h
                    mov d,m
                    inx h
                    xchg
                    shld str2
                    xchg
                    mov e,m
                    inx h
                    mov d,m
                    xchg
                    shld str1
@loop:              mov a,b
                    ora c
                    jz @end
                    lhld str1
                    mov a,m
                    ora a
                    jz @end
                    lhld str2
                    cmp m
                    jnz @end
                    mov a,m
                    ora a
                    jz @end
                    dcx b
                    lhld str1
                    inx h
                    shld str1
                    lhld str2
                    inx h
                    shld str2
                    jmp @loop
@end:               lhld str1
                    mov a,m
                    call an
                    jnz @else
                    lhld str2
                    mov a,m
                    call an
                    jnz @else
                    lxi h,2                       ; DE = len
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    xchg
                    ret
@else:              lxi h,0
                    ret

;-----------------------------------------------------------------------------
; Если дальше в тексте строка HL - пропустить её
; Small-C: match(lit), но аргумент передаётся в HL. Выход: Z - не совпало.
;-----------------------------------------------------------------------------
match:              push h
                    call blanks
                    pop d
                    lhld lptr
                    push h
                    push d
                    call streq
                    pop b
                    pop b
                    mov a,h
                    ora l
                    rz
                    xchg
                    lhld lptr
                    dad d
                    shld lptr
                    inx h
                    shld lptr_next
                    xra a
                    inr a
                    ret

;-----------------------------------------------------------------------------
; То же для слова целиком
; Small-C: amatch(lit,len). Выход: Z - не совпало.
;-----------------------------------------------------------------------------
amatch:             call blanks
                    lxi h,2                       ; BC = len
                    dad sp
                    mov c,m
                    inx h
                    mov b,m
                    inx h
                    mov e,m
                    inx h
                    mov d,m
                    lhld lptr
                    push h
                    push d
                    push b
                    call astreq
                    pop b
                    pop b
                    pop b
                    mov a,h
                    ora l
                    rz
                    xchg
                    lhld lptr
                    dad d
                    shld lptr
                    inx h
                    shld lptr_next
                    call blanks
                    xra a
                    inr a
                    ret

;-----------------------------------------------------------------------------
; Размер массива до «]»
; Small-C: needsub. Выход: HL - размер, 0 - «[]».
; На стеке: +0 num.
;-----------------------------------------------------------------------------
needsub:            lxi h,s_rbracket              ; «]»
                    call match
                    lxi h,0
                    rnz
                    push h
                    lxi h,0                       ; &num
                    dad sp
                    push h
                    call number
                    pop d
                    mov a,h
                    ora l
                    jnz @ok
                    lxi h,e_constant              ; «должна быть константа»
                    call error
                    pop h
                    lxi h,1
                    push h
@ok:                pop h
                    push h
                    mov a,h
                    ora a
                    jp @skip
                    lxi h,e_negative              ; «отрицательное значение недопустимо»
                    call error
                    pop h
                    mov a,h
                    cma
                    mov h,a
                    mov a,l
                    cma
                    mov l,a
                    inx h
                    push h
@skip:              lxi h,s_rbracket              ; «]»
                    push h
                    call needbrack
                    pop d
                    pop h
                    ret

;-----------------------------------------------------------------------------
; Точка с запятой
; Small-C: ns.
;-----------------------------------------------------------------------------
ns:                 lxi h,s_semicolon             ; «;»
                    call match
                    rnz
                    lxi h,e_semicolon             ; «отсутствует ;»
                    jmp error

;-----------------------------------------------------------------------------
; HL не 0, если дальше «;» или конец текста
; Small-C: endst.
;-----------------------------------------------------------------------------
endst:              call blanks
                    lhld lptr
                    push h
                    lxi h,s_semicolon             ; «;»
                    push h
                    call streq
                    pop b
                    pop b
                    xchg
                    lhld lptr
                    mov a,m
                    ora a
                    lxi h,1
                    jz @skip
                    dcx h
@skip:              mov a,l
                    ora e
                    mov l,a
                    mov a,h
                    ora d
                    mov h,a
                    ret

;-----------------------------------------------------------------------------
; Обязательная скобка
; Small-C: needbrack(str).
;-----------------------------------------------------------------------------
needbrack:          lxi h,2                       ; DE = str
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    xchg
                    call match
                    rnz
                    lxi h,e_bracket               ; «отсутствуют скобки»
                    call error
                    mvi c,';'
                    call outbyte
                    lxi h,2                       ; DE = str
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    push d
                    call outstr
                    pop b
                    jmp nl

;-----------------------------------------------------------------------------
; Пропустить пробелы и концы строк
; Small-C: blanks. Попутно проверяет, не встретились ли таблица меток и стек.
;-----------------------------------------------------------------------------
blanks:             lhld symtab_end
@loop:              mov a,m
                    ora a
                    jz @skip
                    lxi d,8
                    dad d
                    jmp @loop
@skip:              shld symtab_end
                    lxi d,0100h                   ; запас 256 байтов
                    xchg
                    lxi h,0
                    dad sp
                    call cmp_hl_de
                    jc no_memory
@loop2:             lhld lptr
                    mov a,m
                    ora a
                    jnz @skip2
                    call inline
                    call preprocess
                    lda eof
                    ora a
                    jz @loop2
                    ret
@skip2:             cpi ' '
                    rnz
                    call gch
                    jmp @loop2
no_memory:          lxi h,e_no_memory             ; «трансляция невозможна-мало озу»
                    call as_puts
                    jmp compiler

;-----------------------------------------------------------------------------
; Пропустить непонятное слово
; Small-C: junk.
;-----------------------------------------------------------------------------
junk:               call inbyte
                    mov a,l
                    call an
                    jz @loop2
@loop:              lhld lptr
                    mov a,m
                    call an
                    jz blanks
                    call gch
                    jmp @loop
@loop2:             lhld lptr
                    mov a,m
                    call an
                    jnz blanks
                    lhld lptr
                    mov a,m
                    ora a
                    jz blanks
                    call gch
                    jmp @loop2

;-----------------------------------------------------------------------------
; NZ, если A - буква
; Small-C: alpha. Буквы: A-Z, «_» и 60h-7Eh, то есть русские буквы КОИ-7. Среди
; них «{» (Ш), «|» (Э), «}» (Щ), «~» (Ч).
;-----------------------------------------------------------------------------
alpha:              cpi 'A'
                    jc ret_false
                    cpi '['
                    jc ret_true
                    cpi '`'
                    jc @skip
                    cpi 7Fh
                    jc ret_true
@skip:              cpi '_'
                    jnz ret_false
ret_true:           xra a
                    inr a
                    ret

;-----------------------------------------------------------------------------
; NZ, если A - цифра
; Small-C: numeric.
;-----------------------------------------------------------------------------
numeric:            cpi '0'
                    jc ret_false
                    cpi ':'
                    jc ret_true
ret_false:          xra a
                    ret

;-----------------------------------------------------------------------------
; NZ, если A - буква или цифра
; Small-C: an.
;-----------------------------------------------------------------------------
an:                 cpi '0'
                    jc ret_false
                    cpi ':'
                    jc ret_true
                    jmp alpha

;-----------------------------------------------------------------------------
; HL = символ, при нужде из следующей строки
; Small-C: inbyte.
;-----------------------------------------------------------------------------
inbyte:             lhld lptr
                    mov a,m
                    ora a
                    jnz gch
                    lda eof
                    ora a
                    lxi h,0
                    rnz
                    call inline
                    call preprocess
                    jmp inbyte

;-----------------------------------------------------------------------------
; То же без препроцессора
; Small-C: inchar.
;-----------------------------------------------------------------------------
inchar:             lhld lptr
                    mov a,m
                    ora a
                    cz inline
                    lda eof
                    ora a
                    lxi h,0
                    rnz

;-----------------------------------------------------------------------------
; HL = очередной символ строки, 0 - конец
; Small-C: gch.
;-----------------------------------------------------------------------------
gch:                lhld lptr
                    mov a,m
                    ora a
                    lxi h,0
                    rz
                    lhld lptr
                    inx h
                    shld lptr
                    lhld lptr_next
                    inx h
                    shld lptr_next
                    mov l,a
                    mvi h,0
                    ret

;-----------------------------------------------------------------------------
; Прочитать строку исходного текста
; Small-C: inline. Лишнее после 64 символов отбрасывается.
;-----------------------------------------------------------------------------
inline:             call kill
                    lda eof
                    ora a
                    rnz
@loop:              call getch
                    mov c,l
                    mov a,l
                    cpi 0FFh
                    jnz @skip
                    mvi a,1                       ; конец текста
                    sta eof
                    ret
@skip:              cpi cr
                    jz @is_cr
                    lxi d,line_end
                    lhld lptr
                    call cmp_hl_de
                    jz @loop
                    mov m,c
                    inx h
                    shld lptr
                    jmp @loop
@is_cr:             lhld lptr
                    mvi m,0
                    lhld lptr
                    lxi d,line
                    call cmp_hl_de
                    jz inline                     ; пустые строки пропускаются
                    lda opt_text
                    ora a
                    jz @skip2
                    mvi c,';'                     ; исходный текст - в комментарий
                    call outbyte
                    lxi h,line
                    push h
                    call outstr
                    pop b
                    call nl
@skip2:             lxi h,line
                    shld lptr
                    inx h
                    shld lptr_next
                    ret

;-----------------------------------------------------------------------------
; Препроцессор: пробелы, комментарии, #DEFINE
; Small-C: preprocess.
; На стеке: +0 arg, +2 sname, +14 k.
;-----------------------------------------------------------------------------
preprocess:         lxi h,-16                     ; место для локальных переменных
                    dad sp
                    sphl
                    lda eof
                    ora a
                    jnz @exit
                    lda in_asm
                    ora a
                    jnz @exit
                    lxi h,mline
                    shld mptr
                    lxi h,line
                    shld lptr
                    inx h
                    shld lptr_next
@next:              lhld lptr
                    mov a,m
                    ora a
                    jz @skip6
                    cpi ' '
                    jnz @not_space
                    lxi h,' '
                    push h
                    call keepch
                    pop b
@loop:              lhld lptr
                    mov a,m
                    cpi ' '
                    jnz @next
                    call gch
                    jmp @loop
@not_space:         cpi '"'
                    jnz @not_quote2
                    mov l,a
                    mvi h,0
                    push h
                    call keepch
                    pop b
                    call gch
@loop2:             lhld lptr
                    mov a,m
                    cpi '"'
                    jz @done
                    ora a
                    jnz @ok
                    lxi h,e_quote2                ; «отсутствуют "»
                    call error
                    jmp @done
@ok:                call gch
                    push h
                    call keepch
                    pop b
                    jmp @loop2
@done:              call gch
                    lxi h,'"'
                    push h
                    call keepch
                    pop b
                    jmp @next
@not_quote2:        cpi '\''
                    jnz @not_quote1
                    lxi h,'\''
                    push h
                    call keepch
                    pop b
                    call gch
@loop3:             lhld lptr
                    mov a,m
                    cpi '\''
                    jz @done2
                    ora a
                    jnz @ok2
                    lxi h,e_quote1                ; «отсутствует '»
                    call error
                    jmp @done2
@ok2:               call gch
                    push h
                    call keepch
                    pop b
                    jmp @loop3
@done2:             call gch
                    lxi h,'\''
                    push h
                    call keepch
                    pop b
                    jmp @next
@not_quote1:        cpi '/'                       ; /* */
                    jnz @else
                    inx h
                    mov a,m
                    cpi '*'
                    jnz @else
                    call inchar
                    call inchar
@loop4:             lhld lptr
                    mov a,m
                    cpi '*'
                    inx h
                    jnz @skip
                    mov a,m
                    cpi '/'
                    jz @is_slash
@skip:              dcx h
                    mov a,m
                    ora a
                    push psw
                    cz inline
                    pop psw
                    cnz inchar
                    lda eof
                    ora a
                    jz @loop4
@is_slash:          call inchar
                    call inchar
                    jmp @next
@else:              lhld lptr
                    mov a,m
                    call an
                    jz @skip5
                    lxi h,14                      ; k = 1
                    dad sp
                    mvi m,1
                    inx h
                    mvi m,0
@loop5:             lhld lptr
                    mov a,m
                    call an
                    jz @skip3
                    lxi h,14                      ; A = k
                    dad sp
                    mov a,m
                    cpi 9
                    jz @skip2
                    mov e,a
                    inx h
                    mov d,m
                    inx d
                    mov m,d
                    dcx h
                    mov m,e
                    dcx d
                    lxi h,2                       ; &sname
                    dad sp
                    dad d
                    xchg
                    lhld lptr
                    mov a,m
                    stax d
@skip2:             call gch                      ; длиннее 8 символов - отбросить
                    jmp @loop5
@skip3:             lxi h,14                      ; DE = k
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    lxi h,2                       ; &sname
                    dad sp
                    dad d
                    mvi m,0
                    dcx d
                    lxi h,2                       ; &sname
                    dad sp
                    mov m,e
                    push h
                    call findmac
                    pop b
                    pop b
                    push h
                    mov a,h
                    ora l
                    jz @skip4
@loop6:             pop h                         ; подставить тело #DEFINE
                    inx h
                    push h
                    dcx h
                    mov a,m
                    ora a
                    jz @next
                    mov l,a
                    mvi h,0
                    push h
                    call keepch
                    pop b
                    jmp @loop6
@skip4:             lxi h,3                       ; обычное имя: без байта длины
                    dad sp
@loop7:             mov a,m
                    ora a
                    jz @next
                    push h
                    mov l,a
                    mvi h,0
                    push h
                    call keepch
                    pop b
                    pop h
                    inx h
                    jmp @loop7
@skip5:             call gch
                    push h
                    call keepch
                    pop b
                    jmp @next
@skip6:             lxi h,0
                    push h
                    call keepch
                    pop h
                    lhld mptr
                    lxi d,mline_end
                    call cmp_hl_de
                    jnz @ok3
                    lxi h,e_line_long             ; «строка слишком длинная»
                    call error
@ok3:               lxi h,mline                   ; обработанная строка - на место исходной
                    shld mptr
                    lxi h,line
                    shld lptr
                    inx h
                    shld lptr_next
                    lhld lptr
                    xchg
                    lhld mptr
@loop8:             mov a,m
                    stax d
                    inx h
                    inx d
                    ora a
                    jnz @loop8
@exit:              lxi h,16                      ; освободить стек
                    dad sp
                    sphl
                    ret

;-----------------------------------------------------------------------------
; Сравнить HL и DE
;-----------------------------------------------------------------------------
cmp_hl_de:          mov a,h
                    cmp d
                    rnz
                    mov a,l
                    cmp e
                    ret

;-----------------------------------------------------------------------------
; Очистить строку
; Small-C: kill.
;-----------------------------------------------------------------------------
kill:               lxi h,line
                    shld lptr
                    xra a
                    mov m,a
                    inx h
                    mov m,a
                    shld lptr_next
                    ret

;-----------------------------------------------------------------------------
; Символ в строку препроцессора
; Small-C: keepch(c).
;-----------------------------------------------------------------------------
keepch:             lxi h,2                       ; A = c
                    dad sp
                    mov a,m
                    mov b,a
                    lhld mptr
                    mov m,a
                    inx h
                    lxi d,mline_end+1
                    call cmp_hl_de
                    jz @skip
                    shld mptr
@skip:              mov l,b
                    mvi h,0
                    ret

;=============================================================================
; Сообщения и вывод
;=============================================================================

;-----------------------------------------------------------------------------
; «Должна быть переменная»
; Small-C: needlval.
;-----------------------------------------------------------------------------
needlval:           lxi h,e_lvalue                ; «должна быть переменная»
                    jmp error

;-----------------------------------------------------------------------------
; «Уже определено», и имя
; Small-C: multidef(sname).
;-----------------------------------------------------------------------------
multidef:           lxi h,e_defined               ; «уже определено»
                    call error
                    mvi c,';'
                    call outbyte
                    lxi h,2                       ; DE = sname
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    push d
                    call outstr
                    pop b
                    jmp nl

;-----------------------------------------------------------------------------
; «Недопустимый символ в имени»
; Small-C: illname.
;-----------------------------------------------------------------------------
illname:            lxi h,e_symbol                ; «недопустимый символ в имени»
                    call error
                    jmp junk

;-----------------------------------------------------------------------------
; Напечатать строку, место ошибки и сообщение HL
; Small-C: error. Всё уходит в ассемблер комментариями.
;-----------------------------------------------------------------------------
error:              push h
                    mvi c,';'
                    call outbyte
                    lxi h,line
                    push h
                    call outstr
                    pop b
                    call nl
                    mvi c,';'
                    call outbyte
                    lhld lptr
                    lxi d,line
@loop:              call cmp_hl_de                ; черта до места ошибки
                    jz @skip
                    push h
                    push d
                    mvi c,'-'
                    call outbyte
                    pop d
                    pop h
                    inx d
                    jmp @loop
@skip:              mvi c,'^'
                    call outbyte
                    call nl
                    mvi c,';'
                    call outbyte
                    call outstr
                    pop d
                    call nl
                    lxi h,as_errors               ; общий с ассемблером счётчик ошибок
                    mov a,m
                    inr a
                    daa
                    mov m,a
                    ret

;-----------------------------------------------------------------------------
; Вывести строку HL до нуля
;-----------------------------------------------------------------------------
outs:               mov a,m
                    ora a
                    rz
                    mov c,a
                    call outbyte
                    inx h
                    jmp outs

;-----------------------------------------------------------------------------
; Вывести число со знаком
; Small-C: outdec(number).
;-----------------------------------------------------------------------------
outdec:             lxi h,2                       ; DE = number
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    xchg
                    mov a,h
                    ora a
                    jp @skip
                    mvi c,'-'
                    call outbyte
                    mov a,h
                    cma
                    mov h,a
                    mov a,l
                    cma
                    mov l,a
                    inx h
@skip:              lxi b,16*256                  ; перевод в двоично-десятичный вид
                    lxi d,0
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
                    call outhex
                    mov a,d
                    call outhex
                    mov a,e
                    call outhex
                    mov a,b
                    ora a
                    rnz
                    mvi c,'0'                     ; число 0

;-----------------------------------------------------------------------------
; Вывести символ C, табуляцию - пробелами
; Small-C: outbyte. Позиции табуляции - столбцы 12, 20 и дальше через 16.
;-----------------------------------------------------------------------------
outbyte:            mov a,c
                    cpi tab
                    jnz @not_tab
                    lda out_col
                    sui 0Ch
                    jm @else
                    sui 8
                    jm @else
@loop:              sui 10h
                    jp @loop
@else:              mov b,a
                    mvi c,' '
@loop2:             push b
                    call outbyte
                    pop b
                    inr b
                    jnz @loop2
                    ret
@not_tab:           push h
                    push d
                    push b
                    lxi h,out_col
                    inr m
                    mov a,c
                    cpi cr
                    jnz @not_cr
                    mvi m,0
                    mvi c,cr
@not_cr:            call outc
                    pop b
                    pop d
                    pop h
                    ret

;-----------------------------------------------------------------------------
; Две цифры A без ведущих нулей
; B - сколько цифр уже выведено.
;-----------------------------------------------------------------------------
outhex:             push psw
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
                    jmp outbyte

;-----------------------------------------------------------------------------
; Вывести имя
; Small-C: outstr(ptr). Байт длины в начале имени пропускается.
;-----------------------------------------------------------------------------
outstr:             lxi h,2                       ; DE = ptr
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    xchg
                    mov a,m
                    cpi ' '
                    jnc outs
                    inx h
                    jmp outs

;-----------------------------------------------------------------------------
; Вывести метку Cn
; Small-C: printlabel(label), там метки начинаются с «cc».
;-----------------------------------------------------------------------------
printlabel:         mvi c,'C'
                    call outbyte
                    lxi h,2                       ; DE = label
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    push d
                    call outdec
                    pop b
                    ret

;-----------------------------------------------------------------------------
; Конец строки: отдать её ассемблеру
; Small-C: nl.
;-----------------------------------------------------------------------------
nl:                 mvi c,cr
                    jmp outbyte

;-----------------------------------------------------------------------------
; Условие в скобках и переход, если оно ложно
; Small-C: test(label).
;-----------------------------------------------------------------------------
test:               lxi h,s_lpar                  ; «(»
                    push h
                    call needbrack
                    pop d
                    call expression
                    lxi h,s_rpar                  ; «)»
                    push h
                    call needbrack
                    pop d
                    lxi h,2                       ; DE = label
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    push d
                    call testjump
                    pop d
                    ret

;-----------------------------------------------------------------------------
; Записать HL в lval
; Small-C: store(lval).
;-----------------------------------------------------------------------------
store:              lxi h,2                       ; DE = lval[0]
                    call load_lval
                    inx h
                    mov c,m
                    inx h
                    mov b,m
                    mov a,b
                    ora c
                    jnz @skip
                    push d
                    call putmem
                    pop d
                    ret
@skip:              push b
                    call putstk
                    pop b
                    ret

;-----------------------------------------------------------------------------
; Загрузить значение lval в HL
; Small-C: rvalue(lval).
;-----------------------------------------------------------------------------
rvalue:             lxi h,2                       ; DE = lval[0]
                    call load_lval
                    inx h
                    mov c,m
                    inx h
                    mov b,m
                    mov a,d
                    ora e
                    jz @else
                    mov a,b
                    ora c
                    jnz @else
                    push d
                    call getmem
                    pop d
                    ret
@else:              push b
                    call indirect
                    pop b
                    ret

;-----------------------------------------------------------------------------
; DE = lval[0], HL - на его старшем байте
; Вход: HL - смещение аргумента lval на стеке вызвавшего.
;-----------------------------------------------------------------------------
load_lval:          inx h
                    inx h
                    dad sp
                    mov e,m
                    inx h
                    mov d,m
                    xchg
                    mov e,m
                    inx h
                    mov d,m
                    ret

;-----------------------------------------------------------------------------
; HL = следующий байт исходного текста
; Нулевой байт читается как пробел.
;-----------------------------------------------------------------------------
getch:              lhld text_pos
                    mov a,m
                    ora a
                    jnz @skip
                    mvi a,' '
@skip:              inx h
                    shld text_pos
                    mov l,a
                    mvi h,0
                    ret

;-----------------------------------------------------------------------------
; HL = HL * 15
;-----------------------------------------------------------------------------
mul15:              mvi a,4
                    push h
                    lxi h,0
@loop:              pop b
                    dad b
                    push b
                    xthl
                    dad h
                    xthl
                    dcr a
                    jnz @loop
                    pop b
                    ret

;=============================================================================
; Конец программы
;=============================================================================

;-----------------------------------------------------------------------------
; GETCHAR и PUTCHAR, если они использованы
;-----------------------------------------------------------------------------
dumplib:            lxi h,s_getchar               ; «GETCHAR»
                    push h
                    call findglb
                    pop d
                    mov a,h
                    ora l
                    jz @skip
                    lxi h,t_getchar
                    push h
                    call outstr
                    pop d
@skip:              lxi h,s_putchar               ; «PUTCHAR»
                    push h
                    call findglb
                    pop d
                    mov a,h
                    ora l
                    jz dumplits
                    lxi h,t_putchar
                    push h
                    call outstr
                    pop d

;-----------------------------------------------------------------------------
; Строковые константы, по 4 в DB
; Small-C: dumplits.
;-----------------------------------------------------------------------------
dumplits:           lhld litptr
                    mov a,h
                    ora l
                    rz
                    lxi h,0
                    push h
                    call printlabel
                    pop b
                    mvi c,':'
                    call outbyte
                    lxi h,0
                    shld str1
@loop:              lhld litptr
                    xchg
                    lhld str1
                    call cmp_hl_de
                    rnc
                    lxi h,t_db
                    push h
                    call outstr
                    pop d
                    lxi h,4                       ; по 4 байта в строке
                    shld str2
@loop2:             lhld str2
                    dcx h
                    shld str2
                    inx h
                    mov a,h
                    ora l
                    jz @loop
                    lhld str1
                    inx h
                    shld str1
                    dcx h
                    xchg
                    lhld litq
                    dad d
                    mov l,m
                    mvi h,0
                    mov a,l
                    call an                       ; буквы и цифры - в апострофах
                    jz @skip
                    push h
                    mvi c,'\''
                    call outbyte
                    pop h
                    mov c,l
                    call outbyte
                    mvi c,'\''
                    call outbyte
                    jmp @done
@skip:              push h
                    call outdec
                    pop b
@done:              lhld str2
                    mov a,h
                    ora l
                    jz @skip2
                    lhld litptr
                    xchg
                    lhld str1
                    call cmp_hl_de
                    jc @skip3
@skip2:             call nl
                    jmp @loop
@skip3:             mvi c,','
                    call outbyte
                    jmp @loop2

;-----------------------------------------------------------------------------
; Глобальные переменные: имя: DS размер
; Small-C: dumpglbs.
;-----------------------------------------------------------------------------
dumpglbs:           lhld glbptr
                    xchg
                    lhld glb_start
                    call cmp_hl_de
                    rnc
                    lxi d,sym_ident
                    dad d
                    mov a,m                       ; функции пропустить
                    cpi id_function
                    jz @is_function
                    lhld glb_start
                    push h
                    call outstr
                    pop b
                    mvi c,':'
                    call outbyte
                    lxi h,t_ds
                    push h
                    call outstr
                    pop b
                    lhld glb_start
                    lxi d,sym_offset+1
                    dad d
                    mov d,m
                    dcx h
                    mov e,m
                    xchg
                    shld str1
                    xchg
                    dcx h
                    dcx h
                    mov a,m
                    cpi ty_int
                    jz @is_int
                    dcx h
                    mov a,m
                    cpi id_pointer
                    jnz @not_pointer
@is_int:            lhld str1                     ; INT и указатели - по 2 байта
                    dad h
                    shld str1
@not_pointer:       lhld str1
                    push h
                    call outdec
                    pop d
                    call nl
@is_function:       lhld glb_start
                    lxi d,sym_size
                    dad d
                    shld glb_start
                    jmp dumpglbs

;-----------------------------------------------------------------------------
; Слова языка
;-----------------------------------------------------------------------------
s_char:             db "CHAR",0
s_int:              db "INT",0
s_asm:              db "#ASM",0
s_define:           db "#DEFINE",0
s_endasm:           db "#ENDASM",0
s_while:            db "WHILE",0
s_return:           db "RETURN",0
s_break:            db "BREAK",0
s_continue:         db "CONTINUE",0
s_if:               db "IF",0
s_else:             db "ELSE",0
s_lpar:             db "(",0
s_rpar:             db ")",0
s_comma:            db ",",0
s_star:             db "*",0
s_lbracket:         db "[",0
s_rbracket:         db "]",0
s_begin:            db "[[",0
s_end:              db "]]",0
s_semicolon:        db ";",0
s_assign:           db "=",0
s_or:               db "!",0
s_xor:              db "^",0
s_and:              db "&",0
s_eq:               db "==",0
s_ne:               db "!=",0
s_le:               db "<=",0
s_ge:               db ">=",0
s_lt:               db "<",0
s_shl:              db "<<",0
s_gt:               db ">",0
s_shr:              db ">>",0
s_plus:             db "+",0
s_minus:            db "-",0
s_mul:              db "*",0
s_div:              db "/",0
s_mod:              db "%",0
s_inc:              db "++",0
s_dec:              db "--",0
s_quote1:           db "'",0
s_quote2:           db "\"",0

;-----------------------------------------------------------------------------
; Библиотечные функции: имена с длиной и тексты
;-----------------------------------------------------------------------------
s_getchar:          db 7
                    db "GETCHAR",0
s_putchar:          db 7
                    db "PUTCHAR",0
t_db:               db " \tDB  ",0
t_getchar:          db "GETCHAR:\tCALL\t0F803H\r"
                    db "\tMOV\tL,A\r"
                    db "\tMVI\tH,0\r"
                    db "\tRET\r",0
t_putchar:          db "PUTCHAR:\tMOV\tC,L\r"
                    db "\tJMP\t0F809H\r",0
t_ds:               db " \tDS\t",0
t_lxi_sp:           db "\r"
                    db "\tLXI\tSP,",0
t_call_main:        db "\r"
                    db "\tCALL\tMAIN\r"
                    db "\tJMP\t0F800H\r",0

;-----------------------------------------------------------------------------
; Сообщения, в КОИ-7
;-----------------------------------------------------------------------------
e_no_memory:        db "\r\n"
                    db "translqciq newozmovna-malo ozu",0 ; трансляция невозможна-мало озу
e_decl_place:       db "INT i CHAR dolvny bytx w na~ale funkcii",0 ; INT и CHAR должны быть в начале функции

;-----------------------------------------------------------------------------
; Настройки: их меняет setup
;-----------------------------------------------------------------------------
opt_text:           db 1                          ; исходный текст в листинге
opt_text_start:     dw text_start                 ; начало исходного текста
opt_code_size:      dw 2048                       ; объём программы
opt_globals:        dw 30                         ; глобальных имён
opt_locals:         dw 30                         ; локальных имён
opt_macro_size:     dw 160                        ; объём тел #DEFINE
opt_macros:         dw 20                         ; число #DEFINE
opt_loops:          dw 10                         ; число циклов
opt_literals:       dw 200                        ; объём строковых констант
opt_ram_top:        dw 0E600h                     ; верхняя граница ОЗУ

;-----------------------------------------------------------------------------
; Переменные компилятора: имена - в defs.asm
; В файле здесь мусор: строки «BEST-C  COMPILER»
;-----------------------------------------------------------------------------
cc_vars:            db 0,0,0,0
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
                    db 0,0,0,0,0,0

;-----------------------------------------------------------------------------
; Сообщения об ошибках
;-----------------------------------------------------------------------------
e_function:         db "neprawilxnoe opisanie funkcii",0 ; неправильное описание функции
e_open_paren:       db "otsutstwuet otkrywa`{aq skobka",0 ; отсутствует открываюшая скобка
e_arg_name:         db "neprawilxnoe imq argumenta",0 ; неправильное имя аргумента
e_comma:            db "otsutstwuet ,",0          ; отсутствует ,
e_arg_count:        db "o{ibo~noe ~islo argumentow",0 ; ошибочное число аргументов
e_no_arg:           db "otsutstwuet imq argumenta",0 ; отсутствует имя аргумента
e_address:          db "neprawilxnyj adres",0     ; неправильный адрес
e_type:             db "nesootwetstwuet tip peremennoj",0 ; несоответствует тип переменной
e_expression:       db "neprawilxnoe wyravenie",0 ; неправильное выражение
e_globals_full:     db "tablica globalxnyh imen perepolnena",0 ; таблица глобальных имен переполнена
e_locals_full:      db "tablica lokalxnyh imen perepolnena",0 ; таблица локальных имен переполнена
e_macros_full:      db "makro-tablica imen perepolnena",0 ; макро-таблица имен переполнена
e_macro_text_full:  db "makro-tablica tel perepolnena",0 ; макро-таблица тел переполнена
e_loops_full:       db "sli{kom mnogo ciklow",0   ; слишком много циклов
e_no_loop:          db "aktiwnyh ciklow net",0    ; активных циклов нет
e_literals_full:    db "stro~nyj bufer perepolnen",0 ; строчный буфер переполнен
e_constant:         db "dolvna bytx konstanta",0  ; должна быть константа
e_negative:         db "otricatelxnoe zna~enie nedopustimo",0 ; отрицательное значение недопустимо
e_semicolon:        db "otsutstwuet ;",0          ; отсутствует ;
e_bracket:          db "otsutstwu`t skobki",0     ; отсутствуют скобки
e_quote2:           db "otsutstwu`t \"",0         ; отсутствуют "
e_quote1:           db "otsutstwuet '",0          ; отсутствует '
e_line_long:        db "stroka sli{kom dlinnaq",0 ; строка слишком длинная
e_lvalue:           db "dolvna bytx peremennaq",0 ; должна быть переменная
e_defined:          db "uve opredeleno",0         ; уже определено
e_symbol:           db "nedopustimyj simwol w imeni",0 ; недопустимый символ в имени
