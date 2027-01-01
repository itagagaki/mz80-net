; ==============================================================================
; screen.asm - MZ-80K VRAM & Cursor Control
; ==============================================================================
; ------------------------------------------------------------------------------
; BLINK_STEP: Wait 1 VSYNC edge and toggle cursor every 30 frames (~0.5s)
; ------------------------------------------------------------------------------
BLINK_STEP:
        push    af
        push    bc
        ; Count down to blink
        ld      a, (BLINK_CNT)
        or      a
        jr      z, blink_toggle
        dec     a
        ld      (BLINK_CNT), a
        jr      blink_step_exit

blink_toggle:
        ld      (BLINK_CNT), a
        ld      a, (FLSST)
        or      a
        jr      nz, blink_turn_off
        call    CURSOR_ON
        jr      blink_step_exit
blink_turn_off:
        call    CURSOR_OFF
blink_step_exit:
        pop     bc
        pop     af
        ret

; ------------------------------------------------------------------------------
; UPDATE_CURSOR_ADDR: Calculate current cursor VRAM address
; Preserves BC, DE, HL
; ------------------------------------------------------------------------------
UPDATE_CURSOR_ADDR:
        push    de
        push    hl
        ld      a, (DSPY)
        call    CALC_ROW_ADDR
        ld      a, (DSPX)
        ld      e, a
        ld      d, $00
        add     hl, de
        ld      (FLPST), hl
        pop     hl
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

CLEAR_LINE_LINK_BIT:
        push    af
        push    bc
        push    de
        push    hl
        call    CALC_LINE_LINK
        ld      a, (hl)
        cpl
        ld      b, a
        ld      a, (de)
        and     b
        ld      (de), a
        pop     hl
        pop     de
        pop     bc
        pop     af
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
; CURSOR_ON: Save underlying char and draw cursor
; Preserves AF, BC, DE, HL
; ------------------------------------------------------------------------------
CURSOR_ON:
        push    af
        push    hl
        ld      a, (FLSST)
        or      a
        jr      nz, cursor_exit         ; Already visible
        ld      hl, (FLPST)
        ld      a, (hl)
        ld      (FLASH), a              ; Save original char
        ld      a, (FLSDT)
        ld      (hl), a                 ; Draw cursor
        ld      a, 1                    ; Mark cursor as visible
cursor_reload:
        ld      (FLSST), a
        ld      a, BLINK_INTERVAL
        ld      (BLINK_CNT), a
cursor_exit:
        pop     hl
        pop     af
        ret

; ------------------------------------------------------------------------------
; CURSOR_OFF: Restore underlying char
; Preserves AF, BC, DE, HL
; ------------------------------------------------------------------------------
CURSOR_OFF:
        push    af
        push    hl
        ld      a, (FLSST)
        or      a
        jr      z, cursor_exit          ; Already hidden
        ld      hl, (FLPST)
        ld      a, (FLASH)
        ld      (hl), a                 ; Restore original char
        xor     a                       ; Mark cursor as hidden
        jr      cursor_reload

; ------------------------------------------------------------------------------
; SUSPEND_CURSOR: Restore underlying char and schedule immediate cursor ON
; Preserves AF, BC, DE, HL
; ------------------------------------------------------------------------------
SUSPEND_CURSOR:
        call    CURSOR_OFF
        push    af
        xor     a
        ld      (BLINK_CNT), a          ; Schedule immediate CURSOR_ON on next BLINK_STEP
        pop     af
        ret

; ------------------------------------------------------------------------------
; CLS: Clear VRAM ($00 = Space) and reset cursor to (0,0)
; HOME: Reset cursor to (0,0)
; Preserves AF, BC, DE, HL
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
        call    SUSPEND_CURSOR
        push    af
        xor     a
        ld      (DSPX), a
        ld      (DSPY), a
        call    UPDATE_CURSOR_ADDR
        pop     af
        ret

; ------------------------------------------------------------------------------
; SCROLL_UP: Scroll screen up by 1 line (40 chars)
; Preserves BC, DE, HL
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
        call    PRNTS                   ; TODO: Reduce UPDATE_CURSOR_ADDR calls
        djnz    prntt_loop
        pop     bc
        ret

; ------------------------------------------------------------------------------
prnt_ctl_home:
        jp      HOME            ; then return

prnt_ctl_cls:
        jp      CLS             ; then return

prnt_ctl_ins:
        jp      INSERT_BLANK    ; then return

prnt_ctl_del:
        jp      BACKSPACE_CHAR  ; then return

prnt_ctl_cr:
        jp      LETNL           ; then return

