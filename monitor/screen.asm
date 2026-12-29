; ==============================================================================
; screen.asm - MZ-80K VRAM & Cursor Control
; ==============================================================================
; ------------------------------------------------------------------------------
; BLINK_STEP: Wait 1 VSYNC edge and toggle cursor every 30 frames (~0.5s)
; ------------------------------------------------------------------------------
BLINK_STEP:
        push    af
        ; Wait until /VBLK becomes 1 (active display)
wait_vblk_high:
        ld      a, (PORT_C)
        bit     7, a
        jr      z, wait_vblk_high
        ; Wait until /VBLK becomes 0 (vertical blanking start)
wait_vblk_low:
        ld      a, (PORT_C)
        bit     7, a
        jr      nz, wait_vblk_low

        ; Increment frame counter
        ld      a, (BLINK_CNT)
        inc     a
        cp      30                      ; Toggle every 30 frames (2Hz blink)
        jr      c, blink_save_cnt
        xor     a
        ld      (BLINK_CNT), a

        ; Toggle cursor state
        ld      a, (FLSST)
        or      a
        jr      nz, blink_turn_off
        call    CURSOR_ON
        jr      blink_done
blink_turn_off:
        call    CURSOR_OFF
        jr      blink_done
blink_save_cnt:
        ld      (BLINK_CNT), a
blink_done:
        pop     af
        ret

; ------------------------------------------------------------------------------
; UPDATE_CURSOR_ADDR: Calculate current cursor VRAM address
; ------------------------------------------------------------------------------
UPDATE_CURSOR_ADDR:
        push    de
        ld      a, (DSPY)
        call    CALC_ROW_ADDR
        ld      a, (DSPX)
        ld      e, a
        ld      d, $00
        add     hl, de
        ld      (FLPST), hl
        pop     de
        ret

; ------------------------------------------------------------------------------
; CALC_LINE_LINK: Calculate the line link table
; Argument: A = row number
; Returns: DE = address of the line link table entry for row A
;          HL = bit mask data address for the corresponding bit in the entry
;          A = (DE)
; Destroys: BC
; ------------------------------------------------------------------------------
CALC_LINE_LINK:
        push    bc
        ld      hl, LINE_LINK
        ld      c, a
        srl     c
        srl     c
        srl     c
        ld      b, $00
        add     hl, bc
        ex      de, hl
        and     $07
        ld      hl, BIT_TABLE
        ld      c, a
        add     hl, bc
        ld      a, (de)
        pop     bc
        ret

TEST_LINE_LINK:
        push    bc
        push    de
        push    hl
        call    CALC_LINE_LINK
        and     (hl)
        pop     hl
        pop     de
        pop     bc
        ret

; ------------------------------------------------------------------------------
; CALC_ROW_ADDR: Calculate VRAM address of the row A into HL
; ------------------------------------------------------------------------------
CALC_ROW_ADDR:
        push    de
        ld      l, a
        ld      h, $00
        add     hl, hl                  ; * 2
        add     hl, hl                  ; * 4
        add     hl, hl                  ; * 8
        ld      d, h
        ld      e, l                    ; DE = Y * 8
        add     hl, hl                  ; * 16
        add     hl, hl                  ; * 32
        add     hl, de                  ; HL = Y * 40
        ld      de, VRAM_BASE
        add     hl, de
        pop     de
        ret

; ------------------------------------------------------------------------------
; CURSOR_ON: Save underlying char and draw cursor block
; ------------------------------------------------------------------------------
CURSOR_ON:
        push    af
        push    hl
        ld      a, (FLSST)
        or      a
        jr      nz, cur_on_done         ; Already visible
        ld      hl, (FLPST)
        ld      a, (hl)
        ld      (FLASH), a              ; Save original char
        ld      a, (FLSDT)
        ld      (hl), a                 ; Draw cursor
        xor     a
        ld      (BLINK_CNT), a
        inc     a
        ld      (FLSST), a              ; Mark cursor as visible
cur_on_done:
        pop     hl
        pop     af
        ret

; ------------------------------------------------------------------------------
; CURSOR_OFF: Restore original char under cursor
; ------------------------------------------------------------------------------
CURSOR_OFF:
        push    af
        push    hl
        ld      a, (FLSST)
        or      a
        jr      z, cur_off_done         ; Already hidden
        ld      hl, (FLPST)
        ld      a, (FLASH)
        ld      (hl), a                 ; Restore original char
        xor     a
        ld      (BLINK_CNT), a
        ld      (FLSST), a              ; Mark cursor as hidden
