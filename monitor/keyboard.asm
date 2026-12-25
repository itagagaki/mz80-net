; ==============================================================================
; keyboard.asm - MZ-80K 8255 PPI Keyboard Scan (Part 1: BRKEY & GETKY)
; ==============================================================================
KEY_PA          equ     0E000h          ; 8255 Port A (Row select 0..9)
KEY_PB          equ     0E001h          ; 8255 Port B (Column bits, active low)
LAST_KEY        equ     01176h          ; Previous key code for edge detection

LINE_BUF_MAX    equ     79              ; Max chars per line (2 lines - 1)

; ------------------------------------------------------------------------------
; BRKEY ($001E): Check if BREAK (Row 8, Bit 7) is pressed -> Z=1 if pressed
; ------------------------------------------------------------------------------
BRKEY:
        push    af
        ld      a, 08h
        ld      (KEY_PA), a
        ld      a, (KEY_PB)
        bit     7, a                    ; Bit 7 = 0 when pressed -> Z=1
        pop     af
        ret

; ------------------------------------------------------------------------------
; GETKY ($001B): Scan keyboard and return ASCII in A (0 if none pressed)
; ------------------------------------------------------------------------------
GETKY:
        push    bc
        push    de
        push    hl

        ; Check SHIFT state (Row 8, Bit 0) -> C = 0 (unshifted) or 80 (shifted)
        ld      a, 08h
        ld      (KEY_PA), a
        ld      a, (KEY_PB)
        ld      c, 00h
        bit     0, a
        jr      nz, scan_start
        ld      c, 80                   ; Offset to shifted table

scan_start:
        ld      b, 00h                  ; B = Row counter (0..9)
scan_row_loop:
        ld      a, b
        ld      (KEY_PA), a
        ld      a, (KEY_PB)
        ld      d, a
        ld      e, 00h                  ; E = Bit index (0..7)

scan_bit_loop:
        bit     0, d
        jr      nz, next_bit            ; Not pressed (bit = 1)

        ; Ignore modifier keys (Row 8: Bit 0=SHIFT, Bit 6=CTRL)
        ld      a, b
        cp      08h
        jr      nz, found_key
        ld      a, e
        cp      00h
        jr      z, next_bit
        cp      06h
        jr      z, next_bit

found_key:
        ; Re-read SHIFT state at the exact moment a key is found (prevents race with Shift release)
        ld      a, 08h
        ld      (KEY_PA), a
        ld      a, (KEY_PB)
        ld      c, 00h
        bit     0, a
        jr      nz, calc_key_idx
        ld      c, 80

calc_key_idx:
        ; Index = Row * 8 + Bit + ShiftOffset
        ld      a, b
        add     a, a
        add     a, a
        add     a, a
        add     a, e
        add     a, c

        ; Index = Row * 8 + Bit
        ld      a, b
        add     a, a
        add     a, a
        add     a, a
        add     a, e
        add     a, c
        ld      l, a
        ld      h, 00h
        ld      de, KEY_TABLE
        add     hl, de
        ld      a, (hl)
        or      a
        jr      nz, getky_ret

next_bit:
        srl     d
        inc     e
        ld      a, e
        cp      08h
        jr      c, scan_bit_loop

        inc     b
        ld      a, b
        cp      10
        jr      c, scan_row_loop

        xor     a                       ; No key pressed -> A = 0

getky_ret:
        pop     hl
        pop     de
        pop     bc
        ret

