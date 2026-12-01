; resync.s -- desync detection and recovery.
;
; Both consoles checksum their sim state every 64 ticks (LS_CKPART) and
; send it; the relay forwards it to the peer. Each compares the peer's CRC
; with its own record for the same tick. On a mismatch:
;   guest: sends RESYNC once and keeps playing
;   host:  waits for a quiet moment (RS_QUIET, capped at RS_PEND_MAX ticks),
;          then streams its state straight out of RAM (image.inc): BEGIN(R),
;          chunks, END. Both sides then re-baseline: tick := R, input rings
;          neutral, watermark R+d-1.
; The guest freezes on BEGIN (LS_HOLD, in its gate) and writes each chunk
; into its own RAM as it lands. Both touch the world at the same point of a
; tick -- in the gate, between passes -- and nothing the sim owns moves
; there (the VBI and interrupts write none of it: hooks.s). Stale INPUT
; frames from before the push carry ticks below the new watermark and are
; dropped (R is 16 ticks out for that).
;
; STATE frame: [len][08][pos_lo][pos_hi][data...]; pos_hi = $FF marks a
; control frame: pos_lo 0 = BEGIN (payload R_lo, R_hi), 1 = END.

RS_PEND_MAX     = 225           ; ticks (15 s) to wait for a quiet moment

; RS_CLR_CRC -- invalidate every record. NOT zero: a zeroed record reads as
; a real one for tick 0 with CRC 0. A tick_lo of $FF never occurs in a
; record (they are all on 64-tick boundaries).
.proc RS_CLR_CRC
        lda     #$FF
        ldx     #31
:       sta     OWN_CRC,x
        dex
        bpl     :-
        rts
.endproc

; RS_SLOT -- X = record offset for tick (A = lo, Y = hi): ((tick >> 6) & 7) * 4
.proc RS_SLOT
        sta     ZP_T1
        tya
        and     #1
        asl     a
        asl     a
        sta     ZP_T2
        lda     ZP_T1
        lsr     a
        lsr     a
        lsr     a
        lsr     a
        lsr     a
        lsr     a
        ora     ZP_T2
        asl     a
        asl     a
        tax
        rts
.endproc

; RS_RECORD_CRC -- keep our (tick, CRC) for the peer's report.
.proc RS_RECORD_CRC
        lda     TICK_LO
        ldy     TICK_HI
        jsr     RS_SLOT
        lda     TICK_LO
        sta     OWN_CRC,x
        lda     TICK_HI
        sta     OWN_CRC+1,x
        lda     CRC_LO
        sta     OWN_CRC+2,x
        lda     CRC_HI
        sta     OWN_CRC+3,x
        rts
.endproc

; RS_ON_CRC -- the peer's CRC: FRMBUF+2/3 tick, +4/5 crc.
.proc RS_ON_CRC
        lda     NET_ACTIVE
        beq     @out
        lda     RESYNC_HOLD
        ora     RS_PEND
        bne     @out            ; already recovering
        lda     FRMBUF+2
        ldy     FRMBUF+3
        jsr     RS_SLOT
        lda     OWN_CRC,x
        cmp     FRMBUF+2
        bne     @out            ; no record for that tick (yet, or any more)
        lda     OWN_CRC+1,x
        cmp     FRMBUF+3
        bne     @out
        lda     OWN_CRC+2,x
        cmp     FRMBUF+4
        bne     @bad
        lda     OWN_CRC+3,x
        cmp     FRMBUF+5
        beq     @out            ; agreed
@bad:   ; wanted, but not acted on here: RS_PENDING waits for a quiet moment.
        ; The guest keeps playing until BEGIN arrives.
        lda     CRC_MIS
        cmp     #$FF
        beq     :+
        inc     CRC_MIS
:       lda     #1
        sta     RS_PEND
        lda     #0
        sta     RS_PTMO
        lda     NET_ROLE
        beq     @out            ; host: RS_PENDING drives the push
        lda     #3              ; guest: ask once
        sta     TXBUF
        lda     #FT_RESYNC
        sta     TXBUF+1
        lda     FRMBUF+2
        sta     TXBUF+2
        lda     FRMBUF+3
        sta     TXBUF+3
        ldx     #4
        jmp     NET_WRITE
@out:   rts
.endproc

