; lockstep.s -- delay-based input lockstep for RealSports Football.
;
; The sim clock: one tick is one main pass. The game's pass ends at $6428,
; where stock waits for the deferred VBI to count G_PACE below zero (every
; pass is 4 frames: emu/profile.lua). NET_GATE takes that wait over:
;
;   epilogue  tick T's: fold a CRC slice, every 64th tick record and send
;             the CRC, T++, the host's resync push when one is due
;   capture   local input -> LOC_RING[T+d]; INPUT(T+d) sent at once
;   pace      G_PACE < 0, pumping the network once a frame meanwhile
;   gate      until the peer's watermark reaches T, pumping; a stall
;             freezes the sim (the VBI touches nothing it owns: hooks.s)
;   feed      both seats' records into the game's input cells, the
;             calibration and K_CLOCK game-clock calls the VBI used to do
;
; Seats: host = the waiting player = seat 0 = controller 1 = HOMETEAM.

LS_TIMEOUT      = 10*60         ; gate frames before the peer is lost
RS_HOLD_TMO     = 20*60         ; hold frames before giving up

; ---------------------------------------------------------------------------
.proc NET_GATE
        inc     GATE_N
        lda     #0
        sta     STALLED
        lda     POST_PEND
        beq     @top
        jsr     LS_CRC_FOLD
.if ::TRACE
        jsr     LS_TRACE
.endif
        jsr     LS_POST
@top:   lda     NET_DROPPED
        beq     :+
        jmp     LS_GONE
:       lda     RESYNC_HOLD
        beq     :+
        jsr     LS_HOLD
        jmp     @top
:       lda     CAP_DONE
        bne     @pace
        jsr     LS_CAPTURE
        lda     NET_MODE
        cmp     #1
        bne     @pace
        jsr     SES_PUMP
        lda     B_RTCLOKL
        sta     PUMP_FR
        jmp     @top
        ; ---- pace: the 4 frames stock waits for ------------------------
@pace:  lda     G_PACE
        bmi     @peer
        lda     NET_MODE
        cmp     #1
        bne     @pace
        lda     B_RTCLOKL
        cmp     PUMP_FR
        beq     @pace
        sta     PUMP_FR
        jsr     SES_PUMP
        jmp     @top
        ; ---- gate: the peer's input for T -------------------------------
@peer:
.if ::STALL_N > 0
        ; det B: a STALL_N-frame stall every 64 ticks, to prove the sim
        ; does not care how long a tick takes
        lda     TICK_LO
        and     #$3F
        cmp     #$20
        bne     @nost
        lda     STALL_CNT
        bne     @nost
        lda     #1
        sta     STALL_CNT
        sta     STALLED
        ldx     #STALL_N
@sf:    lda     B_RTCLOKL
:       cmp     B_RTCLOKL
        beq     :-
        dex
        bne     @sf
@nost:
.endif
        lda     NET_MODE        ; local: nothing to wait for
        bne     :+
        jmp     @feed
:       lda     B_RTCLOKL
        sta     LS_FRAME
        lda     #0
        sta     LS_WAITC_LO
        sta     LS_WAITC_HI
@g:     lda     RMT_WM_LO       ; WM - T >= 0 ?
        sec
        sbc     TICK_LO
        sta     ZP_T3
        lda     RMT_WM_HI
        sbc     TICK_HI
        bpl     @run
        ; ---- stall -------------------------------------------------------
        lda     #1
        sta     STALLED
        jsr     SES_PUMP
        lda     NET_DROPPED
        beq     :+
        jmp     LS_GONE
:       lda     RESYNC_HOLD     ; a BEGIN landed while we waited
        beq     :+
        jsr     LS_HOLD
        jmp     @top
:       lda     B_RTCLOKL       ; count frames, not pumps
        cmp     LS_FRAME
        beq     @g
        sta     LS_FRAME
        lda     HUD_STL
        cmp     #$FF
        beq     :+
        inc     HUD_STL
