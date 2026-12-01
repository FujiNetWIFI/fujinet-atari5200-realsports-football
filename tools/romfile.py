#!/usr/bin/env python3
"""romfile.py -- find the RealSports Football dump in rom/ by SHA-1.

    romfile.py OUT      copy it to OUT (build/rsf16.bin)

Any file name works; only the content is checked.
"""
import hashlib, os, sys

SHA1 = 'a0dbd654ed3ba2583ca175a1356924d9529884df'
ROMDIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'rom')


def find():
    for name in sorted(os.listdir(ROMDIR)):
        path = os.path.join(ROMDIR, name)
        if not os.path.isfile(path) or os.path.getsize(path) != 16384:
            continue
        data = open(path, 'rb').read()
        if hashlib.sha1(data).hexdigest() == SHA1:
            return data
    sys.exit("romfile: no 16K file in rom/ has SHA-1 " + SHA1 +
             " (RealSports Football, CX5207); see rom/README.md")


if __name__ == '__main__':
    data = find()
    with open(sys.argv[1], 'wb') as f:
        f.write(data)
