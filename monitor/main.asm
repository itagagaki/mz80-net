        .org $0000

MONITOR:
        DI
        LD SP, $10F0
        LD HL, $D000
        LD (HL), $08    ; 'H'
        INC HL
        LD (HL), $09    ; 'I'
        HALT
