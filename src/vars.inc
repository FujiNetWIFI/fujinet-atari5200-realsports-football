; vars.inc -- netcode state.
;
; The game leaves only these RAM ranges alone after its boot clear
; (emu/profile.lua): $0555-$082F, between its variables and the first screen
; buffer, and $20AC-$22FF, between the display list and the player/missile
; area. The clear itself ($867E) is patched to skip them (NET_CLRRAM).
; Session-only buffers live in the first screen buffer, which the game
; clears and takes over at handover.
;
; The STAT block sits at a fixed address ($0560) so the Lua rigs can read it
; without a symbol file; keep its order stable and append only.

        .segment "STAT"         ; $0560
NET_ACTIVE:     .res 1          ; +00 1 = lockstep armed
NET_ROLE:       .res 1          ; +01 0 = host (seat 0, HOME), 1 = guest
NET_DROPPED:    .res 1          ; +02 peer gone (either way)
PEER_WHY:       .res 1          ; +03 1 = server said so, 0 = we timed out
PEER_SCR:       .res 1          ; +04 peer-left screen is up
TICK_LO:        .res 1          ; +05 sim tick
TICK_HI:        .res 1          ; +06
DIAG_SLIP:      .res 1          ; +07 stream re-framings
DIAG_REJ:       .res 1          ; +08 refused state chunks
DIAG_TMO:       .res 1          ; +09 mailbox timeouts
DIAG_ERR:       .res 1          ; +0A error replies
RESYNC_HOLD:    .res 1          ; +0B sim frozen for a state push
RS_PEND:        .res 1          ; +0C a resync is wanted
HUD_LEAD:       .res 1          ; +0D slack (remote WM - T) at the last feed
HUD_STL:        .res 1          ; +0E stalled frames (saturating)
HUD_RSY:        .res 1          ; +0F resyncs completed
HUD_HLD:        .res 1          ; +10 hold frames (saturating)
RS_GATE:        .res 1          ; +11 last push: 1 quiet, 2 at the cap
RS_WAITED:      .res 1          ; +12 ticks the last push waited
NET_DELAY:      .res 1          ; +13 d
RMT_WM_LO:      .res 1          ; +14 remote watermark
RMT_WM_HI:      .res 1          ; +15
CRC_LO:         .res 1          ; +16 last checksum
CRC_HI:         .res 1          ; +17
CRC_MIS:        .res 1          ; +18 CRC mismatches seen
NET_MODE:       .res 1          ; +19 0 local, 1 net, 2 solo (test builds)
SES_STATE:      .res 1          ; +1A session progress, for rigs
HUD_POLL:       .res 1          ; +1B transactions / 256 (saturating)
TRACE_LO:       .res 1          ; +1C full-state checksum of the tick just
TRACE_HI:       .res 1          ; +1D   fed (TRACE builds: the det gate)
TRACE_TICK_LO:  .res 1          ; +1E its tick
TRACE_TICK_HI:  .res 1          ; +1F
HUD_XACT:       .res 1          ; +20 frames the last pump took
FED_LO:         .res 1          ; +21 last tick fed (both bytes written
FED_HI:         .res 1          ; +22   before TICK moves: the rigs' clock)
SEED_LO:        .res 1          ; +23 START's seed
SEED_HI:        .res 1          ; +24
GATE_N:         .res 1          ; +25 gate entries, mod 256
        .res    10              ; spare, keep the block 48 bytes

        .segment "NRAM"
LOC_RING:       .res 64         ; our input by (tick & 15) * 4
RMT_RING:       .res 64         ; the peer's
RXACC:          .res 128        ; inbound byte stream, circular (& $7F)
FRMBUF:         .res 80         ; one extracted frame: [len][type][payload]
TXBUF:          .res 72         ; outbound frame under construction
OWN_CRC:        .res 32         ; 8 records: tick_lo tick_hi crc_lo crc_hi
NAME_BUF:       .res 9
NAME_LEN:       .res 1
OPP_NAME:       .res 9
SYN_POT:        .res 4          ; what the game reads as P1 X/Y, P2 X/Y
RNG_LO:         .res 1          ; the sim's stand-in for POKEY RANDOM
RNG_HI:         .res 1
RNDVAL:         .res 1
KEY_PEND:       .res 1          ; local keypad press since the last capture,
                                ;   code + 1 (0 none); NET_KEY sets it
TOP_PEND:       .res 1          ; local top button since the last capture
TRIG_PEND:      .res 1          ; local bottom button seen by a VBI since then
IRQ_T:          .res 1          ; NET_KEY's scratch (interrupt context only)
CAP_DONE:       .res 1          ; this tick's input is captured and sent
SEATREC:        .res 8          ; the tick's records: seat 0, seat 1
CLK_N:          .res 1
PUMP_FR:        .res 1          ; RTCLOK low at the last pacing pump
KEY_LAST_LO:    .res 1          ; RTCLOK at the last keypad interrupt
KEY_LAST_HI:    .res 1
KEY_SOLO:       .res 2          ; local mode: a press per controller
TOP_SOLO:       .res 2
RX_WR:          .res 1
RX_RD:          .res 1
MB_OK:          .res 1
MB_ERR:         .res 1
MB_TMO_LO:      .res 1
MB_TMO_HI:      .res 1
MB_SEQ:         .res 1
MB_T0:          .res 1
MB_ABORT:       .res 1          ; session: SES_KEY * cancels a transaction
NAVAIL_LO:      .res 1
NAVAIL_HI:      .res 1
NGOT:           .res 1
NREQ:           .res 1
LS_WAITC_LO:    .res 1
LS_WAITC_HI:    .res 1
LS_FRAME:       .res 1          ; RTCLOK low at the last frame counted
POST_PEND:      .res 1          ; the gate owes the last tick its epilogue
IN_TICK:        .res 1          ; inside the gate's apply window
RS_ENDP:        .res 1          ; END arrived outside the window
CK_NEXT:        .res 1          ; next CRC part due (4 = complete, $FF void)
STALLED:        .res 1          ; this gate stalled: realign to a VBI
RS_R_LO:        .res 1
RS_R_HI:        .res 1
RS_POS_LO:      .res 1
RS_POS_HI:      .res 1
RS_N:           .res 1
RS_PTMO:        .res 1
RS_TO_LO:       .res 1
RS_TO_HI:       .res 1
RS_REG:         .res 1          ; region walk: table index
ZP_T1:          .res 1          ; scratch (absolute: zero page is scarce)
ZP_T2:          .res 1
ZP_T3:          .res 1
ZP_T4:          .res 1
CAP_LO:         .res 1          ; the tick being captured (T + d)
CAP_HI:         .res 1
FUZ_LO:         .res 1          ; test builds: per-console input fuzz
FUZ_HI:         .res 1
FUZ2_LO:        .res 1          ; SOLO builds: the other seat's fuzz
FUZ2_HI:        .res 1
FUZ_CUR:        .res 8          ; current fuzz records, [0] ours, [4] seat 2
JIT_LO:         .res 1          ; det B: per-tick jitter stream
JIT_HI:         .res 1
STALL_CNT:      .res 1
UI_ROW:         .res 1
UI_COL:         .res 1
UI_PTRSAVE:     .res 2

        .segment "NRAMB"        ; $20B0
HUD_LINE:       .res 40         ; the HUD build's extra display-list line

        .segment "SES"          ; $1400: session only (the game clears it)
LOBBY_CACHE:    .res 73         ; count, then 8 x (name[8] status)
LOBBY_CNT:      .res 1
MENU_SEL:       .res 1
MENU_PREV:      .res 1
SES_TMR:        .res 2
SES_KEY:        .res 1          ; last keypad code (session), $FF none
SES_KEYHOLD:    .res 1
SES_TRY:        .res 1
SRV_BUF_LEN = 80
SRV_BUF:        .res SRV_BUF_LEN ; the devicespec NET_OPEN uses
SRV_LOBBY:      .res 1          ; 1 = it came from the Lobby's appkey
