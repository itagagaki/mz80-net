; ==============================================================================
; keyboard.asm - MZ-80K 8255 PPI Keyboard Scan (Part 1: BRKEY & GETKY)
; ==============================================================================
; ------------------------------------------------------------------------------
; Implementation for BRKEY ($001E): Check if BREAK (Row 8, Bit 7) is pressed -> Z=1 if pressed
; ------------------------------------------------------------------------------
BRKEY_IMPL:
        ld      a, $08
        ld      (KEY_PA), a
        ld      a, (KEY_PB)
        bit     7, a                    ; Bit 7 = 0 when pressed -> Z=1
        ret

; ------------------------------------------------------------------------------
; Implementation for GETKY ($001B): Scan keyboard and return ASCII in A (0 if none pressed)
; ------------------------------------------------------------------------------
GETKY_IMPL:
        push    bc
        push    de
        push    hl

        ; Check SHIFT state (Row 8, Bit 0) -> C = 0 (unshifted) or 80 (shifted)
        ld      a, $08
        ld      (KEY_PA), a
        ld      a, (KEY_PB)
        ld      c, 0
        bit     0, a
        jr      nz, scan_start
        ld      c, 80                   ; Offset to shifted table

scan_start:
        ld      b, 0                    ; B = Row counter (0..9)
scan_row_loop:
        ld      a, b
        ld      (KEY_PA), a
        ld      a, (KEY_PB)
        ld      d, a
        ld      e, 0                    ; E = Bit index (0..7)

scan_bit_loop:
        bit     0, d
        jr      nz, next_bit            ; Not pressed (bit = 1)

        ; Ignore modifier keys (Row 8: Bit 0=SHIFT, Bit 6=CTRL)
        ld      a, b
        cp      8
        jr      nz, found_key
        ld      a, e
        cp      0
        jr      z, next_bit
        cp      6
        jr      z, next_bit

found_key:
        ; Re-read SHIFT state at the exact moment a key is found (prevents race with Shift release)
        ld      a, 08h
        ld      (KEY_PA), a
        ld      a, (KEY_PB)
        ld      c, 0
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
        ld      h, $00
        ld      de, KEY_TABLE
        add     hl, de
        ld      a, (hl)
        or      a
        jr      nz, getky_ret

