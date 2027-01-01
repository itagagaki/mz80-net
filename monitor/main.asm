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

        .org $0030
        jp      $1030           ; $0030: RST 30H vector (for user hook)

        .org $0038
        jp      $1038           ; $0038: RST 38H/IM1 vector (for timer interrupt)

JP_SNDON:
        ret                     ; $003B: Sound on (stub)
        nop
        nop
JP_SNDOFF:
        ret                     ; $003E: Sound off (stub)
        nop
        nop
JP_MELDY:
        ret                     ; $0041: Melody (stub)
        nop
        nop
JP_BEEP:
        ret                     ; $0044: Beep (stub)
        nop
        nop
JP_SNDTMR1:
        ret                     ; $0047: Sound timer 1 (stub)
        nop
        nop
JP_SNDTMR2:
        ret                     ; $004A: Sound timer 2 (stub)
        nop
        nop
JP_SNDTMR3:
        ret                     ; $004D: Sound timer 3 (stub)
        nop
        nop

        .org $0080
MSTART:
        di
        ld      sp, $10F0

        ld      hl, $1030
        ld      (hl), $c9       ; RET
        ld      hl, $1038
        ld      (hl), $c3       ; JP $0392
        inc     hl
        ld      (hl), $92
        inc     hl
        ld      (hl), $03

        ld      a, CURSOR_CODE
        ld      (FLSDT), a      ; Initialize cursor display character
        xor     a
        ld      (FLSST), a      ; Initialize cursor flash status
        ld      (LAST_KEY), a   ; Initialize previous key code for edge detection
        call    CLS             ; Clear screen & initialize cursor (0,0)
        ld      de, MSG_BANNER
        call    JP_MSG          ; Display banner
        call    JP_LETNL
CMD_LOOP:
        ld      a, '*'          ; Print prompt '*'
        call    JP_PRNT
        ld      de, BUFFER
        call    JP_GETL         ; Wait for user input + echo
        call    SKIP_PROMPT
        ld      a, (de)
        cp      $0D
        jr      z, CMD_LOOP
        cp      $1B
        jr      z, CMD_LOOP
        ld      hl, CMD_I_LOVE_ITAGAKI
        call    STRCMP
        jr      z, RUN_I_LOVE_ITAGAKI
        ld      hl, CMD_CG
        call    STRCMP
        jr      z, RUN_CG
        ld      de, MSG_UNDER_CONSTRUCTION
        call    JP_MSG
        call    JP_LETNL
        jr      CMD_LOOP

RUN_I_LOVE_ITAGAKI:
        ld      de, MSG_THANK_YOU
        call    JP_MSG
        call    JP_LETNL
        jr      CMD_LOOP

RUN_CG:
        push    de
        ld      d, 0
        ld      e, 24
        ld      c, 16
cg_dump_loop_row:
        call    CURSOR_OFF
        ld      hl, (FLPST)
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

; ==============================================================================
; Clock Interrupt Handler
; ==============================================================================
        .org    $0392
        ei
        reti

        .org    $03BA
; ==============================================================================
; SP-1002 Public Hex Print Routines ($038A / $03C3 / $0410 / $041F)
; ==============================================================================
;         .org    $03BA
; PRTHL:
;         ld      a, h
;         call    PRTHX
;         ld      a, l
;         call    PRTHX
;         ret

;         .org    $03C3
; PRTHX:
;         push    af
;         rrca
;         rrca
;         rrca
;         rrca
;         call    prthx_nibble
;         pop     af
; prthx_nibble:
;         and     $0F
;         add     a, $30
;         cp      $3A
;         jr      c, prthx_out
;         add     a, $07                  ; 'A'..'F' ($41..$46)
; prthx_out:
;         jp      PRNT                    ; Output via PRNT)

;         .org    $0410
; HLHEX:
;         ret

;         .org    $041F
; _2HEX:
;         ret


        .org    $0430
        ; free

        .org    $05A0
        ; public routines

        .org    $05B0
        ; free
        include "screen.asm"

; ==============================================================================
; SP-1002 Internal Entry ($0946): Control character output used by S-BASIC ($3CB6)
; Input: A = control code (e.g., $16 for CLS)
; Preserves BC, DE, HL
; ==============================================================================
        .org    $0946
        jp      PRNT

        .org    $0949
        ; free
        include "keyboard.asm"

; ==============================================================================
; SP-1002 Public Entry ($0BB9 ADCN): Convert ASCII in A to display code in A
; ==============================================================================
        .org    $0BB9
JP_ADCN:
        jp      ADCN

; ==============================================================================
; SP-1002 Public Entry ($0BCE DACN): Convert display code in A to ASCII in A
; ==============================================================================
        .org    $0BCE
JP_DACN:
        jp      DISP_TO_ASCII_CONV

; ==============================================================================
; SP-1002 Internal Entry ($0DA6): Called before VRAM access - nothing to do in this implementation
; ==============================================================================
        .org    $0DA6
        ret

; ==============================================================================
; SP-1002 Internal Entry ($0DB5): Write display code in A to VRAM at cursor position.
; Preserves BC, DE, HL
; ==============================================================================
        .org    $0DB5
        push    af
        call    PRNT_DISP
        pop     af
        ret

; ==============================================================================
; SP-1002 Internal Entry
; Returns: HL = address of the current cursor position
; ==============================================================================
        .org    $0DDC
        jp      UPDATE_CURSOR_ADDR

; ==============================================================================
; SP-1002 Internal Entry
; Returns: HL = address of the current cursor position
; ==============================================================================
        .org    $0FB1
        ld      hl, (FLPST)
        ret
