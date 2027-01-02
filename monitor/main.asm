        include "definitions.asm"

        .org $0000

; ==========================================
; SP-1002 compatible monitor call jump table
; ==========================================
MSSTART:
        JP      MSTART_IMPL     ; $0000: Cold start
GETL:
        JP      GETL_IMPL       ; $0003: Get line into buffer (DE=buffer start)
LETNL:
        JP      LETNL_IMPL      ; $0006: Line feed
NL:
        JP      NL_IMPL         ; $0009: Conditional line feed
PRNTS:
        JP      PRNTS_IMPL      ; $000C: Output a space
PRNTT:
        JP      PRNTT_IMPL      ; $000F: Output tab
PRNT:
        JP      PRNT_IMPL       ; $0012: Output 1 character (A=ASCII)
MSG:
        JP      MSG_IMPL        ; $0015: Output string; control codes are ignored (DE=first, $0D terminated)
MSGX:
        JP      MSGX_IMPL       ; $0018: Output string; control codes are processed (DE=first, $0D terminated)
GETKY:
        JP      GETKY_IMPL      ; $001B: Get key from keyboard
BRKEY:
        JP      BRKEY_IMPL      ; $001E: Check if BREAK key is pressed
WRINF:
        RET                     ; $0021: Write information block to CMT (stub)
        NOP
        NOP
WRDAT:
        RET                     ; $0024: Write data block to CMT (stub)
        NOP
        NOP
RDINF:
        RET                     ; $0027: Read information block from CMT (stub)
        NOP
        NOP
RDDAT:
        RET                     ; $002A: Read data block from CMT (stub)
        NOP
        NOP
VERFY:
        RET                     ; $002D: Verify data on CMT (stub)
        NOP
        NOP

        .org $0030
        jp      $1030           ; $0030: RST 30H vector (for user hook)

        .org $0038
        jp      $1038           ; $0038: RST 38H/IM1 vector (for timer interrupt)

SNDON:
        ret                     ; $003B: Sound on (stub)
        nop
        nop
SNDOFF:
        ret                     ; $003E: Sound off (stub)
        nop
        nop
MELDY:
        ret                     ; $0041: Melody (stub)
        nop
        nop
BEEP:
        ret                     ; $0044: Beep (stub)
        nop
        nop
SNDTMR1:
        ret                     ; $0047: Sound timer 1 (stub)
        nop
        nop
SNDTMR2:
        ret                     ; $004A: Sound timer 2 (stub)
        nop
        nop
SNDTMR3:
        ret                     ; $004D: Sound timer 3 (stub)
        nop
        nop

; ------------------------------------------------------------------------------
        .org $0080
MSTART_IMPL:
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
        ld      hl, $1000
        ld      (MEMADDR), hl
        call    CLS             ; Clear screen & initialize cursor (0,0)
        ld      de, MSG_BANNER
        call    MSG_IMPL        ; Display banner
MON_LOOP:
        call    NL_IMPL
        ld      a, '*'          ; Print prompt '*'
        call    PRNT_IMPL
        ld      de, BUFFER
        call    GETL_IMPL         ; Wait for user input + echo
        call    SKIP_PROMPT
        ld      a, (de)
        cp      $0D
        jr      z, MON_LOOP
        cp      $1B
        jr      z, MON_LOOP
        ld      hl, CMD_I_LOVE_ITAGAKI_STR
        call    CMD_MATCH
        jr      z, EXEC_I_LOVE_ITAGAKI
        ld      hl, CMD_CG_STR
        call    CMD_MATCH
        jr      z, EXEC_CG
        ld      hl, CMD_D_STR
        call    CMD_MATCH
        jr      z, EXEC_DUMP
        ld      de, MSG_WHAT
        call    MSG_IMPL
        jr      MON_LOOP

; ------------------------------------------------------------------------------
EXEC_I_LOVE_ITAGAKI:
        ld      de, MSG_THANK_YOU
        call    MSG_IMPL
        jr      MON_LOOP

; ------------------------------------------------------------------------------
EXEC_CG:
        push    de
        ld      d, 0
        ld      e, 24
        ld      c, 16
cg_loop_row:
        call    CURSOR_OFF
        ld      hl, (FLPST)
        ld      b, 16
cg_loop_col:
        ld      a, d
        ld      (hl), a
        add     a, $10
        ld      d, a
        inc     hl
        djnz    cg_loop_col
        call    LETNL_IMPL
        inc     d
        dec     c
        jr      z, cg_done
        ld      a, d
        ld      d, 0
        add     hl, de
        ld      d, a
        jr      cg_loop_row
cg_done:
        pop     de
        jr      MON_LOOP

; ------------------------------------------------------------------------------
EXEC_DUMP:
        call    PARSE_ADDR
        jr      c, dump_start
        ld      (MEMADDR), hl
dump_start:
        ld      b, 8
dump_loop_row:
        push    bc
        call    NL_IMPL
        ld      hl, (MEMADDR)
        call    PRTHL_IMPL
        ld      a, ':'
        call    PRNT_IMPL
        ld      de, DUMP_ROW_BUF
        ld      bc, 8
        ldir
        ld      (MEMADDR), hl
        ld      hl, DUMP_ROW_BUF
        ld      b, 8
dump_loop_hex:
        ld      a, (hl)
        call    PRTHX_IMPL
        call    PRNTS_IMPL
        inc     hl
        djnz    dump_loop_hex
        ld      hl, DUMP_ROW_BUF
        ld      b, 8
