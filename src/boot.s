; boot.s -- from the BIOS to the game.
;
; The cart header's start vector ($BFFE) points here instead of the game's
; $6000. The BIOS has done its full cold start and title ($BFFD stays $52).
; NET_BOOT runs the session (or, in test builds, arms SOLO lockstep), then
; hands over to the game's own cold start in a state that is the same on
; both consoles: its zero page cleared as the BIOS leaves it, the stack
; empty, the BIOS's colour shadows as stock's entry sees them
; (emu/profile.lua ENTRY), and the lockstep engine armed at tick 0.

.ifndef BUILD_KIND
BUILD_KIND = 1                  ; 0 hook (local only), 1 net, 2 solo
.endif
.ifndef SOLO_DELAY
SOLO_DELAY = 2
.endif

        .segment "CODE"

.proc NET_BOOT
        sei
        cld
        ldx     #$FF
        txs
        lda     #$04            ; pots on: a 5200 reads a pot that is off
        sta     GTIA_CONSOL     ;   as 228, a stick held down
        ; our RAM from nothing: a warm restart (RESET) comes here too
        lda     #0
        ldx     #$2F
:       sta     $0560,x
        dex
        bpl     :-
        tax
:       sta     $0590,x
        sta     $0690,x
        sta     $0730,x
        inx
        bne     :-
        ldx     #39
:       sta     HUD_LINE,x
        dex
        bpl     :-
        sta     NET_ACTIVE
.if ::BUILD_KIND = 1
        jsr     SES_MAIN
        lda     NET_MODE
        bne     @go
        ; local: the stock game on this console
        lda     #0
        sta     NET_DELAY
        sta     NET_ROLE
        lda     B_RTCLOKL
        sta     SEED_LO
        lda     FN_ACKS
        sta     SEED_HI
        jsr     LS_START
.elseif ::BUILD_KIND = 2
        lda     #2
        sta     NET_MODE
        lda     #SOLO_DELAY
        sta     NET_DELAY
        lda     #0
        sta     NET_ROLE
        lda     #$E1
        sta     SEED_LO
        lda     #$AC
        sta     SEED_HI
        jsr     LS_START
.else
        lda     #0
        sta     NET_MODE
        sta     NET_DELAY
        sta     NET_ROLE
        lda     #$E1
        sta     SEED_LO
        lda     #$AC
        sta     SEED_HI
        jsr     LS_START
.endif
@go:    ; fall through
.endproc

; NET_HANDOVER -- into the game's cold start ($6000: CLI, NMI and IRQ off,
; the RAM clear, the display list, its vectors, its first pass).
.proc NET_HANDOVER
        sei
        lda     #0
        sta     ANTIC_NMIEN
        sta     POKEY_IRQEN
        ldx     #7
:       sta     POKEY_AUDF1,x
        dex
        bpl     :-
        ldx     #$FF
        txs
        ; the game's zero page as the BIOS leaves it: clear
        lda     #0
        ldx     #$19
:       sta     $00,x
        inx
        bne     :-
        sta     B_CRITIC
        sta     B_ATRACT
        ; the colour shadows stock's entry finds
        ldx     #8
:       lda     ENTRY_COLOURS,x
        sta     B_PCOLR0,x
        dex
        bpl     :-
        lda     #<NET_FAULT
        sta     VBRKOP
        lda     #>NET_FAULT
        sta     VBRKOP+1
        lda     #$04
        sta     GTIA_CONSOL
        jmp     G_ENTRY
.endproc

        .segment "RODATA"
ENTRY_COLOURS:
        .byte   $1D, $00, $00, $00, $00, $0F, $00, $00, $00
        .segment "CODE"

; NET_COLD -- the keypad's RESET on our own screens: the BIOS's cold start,
; which comes back to NET_BOOT.
.proc NET_COLD
        sei
        lda     #0
        sta     ANTIC_NMIEN
        jmp     ($FFFC)
.endproc

; NET_FAULT -- a BRK (the game asserts with them): say so, and wait for
; RESET. Never returns.
.proc NET_FAULT
        jsr     UI_INIT
        lda     #<STR_FAULT
        ldx     #>STR_FAULT
        ldy     #9
        jsr     UI_CENTRE
        lda     #<STR_RESET
        ldx     #>STR_RESET
        ldy     #13
        jsr     UI_CENTRE
:       lda     SES_KEY
        cmp     #KEY_RESET
        bne     :-
        jmp     NET_COLD
.endproc

.if ::HUD
; HUD_UPDATE -- HUD builds: the game's display list gets one more text line
; (its JVB at $20A9 moves down three bytes into the free gap) showing the
; field counters. From the gate, after each feed.
HUD_X_LEAD = 2
.proc HUD_UPDATE
        lda     G_DLIST_END
        cmp     #$41
        bne     @draw
        lda     #$42
        sta     G_DLIST_END
        lda     #<HUD_LINE
        sta     G_DLIST_END+1
        lda     #>HUD_LINE
        sta     G_DLIST_END+2
        lda     #$41
        sta     G_DLIST_END+3
        lda     #<G_DLIST
        sta     G_DLIST_END+4
        lda     #>G_DLIST
        sta     G_DLIST_END+5
@draw:  ldx     #0
        ldy     #0
@f:     lda     HUD_FIELDS,y
        beq     @out
        sta     HUD_LINE,x      ; the label (internal code)
        inx
        lda     HUD_FIELDS+1,y
        sty     ZP_T4
        tay
        lda     $0560,y         ; STAT + offset
        pha
        lsr     a
        lsr     a
        lsr     a
        lsr     a
        jsr     @hex
        pla
        and     #$0F
        jsr     @hex
        lda     #0
        sta     HUD_LINE,x
        inx
        ldy     ZP_T4
        iny
        iny
        jmp     @f
@out:   rts
@hex:   cmp     #10
        bcc     :+
        adc     #6
:       adc     #$10            ; internal '0'
        sta     HUD_LINE,x
        inx
        rts
.endproc

        .segment "RODATA"
; label (internal code of its letter), STAT offset
HUD_FIELDS:
        .byte   'L'-$20, $0D    ; HUD_LEAD
        .byte   'S'-$20, $0E    ; HUD_STL
        .byte   'T'-$20, $1B    ; HUD_POLL
        .byte   'R'-$20, $0F    ; HUD_RSY
        .byte   'H'-$20, $10    ; HUD_HLD
        .byte   'M'-$20, $18    ; CRC_MIS
        .byte   'P'-$20, $07    ; DIAG_SLIP
        .byte   'J'-$20, $08    ; DIAG_REJ
        .byte   'O'-$20, $09    ; DIAG_TMO
        .byte   'E'-$20, $0A    ; DIAG_ERR
        .byte   0
        .segment "CODE"
.endif
