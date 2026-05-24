;==============================================================
; paddle4.asm  -  Atari 2600 four-paddle tester
;==============================================================
; Reads all FOUR paddles (INPT0..INPT3) and shows each as a
; coloured vertical bar with its raw value (hex) underneath.
;
; It demonstrates two techniques worth stealing:
;
; 1) MAXIMUM-RANGE PADDLE READ.
;    A paddle is an RC circuit: dump its capacitor (VBLANK bit7),
;    release it, then count scanlines until INPTx bit7 flips high.
;    Bigger pot resistance = slower charge = higher count. Most
;    code only counts during the 192 visible lines, which throws
;    away resolution at both ends. Here we count over the WHOLE
;    frame - VBLANK + visible + overscan (~250 lines) - so the
;    count spans ~$00..$FC instead of ~$00..$C0. (See Count4 and
;    the three counting loops.)
;
; 2) FOUR COLOURS ON THE SAME SCANLINE (via flicker).
;    The TIA has only three independent colour registers
;    (COLUP0, COLUP1, COLUPF), so four differently-coloured bars
;    can't share a scanline. We sidestep that the classic 2600
;    way - alternating frames:
;       even frame -> paddles 0 & 2  (columns 1 & 3)
;       odd  frame -> paddles 1 & 3  (columns 2 & 4)
;    Two bars per frame = two colours per frame; the eye fuses the
;    pair of frames into four columns at ~30 Hz (a little flicker).
;
; Bars are double-size players (P0=COLUP0, P1=COLUP1), 16 px wide.
; The hex strip reuses those same two players as TWO copies each
; (NUSIZ "2 copies wide"), reloading GRP0/GRP1 mid-line so the
; second copy shows the OTHER paddle's digits - i.e. four digits
; from two sprites.
;
; NTSC, 262 scanlines. Assembles with DASM (-f3). MIT licensed.
;==============================================================

    processor 6502
    include "vcs.h"
    include "macro.h"

; live charge counters (reset + counted each frame)
Charge0 = $80
Charge1 = $81
Charge2 = $82
Charge3 = $83
; latched values from the previous frame (what we display)
Raw0    = $84
Raw1    = $85
Raw2    = $86
Raw3    = $87
; per-frame display state
Parity  = $88              ; 0 => draw 0,2 ; 1 => draw 1,3
BarTopL = $89
BarTopR = $8A
Temp    = $8B
ScaleTmp = $8C
RawL    = $8D              ; active left paddle raw value
RawR    = $8E              ; active right paddle raw value
; digit-glyph pointers (lo,hi) for the 2-copy hex strip
PtrLhi  = $8F              ; left number, high hex digit  ($8F/$90)
PtrLlo  = $91              ; left number, low  hex digit  ($91/$92)
PtrRhi  = $93              ; right number, high hex digit ($93/$94)
PtrRlo  = $95              ; right number, low  hex digit ($95/$96)

; four bar/number colors
COL0 = $48                 ; red
COL1 = $C8                 ; green
COL2 = $88                 ; blue
COL3 = $1C                 ; yellow

BARLINES = 183             ; bar height + bar-loop line count

    org $F000

Reset:
    CLEAN_START

;==============================================================
NextFrame:

;--- (1) VSYNC (3 lines) + dump paddle caps -----------------
    lda #2
    sta VSYNC
    lda #$82               ; VBLANK on (bit1) + dump caps (bit7)
    sta VBLANK
    sta WSYNC
    sta WSYNC
    sta WSYNC
    lda #0
    sta VSYNC

;--- (2) VBLANK logic region (timer-paced; absorbs variable logic) ---
    lda #5                 ; expiry mid-line; covers worst-case logic
    sta TIM64T
    ; latch previous counts, reset for this frame
    lda Charge0
    sta Raw0
    lda Charge1
    sta Raw1
    lda Charge2
    sta Raw2
    lda Charge3
    sta Raw3
    lda #0
    sta Charge0
    sta Charge1
    sta Charge2
    sta Charge3

    ; toggle frame parity
    lda Parity
    eor #1
    sta Parity
    bne OddSel
    lda Raw0
    sta RawL
    lda Raw2
    sta RawR
    lda #COL0
    sta COLUP0
    lda #COL2
    sta COLUP1
    jmp SelDone
