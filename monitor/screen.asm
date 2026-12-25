; ==============================================================================
; screen.asm - MZ-80K VRAM & Cursor Control
; ==============================================================================
VRAM_BASE       equ     $D000
VRAM_SIZE       equ     1000            ; 40 x 25
DSP_X           equ     $1171          ; Cursor X (0..39)
DSP_Y           equ     $1172          ; Cursor Y (0..24)

; ------------------------------------------------------------------------------
; SCR_CLEAR: Clear VRAM ($00 = Space) and reset cursor to (0,0)
; ------------------------------------------------------------------------------
SCR_CLEAR:
        push    hl
        push    de
        push    bc
        ld      hl, VRAM_BASE
        ld      de, VRAM_BASE + 1
        ld      bc, VRAM_SIZE - 1
        ld      (hl), $00
        ldir
        xor     a
        ld      (DSP_X), a
        ld      (DSP_Y), a
        pop     bc
        pop     de
        pop     hl
        ret

; ------------------------------------------------------------------------------
; LETNL ($0006): Carriage Return + Line Feed
; ------------------------------------------------------------------------------
SCR_LETNL:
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
        ret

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
SCR_PRNTS:
        push    af
        ld      a, $20
        call    SCR_PRNT
        pop     af
        ret

; ------------------------------------------------------------------------------
; MSG ($0015): Print string pointed by DE until $0D (CR)
; ------------------------------------------------------------------------------
SCR_MSG:
        push    af
        push    de
msg_loop:
        ld      a, (de)
        cp      $0D
        jr      z, msg_cr
        call    SCR_PRNT
        inc     de
        jr      msg_loop
msg_cr:
        call    SCR_LETNL
        pop     de
        pop     af
        ret

; ------------------------------------------------------------------------------
; PRNT ($0012): Print character in A (ASCII) at cursor position
; ------------------------------------------------------------------------------
SCR_PRNT:
        push    af
        push    bc
        push    de
        push    hl

        cp      $0D                     ; CR -> newline
        jr      z, prnt_cr
        cp      $0C                     ; CLS -> clear screen
        jr      z, prnt_cls
        bit     7, a                    ; Check if character is a display code
        jr      z, prnt_ascii
        ld      c, a                    ; Assume character is a display code
        jr      prnt_write_vram         ; Write to VRAM as is

prnt_ascii:
        ; Convert ASCII ($20..$5F) to MZ-80K Display Code
        cp      $20
        jr      c, prnt_done            ; Ignore other control codes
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
        call    SCR_LETNL
        jr      prnt_done
prnt_save_x:
        ld      (DSP_X), a
        jr      prnt_done

prnt_cr:
        call    SCR_LETNL
        jr      prnt_done
prnt_cls:
        call    SCR_CLEAR
prnt_done:
        pop     hl
        pop     de
        pop     bc
        pop     af
        ret

SCR_NL:
SCR_PRNTT:
SCR_MSGX:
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
