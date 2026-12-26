;=============================================================================
; ИМЕНА: Монитор, рабочие области, постоянные
;=============================================================================

;-----------------------------------------------------------------------------
; Подпрограммы Монитора
;-----------------------------------------------------------------------------
mon_start           equ 0F800h       ; запуск; по адресу F801h - адрес перехода
mon_getc            equ 0F803h       ; A = символ с клавиатуры
mon_tape_in         equ 0F806h       ; A = байт с ленты; A=FFh - с поиском синхробайта
mon_putc            equ 0F809h       ; символ C на экран
mon_tape_out        equ 0F80Ch       ; байт C на ленту
mon_kbhit           equ 0F812h       ; A = 0 и Z, если клавиша не нажата
mon_puthex          equ 0F815h       ; A на экран в шестнадцатеричном виде
mon_puts            equ 0F818h       ; строка (HL) до нуля на экран
mon_screen_on       equ 0F82Dh       ; включить отображение
mon_warm            equ 0F86Ch       ; тёплый запуск: LXI SP,76CFh

;-----------------------------------------------------------------------------
; Клавиши и управляющие символы
;-----------------------------------------------------------------------------
key_left            equ 8
key_right           equ 18h
key_up              equ 19h
key_down            equ 1Ah
key_home            equ 0Ch          ; курсор в начало экрана
key_clear           equ 1Fh          ; СТР: очистить экран
key_ar2             equ 1Bh          ; АР2 - начало команды редактора
cr                  equ 0Dh          ; ВК, конец строки текста
lf                  equ 0Ah          ; ПС
tab                 equ 9
bell                equ 7            ; звонок

;-----------------------------------------------------------------------------
; Рабочая область редактора
;-----------------------------------------------------------------------------
ed_line             equ workspace+0  ; буфер текущей строки, 64 байта
ed_pattern          equ workspace+040h ; образец поиска, 64 байта
ed_mark_page        equ workspace+080h ; начало страницы до выбора блока
ed_load_mode        equ workspace+082h ; 0 - заменить, 1 - добавить, 0FFh - сверить
ed_old_len          equ workspace+083h ; длина строки в тексте
ed_new_len          equ workspace+084h ; длина строки в ed_line
ed_col              equ workspace+085h ; столбец курсора
ed_row              equ workspace+086h ; строка курсора
ed_text_end         equ workspace+087h ; адрес байта 0FFh в конце текста
ed_page             equ workspace+089h ; начало страницы
ed_cur_line         equ workspace+08Bh ; начало текущей строки
ed_mark_line        equ workspace+08Dh ; начало блока
ed_insert_mode      equ workspace+08Fh ; не 0 - режим вставки
ed_delta            equ workspace+090h ; насколько новый кусок длиннее старого
ed_src              equ workspace+091h ; начало вставляемого куска
ed_src_end          equ workspace+093h ; его последний байт
ed_dst              equ workspace+095h ; конец заменяемого куска в тексте
ed_name             equ workspace+0C0h ; имя файла
ed_guard            equ workspace+0FFh ; 0FFh, записывается при запуске

;-----------------------------------------------------------------------------
; Рабочая область ассемблера (та же память)
;-----------------------------------------------------------------------------
as_active           equ workspace+0  ; компилятор уже запущен
as_errors           equ workspace+2  ; число ошибок, двоично-десятичное
as_pass             equ workspace+3  ; 1 - первый проход, 0 - второй
as_line_errors      equ workspace+4  ; ошибки в строке: 1, 2, 4, 8, 10h
as_pc               equ workspace+5  ; куда писать код
as_line_pc          equ workspace+7  ; адрес начала строки
as_op_class         equ workspace+9  ; вид операндов команды (cl_...)
as_value            equ workspace+00Ah ; значение операнда
as_value_hi         equ workspace+00Bh ; старший байт; у регистра - его код * 8
as_opcode           equ workspace+00Ch ; код операции
as_symbol_ptr       equ workspace+00Dh ; адрес значения метки этой строки
as_more             equ workspace+011h ; знак слагаемого; остаток DB в листинге
as_mode             equ workspace+012h ; вид трансляции минус 1
as_org_seen         equ workspace+013h ; ORG уже был
as_reloc            equ workspace+014h ; адрес программы минус место в памяти
as_line             equ workspace+016h ; строка на ассемблере, 64 байта
as_name             equ workspace+056h ; имя или цифры числа

