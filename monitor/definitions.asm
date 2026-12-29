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
LINE_LINK       equ     $1173           ; MANG: Line link table (25 bits)
MANG_SIZE       equ     27              ; Size of the MANG
FLASH           equ     $118E           ; Saved char at the cursor-position to restore the display character when the cursor changes from on to off (SP-1002 compatible)
FLPST           equ     $118F           ; Absolute cursor address
FLSST           equ     $1191           ; Cursor flash status: 0 = cursor off, 1 = cursor on (SP-1002 compatible)
FLSDT           equ     $1192           ; Character code of the cursor (SP-1002 compatible)
AMPM            equ     $119B           ; AM/PM flag of the internal clock
TIMFG           equ     $119C           ; Clock working flag ($F0: working)
BUFFER          equ     $11A3           ; Line input buffer (SP-1002 compatible)
BUFFER_SIZE     equ     81              ; Size of the line input buffer

BLINK_CNT       equ     $118B           ; Frame counter for blink
LAST_KEY        equ     $118C           ; Previous key code for edge detection
REPEAT_CNT      equ     $118D           ; Repeat counter for key repeat handling

; Definitions
CURSOR_CODE     equ     $EF             ; $EF: Negative checkered pattern block cursor display code
REPEAT_DELAY_1  equ     30              ; Delay before key repeat starts (in frames)
REPEAT_DELAY_2  equ     5               ; Delay between repeated keys (in frames)