:       inc     LS_WAITC_LO
        bne     :+
        inc     LS_WAITC_HI
:       lda     LS_WAITC_HI
        cmp     #>LS_TIMEOUT
        bcc     @g
        lda     LS_WAITC_LO
        cmp     #<LS_TIMEOUT
        bcc     @g
        lda     #0
        sta     PEER_WHY        ; we timed out, no clean goodbye
        lda     #1
        sta     NET_DROPPED
        jmp     LS_GONE
@run:   bne     @l15            ; slack, for the HUD and the rigs
        lda     ZP_T3
        cmp     #16
        bcc     :+
@l15:   lda     #15
:       sta     HUD_LEAD
@feed:  jsr     LS_FEED
.if ::HUD
        jsr     HUD_UPDATE
.endif
        lda     TICK_LO
        sta     FED_LO
        lda     TICK_HI
        sta     FED_HI
        lda     #1
        sta     POST_PEND
.if ::STALL_N > 0
        lda     TICK_LO
        and     #$3F
        cmp     #$20
        beq     :+
        lda     #0
        sta     STALL_CNT
:
.endif
.if ::JITTER
        jsr     LS_JITTER
.endif
        lda     STALLED
        beq     @out
        ; after a stall the pass starts at the top of a frame, as stock's
        ; always does: its page flip lands in vertical blank
        lda     B_RTCLOKL
:       cmp     B_RTCLOKL
        beq     :-
@out:   rts
.endproc

; ---------------------------------------------------------------------------
; LS_START -- arm the engine at tick 0 (from START, or a local/SOLO boot).
.proc LS_START
        ldx     #63
:       lda     NEUTRAL,x
        sta     LOC_RING,x
        sta     RMT_RING,x
        dex
        bpl     :-
        lda     #0
        sta     TICK_LO
        sta     TICK_HI
        sta     RMT_WM_HI
        sta     NET_DROPPED
        sta     PEER_SCR
        sta     RESYNC_HOLD
        sta     RS_PEND
        sta     LS_WAITC_LO
        sta     LS_WAITC_HI
        sta     POST_PEND
        sta     CAP_DONE
        sta     KEY_PEND
        sta     TOP_PEND
        sta     TRIG_PEND
        sta     STALL_CNT
        sta     HUD_STL
        sta     HUD_HLD
        sta     HUD_RSY
        sta     CRC_MIS
        lda     #$FF
        sta     CK_NEXT
        lda     NET_DELAY
        sec
        sbc     #1
        sta     RMT_WM_LO       ; ticks 0..d-1 are known: neutral
        bcs     :+
        dec     RMT_WM_HI       ; d = 0 (local): WM = -1
:       jsr     RS_CLR_CRC
        ; the sim's RANDOM from the server's seed: both consoles run the
        ; same sequence, a new one every match (never 0: xorshift sticks)
        lda     SEED_LO
        sta     RNG_LO
        lda     SEED_HI
        sta     RNG_HI
        ora     RNG_LO
        bne     :+
        lda     #$A5
        sta     RNG_LO
:       ; fuzz streams, per side, so a rig is reproducible
        lda     #$34
        ldx     #$12
        ldy     NET_ROLE
        beq     :+
        lda     #$78
        ldx     #$56
:       sta     FUZ_LO
        stx     FUZ_HI
        lda     #$78
        sta     FUZ2_LO
        lda     #$56
        sta     FUZ2_HI
        lda     #$E1
        sta     JIT_LO
        lda     #$AC
        sta     JIT_HI
        ldx     #7
:       lda     NEUTRAL,x
        sta     FUZ_CUR,x
        dex
        bpl     :-
        lda     #1
        sta     NET_ACTIVE
        rts
.endproc

        .segment "RODATA"
; A neutral record for every slot: pots centred, no buttons, no key.
NEUTRAL:
        .repeat 16
        .byte   $72, $72, $00, $00
        .endrepeat
        .segment "CODE"

