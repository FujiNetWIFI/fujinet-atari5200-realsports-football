# rom/

Put your own dump of RealSports Football (Atari 5200, CX5207) here, under any
name. It is not in this repository and must never be committed (`.gitignore`
excludes everything in `rom/` except this file, and every `.a52`/`.bin`).

`tools/romfile.py` finds it by its SHA-1 and refuses anything else:

| | |
|---|---|
| Size | 16384 bytes, "2-chip" (two 8K chips, each mirrored) |
| SHA-1 | `a0dbd654ed3ba2583ca175a1356924d9529884df` |
| CRC32 | `4336C2CC` |

The game runs from `$6000-$9FFF`: the first 8K of the file at `$6000`, the
second at `$8000`.