cur_off_done:
        pop     hl
        pop     af
        ret

; ------------------------------------------------------------------------------
; CLS: Clear VRAM ($00 = Space) and reset cursor to (0,0)
; HOME: Reset cursor to (0,0)
; ------------------------------------------------------------------------------
CLS:
        push    af
        push    bc
        push    de
        push    hl
        ld      hl, VRAM_BASE
        ld      de, VRAM_BASE + 1
        ld      bc, VRAM_SIZE - 1
        xor     a
        ld      (hl), a
        ldir
        ld      hl, LINE_LINK
        ld      (hl), a
        inc     hl
        ld      (hl), a
        inc     hl
        ld      (hl), a
        inc     hl
        ld      (hl), a
        pop     hl
        pop     de
        pop     bc
        pop     af
HOME:
        call    CURSOR_OFF
        push    af
        xor     a
        ld      (DSPX), a
        ld      (DSPY), a
        call    UPDATE_CURSOR_ADDR
        pop     af
        jp      CURSOR_ON

; ------------------------------------------------------------------------------
; SCROLL_UP: Scroll screen up by 1 line (40 chars)
; ------------------------------------------------------------------------------
SCROLL_UP:
        push    bc
        push    de
        push    hl
        ld      hl, VRAM_BASE + 40
        ld      de, VRAM_BASE
        ld      bc, 960                 ; 40 * 24
        ldir
        ld      hl, VRAM_BASE + 960
        ld      de, VRAM_BASE + 961
        ld      bc, 39
        ld      (hl), $00
        ldir
        ld      hl, LINE_LINK + 3
        srl     (hl)
        dec     hl
        rr      (hl)
        dec     hl
        rr      (hl)
        dec     hl
        rr      (hl)
        pop     hl
        pop     de
        pop     bc
        ret

; ------------------------------------------------------------------------------
; PRNTS ($000C): Output a space
; Destroy: AF
; ------------------------------------------------------------------------------
PRNTS:
        ld      a, $20
        jp      PRNT

; ------------------------------------------------------------------------------
; PRNTT ($000F): Output tab
; Destroy: AF
; ------------------------------------------------------------------------------
PRNTT:
        ld      a, (DSPX)
prntt_calc:
        sub     10
        jr      nc, prntt_calc
        neg
        push    bc
        ld      b, a
prntt_loop:
        call    PRNTS
        djnz    prntt_loop
        pop     bc
        ret

; ------------------------------------------------------------------------------
; PRNT ($0012): Print character in A (ASCII) at cursor position
; Destroy: AF
; ------------------------------------------------------------------------------
PRNT:
        push    bc
        push    de
        push    hl

        bit     7, a                    ; Check if character is a display code
        jr      nz, prnt_write_vram     ; Write to VRAM as is
        cp      $20
        jr      c, prnt_control
        call    ADCN_ASCII              ; Convert ASCII ($20..$5F) to MZ-80K Display Code
prnt_write_vram:
        call    CURSOR_OFF
        ld      hl, (FLPST)
        ld      (hl), a                 ; Write display code to VRAM

        ; Advance cursor X
        ld      a, (DSPX)
        inc     a
        cp      40
        jr      c, prnt_save_x
        ; Set line link flag and Wrap to next line
        ld      a, (DSPY)
        call    CALC_LINE_LINK
        or      (hl)
        ld      (de), a
prnt_cr:
        call    LETNL
        jr      prnt_exit

prnt_control:
        cp      $08                     ; DEL
        jr      z, prnt_del
        cp      $0D                     ; CR -> newline
        jr      z, prnt_cr
        cp      $0C                     ; CLS -> clear screen
        jr      z, prnt_cls
        cp      $11                     ; Right
        jr      z, prnt_right
        cp      $12                     ; Left
        jr      z, prnt_left
        cp      $13                     ; Down
        jr      z, prnt_down
        cp      $14                     ; Up
        jr      z, prnt_up
        cp      $15                     ; HOME
        jr      z, prnt_home
        cp      $16                     ; INS
        jr      z, prnt_ins
        jr      prnt_exit               ; Ignore other control codes

prnt_right:
        ld      a, (DSPX)
        inc     a
        cp      40
        jr      c, prnt_save_x_after_cursor_off
        jr      prnt_cr

prnt_left:
        ld      a, (DSPX)
        or      a
        jr      z, prnt_left_wrap
        dec     a
prnt_save_x_after_cursor_off:
        call    CURSOR_OFF
prnt_save_x:
        ld      (DSPX), a
        jr      prnt_done

