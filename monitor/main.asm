        .org $0000

; ==========================================
; SP-1002 compatible monitor call jump table
; ==========================================
MONITOR:
        JP COLD_START           ; $0000: Cold start
GETL:
        RET                     ; $0003: (Unimplemented stub)
        NOP
        NOP
LETNL:
        JP SCR_LETNL            ; $0006: Line feed
NL:
        JP SCR_NL               ; $0009: Conditional line feed
PRNTS:
        JP SCR_PRNTS            ; $000C: Output space
PRNTT:
        JP SCR_PRNTT            ; $000F: Output tab
PRNT:
        JP SCR_PRNT             ; $0012: Output 1 character (A=ASCII)
MSG:
        JP SCR_MSG              ; $0015: Output string (DE=first, $0D terminated)
MSGX:
        JP SCR_MSGX             ; $0018: Output string (ignore control codes)
GETKY:
        XOR A                   ; $001B: (Unimplemented stub)
        RET
        NOP
BRKEY:
        OR $FF                  ; $001E: (Unimplemented stub: Z=0)
        RET

; ==========================================
; Cold start
; ==========================================
COLD_START:
        DI
        LD SP, $10F0
        CALL SCR_CLEAR          ; Clear screen & initialize cursor (0,0)
        LD DE, BANNER_MSG
        CALL MSG                ; Display banner
        CALL LETNL
        LD DE, TEST_MSG
        CALL MSG                ; Display test message
        HALT                    ; Halt for testing (to be changed to command loop later)

BANNER_MSG:
        .db "**  MONITOR MZ80.NET-1002  **", $0D
TEST_MSG:
        .db "CGROM TEST: ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789!?.,:;'", $22, "()[]<>@-+=*/\%&#$"
        .db $D0, $D1, $D2, $D3, $D4, $D5,$D6, $D7, $D8, $D9, $DA, $DB, $DC, $DD, $DE, $DF
        .db $0D

        include "screen.asm"