; ---------------------------------------------------------------------------
; LS_CAPTURE -- this console's input for tick T+d into LOC_RING, and out on
; the wire (net) or into the other seat's ring (SOLO).
.proc LS_CAPTURE
        lda     #1
        sta     CAP_DONE
        lda     NET_MODE
        bne     :+
        rts                     ; local: the feed reads the ports live
:       lda     TICK_LO
        clc
        adc     NET_DELAY
        sta     CAP_LO
        lda     TICK_HI
        adc     #0
        sta     CAP_HI
        lda     CAP_LO
        and     #15
        asl     a
        asl     a
        tax                     ; X = slot
.if ::FUZZ
        ldy     #0              ; our stream
        lda     NET_ROLE
        jsr     LS_FUZZ
        ldy     #0
:       lda     FUZ_CUR,y
        sta     LOC_RING,x
        inx
        iny
        cpy     #4
        bne     :-
        dex
        dex
        dex
        dex
.else
        lda     B_PADDL0
        sta     LOC_RING,x
        lda     B_PADDL0+1
        sta     LOC_RING+1,x
        jsr     LS_LOCAL_BTN
        sta     LOC_RING+2,x
        sei                     ; NET_KEY sets it from the keypad interrupt
        lda     KEY_PEND
        ldy     #0
        sty     KEY_PEND
        cli
        sta     LOC_RING+3,x
.endif
        lda     NET_MODE
        cmp     #2
        beq     @solo
        ; INPUT: [7][06][tick_lo][tick_hi][potX][potY][btn][key]
        lda     #7
        sta     TXBUF
        lda     #FT_INPUT
        sta     TXBUF+1
        lda     CAP_LO
        sta     TXBUF+2
        lda     CAP_HI
        sta     TXBUF+3
        ldy     #0
:       lda     LOC_RING,x
        sta     TXBUF+4,y
        inx
        iny
        cpy     #4
        bne     :-
        ldx     #8
        jmp     NET_WRITE
@solo:  ; the other seat: controller 2, or the second fuzz stream
.if ::FUZZ
        stx     ZP_T4
        ldy     #4
        lda     #1
        jsr     LS_FUZZ
        ldx     ZP_T4
        ldy     #4
:       lda     FUZ_CUR,y
        sta     RMT_RING,x
        inx
        iny
        cpy     #8
        bne     :-
.else
        lda     B_PADDL0+2
        sta     RMT_RING,x
        lda     B_PADDL0+3
        sta     RMT_RING+1,x
        lda     GTIA_TRIG0+1
        cmp     #1
        lda     #0
        rol     a
        eor     #1
        sta     RMT_RING+2,x
        lda     #0
        sta     RMT_RING+3,x
.endif
        lda     CAP_LO
        sta     RMT_WM_LO
        lda     CAP_HI
        sta     RMT_WM_HI
        rts
.endproc

; LS_LOCAL_BTN -- A = controller 1's buttons since the last capture: bit 0
; the bottom button (down now, or seen down by a VBI since), bit 1 the top
; button (its interrupt). Keeps X.
.proc LS_LOCAL_BTN
        lda     #0
        sta     ZP_T1
        lda     GTIA_TRIG0
        bne     :+
        inc     ZP_T1
:       lda     TRIG_PEND
        beq     :+
        lda     #1
        sta     ZP_T1
:       lda     #0
        sta     TRIG_PEND
        lda     TOP_PEND
        beq     :+
        lda     ZP_T1
        ora     #2
        sta     ZP_T1
:       lda     #0
        sta     TOP_PEND
        lda     ZP_T1
        rts
.endproc