prnt_left_wrap:
        ld      a, (DSPY)
        or      a
        jr      z, prnt_exit
        call    CURSOR_OFF
        dec     a
        ld      (DSPY), a
        ld      a, 39
        jr      prnt_save_x

prnt_down:
        call    CURSOR_OFF
        ld      a, (DSPY)
        inc     a
        cp      25
        jr      c, prnt_save_y
        call    SCROLL_UP
        ld      a, 24
        jr      prnt_save_y

prnt_up:
        ld      a, (DSPY)
        or      a
        jr      z, prnt_exit
        dec     a
        call    CURSOR_OFF
prnt_save_y:
        ld      (DSPY), a
prnt_done:
        call    UPDATE_CURSOR_ADDR
        call    CURSOR_ON
prnt_exit:
        pop     hl
        pop     de
        pop     bc
        ret

prnt_home:
        call    HOME
        jr      prnt_exit

prnt_del:
        call    BACKSPACE_CHAR
        jr      prnt_exit

prnt_ins:
        call    INSERT_BLANK
        jr      prnt_exit

prnt_cls:
        call    CLS
        jr      prnt_exit

; ------------------------------------------------------------------------------
; MSG ($0015): Print string pointed by DE until $0D (CR), ignoring control codes
; Returns: DE = address of the terminating $0D
; Destroy: AF
; ------------------------------------------------------------------------------
MSG:
msg_loop:
        ld      a, (de)
        cp      $0D
        jr      z, msg_done
        cp      $20
        jr      c, msg_skip
        call    PRNT
msg_skip:
        inc     de
        jr      msg_loop
msg_done:
        ret

; ------------------------------------------------------------------------------
; MSGX ($0018): Print string pointed by DE until $0D (CR), processing control codes
; Returns: DE = address of the terminating $0D
; Destroy: AF
; ------------------------------------------------------------------------------
MSGX:
msgx_loop:
        ld      a, (de)
        cp      $0D
        jr      z, msg_done
        call    PRNT
        inc     de
        jr      msgx_loop

; ------------------------------------------------------------------------------
; LETNL ($0006): Carriage Return + Line Feed
; NL ($0009): Conditional line feed
; Destroy: AF
; ------------------------------------------------------------------------------
NL:
        ld      a, (DSPX)
        or      a
        ret     z
LETNL:
        call    CURSOR_OFF
        xor     a
        ld      (DSPX), a
        ld      a, (DSPY)
        inc     a
        cp      25
        jr      c, letnl_save
        call    SCROLL_UP
        ld      a, 24
letnl_save:
        ld      (DSPY), a
        call    UPDATE_CURSOR_ADDR
        jp      CURSOR_ON

; ------------------------------------------------------------------------------
; BACKSPACE_CHAR: Move cursor left by 1 (wrapping up if X=0) and clear cell
; Destroy: AF
; ------------------------------------------------------------------------------
BACKSPACE_CHAR:
        call    CURSOR_OFF
        ld      a, (DSPX)
        or      a
        jr      nz, bs_dec_x
        ld      a, (DSPY)
        or      a
        jr      z, bs_exit              ; Already at (0, 0)
        dec     a
        ld      (DSPY), a
        ld      a, 40
bs_dec_x:
        dec     a
        ld      (DSPX), a
        call    UPDATE_CURSOR_ADDR
        push    bc
        call    CALC_DRAG_COLS          ; BC = number of columns to drag
        jr      z, bs_done
        push    de
        push    hl
        ld      hl, (FLPST)
        ld      e, l
        ld      d, h
        inc     hl
        ldir
        ex      de, hl
        ld      (hl), $00
        pop     hl
        pop     de
bs_done:
        pop     bc
bs_exit:
        jp      CURSOR_ON

; ------------------------------------------------------------------------------
; INSERT_BLANK: Insert a blank character at the current cursor position
; ------------------------------------------------------------------------------
INSERT_BLANK:
        call    CURSOR_OFF
        push    bc
        call    CALC_DRAG_COLS          ; BC = number of columns to drag
        jr      z, bs_done
        push    de
        push    hl
        ld      hl, (FLPST)
        add     hl, bc
        ld      e, l
        ld      d, h
        dec     hl
        lddr
        ex      de, hl
        ld      (hl), $00
        pop     hl
        pop     de
        jr      bs_done

