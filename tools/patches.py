"""patches.py -- every byte the build changes in RealSports Football's 16K.

Each entry: console address, the ORIGINAL bytes (checked before patching, so
a wrong ROM or a moved routine fails the build), the replacement (a list of
ints and symbol expressions -- 'SYM' or 'SYM+n' expands to the 16-bit
little-endian address from the label file, '<SYM' / '>SYM' to one byte),
and why. check_patch.py fails the build on any difference between the
original and the patched $6000-$9FFF not listed here. Every patch is the
same size as what it replaces.
"""

PATCHES = [
    (0x6428, [0xAD, 0xAD, 0x03, 0x10, 0xFB], [0x20, 'NET_GATE', 0xEA, 0xEA],
     "the pass's wait (LDA $03AD / BPL *-3) -> JSR NET_GATE: the tick boundary"),
    (0x65B9, [0xA9, 0x04, 0x2D], [0x4C, 0x04, 0x66],
     "deferred VBI: skip calibration, trigger sampling and the game clock "
     "($65B9-$6603, JMP $6604, the sound loop); the gate does them per tick"),
    (0x6034, [0x94], ['<NET_VBI'], "VVBLKD low: NET_VBI (latches the trigger) then $6594"),
    (0x6039, [0x65], ['>NET_VBI'], "VVBLKD high"),
    (0x6048, [0xF4], ['<NET_KEY'], "VKYBDF low: NET_KEY"),
    (0x604D, [0x66], ['>NET_KEY'], "VKYBDF high"),
    (0x6052, [0x1C], ['<NET_TOP'], "VTRIGR low: NET_TOP"),
    (0x6057, [0x67], ['>NET_TOP'], "VTRIGR high"),
    (0x609A, [0x8D, 0x1F, 0xC0], [0x20, 'NET_CONSOL'], "STA CONSOL (pots off)"),
    (0x60E8, [0x8D, 0x1F, 0xC0], [0x20, 'NET_CONSOL'], "STA CONSOL (pots on, in $60B7)"),
    (0x67A8, [0x8D, 0x1F, 0xC0], [0x20, 'NET_CONSOL'], "STA CONSOL (keypad select toggle)"),
    (0x656C, [0xAD, 0x0A, 0xE8], [0x20, 'RND_LDA'], "LDA RANDOM"),
    (0x6D24, [0xAD, 0x0A, 0xE8], [0x20, 'RND_LDA'], "LDA RANDOM"),
    (0x6D9B, [0xAD, 0x0A, 0xE8], [0x20, 'RND_LDA'], "LDA RANDOM"),
    (0x6DAF, [0xAD, 0x0A, 0xE8], [0x20, 'RND_LDA'], "LDA RANDOM"),
    (0x6DB6, [0xAD, 0x0A, 0xE8], [0x20, 'RND_LDA'], "LDA RANDOM"),
    (0x8D11, [0xAD, 0x0A, 0xE8], [0x20, 'RND_LDA'], "LDA RANDOM"),
    (0x8D24, [0xAD, 0x0A, 0xE8], [0x20, 'RND_LDA'], "LDA RANDOM (BMI follows)"),
    (0x8D3D, [0xAD, 0x0A, 0xE8], [0x20, 'RND_LDA'], "LDA RANDOM"),
    (0x8C01, [0x2C, 0x0A, 0xE8], [0x20, 'RND_BIT'], "BIT RANDOM"),
    (0x8CB3, [0x2C, 0x0A, 0xE8], [0x20, 'RND_BIT'], "BIT RANDOM (A live after)"),
    (0x8CFD, [0xCD, 0x0A, 0xE8], [0x20, 'RND_CMP'], "CMP RANDOM (BCC follows)"),
    (0x8FDB, [0x11, 0x00], ['SYN_POT'], "LDA $0011,Y (X pot) -> SYN_POT,Y"),
    (0x900F, [0x12, 0x00], ['SYN_POT+1'], "LDA $0012,Y (Y pot) -> SYN_POT+1,Y"),
    (0x6B45, [0xB7, 0x60], ['NET_POTINIT'], "JSR $60B7 (centre capture) -> NET_POTINIT"),
    (0x600C, [0x7E, 0x86], ['NET_CLRRAM'], "JSR $867E (boot RAM clear) -> NET_CLRRAM"),
]
