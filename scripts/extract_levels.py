#!/usr/bin/env python3
"""Render every Gods (ST) level map straight from the disk image, with no emulator.

usage: extract_levels.py DISK2.st OUTDIR

For world w (1-4), part p (a/b):
  clev{w}{p}.map  -> unpack -> 44-byte header, 128x64 map, 128x64 collision, more tables
  cbits{w}{p}.pi1 -> unpack -> Degas PI1 (res, 16 palette words, 320x200 planar); block n (1..) is the
                     32x16 cell n-1, ten per row; block 0 is empty
Map byte: bit 7 = flag, bits 0-6 = block. Palette word: ST 0x0RGB, low 3 bits per channel (bit 3 = STE LSB,
ignored here). Writes OUTDIR/level{w}{p}.png, blocks{w}{p}.png and collision{w}{p}.png.
"""
import os, struct, subprocess, sys
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from unpack_boot import unpack                      # noqa: E402

# blocks per level, table at $18CFC in the game (word per world/part); cells above it are not graphics
BLOCKS_PER_LEVEL = {(1, 'a'): 94, (1, 'b'): 95, (2, 'a'): 95, (2, 'b'): 96,
                    (3, 'a'): 96, (3, 'b'): 95, (4, 'a'): 95, (4, 'b'): 95}

def godsfs(img):
    d = img[22*512:27*512]
    p, ext = 18, []
    while True:
        s, n = struct.unpack('>HH', d[p:p+4]); p += 4
        if s == 0 and n == 0: break
        ext.append((s, n))
    files = {}
    for s, n in ext:
        ln = d[p]; name = d[p+1:p+ln].split(b'\0')[0].decode('latin1'); p += 1 + ln
        files[name] = img[s*512:(s+n)*512]
    return files

def planar(scr, lines, words_per_line):
    w = np.frombuffer(scr[:lines*words_per_line*2], '>u2').reshape(lines, -1, 4).astype(np.uint32)
    bits = (w[..., None] >> (15 - np.arange(16))) & 1
    idx = bits[..., 0, :] | bits[..., 1, :] << 1 | bits[..., 2, :] << 2 | bits[..., 3, :] << 3
    return idx.reshape(lines, -1).astype(np.uint8)

def palette(words):
    return np.array([[((v >> s) & 7) * 0x22 for s in (8, 4, 0)] for v in words],
                    np.uint8)

def save_png(rgb, path):
    ppm = path + '.ppm'
    with open(ppm, 'wb') as f:
        f.write(b'P6 %d %d 255\n' % (rgb.shape[1], rgb.shape[0])); f.write(rgb.tobytes())
    subprocess.run(['magick', ppm, path], check=True); os.unlink(ppm)

def main():
    files = godsfs(open(sys.argv[1], 'rb').read())
    out = sys.argv[2]; os.makedirs(out, exist_ok=True)
    for w in range(1, 5):
        for p in 'ab':
            mp, _ = unpack(files[f'clev{w}{p}.map'], 0)
            pic, _ = unpack(files[f'cbits{w}{p}.pi1'], 0)
            pal = palette(struct.unpack('>16H', pic[2:34]))
            sheet = planar(pic[34:], 200, 80)                 # 320x200 indices
            blocks = [np.zeros((16, 32), np.uint8)]
            for r in range(12):
                for c in range(10):
                    blocks.append(sheet[r*16:(r+1)*16, c*32:(c+1)*32])
            nh = struct.unpack('>H', mp[:2])[0]                 # header: count, word, count words
            off = 4 + 2*nh
            hdr = mp[:off]
            cells = np.frombuffer(mp[off:off+0x2000], np.uint8).reshape(64, 128)
            coll = np.frombuffer(mp[off+0x2000:off+0x4000], np.uint8).reshape(64, 128)
            nblk = BLOCKS_PER_LEVEL[(w, p)]
            used = sorted(set((cells & 0x7f).ravel().tolist()))
            img = np.zeros((64*16, 128*32), np.uint8)
            for r in range(64):
                for c in range(128):
                    n = cells[r, c] & 0x7f
                    img[r*16:(r+1)*16, c*32:(c+1)*32] = blocks[n] if n <= nblk else 16   # 16 = marker
            pal = np.vstack([pal, np.array([[255, 0, 255]], np.uint8)])
            save_png(pal[img], f'{out}/level{w}{p}.png')
            save_png(pal[sheet], f'{out}/blocks{w}{p}.png')   # (pal has the marker colour appended)
            cpal = np.array([[0, 0, 0], [255, 255, 255], [255, 160, 0]] + [[255, 0, 255]] * 253, np.uint8)
            save_png(cpal[np.kron(coll, np.ones((4, 8), np.uint8))], f'{out}/collision{w}{p}.png')
            print(f'world {w}{p}: map {len(mp)} bytes, header {nh} words, blocks used {len(used)} '
                  f'(max {max(used)}, {sum(u > nblk for u in used)} values > {nblk}), flagged cells {int((cells & 0x80).astype(bool).sum())}, '
                  f'collision values {sorted(set(coll.ravel().tolist()))[:12]}')

if __name__ == "__main__":
    main()