; ---------------------------------------------------------------------------
; LS_FEED -- tick T's two records into the game.
.proc LS_FEED
        lda     NET_MODE
        bne     @rings
        ; local: the two ports, live; keys and top buttons reach the game
        ; through its own interrupt handlers
        lda     B_PADDL0
        sta     SEATREC
        lda     B_PADDL0+1
        sta     SEATREC+1
        lda     B_PADDL0+2
        sta     SEATREC+4
        lda     B_PADDL0+3
        sta     SEATREC+5
        ldx     #0
        jsr     LS_LOCAL_BTN
        and     #1
        sta     SEATREC+2
        lda     GTIA_TRIG0+1
        cmp     #1
        lda     #0
        rol     a
        eor     #1
        sta     SEATREC+6
        lda     #0
        sta     SEATREC+3
        sta     SEATREC+7
        jmp     LS_APPLY
@rings: lda     TICK_LO
        and     #15
        asl     a
        asl     a
        tax
        ldy     #0
        lda     NET_ROLE
        beq     :+
        ldy     #4              ; guest: ours is seat 1
:       lda     LOC_RING,x
        sta     SEATREC,y
        lda     LOC_RING+1,x
        sta     SEATREC+1,y
        lda     LOC_RING+2,x
        sta     SEATREC+2,y
        lda     LOC_RING+3,x
        sta     SEATREC+3,y
        tya
        eor     #4
        tay
        lda     RMT_RING,x
        sta     SEATREC,y
        lda     RMT_RING+1,x
        sta     SEATREC+1,y
        lda     RMT_RING+2,x
        sta     SEATREC+2,y
        lda     RMT_RING+3,x
        sta     SEATREC+3,y
        ; fall through
.endproc

; LS_APPLY -- SEATREC into the game: pots, buttons, keys, the options
; invariant, the VBI's calibration and the clock.
.proc LS_APPLY
        lda     G_CONSOL        ; the sim's pots off: they read 228
        and     #$04
        bne     @on
        lda     #POT_NOTREADY
        sta     SYN_POT
        sta     SYN_POT+1
        sta     SYN_POT+2
        sta     SYN_POT+3
        jmp     @btn
@on:    lda     SEATREC
        sta     SYN_POT
        lda     SEATREC+1
        sta     SYN_POT+1
        lda     SEATREC+4
        sta     SYN_POT+2
        lda     SEATREC+5
        sta     SYN_POT+3
@btn:   ldx     #0              ; seat
        ldy     #0              ; its record
@seat:  lda     SEATREC+2,y
        and     #1
        eor     #1
        sta     G_TRIG,x        ; 0 = pressed
        lda     SEATREC+2,y
        and     #2
        beq     :+
        lda     #0
        sta     G_TOP,x
:       lda     SEATREC+3,y
        beq     @nokey
        sec
        sbc     #1
        cmp     #$0F
        bcs     @nokey          ; not a key code: a wire value never
                                ;   reaches the game unchecked
        sta     ZP_T2
        ; the whitelist: in a match PRACTICE GAME (the computer plays the
        ; other side) is never chosen; * on the options screen is the only
        ; way to it
        cmp     #KEY_STAR
        bne     @kok
        cpx     #0
        bne     @kok
        lda     NET_MODE
        beq     @kok
        lda     G_STATE
        cmp     #$07
        beq     @nokey
@kok:   lda     ZP_T2
        sta     G_KEYTMP
        sta     G_KEY,x
        stx     ZP_T1
        sty     ZP_T4
        jsr     G_ATTRACT_RST
        ldx     ZP_T1
        ldy     ZP_T4
@nokey: iny
        iny
        iny
        iny
        inx
        cpx     #2
        bne     @seat
        lda     NET_MODE
        beq     :+
        lda     G_OPTIONS       ; and the invariant itself (Tennis 2.7)
        and     #<~OPT_PRACTICE
        sta     G_OPTIONS
:       jsr     NET_CALIB
.if ::NEG
        rts                     ; det-neg: the clock stays in the VBI
.endif
        lda     #K_CLOCK*QUICKCLOCK
        sta     CLK_N
:       jsr     G_CLOCK
        dec     CLK_N
        bne     :-
        rts
.endproc

