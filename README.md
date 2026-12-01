# RealSports Football (Atari 5200) — FujiNet Netplay

Two-player RealSports Football (Atari, 1982) head to head over the network. Each player sits at their own Atari 5200 with a FujiNet cartridge. A small relay on fujinet.online matches them by name and is listed in the FujiNet Lobby.

![The lobby: waiting for an opponent](docs/screenshots/lobby.png)

![Matched: host on the left, guest on the right](docs/screenshots/matched.png)

*Two consoles, one game: each pair is console 1 (host) and console 2 (guest) at the same tick.*

![Tick 600](docs/screenshots/play-tick600.png)

![Tick 1500](docs/screenshots/play-tick1500.png)

| The pick screen | The opponent walked out |
|---|---|
| ![Pick screen](docs/screenshots/pick.png) | ![Opponent left](docs/screenshots/opponent-left.png) |

## Playing

1. Boot the game:
   - from the FujiNet Lobby: pick **RealSports Football**, then the server, or
   - from CONFIG: `TNFS://apps.irata.online/ATARI-5200/FUJINET/RealSportsFootball.a52`.
2. After the Atari title, the game connects and lists the players who are waiting.
   - **Fire** challenges the one under the cursor (the stick moves it).
   - **\*** plays a local game on this console instead.
3. The player who was waiting is the **host**: HOMETEAM, with the ball first. The challenger plays VISITORS.
4. Both players use **controller 1** on their own console.
5. The host's keypad drives the options screen:
   - **#** toggles REGULATION/SHORT GAME;
   - **START** kicks off;
   - PAUSE and RESET also belong to the host, as on a couch, where only controller 1 has them.
6. Pick formations and plays on the keypad, as in the original. The play you pick never shows on the screen; your formation shows as your players line up, as on a shared TV.

**Details:**
- A match is always TWO PLAYER GAME: PRACTICE GAME (the computer plays the other side) can't be chosen.
- Your name comes from the Lobby's username (`GUESTnn` if there is none).
- Input runs 3 ticks (200 ms) behind, so both consoles see the same game.
- If the opponent leaves you see OPPONENT LEFT, or CONNECTION LOST if their connection dropped. Press RESET on the keypad for a new match.
- With no FujiNet link or no server, the game says so and starts a local game with two controllers on this console.

## How it works

**The image.** The original game runs unchanged on both consoles in delay-based input lockstep. The image is a 32K FujiNet cartridge image:

| Range | Contents |
|---|---|
| `$6000-$9FFF` | the original 16K ("2-chip") |
| `$4000-$5FFF`, `$A000-$AFFF`, `$B800-$BFDF` | the netcode, in the mirrors the game never uses |
| `$B000-$B7FF` | the cart's mailbox |
| `$BFE0` | the `FUJI` claim that keeps the mailbox alive |

**The tick.** One tick is one pass of the game's main loop: 4 frames, 15 per second.

- The pass used to end by waiting for the VBI. Patched, it ends in the netcode's gate, which:
  - sends this console's input for tick T+3;
  - waits for the opponent's input for tick T;
  - feeds both into the game.
- Everything that used to change game state in the VBI moved behind the gate: the game clock, the analog-stick calibration and the fire-button sampling.
- The game's 11 reads of POKEY RANDOM go to a generator seeded by the server.

**Checks and recovery.**
- Every 64 ticks both consoles checksum their state.
- On a mismatch, the host pushes its state at the next pick screen.

**Patches.** `tools/patches.py` lists every byte changed in the original: 26 sites, all the same size as what they replace. Measurements and reasoning are in `PORTING.md`.

## Building

You need cc65 (`ca65`, `ld65`), Python 3 and your own dump of the cartridge in `rom/` (see `rom/README.md`). Nothing in this repository contains the ROM.

```
make                       # build/rsf_net.a52 (endpoint fujinet.online:9800)
make SRV_HOST=... SRV_PORT=...
make relay                 # server/c/rsf-relay
```

Tests need the FujiNet MAME graft (`~/Workspace/mame-a5200`, from fujinet-firmware's `pico/atari-5200/emu/apply.sh`) and a fujinet-pc build (`FNPC_DIST`).

| Gate | What it proves |
|---|---|
| `make verify-org` | The image's `$6000-$9FFF` is the original, byte for byte |
| `make hook` | Every patch is declared; the mailbox rules hold (no stores into cart space, hotspots read only from the mailbox code) |
| `make lag` | Input goes through the delay: START is answered exactly 15 ticks late in a 15-tick build |
| `make det` | 12,000 ticks of fuzzed play, clean vs. stalled and jittered: every tick's whole-state checksum is equal. With the clock left in the VBI the same test fails at tick 400, as it must |
| `make lobby` | The relay's FujiNet Lobby registration, keepalive and offline POST |
| `make rig` | Two MAMEs, two fujinet-pc, the relay, in a private network namespace: more than 4,000 ticks, 0 CRC mismatches, the sim identical tick for tick |
| `make m4` | A poked score on the guest is detected, pushed at the pick screen and healed |
| `make peerleft` | OPPONENT LEFT and CONNECTION LOST |
| `make fullgame` | A fuzzed short game (4x clock) to GAME OVER over the relay: 12,440 ticks, 192 CRC pairs, 0 mismatches |
| `make play` | Two playable MAME windows on this machine |
| `make ladder` | All of the gates, in order |

## The server

`server/c` is the relay, in C. It is vendored from the FujiNet Intellivision relay and speaks its protocol v1: HELLO, a lobby list, JOIN by name, START (role, seed, delay), then INPUT/CRC/STATE frames forwarded verbatim.

- Port 9800.
- FujiNet Lobby appkey `0x2A` (42), platform `atari5200`.
- `server/rsf-relay.service` runs it on fujinet.online.

## Status

Every gate above passes in emulation (MAME, both the 4-port and 2-port BIOS). It has not yet been played on real 5200 hardware.

## Layout

| Path | Contents |
|---|---|
| `src/main.s` | The netcode, one assembly unit; `src/rsf.cfg` places it |
| `src/hooks.s` | What the patched game calls: gate, VBI, keypad, CONSOL, RANDOM, pot calibration, RAM clear |
| `src/boot.s` | From the BIOS to the session to the game's cold start |
| `src/netcode/` | Mailbox, session (lobby, START), lockstep, resync, CRC/image tables |
| `src/ui/text.s` | The session and notice screens (ANTIC mode 2, BIOS font) |
| `tools/` | Image builder, patch table and audit, mailbox-rule checker, Lobby test, `play_local.sh` |
| `emu/`, `test/` | MAME Lua harnesses and the gates |
| `server/c/` | The relay |
