; ==============================================================================
; screen.asm - MZ-80K VRAM & Cursor Control
; ==============================================================================
VRAM_BASE       equ     $D000
VRAM_SIZE       equ     1000            ; 40 x 25
DSP_X           equ     $1171           ; Cursor X (0..39)
DSP_Y           equ     $1172           ; Cursor Y (0..24)
CURSOR_CHAR     equ     $1173           ; Saved char under cursor
BLINK_CNT       equ     $1174           ; Frame counter for blink
CURSOR_STAT     equ     $1175           ; 0 = hidden, 1 = visible
CURSOR_GLYPH    equ     $EF             ; Negative checkered block cursor display code
PORT_C          equ     $E002           ; 8255 Port C (Bit 7 = /VBLK)

; ------------------------------------------------------------------------------
; CLS: Clear VRAM ($00 = Space) and reset cursor to (0,0)
; HOME: Reset cursor to (0,0)
; ------------------------------------------------------------------------------
CLS:
        push    hl
        push    de
        push    bc
        ld      hl, VRAM_BASE
        ld      de, VRAM_BASE + 1
        ld      bc, VRAM_SIZE - 1
        ld      (hl), $00
        ldir
        call    HOME
        pop     bc
        pop     de
        pop     hl
HOME:
        call    CURSOR_OFF
        push    af
        xor     a
        ld      (DSP_X), a
        ld      (DSP_Y), a
        pop     af
        jp      CURSOR_ON

; ------------------------------------------------------------------------------
; LETNL ($0006): Carriage Return + Line Feed
; ------------------------------------------------------------------------------
LETNL:
        call    CURSOR_OFF
        push    af
        xor     a
        ld      (DSP_X), a
        ld      a, (DSP_Y)
        inc     a
        cp      25
        jr      c, letnl_save
        call    SCROLL_UP
        ld      a, 24
letnl_save:
        ld      (DSP_Y), a
        pop     af
        jp      CURSOR_ON

; ------------------------------------------------------------------------------
; SCROLL_UP: Scroll screen up by 1 line (40 chars)
; ------------------------------------------------------------------------------
SCROLL_UP:
        push    hl
        push    de
        push    bc
        ld      hl, VRAM_BASE + 40
        ld      de, VRAM_BASE
        ld      bc, 960                 ; 40 * 24
        ldir
        ld      hl, VRAM_BASE + 960
        ld      de, VRAM_BASE + 961
        ld      bc, 39
        ld      (hl), $00
        ldir
        pop     bc
        pop     de
        pop     hl
        ret

; ------------------------------------------------------------------------------
; PRNTS ($000C): Print one space
; ------------------------------------------------------------------------------
PRNTS:
        push    af
        ld      a, $20
        call    PRNT
        pop     af
        ret

; ------------------------------------------------------------------------------
; MSG ($0015): Print string pointed by DE until $0D (CR)
; ------------------------------------------------------------------------------
MSG:
        push    af
        push    de
msg_loop:
        ld      a, (de)
        cp      $0D
        jr      z, msg_cr
        call    PRNT
        inc     de
        jr      msg_loop
msg_cr:
        call    LETNL
        pop     de
        pop     af
        ret

; ------------------------------------------------------------------------------
; PRNT ($0012): Print character in A (ASCII) at cursor position
; ------------------------------------------------------------------------------
PRNT:
        push    af
        push    bc
        push    de
        push    hl

        cp      $20
        jr      c, prnt_control
        bit     7, a                    ; Check if character is a display code
        jr      z, prnt_ascii
        ld      c, a                    ; Assume character is a display code
        jr      prnt_write_vram         ; Write to VRAM as is

prnt_ascii:
        ; Convert ASCII ($20..$5F) to MZ-80K Display Code
        cp      $60
        jr      c, prnt_lookup
        sub     $20                     ; Convert lowercase 'a'-'z' to uppercase
prnt_lookup:
        sub     $20
        ld      e, a
        ld      d, $00
        ld      hl, ASCII_TO_DISP
        add     hl, de
        ld      c, (hl)                 ; C = Display code