; ------------------------------------------------------------------------------
; CALC_DRAG_COLS: Calculate the number of columns to drag for insert/delete operations
; Return: BC = number of columns to drag, Z flag set if zero
; Destroy: AF
; ------------------------------------------------------------------------------
CALC_DRAG_COLS:
        ld      c, 39
        ld      a, (DSPY)
        cp      24
        jr      nc, calc_remain
        call    TEST_LINE_LINK
        jr      z, calc_remain
        ld      c, 79
calc_remain:
        ld      a, (DSPX)
        sub     a, c
        neg
        ld      c, a
        ld      b, $00
        or      a
        ret

; ------------------------------------------------------------------------------
; ADCN: Convert ASCII in A to MZ-80K Display Code in A
; ------------------------------------------------------------------------------
ADCN:
        ; Convert ASCII in A to Display Code in A (preserve BC, DE, HL)
        bit     7, a
        ret     nz                      ; $80..$FF -> return as-is

        cp      $20
        jr      c, adcn_ctrl            ; Control code (< $20) -> return $00
ADCN_ASCII:
        cp      $60
        jr      c, adcn_lookup
        sub     $20                     ; 'a'..'z' -> 'A'..'Z'
adcn_lookup:
        push    de
        push    hl
        sub     $20
        ld      e, a
        ld      d, $00
        ld      hl, ASCII_TO_DISP_TBL
        add     hl, de
        ld      a, (hl)
        pop     hl
        pop     de
        ret

adcn_ctrl:
        xor     a
        ret

; ------------------------------------------------------------------------------
; DISP_TO_ASCII_CONV: Convert MZ-80K Display Code in A to ASCII in A
; ------------------------------------------------------------------------------
DISP_TO_ASCII_CONV:
        bit     7, a
        ret     nz                      ; $80..$FF -> return as-is

        push    de
        push    hl
        ld      e, a
        ld      d, $00
        ld      hl, DISP_TO_ASCII_TBL
        add     hl, de
        ld      a, (hl)
        pop     hl
        pop     de
        ret

; ------------------------------------------------------------------------------
; ASCII ($20..$5F) to MZ-80K Display Code Table (64 bytes)
; ------------------------------------------------------------------------------
ASCII_TO_DISP_TBL:
        ; $20..$2F: SP ! " # $ % & ' ( ) * + , - . /
        db      $00, $61, $62, $63, $64, $65, $66, $67
        db      $68, $69, $6B, $6A, $2F, $2A, $2E, $2D
        ; $30..$3F: 0 1 2 3 4 5 6 7 8 9 : ; < = > ?
        db      $20, $21, $22, $23, $24, $25, $26, $27
        db      $28, $29, $4F, $2C, $51, $2B, $57, $49
        ; $40..$4F: @ A B C D E F G H I J K L M N O
        db      $55, $01, $02, $03, $04, $05, $06, $07
        db      $08, $09, $0A, $0B, $0C, $0D, $0E, $0F
        ; $50..$5F: P Q R S T U V W X Y Z [ \ ] ^ _
        db      $10, $11, $12, $13, $14, $15, $16, $17
        db      $18, $19, $1A, $52, $59, $54, $50, $3C

; ------------------------------------------------------------------------------
; Display Code ($00..$7F) to ASCII Table (128 bytes)
; Unmapped codes return $20 (Space)
; ------------------------------------------------------------------------------
DISP_TO_ASCII_TBL:
        ; $00..$0F: SP, A..O
        db      " ABCDEFGHIJKLMNO"
        ; $10..$1F: P..Z, [, ...
        db      "PQRSTUVWXYZ[", $20, $20, $20, $20
        ; $20..$2F: 0..9, -, =, ;, /, ., ,
        db      "0123456789-=;/.,"
        ; $30..$3F: ..., _ ($3C)
        db      $20, $20, $20, $20, $20, $20, $20, $20
        db      $20, $20, $20, $20, "_", $20, $20, $20
        ; $40..$4F: ..., ? ($49), : ($4F)
        db      $20, $20, $20, $20, $20, $20, $20, $20
        db      $20, "?", $20, $20, $20, $20, $20, ":"
        ; $50..$5F: ^ ($50), < ($51), \ ($52), ], @ ($55), > ($57), \ ($59)
        db      "^<", $5C, $20, "]", "@", $20, ">", $20, $5C, $20, $20, $20, $20, $20, $20
        ; $60..$6F: SP, !, ", #, $, %, &, ', (, ), +, *
        db      $20, "!", $22, "#$%&'()+*", $20, $20, $20, $20
        ; $70..$7F: Graphic symbols -> map to space ($20)
        db      $20, $20, $20, $20, $20, $20, $20, $20
        db      $20, $20, $20, $20, $20, $20, $20, $20
