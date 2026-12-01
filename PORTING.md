# PORTING.md — what this port measured, decided and learned

This is the Atari 5200 member of the FujiNet netplay family. It assumes the earlier ports' doctrine and doesn't repeat it:
- `intv-baseball-experiment/PORTING.md` (the INTV playbook);
- `fujinet-2600-combat/PORTING.md`, `fujinet-2600-tennis/PORTING.md`, `fujinet-2600-video-olympics/PORTING.md`, `fujinet-2600-dodgem/PORTING.md`;
- `nes-tecmo-bowl` (the closest relative: 6502, football, ca65; its netcode is the base of `src/netcode/`).

What follows is only what was new here.

## 1. The cartridge and the image

- **The game is a "2-chip" 16K but uses one window.** Each 8K chip answers twice:
  - `file[0:8K]` at `$4000` and `$6000`;
  - `file[8K:16K]` at `$8000` and `$A000`.

  The game runs, jumps and reads data only in `$6000-$9FFF`; the BIOS reads its header at `$BFE8`. A flat 32K image (the cart's ROM kind, `rom[a & $7FFF]`) keeps the game exactly where it was and frees 14K for netcode. The cart's mailbox arena (`$B000-$B7FF`) lands in a mirror nothing reads. `make verify-org` checks the split; `tools/build_rom.py` lays the image out.
- **A 2-chip image can never talk to FujiNet.** Only ROM-kind and Super Cart images can claim the mailbox. The original's CRC sits in the cart's database as 2-chip, so it always runs with the mailbox off. The claim at `$BFE0` names the ROM kind explicitly: `"FUJI" 1 1 0`, with `$02` at `$BFE7`.
- **No stores into `$4000-$BFFF`, ever.** The edge has no R/W line, so a store is a read of whatever byte is there. `tools/checkrom.py` walks every byte of the netcode's code segments. That walk is exact because every table lives in RODATA. It also confines hotspot reads to `mailbox.s`.

## 2. The game's frame structure (`emu/profile.lua`)

- **The main pass waits on a VBI countdown.** `$6466` sets `$03AD = 3`, the deferred VBI decrements it, and the pass waits at `$6428` until it goes negative.
  - Every pass in a 10-minute fuzzed profile was exactly 4 frames, in every game state.
  - So the tick is a pass, and `K_CLOCK = 4` clock calls per tick reproduces stock's clock rate exactly.
- **The game clock ran in the deferred VBI, once per real frame.** This was the one real hole (`$672D`, called from `$6601`):
  - A stall on one console ran that console's clock and not the other's.
  - It now runs K times per tick at the gate.
  - The VBI's `JMP $6604` patch skips it, together with the pot calibration and the trigger sampling, which had the same problem.
  - `det-neg` (`make det`) builds the old behaviour and must fail. It does, at tick 400: the kickoff.
- **What still runs per frame in an interrupt writes nothing the sim reads:**
  - the sound sequencer (`$1A`, `$03AE-$03B5`, `$3D-$4C`);
  - attract-mode colours (`$DF-$E7`);
  - the dead keypad counters (`$03FC/D`);
  - the pacing counter.

  They are all outside the CRC and the resync image (`src/netcode/image.inc`).
- **POKEY RANDOM is read at eleven sites, not ten.** `$8CFD cmp $E80A` is easy to miss. The sites come in three shapes (LDA, BIT, CMP); each wrapper keeps the flags and registers the original instruction would have left alone. The game runs `sed` around its score adds, so the generator is shifts and EORs only.

## 3. Inputs

- **Analog sticks: patch the consumers.** The game reads the BIOS's pot copies (`$11-$14`) in four places. Two `LDA $0011,Y` operands now point at `SYN_POT`, and the centre-capture routine `$60B7` has a copy that reads it.
- **A pot that is off reads 228 on a real 5200.** The game switches its pots off (CONSOL bit 2) after every play and back on at the defence's pick.
  - The netcode keeps the hardware pots on always: the "turn the pots on" rule for every 5200 program.
  - It emulates the off state in the sim instead: `SYN_POT = $E4` while the game's own shadow says off.
  - MAME ignores CONSOL bit 2, so stock under MAME behaves differently from stock on hardware. This port follows hardware.
- **Keypad and top button.** Both are multiplexed per controller through CONSOL bits 0-1, which the game toggles every pass.
  - In a match the keypad always scans controller 1, the only one there is.
  - `NET_KEY` keeps the stock handler's rule: a key counts when it comes 3 or more frames after the last keypad interrupt. The BIOS scans with debounce off, so a held key interrupts on every scan.
  - Presses wait in a latch for the gate.
  - Local mode hands both interrupts to the game's own handlers unchanged.
- **The bottom button is latched in the VBI.** A press shorter than a tick still reaches the sim.
- **Who drives the menus.** The options screen, PAUSE and RESET read only controller 1's keypad cell (`$E9`). So "the host drives the options" needed no code; the guest's keys land in `$EA`, which those screens never read.
  - The whitelist drops the host's `*` on the options screen (`$F0 = $07`).
  - It forces `$03CA` bit 7 off every tick (Tennis §2.7).
  - `make fullgame` checks the result: `#` toggled once, `*` never.
- **Picks are not shown.** The prompt row shows only OFF:/DEF: and PICK FORMATION / PICK PLAY / CHANGE PLAY?, and it clears when a pick is made. So there was nothing to hide. The formation shows as players line up, which is the game.

## 4. RAM

- The game clears `$0220-$3FFF` at boot (`$867E`).
- It then uses `$0220-$0554` and two mode-E screen buffers: `$0830-$1FEF` and `$2830-$3FEF`.
- That leaves `$0555-$082F` and `$20AC-$22FF` free: about 1.3K for all netcode state. The boot clear is patched to spare it.
- Zero page `$1C`, `$FE` and `$FF` are never written by the game.
- The session's buffers and screens live in the first screen buffer, which is free until handover.
- No staging buffer for a resync image fits, so the host streams it straight from RAM, region by region. The guest writes each chunk into live RAM while held in its gate, bounds-checked against the region table.

## 5. Bugs this port hit (each cost a rig run)

- **Ring deadlock on resync.** The receive ring held 67 bytes of a 68-byte STATE chunk. The pump refused to READ because a full 64-byte read wouldn't fit, so the frame never completed and the guest held until it timed out. Fix: READ `min(available, 64, room)`, and never skip a read for want of room.
- **A retry counter in a scratch byte the mailbox code also uses.** `SES_GETNAME`'s two tries became endless tries whenever the FujiNet had no link. Counters that live across a call into `mailbox.s` get their own variable.
- **The appkey file name is lower-case hex** (`0001012a.key`) on fujinet-pc, and Linux is case-sensitive. The rig wrote `0001012A.key`, so the Lobby handoff silently fell back to the baked endpoint, a dead port on purpose.
- **ca65 `.if` on a build switch inside a `.proc` needs `::`**. Otherwise it is "Constant expression expected".
- **Local mode must not wait for a peer.** With d = 0 the watermark is -1, so the gate stalled forever. It now skips the peer gate when there is no network.
- **The Lobby's limits.** Production refused the first registration with a bare HTTP 400: the game name may be 2-16 characters and every URL at most 64 (fujinet-lobby `server/model.go`, `CheckInput`), and "RealSports Football" plus `.../FUJINET/RealSportsFootball.a52` broke both. The entry is now "RS Football" with `RSFootball.a52`. The relay checks those rules at startup and names the one broken; `tools/test_lobby_pub.py` asserts them, since a mock Lobby accepts anything.
- **Fallback timing.** With no ESP32 behind the cart, every transaction errors. The session now reads the cart's link bit (`$B401` bit 0) after the first one and falls back in 2 seconds. `*` cancels any session transaction.

## 6. Numbers

| What | Value |
|---|---|
| Tick | 4 frames (15 Hz) |
| Default delay | d = 3 (200 ms); the relay's `--delay` sets it, the ROM accepts 1-4 |
| CRC | Every 64 ticks over 1,012 bytes, folded over 4 gates |
| Resync image | 2,464 bytes: the CRC regions, the display list and the player/missile area; not the screens (the game redraws them) |
| Netcode | About 5.2K of code |
| Relay | About 38K of text; per-client transmit backlog 16K |
