; defs.inc -- equates shared by every netcode module.
;
; Three address spaces meet here: the 5200 hardware and BIOS, the FujiNet
; cartridge mailbox at $B000 (mirrored from fujinet-firmware
; pico/atari-5200/firmware/include/fuji_mailbox.h), and the game's own RAM
; and code (measured, not assumed: emu/profile.lua, spikes/NOTES.md).

; ---------------------------------------------------------------- hardware
GTIA_HPOSP0     = $C000
GTIA_GRAFP0     = $C00D         ; GRAFP0-3 $C00D-$C010, GRAFM $C011
GTIA_TRIG0      = $C010         ; read: 0 = pressed (TRIG0-3 $C010-$C013)
GTIA_COLPF1     = $C017
GTIA_COLPF2     = $C018
GTIA_COLBK      = $C01A
GTIA_PRIOR      = $C01B
GTIA_GRACTL     = $C01D
GTIA_CONSOL     = $C01F         ; bit 2 pots on, bits 0-1 keypad select
ANTIC_DMACTL    = $D400
ANTIC_CHBASE    = $D409
ANTIC_WSYNC     = $D40A
ANTIC_VCOUNT    = $D40B
ANTIC_NMIEN     = $D40E
POKEY_AUDF1     = $E800         ; AUDF1/AUDC1 .. AUDF4/AUDC4 $E800-$E807
POKEY_AUDCTL    = $E808
POKEY_IRQEN     = $E80E
POKEY_SKCTL     = $E80F

; ---------------------------------------------------------------- BIOS
B_POKMSK        = $00
B_RTCLOKH       = $01           ; RTCLOK: $02 is the low byte, +1 per VBI
B_RTCLOKL       = $02
B_CRITIC        = $03
B_ATRACT        = $04
B_SDLSTL        = $05           ; display list shadow
B_SDLSTH        = $06
B_SDMCTL        = $07
B_PCOLR0        = $08           ; $08-$0B players, $0C-$10 COLOR0-4
B_COLOR1        = $0D           ; mode 2: character luminance
B_COLOR2        = $0E           ; mode 2: background
B_COLOR4        = $10           ; border
B_PADDL0        = $11           ; $11-$18: the BIOS VBI's copies of POT0-7
VVBLKI          = $0202
VVBLKD          = $0204
VDSLST          = $0206
VKYBDI          = $0208
VKYBDF          = $020A
VTRIGR          = $020C
VBRKOP          = $020E
BIOS_XITVBL     = $FCB2         ; pla tay pla tax pla rti (also the keypad exit)
BIOS_FONT       = $F8           ; CHBASE page of the BIOS font

; ---------------------------------------------------------------- mailbox
; Console -> cart is reads only: lda FN_RSEL+n selects register n, lda
; FN_RDAT+v writes v to it, lda FN_TX+b appends byte b. Only mailbox.s may
; touch $B500-$B7FF (tools/checkrom.py), always lda abs or abs,X/Y from a
; page-aligned base, never twice in a row at one address.
FN_RPLY         = $B000         ; 1K reply window
FN_ACKS         = $B400         ; echoes SEQ when the reply is ready
FN_STATUS       = $B401         ; bit 0: the ESP32 link is up
FN_ERR          = $B402
FN_RCMD         = $B403         ; $06 ACK / $15 NAK
FN_RXLO         = $B404
FN_RXHI         = $B405
FN_MAG0         = $B409         ; 'F'
FN_MAG1         = $B40A         ; 'N'
FN_MODE         = $B412         ; 3 = an app that claims the mailbox
FN_RSEL         = $B500
FN_RDAT         = $B600
FN_TX           = $B700
FR_DEV          = $00
FR_CMD          = $01
FR_NPAR         = $02
FR_DRST         = $05
FR_SEQ          = $10

