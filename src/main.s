; main.s -- the netcode for RealSports Football (Atari 5200) on the FujiNet
; cartridge: one assembly unit, linked by src/rsf.cfg into the parts of the
; 32K image the original 16K does not use. tools/build_rom.py splices it
; around the game and applies tools/patches.py.
;
; Build switches (-D):
;   BUILD_KIND  0 hook (local only, no network), 1 net, 2 solo
;   SOLO_DELAY  solo builds: the input delay d
;   FUZZ        inputs from in-console random streams (det, rig)
;   TRACE       every tick's whole-state checksum in STAT (det)
;   STALL_N     det B: an N-frame stall every 64 ticks
;   JITTER      det B: a random delay after every feed
;   AUTO_JOIN   rig: challenge the first waiting player
;   GUEST_SEED  rig: per-console GUESTnn digits
;   HUD         an extra display-list line with the field counters
;   NEG         det-neg: leave the game clock to the VBI (must fail det)
;   QUICKCLOCK  fullgame rig: the game clock this many times as fast

        .setcpu "6502"

.ifndef FUZZ
FUZZ = 0
.endif
.ifndef TRACE
TRACE = 0
.endif
.ifndef STALL_N
STALL_N = 0
.endif
.ifndef JITTER
JITTER = 0
.endif
.ifndef AUTO_JOIN
AUTO_JOIN = 0
.endif
.ifndef HUD
HUD = 0
.endif
.ifndef NEG
NEG = 0
.endif
.ifndef QUICKCLOCK
QUICKCLOCK = 1                  ; test builds: the game clock N times as fast
.endif

        .include "defs.inc"
        .include "vars.inc"

        .segment "CODE"
        .include "boot.s"
        .include "hooks.s"
        .include "netcode/lockstep.s"
        .include "netcode/image.inc"
        .include "netcode/resync.s"
        .include "netcode/session.s"
        .include "ui/text.s"
        .include "netcode/mailbox.s"

        .export NET_BOOT, NET_GATE, NET_VBI, NET_KEY, NET_TOP, NET_CONSOL
        .export RND_LDA, RND_BIT, RND_CMP, NET_POTINIT, NET_CLRRAM