; ---------------------------------------------------------------------------
; LS_HOLD -- resync hold (guest): the sim stays frozen here, pumping, until
; END rebases us (RESYNC_HOLD back to 0) or the peer is lost.
.proc LS_HOLD
        lda     B_RTCLOKL
        sta     LS_FRAME
        lda     #0
        sta     RS_TO_LO
        sta     RS_TO_HI
@l:     jsr     SES_PUMP
        lda     RESYNC_HOLD
        beq     @out
        lda     NET_DROPPED
        bne     @out
        lda     B_RTCLOKL
        cmp     LS_FRAME
        beq     @l
        sta     LS_FRAME
        lda     HUD_HLD
        cmp     #$FF
        beq     :+
        inc     HUD_HLD
:       inc     RS_TO_LO
        bne     :+
        inc     RS_TO_HI
:       lda     RS_TO_HI
        cmp     #>RS_HOLD_TMO
        bcc     @l
        lda     RS_TO_LO
        cmp     #<RS_HOLD_TMO
        bcc     @l
        lda     #0
        sta     PEER_WHY
        sta     RESYNC_HOLD
        lda     #1
        sta     NET_DROPPED
@out:   rts
.endproc

; ---------------------------------------------------------------------------
; LS_POST -- the epilogue of tick T, at the next gate.
.proc LS_POST
        lda     #0
        sta     POST_PEND
        sta     CAP_DONE
        lda     TICK_LO
        and     #$3F
        bne     @nocrc
        lda     CK_NEXT
        cmp     #4
        bne     @nocrc          ; void: a resync cut this one short
        lda     #$FF
        sta     CK_NEXT
        jsr     RS_RECORD_CRC
        lda     NET_MODE
        cmp     #1
        bne     @nocrc
        lda     #5
        sta     TXBUF
        lda     #FT_CRC
        sta     TXBUF+1
        lda     TICK_LO
        sta     TXBUF+2
        lda     TICK_HI
        sta     TXBUF+3
        lda     CRC_LO
        sta     TXBUF+4
        lda     CRC_HI
        sta     TXBUF+5
        ldx     #6
        jsr     NET_WRITE
@nocrc: inc     TICK_LO
        bne     :+
        inc     TICK_HI
:       lda     NET_MODE
        cmp     #1
        bne     :+
        jmp     RS_PENDING
:       rts
.endproc

; LS_CRC_FOLD -- at the gate, after tick T's pass and before its epilogue:
; nothing the sim owns moves now. The CRC for every 64th tick is folded
; over four gates, a quarter of the state each (T & $3F = $3D, $3E, $3F,
; $00), so no pass pays for all of it; both consoles fold the same bytes at
; the same ticks. A resync can land mid-fold; CK_NEXT then voids that CRC.
.proc LS_CRC_FOLD
        lda     TICK_LO
        clc
        adc     #3
        and     #$3F
        cmp     #4
        bcs     @out
        tax                     ; the part: 0-3
        bne     :+
        lda     #0
        sta     CRC_LO
        sta     CRC_HI
        sta     CK_NEXT
:       cpx     CK_NEXT
        bne     @out
        jsr     LS_CKPART
        inc     CK_NEXT
@out:   rts
.endproc

.if ::TRACE
; LS_TRACE -- TRACE builds: every tick's whole-state checksum, for the det
; gate's Lua tap (TRACE_TICK_HI is written last).
.proc LS_TRACE
        lda     CRC_LO
        pha
        lda     CRC_HI
        pha
        lda     #0
        sta     CRC_LO
        sta     CRC_HI
        ldx     #0
:       stx     ZP_T4
        jsr     LS_CKPART
        ldx     ZP_T4
        inx
        cpx     #4
        bne     :-
        lda     CRC_LO
        sta     TRACE_LO
        lda     CRC_HI
        sta     TRACE_HI
        lda     TICK_LO
        sta     TRACE_TICK_LO
        lda     TICK_HI
        sta     TRACE_TICK_HI
        pla
        sta     CRC_HI
        pla
        sta     CRC_LO
        rts