FNDEV_FUJI      = $70
FNDEV_N1        = $71
NETCMD_OPEN     = $4F
NETCMD_CLOSE    = $43
NETCMD_READ     = $52
NETCMD_WRITE    = $57
NETCMD_STATUS   = $53
OPEN_MODE_RW    = 12
CMD_OPEN_APPKEY = $DC
CMD_CLOSE_APPKEY = $DB
CMD_READ_APPKEY = $DD

; Mailbox wait budgets, in frames. The cart gives up on most commands after
; 5 s and on network OPEN/CLOSE after 90 s, and always echoes ACKSEQ.
MB_TMO_FAST     = 6*60
MB_TMO_OPEN     = 40*60         ; a connect that has not happened by now
                                ;   will not; the session falls back

; ---------------------------------------------------------------- wire
; Frame type ids -- must match server/c (protocol v1, the INTV/NES family).
FT_HELLO        = $01
FT_LIST         = $02
FT_LOBBY        = $03
FT_JOIN         = $04
FT_START        = $05
FT_INPUT        = $06
FT_CRC          = $07
FT_STATE        = $08
FT_RESYNC       = $09
FT_BYE          = $0A
FT_PEER_LEFT    = $0B
FT_PING         = $0C
FT_PONG         = $0D
PROTO_VER       = 1

; ---------------------------------------------------------------- the game
; RealSports Football runs its logic in one main pass per 4 frames: $6466
; sets G_PACE = 3, the deferred VBI ($6594) decrements it, and the pass
; waits at $6428 until it goes negative. Seat 0 is controller 1 = HOMETEAM,
; which has the ball first (G_OFFENSE = 0 at kickoff; scores go to team
; G_OFFENSE, $7089).
G_ENTRY         = $6000         ; the game's own cold start
G_PACE          = $03AD
G_STATE         = $F0           ; $07 options, $82/$84 between plays, $85-$86
                                ;   live, $01 end of play, $00 boot
G_OFFENSE       = $DD           ; controller index with the ball
G_KEY           = $E9           ; $E9/$EA: keypad code per controller, $FF none
G_KEYTMP        = $03FB         ; the stock handler's copy of the code
G_TRIG          = $03F7         ; $03F7/$03F8: bottom button, 0 = pressed
G_TOP           = $03F3         ; $03F3/$03F4: top button, 0 = pressed
G_CONSOL        = $03B8         ; the game's CONSOL shadow: bit 2 pots on
G_CALIB         = $02AF         ; bit 7/6: controller 1/2 centre captured
G_POTMIN        = $0417         ; $0417-$041A
G_POTMAX        = $041B         ; $041B-$041E
G_POTMID        = $041F         ; $041F-$0422
G_OPTIONS       = $03CA         ; bit 7 PRACTICE GAME, bit 6 SHORT GAME
G_CLOCK         = $672D         ; the game clock: one call per frame in stock
G_ATTRACT_RST   = $869A         ; the keypad handler's attract-mode reset
G_KEY_HANDLER   = $66F4         ; stock VKYBDF
G_TOP_HANDLER   = $671C         ; stock VTRIGR
G_VBI           = $6594         ; stock VVBLKD
G_DLIST         = $2000         ; built from the template at $9E5D
G_DLIST_END     = $20A9         ; its JVB ($41 $00 $20)
POT_NOTREADY    = $E4           ; a pot that is off reads 228

KEY_STAR        = $0A           ; keypad codes (BIOS table at $FD13)
KEY_HASH        = $0B
KEY_START       = $0C
KEY_PAUSE       = $0D
KEY_RESET       = $0E
OPT_PRACTICE    = $80

K_CLOCK         = 4             ; clock calls per tick: every stock pass is
                                ;   4 frames (emu/profile.lua, all states)

; ---------------------------------------------------------------- zero page
; Never written by the game (emu/profile.lua): the BIOS clears them at boot.
ZP_TMP          = $1C
ZP_PTR          = $FE           ; 2 bytes
