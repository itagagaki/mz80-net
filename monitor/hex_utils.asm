; ==============================================================================
; hex_utils.asm - SP-1002 Hexadecimal Conversion & Output Routines
; ==============================================================================

; ------------------------------------------------------------------------------
; PRTHL_IMPL ($03BA): Print HL as 4 hex digits
; Preserves BC, DE, HL
; ------------------------------------------------------------------------------
PRTHL_IMPL:
        ld      a, h
        call    PRTHX_IMPL
        ld      a, l
        jp      PRTHX_IMPL

; ------------------------------------------------------------------------------
; PRTHX_IMPL ($03C3): Print A as 2 hex digits
; Preserves BC, DE, HL
; ------------------------------------------------------------------------------
PRTHX_IMPL:
        push    af
        rrca
        rrca
        rrca
        rrca
        call    ASC_IMPL
        call    PRNT
        pop     af
        call    ASC_IMPL
        jp      PRNT

; ------------------------------------------------------------------------------
; ASC_IMPL ($03DA): Convert low nibble of A ($00..$0F) to ASCII ('0'..'9','A'..'F')
; Preserves BC, DE, HL
; ------------------------------------------------------------------------------
ASC_IMPL:
        and     $0F
        add     a, $90
        daa
        adc     a, $40
        daa
        ret

; ------------------------------------------------------------------------------
; HEX_IMPL ($03F9): Convert ASCII hex char in A to value $00..$0F
; Returns: A = value ($00..$0F), CY = 0 if valid, CY = 1 if invalid
; Preserves BC, DE, HL
; ------------------------------------------------------------------------------
HEX_IMPL:
        sub     '0'
        ret     c                       ; < '0' -> Invalid (CY = 1)
        cp      10
        ccf
        ret     nc                      ; '0'..'9' -> Valid (CY = 0)
        sub     'A' - '0' - 10
        cp      10
        ret     c                       ; Between '9' and 'A' -> Invalid (CY = 1)
        cp      16
        ccf                             ; 'A'..'F' -> CY = 0, >= 'G' -> CY = 1
        ret

; ------------------------------------------------------------------------------
; HLHEX_IMPL ($0410): Parse 4 hex chars at (DE) into HL, advancing DE by 4
; Returns: HL = 16-bit value, DE = DE + 4, CY = 0 if valid, CY = 1 on error
; Preserves BC
; ------------------------------------------------------------------------------
HLHEX_IMPL:
        call    TWOHEX_IMPL
        ret     c
        ld      h, a
        call    TWOHEX_IMPL
        ret     c
        ld      l, a
        ret

; ------------------------------------------------------------------------------
; TWOHEX_IMPL ($041F): Parse 2 hex chars at (DE) into A, advancing DE by 2
; Returns: A = 8-bit value, DE = DE + 2, CY = 0 if valid, CY = 1 on error
; Preserves BC, HL
; ------------------------------------------------------------------------------
TWOHEX_IMPL:
        push    bc
        ld      a, (de)
        call    HEX_IMPL
        jr      c, twohex_err
        rlca
        rlca
        rlca
        rlca
        ld      b, a
        inc     de
        ld      a, (de)
        call    HEX_IMPL
        jr      c, twohex_err
        or      b
        inc     de
        pop     bc
        or      a                       ; Ensure CY = 0
        ret
twohex_err:
        pop     bc
        scf                             ; Ensure CY = 1
        ret
