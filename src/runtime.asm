;=============================================================================
; ТЕКСТЫ, ИЗ КОТОРЫХ СОСТАВЛЯЕТСЯ ПРОГРАММА
;=============================================================================

;-----------------------------------------------------------------------------
; Команды
;-----------------------------------------------------------------------------
t_lda:              db "\tLDA\t",0
t_char_loaded:      db "\r"
                    db "\tMOV\tL,A\r"
                    db "\tMVI\tH,0",0
t_lhld:             db "\tLHLD\t",0
t_lxi_h:            db "\tLXI\tH,",0
t_dad_sp:           db "\r"
                    db "\tDAD\tSP",0
t_sta:              db "\tMOV\tA,L\r"
                    db "\tSTA\t",0
t_shld:             db "\tSHLD\t",0
t_store_char:       db "\tMOV\tA,L\r"
                    db "\tSTAX\tD",0
t_store_int:        db "\tMOV\tA,L\r"
                    db "\tSTAX\tD\r"
                    db "\tINX\tD\r"
                    db "\tMOV\tA,H\r"
                    db "\tSTAX\tD",0
t_load_char:        db "\tMOV\tL,M\r"
                    db "\tMVI\tH,0",0
t_load_int:         db "\tMOV\tA,M\r"
                    db "\tINX\tH\r"
                    db "\tMOV\tH,M\r"
                    db "\tMOV\tL,A",0
t_call:             db "\tCALL\t",0
t_call_hl:          db "\tLXI\tH,$+5\r"
                    db "\tXTHL\r"
                    db "\tPCHL",0
t_jmp:              db "\tJMP\t",0
t_jz:               db "\tMOV\tA,H\r"
                    db "\tORA\tL\r"
                    db "\tJZ\t",0
t_inx_sp:           db "\tINX\tSP",0
t_pop_b:            db "\tPOP\tB",0
t_dcx_sp:           db "\tDCX\tSP",0
t_push_b:           db "\tPUSH\tB",0
t_xchg_lxi:         db "\tXCHG\r"
                    db "\tLXI\tH,",0
t_set_sp:           db "\r"
                    db "\tDAD\tSP\r"
                    db "\tSPHL\r"
t_xchg:             db "\tXCHG",0
t_immed:            db "\tLXI\tH,",0
t_push_h:           db "\tPUSH\tH",0
t_pop_d:            db "\tPOP\tD",0
t_xthl:             db "\tXTHL",0
t_dad_h:            db "\tDAD\tH",0
t_ret:              db "\tRET",0
t_dad_d:            db "\tDAD\tD",0
t_sub:              db "\tMOV\tA,E\r"
                    db "\tSUB\tL\r"
                    db "\tMOV\tL,A\r"
                    db "\tMOV\tA,D\r"
                    db "\tSBB\tH\r"
                    db "\tMOV\tH,A",0
t_call_cc1:         db "\tCALL\tCC1",0
t_call_cc2:         db "\tCALL\tCC2",0
t_or:               db "\tMOV\tA,E\r"
                    db "\tORA\tL\r"
                    db "\tMOV\tL,A\r"
                    db "\tMOV\tA,D\r"
                    db "\tORA\tH\r"
                    db "\tMOV\tH,A",0
t_xor:              db "\tMOV\tA,E\r"
                    db "\tXRA\tL\r"
                    db "\tMOV\tL,A\r"
                    db "\tMOV\tA,D\r"
                    db "\tXRA\tH\r"
                    db "\tMOV\tH,A",0
t_and:              db "\tMOV\tA,E\r"
                    db "\tANA\tL\r"
                    db "\tMOV\tL,A\r"
                    db "\tMOV\tA,D\r"
                    db "\tANA\tH\r"
                    db "\tMOV\tH,A",0
t_call_cc3:         db "\tCALL\tCC3",0
t_call_cc4:         db "\tCALL\tCC4",0
t_neg:              db "\tMOV\tA,L\r"
                    db "\tCMA\r"
                    db "\tMOV\tL,A\r"
                    db "\tMOV\tA,H\r"
                    db "\tCMA\r"
                    db "\tMOV\tH,A\r"
                    db "\tINX\tH",0
t_inx_h:            db "\tINX\tH",0
t_dcx_h:            db "\tDCX\tH",0
t_call_cc5:         db "\tCALL\tCC5",0
t_call_cc6:         db "\tCALL\tCC6",0
t_call_cc7:         db "\tCALL\tCC7",0
t_call_cc8:         db "\tCALL\tCC8",0
t_call_cc9:         db "\tCALL\tCC9",0
t_call_cc10:        db "\tCALL\tCC10",0
t_call_cc11:        db "\tCALL\tCC11",0
t_call_cc12:        db "\tCALL\tCC12",0
t_call_cc13:        db "\tCALL\tCC13",0
t_call_cc14:        db "\tCALL\tCC14",0

