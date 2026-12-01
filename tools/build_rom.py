#!/usr/bin/env python3
"""build_rom.py -- the 32K FujiNet image of RealSports Football.

    build_rom.py ROM16 NET.bin NET.lbl OUT.a52   the netplay image
    build_rom.py --org ROM16 OUT32               the 2-chip view, flat: what
                                                 the console sees of the
                                                 original (no claim)
    build_rom.py --split IMG32 OUT16             $6000-$9FFF back out

The original is a "2-chip" 16K: file[0:8K] answers at $4000 and $6000,
file[8K:16K] at $8000 and $A000. The game runs only from $6000-$9FFF (and
the BIOS reads its header at $BFE8); a flat 32K image (the cart's ROM kind,
rom[a & $7FFF]) keeps it exactly there and frees the rest:

    $4000-$5FFF  netcode (LO)          $A000-$AFFF  netcode (HI)
    $6000-$9FFF  the original, patched $B000-$B7FF  $FF: the mailbox arena
    $B800-$BFDF  netcode (TOP)         $BFE0-$BFE7  "FUJI" 1 1 0, $02
    $BFE8-$BFFF  the original header; $BFFE -> NET_BOOT

NET.bin is ld65's output (src/rsf.cfg): LO, HI and TOP end to end.
"""
import hashlib, os, re, sys
sys.path.insert(0, os.path.dirname(__file__))
from patches import PATCHES

SHA1 = 'a0dbd654ed3ba2583ca175a1356924d9529884df'
LO, HI, TOP = (0x4000, 0x2000), (0xA000, 0x1000), (0xB800, 0x07E0)
WIN = 0x4000


def off(a):
    return a - WIN


def load_orig(path):
    d = open(path, 'rb').read()
    if len(d) != 16384 or hashlib.sha1(d).hexdigest() != SHA1:
        sys.exit("build_rom: %s is not RealSports Football (sha1 %s)" % (path, SHA1))
    return d


def labels(path):
    syms = {}
    for line in open(path):
        m = re.match(r"al\s+([0-9A-Fa-f]+)\s+\.(\S+)", line)
        if m:
            syms[m.group(2)] = int(m.group(1), 16)
    return syms


def value(spec, syms):
    m = re.fullmatch(r"([<>]?)([A-Za-z_][A-Za-z0-9_]*)(?:\+(\d+))?", spec)
    if not m:
        sys.exit("build_rom: bad patch spec %r" % spec)
    if m.group(2) not in syms:
        sys.exit("build_rom: patch symbol %s not in the label file" % m.group(2))
    v = syms[m.group(2)] + int(m.group(3) or 0)
    if m.group(1) == '<':
        return [v & 0xFF]
    if m.group(1) == '>':
        return [v >> 8]
    return [v & 0xFF, v >> 8]


def org(orig):
    a, b = orig[:0x2000], orig[0x2000:]
    return a + a + b + b


def build(orig, net, syms):
    if len(net) != LO[1] + HI[1] + TOP[1]:
        sys.exit("build_rom: netcode is %d bytes, expected %d" % (len(net), LO[1] + HI[1] + TOP[1]))
    img = bytearray([0xFF]) * 0x8000
    img[off(LO[0]):off(LO[0]) + LO[1]] = net[:LO[1]]
    img[off(HI[0]):off(HI[0]) + HI[1]] = net[LO[1]:LO[1] + HI[1]]
    img[off(TOP[0]):off(TOP[0]) + TOP[1]] = net[LO[1] + HI[1]:]
    game = bytearray(orig)
    skip = {int(x, 16) for x in os.environ.get('PATCH_SKIP', '').split(',') if x}
    for addr, old, new, why in PATCHES:
        if addr in skip:
            continue                    # test builds only (det-neg)
        o = addr - 0x6000
        if list(game[o:o + len(old)]) != old:
            sys.exit("build_rom: ${:04X} holds {} not {} ({})".format(
                addr, bytes(game[o:o + len(old)]).hex(), bytes(old).hex(), why))
        out = []
        for x in new:
            out += value(x, syms) if isinstance(x, str) else [x]
        if len(out) != len(old):
            sys.exit("build_rom: ${:04X}: {} bytes for {} ({})".format(addr, len(out), len(old), why))
        game[o:o + len(old)] = bytes(out)
    img[off(0x6000):off(0xA000)] = game
    img[off(0xB000):off(0xB800)] = b'\xFF' * 0x800
    img[off(0xBFE0):off(0xBFE8)] = b'FUJI' + bytes([1, 1, 0, 2])
    img[off(0xBFE8):] = orig[0x3FE8:]
    boot = syms['NET_BOOT']
    img[off(0xBFFE)] = boot & 0xFF
    img[off(0xBFFF)] = boot >> 8
    return bytes(img)


def main():
    a = sys.argv[1:]
    if a and a[0] == '--org':
        open(a[2], 'wb').write(org(load_orig(a[1])))
    elif a and a[0] == '--split':
        img = open(a[1], 'rb').read()
        open(a[2], 'wb').write(img[off(0x6000):off(0xA000)])
    elif len(a) == 4:
        orig = load_orig(a[0])
        out = build(orig, open(a[1], 'rb').read(), labels(a[2]))
        open(a[3], 'wb').write(out)
    else:
        sys.exit(__doc__)


if __name__ == '__main__':
    main()
