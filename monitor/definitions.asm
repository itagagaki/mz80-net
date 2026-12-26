; VRAM
VRAM_BASE       equ     $D000
VRAM_SIZE       equ     1000            ; 40 x 25

; I/O ports
KEY_PA          equ     $E000           ; 8255 Port A (Row select 0..9)
KEY_PB          equ     $E001           ; 8255 Port B (Column bits, active low)
PORT_C          equ     $E002           ; 8255 Port C (Bit 7 = /VBLK)

; Work area
DSPX            equ     $1171           ; Cursor X position (0..39) (SP-1002 compatible)
DSPY            equ     $1172           ; Cursor Y position (0..24) (SP-1002 compatible)
CURSOR_STAT     equ     $1174           ; 0 = hidden, 1 = visible
CURSOR_CHAR     equ     $1175           ; Saved char under cursor
BLINK_CNT       equ     $1176           ; Frame counter for blink
LAST_KEY        equ     $1177           ; Previous key code for edge detection
BUFFER          equ     $11A3           ; Line input buffer (SP-1002 compatible)
BUFFER_SIZE     equ     81              ; Size of the line input buffer

; Definitions
CURSOR_GLYPH    equ     $EF             ; $EF: Negative checkered pattern block cursor display code
