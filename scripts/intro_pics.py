#!/usr/bin/env python3
"""Pull the intro's Degas pictures out of the unpacked intro program (out/intro_140.bin, unpack_boot.py).

  intro_pics.py INTRO.bin OUTDIR      -> OUTDIR/pic_<offset>.png (+ .npy indices, .pal ST palette)

Each is a PI1: u16 resolution (0 = low), 16 ST palette words (0RGB, 3 bits each), 32000 bytes of 4 interleaved
bitplanes (160 bytes a line). Found by scanning for that header.
"""
import struct
import sys
from pathlib import Path

import numpy as np

PICS = (319872, 351906, 383920)


def planar(data, lines=200):
    a = np.frombuffer(data[:lines * 160], ">u2").reshape(lines, 20, 4)
    img = np.zeros((lines, 320), np.uint8)
    for p in range(4):
        img |= ((((a[:, :, p, None] >> (15 - np.arange(16))) & 1).reshape(lines, 320)) << p).astype(np.uint8)
    return img


def st_rgb(word):
    return [((word >> s) & 7) * 255 // 7 for s in (8, 4, 0)]


def picture(d, off):
    pal = struct.unpack(">16H", d[off + 2:off + 34])
    return planar(d[off + 34:off + 34 + 32000]), pal


def main():
    d = Path(sys.argv[1]).read_bytes()
    out = Path(sys.argv[2])
    out.mkdir(parents=True, exist_ok=True)
    for off in PICS:
        img, pal = picture(d, off)
        rgb = np.array([st_rgb(w) for w in pal], np.uint8)[img]
        (out / f"pic_{off}.ppm").write_bytes(b"P6 320 200 255\n" + rgb.tobytes())
        print(off, " ".join("%03x" % w for w in pal))


if __name__ == "__main__":
    main()