;-----------------------------------------------------------------------------
; Библиотека времени выполнения: DE - левый операнд, HL - правый
;-----------------------------------------------------------------------------

; CC1: умножение
rt_mult:            db "CC1:\tMVI\tC,0\r"
                    db "\tCALL\tCC16\r"
                    db "\tXCHG\r"
                    db "\tCALL\tCC16\r"
                    db "\tPUSH\tB\r"
                    db "\tMOV\tB,H\r"
                    db "\tMOV\tC,L\r"
                    db "\tLXI\tH,0\r"
                    db "\tMOV\tA,C\r"
                    db "\tRRC\r"
                    db "\tJNC\t$+4\r"
                    db "\tDAD\tD\r"
                    db "\tXCHG\r"
                    db "\tDAD\tH\r"
                    db "\tXCHG\r"
                    db "\tORA\tA\r"
                    db "\tMOV\tA,B\r"
                    db "\tRAR\r"
                    db "\tMOV\tB,A\r"
                    db "\tMOV\tA,C\r"
                    db "\tRAR\r"
                    db "\tMOV\tC,A\r"
                    db "\tORA\tB\r"
                    db "\tJNZ\t$-17\r"
                    db "\tPOP\tPSW\r"
                    db "\tRP\r"
                    db "\tJMP\tCC16+12",0

; CC2: деление, HL - частное, DE - остаток (без знака делимого)
rt_div:             db "CC2:\tMVI\tC,0\r"
                    db "\tCALL\tCC16\r"
                    db "\tXCHG\r"
                    db "\tCALL\tCC16\r"
                    db "\tPUSH\tB\r"
                    db "\tLXI\tB,1\r"
                    db "\tXCHG\r"
                    db "\tPUSH\tH\r"
                    db "\tDAD\tH\r"
                    db "\tXCHG\r"
                    db "\tCALL\tCC15\r"
                    db "\tJC\t$+15\r"
                    db "\tXCHG\r"
                    db "\tPOP\tH\r"
                    db "\tMOV\tA,C\r"
                    db "\tADD\tA\r"
                    db "\tMOV\tC,A\r"
                    db "\tMOV\tA,B\r"
                    db "\tADC\tA\r"
                    db "\tMOV\tB,A\r"
                    db "\tDAD\tH\r"
                    db "\tJMP\t$-18\r"
                    db "\tPOP\tD\r"
                    db "\tPUSH\tB\r"
                    db "\tMOV\tB,D\r"
                    db "\tMOV\tC,E\r"
                    db "\tLXI\tD,0\r"
                    db "\tMOV\tA,L\r"
                    db "\tSUB\tC\r"
                    db "\tMOV\tL,A\r"
                    db "\tMOV\tA,H\r"
                    db "\tSBB\tB\r"
                    db "\tMOV\tH,A\r"
                    db "\tJC\t$+11\r"
                    db "\tXTHL\r"
                    db "\tXCHG\r"
                    db "\tDAD\tD\r"
                    db "\tXCHG\r"
                    db "\tXTHL\r"
                    db "\tJMP\t$+4\r"
                    db "\tDAD\tB\r"
                    db "\tXTHL\r"
                    db "\tORA\tA\r"
                    db "\tMOV\tA,B\r"
                    db "\tRAR\r"
                    db "\tMOV\tB,A\r"
                    db "\tMOV\tA,C\r"
                    db "\tRAR\r"
                    db "\tMOV\tC,A\r"
                    db "\tORA\tA\r"
                    db "\tMOV\tA,H\r"
                    db "\tRAR\r"
                    db "\tMOV\tH,A\r"
                    db "\tMOV\tA,L\r"
                    db "\tRAR\r"
                    db "\tMOV\tL,A\r"
                    db "\tXTHL\r"
                    db "\tJNC\t$-34\r"
                    db "\tPOP\tB\r"
                    db "\tXCHG\r"
                    db "\tPOP\tPSW\r"
                    db "\tRP\r"
                    db "\tJMP\tCC16+12",0

; CC3: сдвиг вправо, логический
rt_asr:             db "CC3:\tXCHG\r"
                    db "\tMOV\tA,D\r"
                    db "\tORA\tA\r"
                    db "\tJNZ\t$+22\r"
                    db "\tMOV\tA,E\r"
                    db "\tCPI\t16\r"
                    db "\tJNC\t$+16\r"
                    db "\tORA\tA\r"
                    db "\tRZ\r"
                    db "\tXRA\tA\r"
                    db "\tMOV\tA,H\r"
                    db "\tRAR\r"
                    db "\tMOV\tH,A\r"
                    db "\tMOV\tA,L\r"
                    db "\tRAR\r"
                    db "\tMOV\tL,A\r"
                    db "\tDCR\tE\r"
                    db "\tJMP\t$-9\r"
                    db "\tLXI\tH,0\r"
                    db "\tRET",0