; RS_ON_REQ -- the guest asked for a push (host only, once).
.proc RS_ON_REQ
        lda     NET_ROLE
        bne     @out
        lda     RESYNC_HOLD
        ora     RS_PEND
        bne     @out
        lda     #1
        sta     RS_PEND
        lda     #0
        sta     RS_PTMO
@out:   rts
.endproc

; RS_PENDING -- host, once per tick (after T++): push when quiet or capped.
.proc RS_PENDING
        lda     RS_PEND
        beq     @out
        lda     NET_ROLE
        ora     RESYNC_HOLD
        bne     @out
        lda     RS_PTMO
        cmp     #$FF
        beq     :+
        inc     RS_PTMO
:       jsr     RS_QUIET
        beq     @tmo
        lda     #1              ; quiet: the swap should be invisible
        bne     @go
@tmo:   lda     RS_PTMO
        cmp     #RS_PEND_MAX
        bcc     @out
        lda     #2              ; gave up waiting: pushing mid-play
@go:    sta     RS_GATE
        lda     RS_PTMO
        sta     RS_WAITED
        jmp     RS_PUSH
@out:   rts
.endproc

; RS_QUIET -- Z clear if now is a good moment to replace the world: the
; options screen, or the pick screen (the ball is dead, the field still).
; The phase byte, not the clock: the clock runs on after a play ends.
.proc RS_QUIET
        lda     G_STATE
        cmp     #$84
        beq     @yes
        cmp     #$07
        beq     @yes
        cmp     #$00
        beq     @yes
        lda     #0
        rts
@yes:   lda     #1
        rts
.endproc

; ---------------------------------------------------------------------------
; RS_PUSH -- host: BEGIN(R), the image region by region, END, re-baseline.
; Runs to completion in the gate: the sim cannot move underneath it.
.proc RS_PUSH
        jsr     RS_ENTER_HOLD
        lda     TICK_LO
        clc
        adc     #16
        sta     RS_R_LO
        lda     TICK_HI
        adc     #0
        sta     RS_R_HI
        lda     #5              ; BEGIN
        sta     TXBUF
        lda     #FT_STATE
        sta     TXBUF+1
        lda     #0
        sta     TXBUF+2
        lda     #$FF
        sta     TXBUF+3
        lda     RS_R_LO
        sta     TXBUF+4
        lda     RS_R_HI
        sta     TXBUF+5
        ldx     #6
        jsr     NET_WRITE
        lda     #0
        sta     RS_POS_LO
        sta     RS_POS_HI
@chunk: jsr     IMG_LOCATE      ; ZP_PTR = where pos is, ZP_T1/T2 = left
        bcs     @end            ;   in its region; C set past the end
        lda     ZP_T2
        bne     @full
        lda     ZP_T1
        cmp     #RS_CHUNK
        bcc     @n
@full:  lda     #RS_CHUNK
@n:     sta     RS_N
        clc
        adc     #3
        sta     TXBUF
        lda     #FT_STATE
        sta     TXBUF+1
        lda     RS_POS_LO
        sta     TXBUF+2
        lda     RS_POS_HI
        sta     TXBUF+3
        ldy     #0
:       lda     (ZP_PTR),y
        sta     TXBUF+4,y
        iny
        cpy     RS_N
        bne     :-
        lda     RS_N
        clc
        adc     #4
        tax
        jsr     NET_WRITE
        lda     RS_POS_LO
        clc
        adc     RS_N
        sta     RS_POS_LO
        bcc     @chunk
        inc     RS_POS_HI
        jmp     @chunk
@end:   lda     #3              ; END
        sta     TXBUF
        lda     #FT_STATE
        sta     TXBUF+1
        lda     #1
        sta     TXBUF+2
        lda     #$FF
        sta     TXBUF+3
        ldx     #4
        jsr     NET_WRITE
        jmp     RS_REBASE
.endproc

; IMG_LOCATE -- for image position RS_POS_LO/HI: ZP_PTR = its address and
; ZP_T1/ZP_T2 = the bytes left in its region (C clear), or C set if it is
; past the image.
.proc IMG_LOCATE
        lda     RS_POS_LO
        sta     ZP_T3
        lda     RS_POS_HI
        sta     ZP_T4
        ldx     #0