; ------------------------------------------------------------------------------
; Key Matrix Table (Bit 0 -> Bit 7 for each of 10 rows)
; ------------------------------------------------------------------------------
KEY_TABLE:
        ; --- Unshifted (Row 0..9, Bit 0..7) ---
        db      "87654321"                      ; Row 0: b0=8 .. b7=1
        db      "IUYTREWQ"                      ; Row 1: b0=I,b1=U,b2=Y,b3=T,b4=R,b5=E,b6=W,b7=Q
        db      "KJHFGDSA"                      ; Row 2: b0=K .. b7=A
        db      "MNBVCXZ", 00h                  ; Row 3: b0=M .. b6=Z, b7=none
        db      "=-09@^PO"                      ; Row 4: b0==,b1=-,b2=0,b3=9,b4=@,b5=^,b6=P,b7=O
        db      00h, 00h, 00h, 00h, "[", ":", ";", "L"  ; Row 5: b4=[,b5=:,b6=;,b7=L
        db      00h, 00h, 00h, 00h, "]", "/", ".", ","  ; Row 6: b4=],b5=/,b6=.,b7=,
        db      00h, 00h, 00h, 00h, 00h, 00h, 00h, 00h  ; Row 7
        db      00h, 00h, 00h, 11h, 00h, 00h, 00h, 00h  ; Row 8
        db      0Dh, 00h, 13h, 00h, " ", 15h, 00h, 08h  ; Row 9: b0=CR,b4=SPC,b7=DEL

        ; --- Shifted (Row 0..9, Bit 0..7) ---
        db      "('&%$#", 22h, "!"              ; Row 0: b0=( .. b6=!, b7="
        db      "IUYTREWQ"                      ; Row 1
        db      "KJHFGDSA"                      ; Row 2
        db      "MNBVCXZ", 00h                  ; Row 3
        db      "=-0)@^PO"                      ; Row 4: b3=Shift+9=')'
        db      00h, 00h, 00h, 00h, "[", "*", "+", "L"  ; Row 5: b5=*, b6=+
        db      00h, 00h, 00h, 00h, "]", "?", ">", "<"  ; Row 6: b5=?, b6=>, b7=<
        db      00h, 00h, 00h, 00h, 00h, 00h, 00h, 00h  ; Row 7
        db      00h, 00h, 00h, 12h, 00h, 00h, 00h, 1Bh  ; Row 8
        db      0Dh, 00h, 14h, 00h, " ", 0ch, 00h, 08h  ; Row 9

; ------------------------------------------------------------------------------
; GETL ($0003): Read a line into buffer pointed by DE, terminated by $0D
; ------------------------------------------------------------------------------
GETL:
        push    bc
        push    de
        push    hl
        ld      b, 00h                  ; B = Current character count

getl_loop:
        call    BLINK_STEP              ; Blink cursor while waiting
        call    GETKY
        ld      hl, LAST_KEY
        cp      (hl)
        jr      z, getl_loop            ; Same key still held -> ignore
        ld      (hl), a                 ; Save new key state
        or      a
        jr      z, getl_loop            ; Key released (A = 0) -> continue

        ; Check special keys
        cp      0Dh                     ; CR (Enter)
        jr      z, getl_cr
        cp      08h                     ; DEL (Backspace)
        jr      z, getl_del
        cp      1Bh                     ; BREAK (Shift+Escape)
        jr      z, getl_break

        ; Normal printable character ($20..$7F)
        cp      20h
        jr      c, getl_echo
        ld      c, a                    ; Save char in C
        ld      a, b
        cp      LINE_BUF_MAX
        jr      nc, getl_loop           ; Buffer full -> ignore

        call    CURSOR_OFF
        ld      a, c
        ld      (de), a                 ; Store into buffer
        inc     de
        inc     b
getl_echo:
        call    PRNT                    ; Echo character
        jr      getl_loop

getl_del:
        ld      a, b
        or      a
        jr      z, getl_loop            ; Nothing to delete
        dec     de
        dec     b
        call    BACKSPACE_CHAR          ; Move cursor back & erase
        jr      getl_loop

getl_break:
        call    CURSOR_OFF
        pop     hl
        pop     de                      ; Restore original buffer start
        ld      a, 1Bh
        ld      (de), a                 ; Store $1B at start of buffer
        call    LETNL
        pop     bc
        ret

getl_cr:
        call    CURSOR_OFF
        ld      a, 0Dh
        ld      (de), a                 ; Terminate buffer with $0D
        call    LETNL
        pop     hl
        pop     de
        pop     bc
        ret

; ------------------------------------------------------------------------------
; BACKSPACE_CHAR: Move cursor left by 1 (wrapping up if X=0) and clear cell
; ------------------------------------------------------------------------------
BACKSPACE_CHAR:
        call    CURSOR_OFF
        push    af
        push    hl
        ld      a, (DSP_X)
        or      a
        jr      nz, bs_dec_x
        ld      a, (DSP_Y)
        or      a
        jr      z, bs_done              ; Already at (0, 0)
        dec     a
        ld      (DSP_Y), a
        ld      a, 40
bs_dec_x:
        dec     a
        ld      (DSP_X), a
        call    CALC_CURSOR_ADDR
        ld      (hl), 00h               ; Clear cell with space ($00)
bs_done:
        pop     hl
        pop     af
        jp      CURSOR_ON