OddSel:
    lda Raw1
    sta RawL
    lda Raw3
    sta RawR
    lda #COL1
    sta COLUP0
    lda #COL3
    sta COLUP1
SelDone:
    ; bar tops from the active pair
    lda RawL
    jsr ScaleTop
    sta BarTopL
    lda RawR
    jsr ScaleTop
    sta BarTopR

    ; digit pointers: left number (RawL) hi/lo nibble glyphs
    lda RawL
    and #$0F
    asl
    asl
    asl
    clc
    adc #<DigitGfx
    sta PtrLlo
    lda #>DigitGfx
    sta PtrLlo+1
    lda RawL
    lsr
    lsr
    lsr
    lsr
    asl
    asl
    asl
    clc
    adc #<DigitGfx
    sta PtrLhi
    lda #>DigitGfx
    sta PtrLhi+1
    ; right number (RawR)
    lda RawR
    and #$0F
    asl
    asl
    asl
    clc
    adc #<DigitGfx
    sta PtrRlo
    lda #>DigitGfx
    sta PtrRlo+1
    lda RawR
    lsr
    lsr
    lsr
    lsr
    asl
    asl
    asl
    clc
    adc #<DigitGfx
    sta PtrRhi
    lda #>DigitGfx
    sta PtrRhi+1

    lda #$05               ; double-size players = 16 px bars
    sta NUSIZ0
    sta NUSIZ1

WaitLogic:
    lda INTIM              ; hold until the timer-paced logic region ends
    bne WaitLogic
    sta WSYNC

;--- (2b) position the two bar columns (parity-dependent) ----
    lda Parity
    bne PosOdd
    ; even: P0 @ col1, P1 @ col3
    SLEEP 19
    sta RESP0
    SLEEP 18
    sta RESP1
    jmp PosDone
PosOdd:
    ; odd: P0 @ col2, P1 @ col4
    SLEEP 29
    sta RESP0
    SLEEP 18                ; 63 px gap (match col3) so col4 bar lines up with its text
    sta RESP1
PosDone:
    sta WSYNC

;--- (2c) release caps, count remaining VBLANK lines ---------
    lda #2
    sta VBLANK             ; bit7=0 release (charging starts)
    ldx #30                ; tune so total frame = 262 scanlines
VbCount:
    sta WSYNC
    jsr Count4
    dex
    bne VbCount

;==============================================================
; (3) Visible: bars (183) + position line + hex strip (8)
;==============================================================
    lda #0
    sta VBLANK
    sta COLUBK
    ldy #0
BarLoop:
    sta WSYNC
    cpy BarTopL            ; left bar on when y >= BarTopL
    lda #0
    bcc OffL
    lda #$FF
OffL:
    sta GRP0
    cpy BarTopR            ; right bar
    lda #0
    bcc OffR
    lda #$FF
OffR:
    sta GRP1
    bit INPT0              ; count all 4 paddles
    bmi B1
    inc Charge0
B1:
    bit INPT1
    bmi B2
    inc Charge1
B2:
    bit INPT2
    bmi B3
    inc Charge2
B3:
    bit INPT3
    bmi B4
    inc Charge3
B4:
    iny
    cpy #BARLINES
    bne BarLoop

;--- position line: bars off, switch to 2 wide copies, move P1 ---
    sta WSYNC
    lda #0
    sta GRP0
    sta GRP1
    lda #$04               ; 2 copies wide (64 px) = column spacing
    sta NUSIZ0
    sta NUSIZ1
    lda Parity             ; re-strobe P1 to (col_left + ~9) for the ones digit
    bne TPosOdd
    SLEEP 6
    sta RESP1
    jmp TextEven
TPosOdd:
    SLEEP 16
    sta RESP1
    jmp TextOdd

;--- hex strip: even (numbers under col1, col3) ---
TextEven:
    lda #$0E               ; hex digits = white (uniform)
    sta COLUP0
    sta COLUP1
    ldy #0
TextEvenLoop:
    sta WSYNC
    lda (PtrLhi),y         ; left tens  -> copy0 of P0
    sta GRP0
    lda (PtrLlo),y         ; left ones  -> copy0 of P1
    sta GRP1
    SLEEP 11               ; let copy0 draw, then reload for copy1
    lda (PtrRhi),y         ; right tens -> copy1 of P0
    sta GRP0
    lda (PtrRlo),y         ; right ones -> copy1 of P1
    sta GRP1
    iny
    cpy #8
    bne TextEvenLoop
    jmp TextDone