;-----------------------------------------------------------------------------
; Переменные компилятора; cc_init обнуляет их до glb_start
;-----------------------------------------------------------------------------
eof                 equ cc_vars+0    ; исходный текст кончился
in_asm              equ cc_vars+1    ; внутри #ASM: препроцессор выключен
out_col             equ cc_vars+2    ; столбец вывода
use_mult            equ cc_vars+3    ; нужна CC1; здесь же setup читает число
use_div             equ cc_vars+4    ; CC2
use_asr             equ cc_vars+5    ; CC3
use_asl             equ cc_vars+6    ; CC4
use_eq              equ cc_vars+7    ; CC5
use_ne              equ cc_vars+8    ; CC6
use_lt              equ cc_vars+9    ; CC7
use_le              equ cc_vars+00Ah ; CC8
use_gt              equ cc_vars+00Bh ; CC9
use_ge              equ cc_vars+00Ch ; CC10
use_ult             equ cc_vars+00Dh ; CC11
use_ule             equ cc_vars+00Eh ; CC12
use_ugt             equ cc_vars+00Fh ; CC13
use_uge             equ cc_vars+010h ; CC14
use_cmp             equ cc_vars+011h ; CC15
text_pos            equ cc_vars+012h ; место в исходном тексте
argstk              equ cc_vars+014h ; размер аргументов, ещё не описанных
sp                  equ cc_vars+016h ; глубина стека создаваемой программы; указатель вопросов в setup
symtab_end          equ cc_vars+018h ; конец таблицы меток ассемблера
lptr                equ cc_vars+01Ah ; место в line
lastst              equ cc_vars+01Ch ; вид последнего оператора
lptr_next           equ cc_vars+01Dh ; lptr + 1
tmp                 equ cc_vars+01Fh ; временная ячейка
cptr                equ cc_vars+021h ; адрес записи таблицы имён
const_val           equ cc_vars+023h ; куда записать константу
find_end            equ cc_vars+025h ; конец таблицы при поиске
str1                equ cc_vars+027h ; временный указатель или счётчик
str2                equ cc_vars+029h ; временный указатель или счётчик
nxtlab              equ cc_vars+02Bh ; номер последней метки
mptr                equ cc_vars+02Dh ; место в mline
litptr              equ cc_vars+02Fh ; занято в буфере строк
decl_size           equ cc_vars+031h ; место под локальные переменные
minus               equ cc_vars+033h ; знак числа
glb_start           equ cc_vars+034h ; начало глобальных имён
glbptr              equ cc_vars+036h ; свободная запись
glb_end             equ cc_vars+038h ; последняя запись
loc_start           equ cc_vars+03Ah ; начало локальных имён
locptr              equ cc_vars+03Ch ; свободная запись
loc_end             equ cc_vars+03Eh ; последняя запись
mac_text_start      equ cc_vars+040h ; тела #DEFINE
mac_text_ptr        equ cc_vars+042h ; свободное место
mac_text_end        equ cc_vars+044h ; конец
mac_ptrs_start      equ cc_vars+046h ; адреса тел #DEFINE
mac_ptrs_ptr        equ cc_vars+048h ; свободное место
mac_ptrs_end        equ cc_vars+04Ah ; конец
mac_names_start     equ cc_vars+04Ch ; имена #DEFINE, по 10 байтов
mac_names_ptr       equ cc_vars+04Eh ; свободное место
wq                  equ cc_vars+050h ; циклы, по 6 байтов
wqptr               equ cc_vars+052h ; свободное место
wq_end              equ cc_vars+054h ; конец
litq                equ cc_vars+056h ; строковые константы
line                equ cc_vars+058h ; строка исходного текста, 64 байта
line_end            equ cc_vars+098h
mline               equ cc_vars+099h ; строка после препроцессора, 64 байта
mline_end           equ cc_vars+0D9h

;-----------------------------------------------------------------------------
; Запись таблицы имён компилятора: 15 байтов
;-----------------------------------------------------------------------------
sym_name            equ 0            ; длина и до 8 символов, в конце 0
sym_ident           equ 10           ; что это: id_...
sym_type            equ 11           ; ty_...
sym_storage         equ 12           ; 1 - глобальное, 2 - на стеке
sym_offset          equ 13           ; размер или место на стеке, 2 байта
sym_size            equ 15           ; размер записи

id_variable         equ 1            ; переменная
id_array            equ 2            ; массив
id_pointer          equ 3            ; указатель
id_function         equ 4            ; функция
ty_char             equ 1            ; CHAR
ty_int              equ 2            ; INT

;-----------------------------------------------------------------------------
; Виды операторов, lastst
;-----------------------------------------------------------------------------
st_if               equ 1            ; IF
st_while            equ 2            ; WHILE
st_return           equ 3            ; RETURN
st_break            equ 4            ; BREAK
st_continue         equ 5            ; CONTINUE
st_asm              equ 6            ; #ASM
st_expression       equ 7            ; выражение

;-----------------------------------------------------------------------------
; Виды операндов команд ассемблера, as_op_class
;-----------------------------------------------------------------------------
cl_none             equ 0            ; без операндов
cl_reg              equ 1            ; регистр в битах 0-2
cl_inr              equ 2            ; регистр в битах 3-5
cl_mov              equ 3            ; два регистра
cl_imm8             equ 4            ; байт
cl_mvi              equ 5            ; регистр и байт
cl_addr             equ 6            ; адрес
cl_pair             equ 7            ; пара B, D, H, SP
cl_push             equ 8            ; пара B, D, H, PSW
cl_stax             equ 9            ; пара B, D
cl_lxi              equ 10           ; пара и слово
cl_rst              equ 11           ; номер 0-7
cl_org              equ 12           ; ORG
cl_end              equ 13           ; END
cl_db               equ 14           ; DB
cl_dw               equ 15           ; DW
cl_ds               equ 16           ; DS
cl_equ              equ 17           ; EQU