; ------------------------------------------------------------------------------
; PRNT ($0012): Print character in A (ASCII) at cursor position
; ------------------------------------------------------------------------------
PRNT:
        bit     7, a                    ; Check if character is a display code
        jr      nz, PRNT_DISP           ; Write to VRAM as is
        cp      $08                     ; DEL
        jr      z, prnt_ctl_del
        cp      $0D                     ; CR -> newline
        jr      z, prnt_ctl_cr
        cp      $11                     ; Right
        jr      z, prnt_ctl_right
        cp      $12                     ; Left
        jr      z, prnt_ctl_left
        cp      $13                     ; Down
        jr      z, prnt_ctl_down
        cp      $14                     ; Up
        jr      z, prnt_ctl_up
        cp      $15                     ; HOME
        jr      z, prnt_ctl_home
        cp      $16                     ; CLS -> clear screen
        jr      z, prnt_ctl_cls
        cp      $18                     ; INS
        jr      z, prnt_ctl_ins
        cp      $20
        ret     c                       ; Ignore other control codes
        cp      $71
        jr      c, prnt_conv_ascii
        cp      $79
        jr      c, PRNT_DISP
prnt_conv_ascii:
        call    ADCN_ASCII              ; Convert ASCII ($20..$5F) to MZ-80K Display Code
PRNT_DISP:
        push    bc
        push    de
        push    hl
        call    SUSPEND_CURSOR
        ld      hl, (FLPST)
        ld      (hl), a                 ; Write display code to VRAM

        ; Advance cursor X
        ld      a, (DSPX)
        inc     a
        cp      40
        jr      nc, prnt_wrap
        ld      (DSPX), a
        call    UPDATE_CURSOR_ADDR
        jr      prnt_exit

prnt_wrap:
        ld      a, (DSPY)
        call    CALC_LINE_LINK
        or      (hl)
        ld      (de), a                 ; Set line link flag and Wrap to next line
        call    LETNL
prnt_exit:
        pop     hl
        pop     de
        pop     bc
        ret

prnt_ctl_right:
        call    SUSPEND_CURSOR
        ld      a, (DSPX)
        inc     a
        cp      40
        jr      c, prnt_ctl_save_x
        jr      prnt_ctl_cr

prnt_ctl_left:
        call    SUSPEND_CURSOR
        ld      a, (DSPX)
        or      a
        jr      z, prnt_ctl_left_wrap
        dec     a
prnt_ctl_save_x:
        ld      (DSPX), a
prnt_ctl_cursor_moved:
        jp      UPDATE_CURSOR_ADDR      ; then return

prnt_ctl_down:
        call    SUSPEND_CURSOR
        ld      a, (DSPY)
        inc     a
        cp      25
        jr      c, prnt_ctl_save_y
        call    SCROLL_UP
        ld      a, 24
        jr      prnt_ctl_save_y

prnt_ctl_up:
        call    SUSPEND_CURSOR
        ld      a, (DSPY)
        or      a
        ret     z
        dec     a
prnt_ctl_save_y:
        ld      (DSPY), a
        jr      prnt_ctl_cursor_moved

prnt_ctl_left_wrap:
        ld      a, (DSPY)
        or      a
        ret     z
        dec     a
        ld      (DSPY), a
        ld      a, 39
        jr      prnt_ctl_save_x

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
        call    SUSPEND_CURSOR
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
        jp      UPDATE_CURSOR_ADDR      ; then return

; ------------------------------------------------------------------------------
; BACKSPACE_CHAR: Move cursor left by 1 (wrapping up if X=0) and clear cell
; Destroy: AF
; TODO: 連結先の行の末尾が空白になったら CLEAR_LINE_LINK_BIT を呼ぶべきかもしれない
; 現在の実装では、41 文字入力したあとに1文字消して40文字に戻した場合は行リンクが残る
; ------------------------------------------------------------------------------
BACKSPACE_CHAR:
        call    SUSPEND_CURSOR
        ld      a, (DSPX)
        or      a
        jr      nz, bs_dec_x
        ld      a, (DSPY)
        or      a
        ret     z                     ; Already at (0, 0)
        dec     a
        ld      (DSPY), a
        ld      a, 40
bs_dec_x:
        dec     a
        ld      (DSPX), a
        call    UPDATE_CURSOR_ADDR
        push    bc
        call    CALC_DRAG_COLS          ; BC = number of columns to drag
        jr      z, drag_done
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
drag_done:
        pop     bc
        ret

; ------------------------------------------------------------------------------
; INSERT_BLANK: Insert a blank character at the current cursor position
; ------------------------------------------------------------------------------
INSERT_BLANK:
        call    SUSPEND_CURSOR
        push    bc
        call    CALC_DRAG_COLS          ; BC = number of columns to drag
        jr      z, drag_done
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
        jr      drag_done       ; then return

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
; VRAM_TO_ASCII_CONV: Convert MZ-80K Display Code in A to ASCII in A
; Restores quoted control symbols ($C1..$C6 -> $11..$16)
; ------------------------------------------------------------------------------
VRAM_TO_ASCII_CONV:
        cp      $C1
        jr      c, DISP_TO_ASCII_CONV
        cp      $C9
        jr      nc, DISP_TO_ASCII_CONV
        sub     $B0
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