;--- hex strip: odd (numbers under col2, col4) ---
TextOdd:
    lda #$0E               ; hex digits = white (uniform)
    sta COLUP0
    sta COLUP1
    ldy #0
TextOddLoop:
    sta WSYNC
    lda (PtrLhi),y
    sta GRP0
    lda (PtrLlo),y
    sta GRP1
    SLEEP 22
    lda (PtrRhi),y
    sta GRP0
    lda (PtrRlo),y
    sta GRP1
    iny
    cpy #8
    bne TextOddLoop

TextDone:
    sta WSYNC              ; bound the last text line (kills the 76-cycle parity straddle)
    lda #0
    sta GRP0
    sta GRP1

;--- (4) Overscan (30 lines), keep counting -----------------
    lda #2
    sta VBLANK
    ldx #30
OsLoop:
    sta WSYNC
    jsr Count4
    dex
    bne OsLoop

    jmp NextFrame

;==============================================================
; Count4 - bump each paddle's counter while its cap is charging
;==============================================================
Count4:
    bit INPT0
    bmi C1
    inc Charge0
C1:
    bit INPT1
    bmi C2
    inc Charge1
C2:
    bit INPT2
    bmi C3
    inc Charge2
C3:
    bit INPT3
    bmi C4
    inc Charge3
C4:
    rts

;==============================================================
; ScaleTop - A = raw (0..252) -> A = bar top = 183 - min(raw*3/4,183)
;==============================================================
ScaleTop:
    sta Temp               ; raw
    lsr
    lsr                    ; raw/4
    sta ScaleTmp
    lda Temp
    sec
    sbc ScaleTmp           ; raw * 3/4
    cmp #BARLINES          ; constant-time clamp (both paths equal cycles)
    bcs StClamp
    bcc StOk
StClamp:
    lda #BARLINES
StOk:
    sta ScaleTmp           ; scaled height
    lda #BARLINES
    sec
    sbc ScaleTmp           ; top = 183 - height
    rts

;==============================================================
; Hex digit font: 16 glyphs (0-F) x 8 rows, page-aligned, top-first
;==============================================================
    align 256
DigitGfx:
    .byte %01111100,%11000110,%11000110,%11000110,%11000110,%11000110,%01111100,%00000000 ; 0
    .byte %00011000,%00111000,%00011000,%00011000,%00011000,%00011000,%01111110,%00000000 ; 1
    .byte %01111100,%11000110,%00000110,%00001100,%00110000,%11000000,%11111110,%00000000 ; 2
    .byte %01111100,%11000110,%00000110,%00111100,%00000110,%11000110,%01111100,%00000000 ; 3
    .byte %00001100,%00011100,%00111100,%01101100,%11001100,%11111110,%00001100,%00000000 ; 4
    .byte %11111110,%11000000,%11111100,%00000110,%00000110,%11000110,%01111100,%00000000 ; 5
    .byte %00111100,%01100000,%11000000,%11111100,%11000110,%11000110,%01111100,%00000000 ; 6
    .byte %11111110,%00000110,%00001100,%00011000,%00110000,%00110000,%00110000,%00000000 ; 7
    .byte %01111100,%11000110,%11000110,%01111100,%11000110,%11000110,%01111100,%00000000 ; 8
    .byte %01111100,%11000110,%11000110,%01111110,%00000110,%00001100,%01111000,%00000000 ; 9
    .byte %00111000,%01101100,%11000110,%11000110,%11111110,%11000110,%11000110,%00000000 ; A
    .byte %11111100,%11000110,%11000110,%11111100,%11000110,%11000110,%11111100,%00000000 ; B
    .byte %01111100,%11000110,%11000000,%11000000,%11000000,%11000110,%01111100,%00000000 ; C
    .byte %11111000,%11001100,%11000110,%11000110,%11000110,%11001100,%11111000,%00000000 ; D
    .byte %11111110,%11000000,%11000000,%11111000,%11000000,%11000000,%11111110,%00000000 ; E
    .byte %11111110,%11000000,%11000000,%11111000,%11000000,%11000000,%11000000,%00000000 ; F

;==============================================================
    org $FFFC
    .word Reset
    .word Reset