dump_loop_ascii:
        ld      a, (hl)
        bit     7, a
        jr      nz, dump_loop_ascii_non_printable
        cp      $20
        jr      nc, dump_loop_ascii_print
dump_loop_ascii_non_printable:
        ld      a, '.'
dump_loop_ascii_print:
        call    PRNT_IMPL
        inc     hl
        djnz    dump_loop_ascii
        pop     bc
        djnz    dump_loop_row

        jp      MON_LOOP
; ------------------------------------------------------------------------------
BIT_TABLE:              .db     $01, $02, $04, $08, $10, $20, $40, $80

; ------------------------------------------------------------------------------
CMD_I_LOVE_ITAGAKI_STR: .db     "I LOVE ITAGAKI", 0
CMD_CG_STR:             .db     "CG", 0
CMD_D_STR:              .db     "D", 0

; ------------------------------------------------------------------------------
MSG_BANNER:             .db     "**  MONITOR MZ80.NET-1002  **", $0D
MSG_WHAT:               .db     "?", $0D
MSG_THANK_YOU:          .db     "THANK YOU!", $0D

; ------------------------------------------------------------------------------
SKIP_PROMPT:
        ; Skip prompt and leading spaces from the string at DE
        ld      a, (de)
        cp      '*'
        jr      nz, SKIP_SPACES
        inc     de
SKIP_SPACES:
        ld      a, (de)
        cp      ' '
        ret     nz
        inc     de
        jr      SKIP_SPACES

; ------------------------------------------------------------------------------
CMD_MATCH:
        ; Compare strings at HL and DE
        ; Returns Z flag set if equal, NZ if not
        push    de
cmd_match_loop:
        ld      a, (hl)
        or      a
        ld      b, a
        ld      a, (de)
        jr      z, cmd_match_check_delimiter
        cp      b
        jr      nz, cmd_match_not_equal
        cp      $0D
        jr      z, cmd_match_not_equal
        inc     hl
        inc     de
        jr      cmd_match_loop

cmd_match_check_delimiter:
        or      a
        jr      z, cmd_matched
        cp      $0D
        jr      z, cmd_matched
        cp      ' '
        jr      z, cmd_matched
        cp      '$'
        jr      z, cmd_matched
cmd_match_not_equal:
        pop     de      ; restore original DE
        ret

cmd_matched:
        pop     bc      ; discard saved DE, keep advanced DE
        ret

; ------------------------------------------------------------------------------
; PARSE_ADDR: Skip spaces, consume optional '$', and parse 4 hex digits via HLHEX
; ------------------------------------------------------------------------------
PARSE_ADDR:
        call    SKIP_SPACES
        ld      a, (de)
        cp      '$'
        jr      nz, parse_addr_hex
        inc     de                      ; Skip optional '$'
parse_addr_hex:
        jp      HLHEX_IMPL

; ==============================================================================
; Clock Interrupt Handler
; ==============================================================================
        .org    $0392
        ei
        reti

; ==============================================================================
; SP-1002 Internal (semi-public) Hex Print Routines ($038A / $03C3 / $0410 / $041F)
; ==============================================================================
        .org    $03BA
PRTHL:
        jp      PRTHL_IMPL

        .org    $03C3
PRTHX:
        jp      PRTHX_IMPL

        .org    $0410
HLHEX:
        jp      HLHEX_IMPL

        .org    $041F
_2HEX:
        jp      TWOHEX_IMPL

; ==============================================================================
        .org    $0430
        ; free

; ==============================================================================
        .org    $05A0
        ; public routines

; ==============================================================================
        .org    $05B0
        ; free
        include "screen.asm"

; ==============================================================================
; SP-1002 Internal (semi-public) Entry ($0946): Control character output used by S-BASIC ($3CB6)
; Input: A = control code (e.g., $16 for CLS)
; Preserves BC, DE, HL
; ==============================================================================
        .org    $0946
        jp      PRNT_IMPL

; ==============================================================================
        .org    $0949
        ; free
        include "keyboard.asm"
        include "hex_utils.asm"

; ==============================================================================
; SP-1002 Internal (semi-public) Entry ($0BB9 ADCN): Convert ASCII in A to display code in A
; ==============================================================================
        .org    $0BB9
ADCN:
        jp      ADCN_IMPL

; ==============================================================================
; SP-1002 Internal (semi-public) Entry ($0BCE DACN): Convert display code in A to ASCII in A
; ==============================================================================
        .org    $0BCE
DACN:
        jp      DACN_IMPL

; ==============================================================================
; SP-1002 Internal (semi-public) Entry ($0DA6): Called before VRAM access - nothing to do in this implementation
; ==============================================================================
        .org    $0DA6
        ret

; ==============================================================================
; SP-1002 Internal (semi-public) Entry ($0DB5): Write display code in A to VRAM at cursor position.
; Preserves BC, DE, HL
; ==============================================================================
        .org    $0DB5
        push    af
        call    PRNT_DISP
        pop     af
        ret

; ==============================================================================
; SP-1002 Internal (semi-public) Entry
; Returns: HL = address of the current cursor position
; ==============================================================================
        .org    $0DDC
        jp      UPDATE_CURSOR_ADDR

; ==============================================================================
; SP-1002 Internal (semi-public) Entry
; Returns: HL = address of the current cursor position
; ==============================================================================
        .org    $0FB1
        ld      hl, (FLPST)
        ret
