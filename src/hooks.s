; hooks.s -- what the patched game calls (tools/patches.py names each site).
;
;   NET_GATE      $6428: the main pass's wait. The tick boundary (lockstep.s)
;   NET_VBI       VVBLKD: latch the local trigger, then the game's VBI
;   NET_KEY       VKYBDF: the keypad interrupt
;   NET_TOP       VTRIGR: the top button
;   NET_CONSOL    the game's three stores to CONSOL
;   RND_LDA/BIT/CMP  the eleven reads of POKEY RANDOM
;   NET_POTINIT   the game's $60B7 (centre capture), reading SYN_POT
;   NET_CLRRAM    the game's $867E (boot RAM clear), sparing our RAM
;
; Local mode (NET_MODE 0) is the stock game on one console with two
; controllers: the keypad and top-button interrupts go to the game's own
; handlers, CONSOL keeps the game's keypad select, and the gate feeds the
; live ports. Every mode forces the pots on in hardware (a 5200 reads a pot
; that is off as 228, and so does the sim here: SYN_POT).

        .segment "CODE"

; ---------------------------------------------------------------------------
; NET_VBI -- the game's deferred VBI, after a bottom-button latch: a press
; shorter than a tick must still reach the sim. The BIOS has saved A/X/Y.
.proc NET_VBI
        lda     GTIA_TRIG0
        bne     :+
        lda     #1
        sta     TRIG_PEND
:       jmp     G_VBI
.endproc

; NET_KEY -- the keypad interrupt (BIOS $FD02: A = key code from its table,
; A/X/Y pushed; leave through BIOS_XITVBL). Net and solo: a press is a key
; that comes at least 3 frames after the last keypad interrupt -- the
; BIOS scans with debounce off, so a held key interrupts on every scan --
; which is the stock handler's rule ($03FC). The press waits in KEY_PEND
; for the gate to capture it.
.proc NET_KEY
        ldx     NET_MODE
        bne     @net
        jmp     G_KEY_HANDLER   ; local: the stock handler, as it was
@net:   cmp     #$10
        bcs     @out            ; $FF: no key
        tay
        cld
@rt:    ldx     B_RTCLOKH       ; RTCLOK, tear-safe: the VBI may tick it
        lda     B_RTCLOKL
        cpx     B_RTCLOKH
        bne     @rt
        pha
        sec
        sbc     KEY_LAST_LO
        sta     IRQ_T
        txa
        sbc     KEY_LAST_HI
        stx     KEY_LAST_HI
        tax
        pla
        sta     KEY_LAST_LO
        txa
        bne     @new            ; 256 frames or more
        lda     IRQ_T
        cmp     #3
        bcc     @out
@new:   iny
        sty     KEY_PEND
@out:   jmp     BIOS_XITVBL
.endproc

; NET_TOP -- the top button (BIOS: A pushed; leave with pla / rti).
.proc NET_TOP
        lda     NET_MODE
        bne     :+
        jmp     G_TOP_HANDLER
:       lda     #1
        sta     TOP_PEND
        pla
        rti
.endproc

; NET_CONSOL -- `sta $C01F` with A, X, Y and the flags kept. Pots always on;
; in a match the keypad always scans controller 1, the only one there is.
.proc NET_CONSOL
        php
        pha
        lda     NET_MODE
        bne     @net
        pla
        pha
        ora     #$04
        sta     GTIA_CONSOL
        pla
        plp
        rts
@net:   pla
        pha
        and     #$FC
        ora     #$04
        sta     GTIA_CONSOL
        pla
        plp
        rts
.endproc

; ---------------------------------------------------------------------------
; POKEY RANDOM is a free-running counter: two consoles never read the same
; value. Every read the game makes goes through one of these instead, which
; step a sim-space generator (seeded from START, in the CRC and the resync
; image). Each keeps X, Y and the flags the replaced instruction would have
; left alone; the generator is shifts and EORs, so decimal mode (the game
; runs `sed` around its score adds) cannot touch it.

; RND_LDA -- lda $E80A: A = value, N/Z from it, C/V/D kept.
.proc RND_LDA
        php
        jsr     PRNG_NEXT
        plp
        lda     RNDVAL
        rts
.endproc

; RND_BIT -- bit $E80A: A and C kept; N, V, Z as BIT sets them.
.proc RND_BIT
        php
        pha
        jsr     PRNG_NEXT
        pla
        plp
        bit     RNDVAL
        rts
.endproc