prnt_write_vram:
        call    CURSOR_OFF
        ; Calculate VRAM address: VRAM_BASE + (DSP_Y * 40) + DSP_X
        ld      a, (DSP_Y)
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
        ld      a, (DSP_X)
        ld      e, a
        ld      d, $00
        add     hl, de
        ld      de, VRAM_BASE
        add     hl, de
        ld      (hl), c                 ; Write display code to VRAM

        ; Advance cursor X
        ld      a, (DSP_X)
        inc     a
        cp      40
        jr      c, prnt_save_x
prnt_cr:
        call    LETNL
        jr      prnt_exit

prnt_control:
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
        jr      prnt_exit               ; Ignore other control codes

prnt_right:
        ld      a, (DSP_X)
        inc     a
        cp      40
        jr      c, prnt_save_x_after_cursor_off
        jr      prnt_cr

prnt_left:
        ld      a, (DSP_X)
        or      a
        jr      z, prnt_left_wrap
        dec     a
prnt_save_x_after_cursor_off:
        call    CURSOR_OFF
prnt_save_x:
        ld      (DSP_X), a
        jr      prnt_done

prnt_left_wrap:
        ld      a, (DSP_Y)
        or      a
        jr      z, prnt_exit
        call    CURSOR_OFF
        dec     a
        ld      (DSP_Y), a
        ld      a, 39
        jr      prnt_save_x

prnt_up:
        ld      a, (DSP_Y)
        or      a
        jr      z, prnt_exit
        dec     a
        call    CURSOR_OFF
        ld      (DSP_Y), a
        jr      prnt_done

prnt_down:
        call    CURSOR_OFF
        ld      a, (DSP_Y)
        inc     a
        cp      25
        jr      c, prnt_save_y
        call    SCROLL_UP
        ld      a, 24
prnt_save_y:
        ld      (DSP_Y), a
prnt_done:
        call    CURSOR_ON
prnt_exit:
        pop     hl
        pop     de
        pop     bc
        pop     af
        ret

prnt_home:
        call    HOME
        jr      prnt_exit

prnt_cls:
        call    CLS
        jr      prnt_exit

NL:
PRNTT:
MSGX:
        ret

; ------------------------------------------------------------------------------
; CALC_CURSOR_ADDR: Calculate current cursor VRAM address into HL
; ------------------------------------------------------------------------------
CALC_CURSOR_ADDR:
        push    de
        ld      a, (DSP_Y)
        ld      l, a
        ld      h, 00h
        add     hl, hl                  ; * 2
        add     hl, hl                  ; * 4
        add     hl, hl                  ; * 8
        ld      d, h
        ld      e, l                    ; DE = Y * 8
        add     hl, hl                  ; * 16
        add     hl, hl                  ; * 32
        add     hl, de                  ; HL = Y * 40
        ld      a, (DSP_X)
        ld      e, a
        ld      d, 00h
        add     hl, de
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
        ld      a, (CURSOR_STAT)
        or      a
        jr      nz, cur_on_done         ; Already visible
        call    CALC_CURSOR_ADDR
        ld      a, (hl)
        ld      (CURSOR_CHAR), a        ; Save original char
        ld      (hl), CURSOR_GLYPH      ; Draw cursor
        xor     a
        ld      (BLINK_CNT), a
        inc     a
        ld      (CURSOR_STAT), a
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
        ld      a, (CURSOR_STAT)
        or      a
        jr      z, cur_off_done         ; Already hidden
        call    CALC_CURSOR_ADDR
        ld      a, (CURSOR_CHAR)
        ld      (hl), a                 ; Restore original char
        xor     a
        ld      (BLINK_CNT), a
        ld      (CURSOR_STAT), a
cur_off_done:
        pop     hl
        pop     af
        ret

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
        ld      a, (CURSOR_STAT)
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
; ASCII ($20..$5F) to MZ-80K Display Code Table (64 bytes)
; ------------------------------------------------------------------------------
ASCII_TO_DISP:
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
