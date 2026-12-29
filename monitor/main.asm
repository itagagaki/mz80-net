        include "definitions.asm"

        .org $0000

; ==========================================
; SP-1002 compatible monitor call jump table
; ==========================================
JP_MSSTART:
        JP      MSTART          ; $0000: Cold start
JP_GETL:
        JP      GETL            ; $0003: Get line into buffer (DE=buffer start)
JP_LETNL:
        JP      LETNL           ; $0006: Line feed
JP_NL:
        JP      NL              ; $0009: Conditional line feed
JP_PRNTS:
        JP      PRNTS           ; $000C: Output a space
JP_PRNTT:
        JP      PRNTT           ; $000F: Output tab
JP_PRNT:
        JP      PRNT            ; $0012: Output 1 character (A=ASCII)
JP_MSG:
        JP      MSG             ; $0015: Output string; control codes are ignored (DE=first, $0D terminated)
JP_MSGX:
        JP      MSGX            ; $0018: Output string; control codes are processed (DE=first, $0D terminated)
JP_GETKY:
        JP      GETKY           ; $001B: Get key from keyboard
JP_BRKEY:
        JP      BRKEY           ; $001E: Check if BREAK key is pressed
JP_WRINF:
        RET                     ; $0021: Write information block to CMT (stub)
        NOP
        NOP
JP_WRDAT:
        RET                     ; $0024: Write data block to CMT (stub)
        NOP
        NOP
JP_RDINF:
        RET                     ; $0027: Read information block from CMT (stub)
        NOP
        NOP
JP_RDDAT:
        RET                     ; $002A: Read data block from CMT (stub)
        NOP
        NOP
JP_VERFY:
        RET                     ; $002D: Verify data on CMT (stub)
        NOP
        NOP
JP_RST30:
        RET                     ; $0030: RST 30H vector (stub)
        NOP
        NOP

; ==========================================
; IM1 vectror
; ==========================================
        .org $0038
        ei
        reti

        .org $0040
; ==========================================
; Cold start
; ==========================================
MSTART:
        di
        ld      sp, $10F0
        ld      hl, $1038
        ld      a, $C3
        ld      (hl), a
        inc     hl
        ld      a, $92
        ld      (hl), a
        inc     hl
        ld      a, $03
        ld      (hl), a

        ld      a, CURSOR_CODE
        ld      (FLSDT), a
        call    CLS             ; Clear screen & initialize cursor (0,0)
        ld      de, MSG_BANNER
        call    JP_MSG          ; Display banner
CMD_LOOP:
        ld      a, '*'          ; Print prompt '*'
        call    JP_PRNT
        ld      de, BUFFER
        call    JP_GETL         ; Wait for user input + echo
        call    SKIP_PROMPT
        ld      a, (de)
        cp      $0D
        jr      z, CMD_LOOP
        ld      hl, CMD_I_LOVE_ITAGAKI
        call    STRCMP
        jr      z, RUN_I_LOVE_ITAGAKI
        ld      hl, CMD_CG
        call    STRCMP
        jr      z, RUN_CG
        ld      de, MSG_UNDER_CONSTRUCTION
        call    JP_MSG
        jr      CMD_LOOP

RUN_I_LOVE_ITAGAKI:
        ld      de, MSG_THANK_YOU
        call    JP_MSG
        jr      CMD_LOOP

RUN_CG:
        push    de
        ld      d, 0
        ld      e, 24
        ld      c, 16
cg_dump_loop_row:
        call    CALC_CURSOR_ADDR
        call    CURSOR_OFF
        ld      b, 16
cg_dump_loop_col:
        ld      a, d
        ld      (hl), a
        add     a, $10
        ld      d, a
        inc     hl
        djnz    cg_dump_loop_col
        call    JP_LETNL
        inc     d
        dec     c
        jr      z, cg_dump_done
        ld      a, d
        ld      d, 0
        add     hl, de
        ld      d, a
        jr      cg_dump_loop_row
cg_dump_done:
        pop     de
        jr      CMD_LOOP

; ------------------------------------------------------------------------------
BIT_TABLE:
        .db     $01, $02, $04, $08, $10, $20, $40, $80

; ------------------------------------------------------------------------------
MSG_BANNER:
        .db     "**  MONITOR MZ80.NET-1002  **", $0D
MSG_UNDER_CONSTRUCTION:
        .db     "SORRY, UNDER CONSTRUCTION", $0D
MSG_THANK_YOU:
        .db     "THANK YOU!", $0D
CMD_I_LOVE_ITAGAKI:
        .db     "I LOVE ITAGAKI", $0D
CMD_CG:
        .db     "CG", $0D

; ------------------------------------------------------------------------------
SKIP_PROMPT:
        ; Skip prompt and leading spaces from the string at DE
        push    hl
        ex      de, hl
        ld      a, (hl)
        cp      '*'
        jr      nz, skip_leading
        inc     hl
skip_leading:
        ld      a, (hl)
        cp      ' '
        jr      nz, skip_done
        inc     hl
        jr      skip_leading
skip_done:
        ex      de, hl
        pop     hl
        ret

; ------------------------------------------------------------------------------
STRCMP:
        ; Compare strings at HL and DE
        ; Returns Z flag set if equal, NZ if not
        push    hl
        push    de
STRCMP_LOOP:
        ld      a, (hl)
        ex      de, hl
        ld      b, (hl)
        ex      de, hl
        cp      b
        jr      nz, STRCMP_NOT_EQUAL
        inc     hl
        inc     de
        cp      $0D
        jr      nz, STRCMP_LOOP
        pop     de
        pop     hl
        ret
STRCMP_NOT_EQUAL:
        pop     de
        pop     hl
        ret

; ------------------------------------------------------------------------------
        include "screen.asm"
        include "keyboard.asm"
