; image.inc -- what the CRC covers and what a resync replaces.
;
; The sim's state, from emu/profile.lua's write map: zero page $19-$FD and
; $0220-$0554, minus what is not the sim's or not deterministic:
;   $1A          the sound sequencer's frame count (VBI)
;   $1C          ours
;   $3D-$4C      the sound engine's pointers (the VBI plays them)
;   $DF-$E7      attract-mode colours (VBI, display only)
;   $03A8        the stock keypad handler's lock
;   $03AD        G_PACE: counted down by the VBI in real frames
;   $03AE-$03B5  the sound voices (VBI)
;   $03FB-$03FD  the stock keypad handler's code and per-port frame counts
; plus the sim's RANDOM (RNG_LO/HI). The screens, the display list and the
; player/missile graphics are drawn from that state; the resync image
; carries the display list and PMG too (the game erases sprites where its
; state says they were), not the two 6K screens.

        .segment "RODATA"
; CK_TBL: address, count (1-255); a count of 0 ends a part.
CK_TBL:
CK_P0:  .word   $0019
        .byte   1
        .word   $001B
        .byte   1
        .word   $001D
        .byte   $3D-$1D
        .word   $004D
        .byte   $DF-$4D
        .word   $00E8
        .byte   $FE-$E8
        .word   0
        .byte   0
CK_P1:  .word   $0220
        .byte   255
        .word   0
        .byte   0
CK_P2:  .word   $031F
        .byte   $03A8-$031F
        .word   $03A9
        .byte   $03AD-$03A9
        .word   $03B6
        .byte   $03FB-$03B6
        .word   0
        .byte   0
CK_P3:  .word   $03FE
        .byte   255
        .word   $04FD
        .byte   $0555-$04FD
        .word   RNG_LO
        .byte   2
        .word   0
        .byte   0
CK_PARTS:
        .byte   CK_P0-CK_TBL, CK_P1-CK_TBL, CK_P2-CK_TBL, CK_P3-CK_TBL

; IMG_TBL: address, count (16 bits); a count of 0 ends it. The image is the
; regions end to end; a STATE chunk never crosses one.
IMG_TBL:
        .word   $0019, 1
        .word   $001B, 1
        .word   $001D, $3D-$1D
        .word   $004D, $DF-$4D
        .word   $00E8, $FE-$E8
        .word   $0220, $03A8-$0220
        .word   $03A9, $03AD-$03A9
        .word   $03B6, $03FB-$03B6
        .word   $03FE, $0555-$03FE
        .word   RNG_LO, 2
        .word   G_DLIST, G_DLIST_END+3-G_DLIST
        .word   $2300, $0500
        .word   0, 0
        .segment "CODE"
IMG_TOTAL = 1+1+($3D-$1D)+($DF-$4D)+($FE-$E8)+($03A8-$0220)+($03AD-$03A9)+($03FB-$03B6)+($0555-$03FE)+2+(G_DLIST_END+3-G_DLIST)+$0500
RS_CHUNK        = 64            ; data bytes per STATE frame (len = n + 3)