.endproc
.endif

; ---------------------------------------------------------------------------
; LS_CKPART -- X = part (0-3): fold that part of the sim state into
; CRC_LO/HI, Fletcher style (lo += b; hi += lo; the carries ride along).
; The parts are the regions of image.inc's CK_TBL.
.proc LS_CKPART
        lda     CK_PARTS,x
        sta     ZP_T2
@reg:   ldx     ZP_T2
        lda     CK_TBL+2,x
        beq     @done
        sta     ZP_T1
        lda     CK_TBL,x
        sta     ZP_PTR
        lda     CK_TBL+1,x
        sta     ZP_PTR+1
        inx
        inx
        inx
        stx     ZP_T2
        ldy     #0
        lda     CRC_HI
        sta     ZP_T3
        lda     CRC_LO
        clc
@b:     adc     (ZP_PTR),y
        tax
        adc     ZP_T3
        sta     ZP_T3
        txa
        iny
        cpy     ZP_T1
        bne     @b
        sta     CRC_LO
        lda     ZP_T3
        sta     CRC_HI
        jmp     @reg
@done:  rts
.endproc

; ---------------------------------------------------------------------------
.if ::FUZZ
FUZZ_FROM       = 400           ; the scripted options screen ends here

; LS_FUZZ -- A = seat, Y = FUZ_CUR offset (0 our stream, 4 the SOLO peer's):
; that seat's record for tick CAP. Before FUZZ_FROM a script plays the
; options screen (FZ_TAB); then each seat gets a new random stick every 8
; ticks, the bottom button often (it snaps the ball and throws), the top
; button now and then, and a digit key every ~24 ticks. PAUSE and RESET
; only from the script. Keeps X.
.proc LS_FUZZ
        sta     ZP_T3
        stx     ZP_T4
        lda     CAP_LO
        cmp     #<FUZZ_FROM
        lda     CAP_HI
        sbc     #>FUZZ_FROM
        bcs     @fuzz
        ; scripted: FZ_TAB entries of seat, from, to, key
        lda     #0
        sta     FUZ_CUR+2,y
        sta     FUZ_CUR+3,y
        lda     #$72
        sta     FUZ_CUR,y
        sta     FUZ_CUR+1,y
        ldx     #0
@e:     lda     FZ_TAB,x
        bpl     :+
        jmp     @out
:       cmp     ZP_T3
        bne     @next
        lda     CAP_LO
        cmp     FZ_TAB+1,x
        lda     CAP_HI
        sbc     FZ_TAB+2,x
        bcc     @next
        lda     CAP_LO
        cmp     FZ_TAB+3,x
        lda     CAP_HI
        sbc     FZ_TAB+4,x
        bcs     @next
        lda     FZ_TAB+5,x
        sta     FUZ_CUR+3,y
@next:  txa
        clc
        adc     #6
        tax
        jmp     @e
@fuzz:  ldx     #0              ; FUZ_LO/HI for Y = 0
        cpy     #0
        beq     :+
        ldx     #2              ; FUZ2_LO/HI for Y = 4
:       jsr     xorshift        ; A = random, stream X
        sta     ZP_T1
        lda     CAP_LO
        and     #7
        bne     @hold
        lda     ZP_T1
        sta     FUZ_CUR,y       ; new stick
        jsr     xorshift
        cmp     #$E5
        bcc     :+
        lda     #$72
:       sta     FUZ_CUR+1,y
@hold:  ; bottom button: down 3 ticks in 8
        jsr     xorshift
        and     #7
        cmp     #3
        lda     #0
        rol     a
        eor     #1
        sta     ZP_T2
        jsr     xorshift
        and     #$3F
        bne     :+
        lda     ZP_T2
        ora     #2
        sta     ZP_T2
:       lda     ZP_T2
        sta     FUZ_CUR+2,y
        ; a key now and then: digits 1-9 mostly, 0 * # rarely
        lda     #0
        sta     FUZ_CUR+3,y
        jsr     xorshift
        cmp     #40
        bcs     @out
        jsr     xorshift
        and     #15
        cmp     #12
        bcc     :+
        sbc     #8
:       clc
        adc     #1              ; code + 1
        sta     FUZ_CUR+3,y
@out:   ldx     ZP_T4
        rts
; xorshift16 (7, 9, 8) on FUZ_LO+X / FUZ_HI+X; A = the new high byte
xorshift:
        lda     FUZ_HI,x
        lsr     a
        lda     FUZ_LO,x
        ror     a
        eor     FUZ_HI,x
        sta     FUZ_HI,x
        ror     a
        eor     FUZ_LO,x
        sta     FUZ_LO,x
        eor     FUZ_HI,x
        sta     FUZ_HI,x
        rts
.endproc

        .segment "RODATA"
; seat, from, to (ticks), key + 1. The options screen: the host's * (PRACTICE
; GAME: the whitelist drops it in a match), the guest's # (the options screen
; reads controller 1 only), the host's # (SHORT GAME), then START.
FZ_TAB:
        .byte   0
        .word   120, 121
        .byte   KEY_STAR+1
        .byte   1
        .word   130, 131
        .byte   KEY_HASH+1
        .byte   0
        .word   150, 151
        .byte   KEY_HASH+1
        .byte   0
        .word   200, 201
        .byte   KEY_START+1
        .byte   $FF
        .segment "CODE"
