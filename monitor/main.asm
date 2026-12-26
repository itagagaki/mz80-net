        include "definitions.asm"

        .org $0000

; ==========================================
; SP-1002 compatible monitor call jump table
; ==========================================
MONITOR:
        JP      COLD_START      ; $0000: Cold start
JP_GETL:
        JP      GETL            ; $0003: Get line into buffer (DE=buffer start)
JP_LETNL:
        JP      LETNL           ; $0006: Line feed
JP_NL:
        JP      NL              ; $0009: Conditional line feed
JP_PRNTS:
        JP      PRNTS           ; $000C: Output space
JP_PRNTT:
        JP      PRNTT           ; $000F: Output tab
JP_PRNT:
        JP      PRNT            ; $0012: Output 1 character (A=ASCII)
JP_MSG:
        JP      MSG             ; $0015: Output string (DE=first, $0D terminated)
JP_MSGX:
        JP      MSGX            ; $0018: Output string (ignore control codes)
JP_GETKY:
        JP      GETKY           ; $001B: Get key from keyboard
JP_BRKEY:
        JP      BRKEY           ; $001E: Check if BREAK key is pressed

; ==========================================
; Cold start
; ==========================================
COLD_START:
        di
        ld      sp, $10F0
        ld      a, CURSOR_CODE
        ld      (FLSDT), a
        call    CLS             ; Clear screen & initialize cursor (0,0)
        ld      de, BANNER_MSG
        call    MSG             ; Display banner
CMD_LOOP:
        ld      a, '*'          ; Print prompt '*'
        call    PRNT
        ld      de, BUFFER
        call    GETL            ; Wait for user input + echo
        ;call    MSG             ; Echo the input line back to the user
        jr      CMD_LOOP        ; Next prompt (command parser comes next!)

BANNER_MSG:
        .db     "**  MONITOR MZ80.NET-1002  **", $0D

BIT_TABLE:
        .db     $01, $02, $04, $08, $10, $20, $40, $80

TEST_MSG:
        .db     "CGROM TEST: ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789!?.,:;'", $22, "()[]<>@-+=*/\%&#$"
        .db     $D0, $D1, $D2, $D3, $D4, $D5, $D6, $D7, $D8, $D9, $DA, $DB, $DC, $DD, $DE, $DF
        .db     $0D

        include "screen.asm"
        include "keyboard.asm"
