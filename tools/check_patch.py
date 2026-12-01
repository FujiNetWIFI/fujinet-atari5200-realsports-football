#!/usr/bin/env python3
"""check_patch.py ROM16 IMG32 -- audit a built image against the original.

Fails unless $6000-$9FFF differs from the original ONLY at the bytes
tools/patches.py declares, the header $BFE8-$BFFD is the original's, and
$BFFE/$BFFF (the start vector) points into the netcode.
"""
import os, sys
sys.path.insert(0, os.path.dirname(__file__))
from patches import PATCHES

orig = open(sys.argv[1], 'rb').read()
img = open(sys.argv[2], 'rb').read()
bad = 0
if len(img) != 0x8000:
    sys.exit("check_patch: image is %d bytes, not 32K" % len(img))
game = img[0x2000:0x6000]
declared = set()
for addr, old, new, why in PATCHES:
    declared.update(range(addr - 0x6000, addr - 0x6000 + len(old)))
diffs = [i for i in range(0x4000) if game[i] != orig[i]]
for i in diffs:
    if i not in declared:
        print("undeclared change at ${:04X}: {:02X} -> {:02X}".format(0x6000 + i, orig[i], game[i]))
        bad += 1
if img[0x7FE8:0x7FFE] != orig[0x3FE8:0x3FFE]:
    print("the cart header $BFE8-$BFFD differs from the original")
    bad += 1
start = img[0x7FFE] | img[0x7FFF] << 8
if not (0x4000 <= start < 0x6000):
    print("start vector ${:04X} is not in the netcode".format(start))
    bad += 1
if bad:
    sys.exit("check_patch: FAIL ({} problems)".format(bad))
print("check_patch: OK -- {} declared patch sites, {} bytes changed in $6000-$9FFF".format(
    len(PATCHES), len(diffs)))