.endif

.if ::JITTER
; LS_JITTER -- det B: hold the pass back 0-31 x ~1300 cycles (up to about
; 1.4 frames), a different amount every tick, so it runs at a different
; place in the frame and sometimes overruns its 4 frames.
.proc LS_JITTER
        lda     JIT_HI
        lsr     a
        lda     JIT_LO
        ror     a
        eor     JIT_HI
        sta     JIT_HI
        ror     a
        eor     JIT_LO
        sta     JIT_LO
        eor     JIT_HI
        sta     JIT_HI
        and     #$1F
        tay
        beq     @out
@o:     ldx     #0
@i:     dex
        bne     @i
        dey
        bne     @o
@out:   rts
.endproc
.endif

; ---------------------------------------------------------------------------
; LS_GONE -- the peer is gone (PEER_WHY says how). The sim cannot advance
; without the peer's input, so this never returns: the game's VBI and
; sound off, our own screen with the opponent's name and the four field-
; diagnostic counters (the one time a player on real hardware can read
; them), and a spin until the keypad's RESET restarts the console.
.proc LS_GONE
        lda     #1
        sta     PEER_SCR
        jsr     UI_INIT
        lda     PEER_WHY
        beq     @lost
        lda     #<STR_GONE
        ldx     #>STR_GONE
        jmp     @say
@lost:  lda     #<STR_LOST
        ldx     #>STR_LOST
@say:   ldy     #6
        jsr     UI_CENTRE
        lda     #<OPP_NAME
        ldx     #>OPP_NAME
        ldy     #9
        jsr     UI_CENTRE
        lda     #<STR_RESET
        ldx     #>STR_RESET
        ldy     #13
        jsr     UI_CENTRE
        lda     #<STR_DIAG
        ldx     #>STR_DIAG
        ldy     #18
        jsr     UI_CENTRE
        lda     #19
        sta     UI_ROW
        lda     #13
        sta     UI_COL
        lda     DIAG_SLIP
        jsr     UI_HEX2
        lda     #18
        sta     UI_COL
        lda     DIAG_REJ
        jsr     UI_HEX2
        lda     #22
        sta     UI_COL
        lda     DIAG_TMO
        jsr     UI_HEX2
        lda     #26
        sta     UI_COL
        lda     DIAG_ERR
        jsr     UI_HEX2
@spin:  lda     SES_KEY
        cmp     #KEY_RESET
        bne     @spin
        jmp     NET_COLD
.endproc