@r:     lda     IMG_TBL+2,x
        ora     IMG_TBL+3,x
        beq     @past
        ; pos < count ?
        lda     ZP_T3
        cmp     IMG_TBL+2,x
        lda     ZP_T4
        sbc     IMG_TBL+3,x
        bcc     @in
        lda     ZP_T3           ; pos -= count
        sec
        sbc     IMG_TBL+2,x
        sta     ZP_T3
        lda     ZP_T4
        sbc     IMG_TBL+3,x
        sta     ZP_T4
        txa
        clc
        adc     #4
        tax
        jmp     @r
@in:    lda     IMG_TBL,x       ; address = base + pos
        clc
        adc     ZP_T3
        sta     ZP_PTR
        lda     IMG_TBL+1,x
        adc     ZP_T4
        sta     ZP_PTR+1
        lda     IMG_TBL+2,x     ; left = count - pos
        sec
        sbc     ZP_T3
        sta     ZP_T1
        lda     IMG_TBL+3,x
        sbc     ZP_T4
        sta     ZP_T2
        clc
        rts
@past:  sec
        rts
.endproc

; ---------------------------------------------------------------------------
; RS_ON_STATE -- guest: a STATE frame in FRMBUF.
.proc RS_ON_STATE
        lda     NET_ACTIVE
        bne     :+
        rts
:       lda     FRMBUF+3
        cmp     #$FF
        beq     @ctl
        ; Data is only legitimate inside a hold a BEGIN opened. Outside one
        ; a "STATE" frame is a misparse, and its position would aim a write
        ; anywhere.
        lda     RESYNC_HOLD
        beq     @bad
        lda     NET_ROLE
        beq     @bad            ; the host never takes one
        lda     FRMBUF
        sec
        sbc     #3
        beq     @bad
        bcc     @bad
        sta     RS_N
        lda     FRMBUF+2
        sta     RS_POS_LO
        lda     FRMBUF+3
        sta     RS_POS_HI
        jsr     IMG_LOCATE
        bcs     @bad            ; past the image
        lda     ZP_T2           ; n <= left in this region
        bne     @inb
        lda     ZP_T1
        cmp     RS_N
        bcc     @bad
@inb:   ldy     #0
:       lda     FRMBUF+4,y
        sta     (ZP_PTR),y
        iny
        cpy     RS_N
        bne     :-
        rts
@ctl:   lda     FRMBUF+2
        bne     @endf
        lda     FRMBUF
        cmp     #5
        bcc     @bad
        lda     NET_ROLE
        beq     @bad
        jsr     RS_ENTER_HOLD   ; BEGIN
        lda     FRMBUF+4
        sta     RS_R_LO
        lda     FRMBUF+5
        sta     RS_R_HI
        rts
@endf:  cmp     #1
        bne     @out
        lda     RESYNC_HOLD
        beq     @out            ; no hold open: not our END
        jmp     RS_REBASE
@bad:   lda     DIAG_REJ        ; a misframed stream got this far
        cmp     #$FF
        beq     @out
        inc     DIAG_REJ
@out:   rts
.endproc

; ---------------------------------------------------------------------------
.proc RS_ENTER_HOLD
        lda     #1
        sta     RESYNC_HOLD
        lda     #0
        sta     RS_TO_LO
        sta     RS_TO_HI
        jmp     RS_CLR_CRC
.endproc

.proc RS_REBASE
        lda     HUD_RSY
        cmp     #$FF
        beq     :+
        inc     HUD_RSY
:       lda     #0
        sta     RS_PEND
        sta     RS_PTMO
        sta     POST_PEND
        sta     CAP_DONE
        ldx     #63             ; every input ring back to neutral
:       lda     NEUTRAL,x
        sta     LOC_RING,x
        sta     RMT_RING,x
        dex
        bpl     :-
        lda     RS_R_LO
        sta     TICK_LO
        lda     RS_R_HI
        sta     TICK_HI
        ; watermark = R + d - 1
        lda     RS_R_LO
        clc
        adc     NET_DELAY
        sta     ZP_T1
        lda     RS_R_HI
        adc     #0
        sta     ZP_T2
        lda     ZP_T1
        sec
        sbc     #1
        sta     RMT_WM_LO
        lda     ZP_T2
        sbc     #0
        sta     RMT_WM_HI
        jsr     RS_CLR_CRC
        lda     #$FF            ; a CRC folded across the rebase is void
        sta     CK_NEXT
        lda     #0
        sta     RESYNC_HOLD
        sta     LS_WAITC_LO
        sta     LS_WAITC_HI
        rts
.endproc
