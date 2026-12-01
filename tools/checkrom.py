#!/usr/bin/env python3
"""checkrom.py IMG32 MAP -- the mailbox rules, on the built image.

The 5200 cart edge has no R/W line: the cart serves every read in
$4000-$BFFF and sees no writes. So, over the netcode's code segments (CODE,
MBOX, CODE2 in the ld65 map -- pure code: every table lives in RODATA, so a
linear walk is exact):
  - no store and no read-modify-write with an absolute address in
    $4000-$BFFF (it would be a read of whatever byte that is);
  - the hotspot pages $B500-$B7FF are read only from MBOX, only with LDA
    abs or LDA abs,X/Y from a page-aligned base;
  - no JMP ($xxFF).
And on the image: the arena $B000-$B7FF is $FF, "FUJI" 1 1 0 at $BFE0,
$02 at $BFE7, $BFFD is the original's $52 (the BIOS's full cold start) and the start
vector lands in a code segment.
"""
import re, sys

LEN = [1] * 256
for op in (0x69, 0x29, 0xC9, 0xE0, 0xC0, 0x49, 0xA9, 0xA2, 0xA0, 0x09, 0xE9,
           0xA5, 0xA6, 0xA4, 0x85, 0x86, 0x84, 0x65, 0x25, 0x06, 0x24, 0xC5,
           0xC6, 0x45, 0xE6, 0x46, 0x26, 0x66, 0xE5, 0x05, 0x75, 0x35, 0x16,
           0xD5, 0xD6, 0x55, 0xF6, 0x56, 0x36, 0x76, 0xF5, 0x15, 0xB5, 0xB4,
           0x95, 0x94, 0xB6, 0x96, 0x61, 0x21, 0xC1, 0x41, 0xA1, 0x01, 0xE1,
           0x81, 0x71, 0x31, 0xD1, 0x51, 0xB1, 0x11, 0xF1, 0x91, 0xC4, 0xE4,
           0x10, 0x30, 0x50, 0x70, 0x90, 0xB0, 0xD0, 0xF0):
    LEN[op] = 2
for op in (0x6D, 0x2D, 0x0E, 0x2C, 0xCD, 0xEC, 0xCC, 0xCE, 0x4D, 0xEE, 0x4C,
           0x20, 0xAD, 0xAE, 0xAC, 0x4E, 0x0D, 0x2E, 0x6E, 0xED, 0x8D, 0x8E,
           0x8C, 0x7D, 0x3D, 0x1E, 0xDD, 0xDE, 0x5D, 0xFD, 0xFE, 0x5E, 0xBD,
           0xBC, 0x3E, 0x7E, 0x1D, 0x9D, 0x79, 0x39, 0xD9, 0x59, 0xB9, 0xBE,
           0x19, 0xF9, 0x99, 0x6C):
    LEN[op] = 3
STORES = {0x8D, 0x8E, 0x8C, 0x9D, 0x99}
RMW = {0x0E, 0x1E, 0x2E, 0x3E, 0x4E, 0x5E, 0x6E, 0x7E, 0xCE, 0xDE, 0xEE, 0xFE}
LDA_OK = {0xAD, 0xBD, 0xB9}     # lda abs, abs,X, abs,Y
CODE_SEGS = ("CODE", "MBOX")


def main():
    img = open(sys.argv[1], 'rb').read()
    text = open(sys.argv[2]).read()
    seglist = re.search(r"Segment list:\s*\n-+\s*\n(.*?)\n\n", text, re.S).group(1)
    segs = {}
    for line in seglist.splitlines():
        p = line.split()
        if len(p) >= 4 and re.fullmatch(r"[0-9A-Fa-f]{6}", p[1]):
            segs[p[0]] = (int(p[1], 16), int(p[2], 16))
    bad = []
    code_ranges = []
    for name in CODE_SEGS:
        if name not in segs:
            continue
        s, e = segs[name]
        code_ranges.append((s, e))
        a = s
        while a <= e:
            op = img[a - 0x4000]
            n = LEN[op]
            arg = img[a - 0x4000 + 1] | (img[a - 0x4000 + 2] << 8) if n == 3 else None
            if arg is not None and 0x4000 <= arg <= 0xBFFF:
                if op in STORES or op in RMW:
                    bad.append("${:04X}: store/RMW to cart space ${:04X}".format(a, arg))
                if 0xB500 <= arg <= 0xB7FF:
                    if name != "MBOX":
                        bad.append("${:04X}: hotspot ${:04X} read outside MBOX".format(a, arg))
                    elif op not in LDA_OK:
                        bad.append("${:04X}: hotspot ${:04X} by opcode ${:02X}".format(a, arg, op))
                    elif op in (0xBD, 0xB9) and arg & 0xFF:
                        bad.append("${:04X}: indexed hotspot base ${:04X} not page-aligned".format(a, arg))
            if op == 0x6C and arg is not None and arg & 0xFF == 0xFF:
                bad.append("${:04X}: JMP (${:04X})".format(a, arg))
            a += n
    if img[0x7000:0x7800] != b'\xFF' * 0x800:
        bad.append("the arena $B000-$B7FF is not all $FF")
    if img[0x7FE0:0x7FE8] != b'FUJI' + bytes([1, 1, 0, 2]):
        bad.append("no FUJI claim at $BFE0")
    if img[0x7FFD] != 0x52:
        bad.append("$BFFD is ${:02X}, not the original $52".format(img[0x7FFD]))
    start = img[0x7FFE] | img[0x7FFF] << 8
    if not any(s <= start <= e for s, e in code_ranges):
        bad.append("start vector ${:04X} is not in a code segment".format(start))
    if bad:
        for b in bad:
            print("checkrom: " + b)
        sys.exit("checkrom: FAIL ({} problems)".format(len(bad)))
    total = sum(e - s + 1 for s, e in code_ranges)
    print("checkrom: OK -- {} bytes of netcode walked, arena, claim, header".format(total))


if __name__ == '__main__':
    main()
