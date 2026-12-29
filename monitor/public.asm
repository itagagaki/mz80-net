; ==============================================================================
; SP-1002 Public Hex Print Routines ($038E / $0392)
; ==============================================================================
        .org    $03BA
PRTHL:
        ld      a, h
        call    PRTHX
        ld      a, l
        call    PRTHX
        ret

        .org    $03C3
PRTHX:
        push    af
        rrca
        rrca
        rrca
        rrca
        call    prthx_nibble
        pop     af
prthx_nibble:
        and     0Fh
        add     a, 30h
        cp      3Ah
        jr      c, prthx_out
        add     a, $07                  ; 'A'..'F' ($41..$46)
prthx_out:
        jp      PRNT                    ; Output via PRNT)

        .org    $0410
HLHEX:
        ret

        .org    $041F
_2HEX:
        ret

        .org    $0DDC
        jp      PRNT