next_bit:
        srl     d
        inc     e
        ld      a, e
        cp      8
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
        db      "MNBVCXZ", $00                  ; Row 3: b0=M .. b6=Z, b7=none
        db      "=-09@^PO"                      ; Row 4: b0==,b1=-,b2=0,b3=9,b4=@,b5=^,b6=P,b7=O
        db      $00, $00, $00, $00, "[", ":", ";", "L"  ; Row 5: b4=[,b5=:,b6=;,b7=L
        db      $00, $00, $00, $00, "]", "/", ".", ","  ; Row 6: b4=],b5=/,b6=.,b7=,
        db      $00, $00, $00, $00, $00, $00, $00, $00  ; Row 7
        db      $00, $00, $00, $11, $00, $00, $00, $00  ; Row 8
        db      $0D, $00, $13, $00, " ", $15, $00, $08  ; Row 9: b0=CR,b4=SPC,b7=DEL

        ; --- Shifted (Row 0..9, Bit 0..7) ---
        db      "('&%$#", $22, "!"              ; Row 0: b0=( .. b6=!, b7="
        db      "IUYTREWQ"                      ; Row 1
        db      "KJHFGDSA"                      ; Row 2
        db      "MNBVCXZ", $00                  ; Row 3
        db      "=-0)@^PO"                      ; Row 4: b3=Shift+9=')'
        db      $00, $00, $00, $00, "[", "*", "+", "L"  ; Row 5: b5=*, b6=+
        db      $00, $00, $00, $00, "]", "?", ">", "<"  ; Row 6: b5=?, b6=>, b7=<
        db      $00, $00, $00, $00, $00, $00, $00, $00  ; Row 7
        db      $00, $00, $00, $12, $00, $00, $00, $1B  ; Row 8
        db      $0D, $00, $14, $00, " ", $16, $00, $18  ; Row 9

; ------------------------------------------------------------------------------
; Implementation for GETL ($0003): Read a line into buffer pointed by DE, terminated by $0D
; ------------------------------------------------------------------------------
GETL_IMPL:
        push    bc
        push    hl
        xor     a
        ld      (STRGF), a              ; Reset quote mode
        ; Clear LINE_LINK for current DSPY (and DSPY-1 if >0) so previous output never links with new input
        ld      a, (DSPY)
        call    CLEAR_LINE_LINK_BIT
        or      a
        jr      z, getl_loop
        dec     a
        call    CLEAR_LINE_LINK_BIT
getl_loop:
        call    BLINK_STEP              ; Blink cursor while waiting
        call    GETKY_IMPL
        ld      c, a
        ld      a, (LAST_KEY)
        cp      c
        jr      nz, getl_new_key
        or      a
        jr      z, getl_loop            ; No key pressed -> continue
        ; C: Key code
        ld      hl, REPEAT_CNT
        ld      a, (hl)
        inc     hl
        or      (hl)
        jr      z, getl_repeat
        ld      b, (hl)
        dec     hl
        ld      c, (hl)
        dec     bc
        ld      (hl), c
        inc     hl
        ld      (hl), b
        jr      getl_loop

getl_repeat:
        ; C: Key code
        ld      a, c
        cp      $0D                     ; Do NOT auto-repeat Enter (CR)
        jr      z, getl_loop
        cp      $1B                     ; Do NOT auto-repeat BREAK
        jr      z, getl_loop
        ld      c, REPEAT_DELAY_2
        jr      getl_process

getl_new_key:
        ; C: Key code
        ld      a, c
        ld      (LAST_KEY), a           ; Save new key state
        or      a
        jr      z, getl_loop            ; Key released (A = 0) -> continue
        ld      c, REPEAT_DELAY_1
getl_process:
        ; A: Key code, C: Repeat delay
        ld      b, 0
        cp      $20
        jr      c, getl_process_set_repeat
        ; If the key code is >= $20 (a printable character), double the repeat delay, as it's faster than control characters on PRNT. (暫定)
        push    af
        ld      a, c
        add     a, c
        ld      c, a
        ld      a, b
        adc     a, 0
        ld      b, a
        pop     af
getl_process_set_repeat:
        ld      hl, REPEAT_CNT
        ld      (hl), c
        inc     hl
        ld      (hl), b
        ; Check special keys
        cp      $0D                     ; CR (Enter)
        jr      z, getl_cr
        cp      $1B                     ; BREAK (Shift+Escape)
        jr      z, getl_break
        cp      $08
        jr      z, getl_echo            ; DEL: Alaways edit even in quotes
        cp      $22                     ; Quote (")
        jr      nz, getl_check_quote
        ; Toggle quote mode
        ld      a, (STRGF)
        xor     1
        ld      (STRGF), a
        ld      a, $22
        jr      getl_echo

getl_check_quote:
        cp      $11
        jr      c, getl_echo
        cp      $19
        jr      nc, getl_echo
        ld      b, a
        ld      a, (STRGF)
        or      a
        ld      a, b
        jr      z, getl_echo
        add     a, $b0
getl_echo:
        call    PRNT_IMPL               ; Echo character
        jr      getl_loop

getl_break:
        ld      a, $1B
        ld      (de), a                 ; Store $1B at start of buffer
        jr      getl_done_nl

getl_cr:
        call    SUSPEND_CURSOR
        push    de
        ld      a, (DSPY)
        or      a
        jr      z, getl_cr_not_2nd_row
        dec     a
        call    TEST_LINE_LINK
        jr      nz, getl_cr_linked_with_prev    ; Get previous row and current row
getl_cr_not_2nd_row:
        ld      a, (DSPY)
        call    TEST_LINE_LINK
        jr      nz, getl_cr_linked_with_next
        ; Get current row only
        ld      a, (DSPY)
        call    CALC_ROW_ADDR
        ld      bc, 40
        jr      getl_cr_capture

getl_cr_linked_with_prev:
        ld      a, (DSPY)
        dec     a
        call    CALC_ROW_ADDR
        jr      getl_cr_capture_80

getl_cr_linked_with_next:
        ; Get current row and next row
        ld      a, (DSPY)
        call    CALC_ROW_ADDR
getl_cr_capture_80:
        ld      bc, 80
getl_cr_capture:
        pop     de
        ; Search for the last non-space character in the row(s) to determine the effective length
        push    hl
        add     hl, bc
getl_cr_find_loop:
        ld      a, b
        or      c
        jr      z, getl_cr_find_done
        dec     hl
        ld      a, (hl)
        or      a
        jr      nz, getl_cr_find_done
        dec     bc
        jr      getl_cr_find_loop
getl_cr_find_done:
        pop     hl
        push    de
getl_cr_copy_loop:
        ld      a, b
        or      c
        jr      z, getl_cr_copy_done
        ld      a, (hl)
        call    VRAM_TO_ASCII_CONV
        ld      (de), a                 ; Store converted ASCII character into buffer
        inc     de
        inc     hl
        dec     bc
        jr      getl_cr_copy_loop
getl_cr_copy_done:
        ld      a, $0D
        ld      (de), a                 ; Terminate buffer with $0D
        pop     de
getl_done_nl:
        pop     hl
        pop     bc
        jp      LETNL_IMPL      ; then return