; RND_CMP -- cmp $E80A: A and V kept; N, Z, C as CMP sets them.
.proc RND_CMP
        php
        pha
        jsr     PRNG_NEXT
        pla
        plp
        cmp     RNDVAL
        rts
.endproc

; PRNG_NEXT -- xorshift16 (7, 9, 8); RNDVAL = A = the new high byte. Keeps
; X and Y.
.proc PRNG_NEXT
        lda     RNG_HI
        lsr     a
        lda     RNG_LO
        ror     a
        eor     RNG_HI
        sta     RNG_HI
        ror     a
        eor     RNG_LO
        sta     RNG_LO
        eor     RNG_HI
        sta     RNG_HI
        sta     RNDVAL
        rts
.endproc

; ---------------------------------------------------------------------------
; NET_POTINIT -- the game's $60B7, called once per down at the defence's
; pick while its pots are off: if a controller's Y pot reads anything but
; 228, take both its pots as the centre and stop calibrating it ($02AF bit
; 7/6). Reads SYN_POT, not the BIOS's copies; the CONSOL store goes through
; NET_CONSOL like the other two.
.proc NET_POTINIT
        lda     G_CONSOL
        and     #$04
        bne     @out
        lda     #$40
        sta     $D6
        ldx     #$03
@l:     lda     SYN_POT,x       ; $11,x: the Y pot
        cmp     #POT_NOTREADY
        beq     @next
        sta     G_POTMID,x
        lda     G_CALIB
        ora     $D6
        sta     G_CALIB
        lda     SYN_POT-1,x     ; $10,x: the X pot
        sta     G_POTMID-1,x
@next:  dex
        dex
        asl     $D6
        bcc     @l
        lda     G_CONSOL
        ora     #$04
        sta     G_CONSOL
        jsr     NET_CONSOL
@out:   rts
.endproc

; NET_CALIB -- the deferred VBI's per-frame calibration ($65B9-$65F3), once
; per tick from the gate, on SYN_POT. Stock runs it every frame on values
; that change between frames; here the values change only at the tick, and
; min/max/centre of an unchanged value is idempotent, so once is all four.
.proc NET_CALIB
        lda     #$04
        and     G_CONSOL
        beq     @out
        ldx     #$03
@l:     cpx     #$02
        bcs     @c2
        bit     G_CALIB
        bmi     @next
        bpl     @do
@c2:    bit     G_CALIB
        bvc     @do
        bvs     @next
@do:    lda     SYN_POT,x
        cmp     G_POTMAX,x
        bcc     @lo
        sta     G_POTMAX,x
        bcs     @mid
@lo:    cmp     G_POTMIN,x
        bcs     @next
        sta     G_POTMIN,x
@mid:   lda     G_POTMAX,x
        clc
        adc     G_POTMIN,x
        ror     a
        sta     G_POTMID,x
@next:  dex
        bpl     @l
@out:   rts
.endproc

; ---------------------------------------------------------------------------
; NET_CLRRAM -- the game's boot clear of $0220-$3FFF, minus the netcode's
; RAM ($0560-$082F, $20B0-$22FF). Leaves what $867E leaves: $4D/$4E =
; $0000/$40 page, A = $40, Y = 0.
.proc NET_CLRRAM
        lda     #<$0220
        ldx     #>$0220
        ldy     #>$0560
        jsr     clr_from
        lda     #$30
        ldx     #>$0830
        ldy     #>$20B0
        jsr     clr_from
        lda     #$00
        ldx     #>$2300
        ldy     #>$4000
        jsr     clr_from
        ; $0560-$05FF and $2000-$20AF: the partial pages either side
        lda     #0
        ldx     #$5F
:       sta     $0500,x
        dex
        bpl     :-
        ldx     #$AF
:       sta     $2000,x
        dex
        bne     :-
        sta     $2000
        lda     #0
        sta     $4D
        lda     #$40
        sta     $4E
        ldy     #0
        rts
; clr_from -- clear from page X offset A up to page Y (exclusive): whole
; pages after the first.
clr_from:
        sta     ZP_PTR
        stx     ZP_PTR+1
        sty     ZP_T1
        lda     #0
        ldy     ZP_PTR
        ldx     #0
        stx     ZP_PTR
@b:     sta     (ZP_PTR),y
        iny
        bne     @b
        inc     ZP_PTR+1
        ldx     ZP_PTR+1
        cpx     ZP_T1
        bne     @b
        rts
.endproc