; CC4: сдвиг влево
rt_asl:             db "CC4:\tXCHG\r"
                    db "\tMOV\tA,D\r"
                    db "\tORA\tA\r"
                    db "\tJNZ\t$+16\r"
                    db "\tMOV\tA,E\r"
                    db "\tCPI\t16\r"
                    db "\tJNC\t$+10\r"
                    db "\tORA\tA\r"
                    db "\tRZ\r"
                    db "\tDAD\tH\r"
                    db "\tDCR\tA\r"
                    db "\tJMP\t$-3\r"
                    db "\tLXI\tH,0\r"
                    db "\tRET",0

; CC5: равно
rt_eq:              db "CC5:\tCALL\tCC15\r"
                    db "\tLXI\tH,0\r"
                    db "\tRNZ\r"
                    db "\tINX\tH\r"
                    db "\tRET",0

; CC6: не равно
rt_ne:              db "CC6:\tCALL\tCC15\r"
                    db "\tLXI\tH,0\r"
                    db "\tRZ\r"
                    db "\tINX\tH\r"
                    db "\tRET",0

; CC7: меньше, со знаком; дальше - CC11
rt_lt:              db "CC7:\tLXI\tB,8000H\r"
                    db "\tDAD\tB\r"
                    db "\tXCHG\r"
                    db "\tDAD\tB\r"
                    db "\tXCHG\r"

; CC11: меньше, без знака
rt_ult:             db "CC11:\tCALL\tCC15\r"
                    db "\tLXI\tH,0\r"
                    db "\tRC\r"
                    db "\tRZ\r"
                    db "\tINX\tH\r"
                    db "\tRET",0

; CC8: меньше или равно, со знаком; дальше - CC12
rt_le:              db "CC8:\tLXI\tB,8000H\r"
                    db "\tDAD\tB\r"
                    db "\tXCHG\r"
                    db "\tDAD\tB\r"
                    db "\tXCHG\r"

; CC12: меньше или равно, без знака
rt_ule:             db "CC12:\tCALL\tCC15\r"
                    db "\tLXI\tH,0\r"
                    db "\tRC\r"
                    db "\tINX\tH\r"
                    db "\tRET",0

; CC9: больше, со знаком; дальше - CC13
rt_gt:              db "CC9:\tLXI\tB,8000H\r"
                    db "\tDAD\tB\r"
                    db "\tXCHG\r"
                    db "\tDAD\tB\r"
                    db "\tXCHG\r"

; CC13: больше, без знака
rt_ugt:             db "CC13:\tCALL\tCC15\r"
                    db "\tLXI\tH,0\r"
                    db "\tRNC\r"
                    db "\tINX\tH\r"
                    db "\tRET",0

; CC10: больше или равно, со знаком; дальше - CC14
rt_ge:              db "CC10:\tLXI\tB,8000H\r"
                    db "\tDAD\tB\r"
                    db "\tXCHG\r"
                    db "\tDAD\tB\r"
                    db "\tXCHG\r"

; CC14: больше или равно, без знака
rt_uge:             db "CC14:\tCALL\tCC15\r"
                    db "\tLXI\tH,1\r"
                    db "\tRC\r"
                    db "\tRZ\r"
                    db "\tDCX\tH\r"
                    db "\tRET",0

; CC15: сравнить HL и DE
rt_cmp:             db "CC15:\tMOV\tA,H\r"
                    db "\tCMP\tD\r"
                    db "\tRNZ\r"
                    db "\tMOV\tA,L\r"
                    db "\tCMP\tE\r"
                    db "\tRET",0

; CC16: HL = |HL|, смена знака - в бите 7 регистра C; HL = 0 - сразу выйти из CC1 или CC2 с нулём
rt_sign:            db "CC16:\tMOV\tA,H\r"
                    db "\tORA\tL\r"
                    db "\tJNZ\t$+7\r"
                    db "\tPOP\tD\r"
                    db "\tMOV\tD,H\r"
                    db "\tMOV\tE,L\r"
                    db "\tRET\r"
                    db "\tMOV\tA,H\r"
                    db "\tORA\tA\r"
                    db "\tRP\r"
                    db "\tMOV\tA,H\r"
                    db "\tCMA\r"
                    db "\tMOV\tH,A\r"
                    db "\tMOV\tA,L\r"
                    db "\tCMA\r"
                    db "\tMOV\tL,A\r"
                    db "\tINX\tH\r"
                    db "\tMOV\tA,C\r"
                    db "\tXRI\t80H\r"
                    db "\tMOV\tC,A\r"
                    db "\tRET",0
