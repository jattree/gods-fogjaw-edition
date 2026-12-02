#!/usr/bin/env python3
"""Build the Gods level viewer (.nex) for the ZX Spectrum Next from your own Atari ST Gods disk 2.

  python3 -I build.py "Gods (Disk 2 of 2).stx" gods-viewer.nex [LEVEL]

LEVEL is 1a (default) .. 4b. Needs build/viewer.bin from make.sh. Nothing of the game is in this
repository: the map, blocks and palette come from the disk at build time.

Data layout in the .nex (16K banks; see viewer.asm):
  bank 2      viewer code at $8000, palette and start position patched in
  bank 13     map, page 26: 128 x 64 block numbers (bit 7 and numbers past the level's block count
              cleared to 0); page 27: the collision layer as stored
              (128 x 64 bytes)
  bank 14+    blocks from page 28: 32 x 16 bytes each, column-major (x * 16 + y), 16 per 8K page
  bank 24+    hero frames from page 48: always1 0-38 then always2 0-18 (frame numbers as the game's
              state table uses them, to be confirmed), each 32x48 as six 4-bit 16x16 patterns in the order
              top-left, top-right, middle-left, ... (128 bytes each, 1024 per frame, 8 per 8K page)
"""
import os
import re
import struct
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "scripts"))
from extract_levels import BLOCKS_PER_LEVEL, godsfs, planar  # noqa: E402
from stx import parse, to_st                                  # noqa: E402
from unpack_boot import unpack                                # noqa: E402

PAL_OFF, START_OFF, TEST_OFF = 3, 35, 39   # viewer.asm: jp start, pal (32 bytes), startx, starty, testflag
MUSIC_OFF = 40                      # music_default: soundtrack at start (music streams from the SD card)
DEMO_OFF = 41                       # demoflag: play the input script in page 13 + $1000 (make_bundle.py --demo)
DEV_OFF = 42                        # devflag: the test viewer's extra keys (T, M, 5, 6)
TEST_BANK = 28                      # page 56: hero test script (viewer.asm run_test)
HERO_VARS = ("state", "step", "x", "y", "land", "fall", "jx", "steer", "hl", "hr", "v", "ji", "face", "pp")
MAP_BANK, BLK_BANK, HERO_BANK = 13, 14, 24
HERO_FRAMES = [(1, n) for n in range(39)] + [(2, n) for n in range(19)]
START = (0, 1024 - 256)             # camera at the bottom-left: the hero starts at cell (0, 52)


def disk_image(path):
    """A disk as raw .st bytes, from a Pasti .stx or a raw .st (a path, or the file's bytes)."""
    data = bytes(path) if isinstance(path, (bytes, bytearray)) else Path(path).read_bytes()
    if data[:4] == b"RSY\0":
        st, _ = to_st(parse(data))
        return st
    return data


def level_data(files, world, part):
    """-> (map bytes 128x64, list of 32x16 index arrays (block 0 empty), 16 ST palette words)."""
    mp, _ = unpack(files[f"clev{world}{part}.map"], 0)
    pic, _ = unpack(files[f"cbits{world}{part}.pi1"], 0)
    pal = struct.unpack(">16H", pic[2:34])
    sheet = planar(pic[34:], 200, 80)
    nblk = BLOCKS_PER_LEVEL[(world, part)]
    blocks = [sheet[0:16, 0:32] * 0]
    for n in range(nblk):
        r, c = divmod(n, 10)
        blocks.append(sheet[r * 16:(r + 1) * 16, c * 32:(c + 1) * 32])
    off = 4 + 2 * struct.unpack(">H", mp[:2])[0]
    cells = bytes(b & 0x7F if (b & 0x7F) <= nblk else 0 for b in mp[off:off + 0x2000])
    return cells, blocks, pal, mp[off + 0x2000:off + 0x4000]


def hero_frames(files):
    """-> bytes: every hero frame as 6 x 128-byte 4-bit patterns, padded to 1024 bytes a frame."""
    sheets, tables = {}, {}
    for n in (1, 2):
        pic, _ = unpack(files[f"calways{n}.pi1"], 0)
        sheets[n] = planar(pic[34:], 200, 80)
        d = files[f"always{n}.dat"]
        tables[n] = [struct.unpack(">5H", d[2 + 10 * i:12 + 10 * i]) for i in range(struct.unpack(">H", d[:2])[0])]
    out = b""
    for sheet, n in HERO_FRAMES:
        w1, h1, _, x, y = tables[sheet][n]
        box = sheets[sheet][0:48, 0:32] * 0
        box[:h1 + 1, :w1 + 1] = sheets[sheet][y:y + h1 + 1, x:x + w1 + 1]
        frame = b""
        for py in range(3):
            for px in range(2):
                cell = box[py * 16:py * 16 + 16, px * 16:px * 16 + 16]
                frame += bytes((cell[:, 0::2] << 4 | cell[:, 1::2]).ravel())
        out += frame + bytes(1024 - len(frame))
    return out


def next_colour(st):
    """ST 0x0RGB (3 bits a channel) -> Next 9-bit as the two NR $44 bytes."""
    r, g, b = st >> 8 & 7, st >> 4 & 7, st & 7
    return bytes([r << 5 | g << 2 | b >> 1, b & 1])


def nex(banks, pc, sp):
    """NEX V1.2: 512-byte header, then 16K banks in the order 5, 2, 0, 1, 3, 4, 6, 7, 8, ..."""
    h = bytearray(512)
    h[0:4], h[4:8] = b"Next", b"V1.2"
    h[8] = 1 if max(banks) > 47 else 0     # 0: 768K, 1: needs the 2 MB machine
    h[9] = len(banks)
    h[12:14] = sp.to_bytes(2, "little")
    h[14:16] = pc.to_bytes(2, "little")
    sym = HERE / "build" / "viewer.sym"             # V1.2 file handle: the loader leaves the .nex open and writes its
    m = re.search(r"^nex_h: EQU 0x([0-9A-F]+)", sym.read_text(), re.M) if sym.exists() else None
    if m:                                           # handle to nex_h (suspend.asm reads the code as loaded from it)
        h[140:142] = int(m[1], 16).to_bytes(2, "little")
    for b in banks:
        h[18 + b] = 1
    body = b""
    for b in [5, 2, 0, 1, 3, 4] + list(range(6, 112)):
        if b in banks:
            assert len(banks[b]) <= 0x4000
            body += banks[b] + bytes(0x4000 - len(banks[b]))
    return bytes(h) + body


def code_banks():
    """{bank: bytes}: the fixed code (bank 2, $8000-$BFFF) and every banked code page build/pageNN.bin (MMU3)."""
    banks = {2: (HERE / "build" / "viewer.bin").read_bytes()}
    for f in sorted((HERE / "build").glob("page*.bin")):
        page = int(f.stem[4:])
        b = bytearray(banks.get(page // 2, bytes(0x4000)).ljust(0x4000, b"\0"))
        b[(page & 1) * 0x2000:(page & 1) * 0x2000 + 0x2000] = f.read_bytes()
        banks[page // 2] = bytes(b)
    return banks


def test_script(rows):
    """Hero test: rows[0]'s hero variables, then each row's (input, $314, $362) to replay."""
    head = b"".join(struct.pack("<h", rows[0][f]) for f in HERO_VARS)
    recs = b"".join(bytes([r["inp"] & 31, 0xFF if r["half"] else 0, r["alt"] & 1, 0]) for r in rows)
    out = head + struct.pack("<Hhhh", len(rows), rows[0].get("cx", 0), rows[0].get("cy", 0), 0) + recs
    assert len(out) <= 0x2000, "too many updates for one page"
    return out


def build(disk, level="1a", test_rows=None, music=0):
    world, part = int(level[0]), level[1]
    files = godsfs(disk_image(disk))
    cells, blocks, pal, coll = level_data(files, world, part)
    cb = code_banks()
    code = bytearray(cb[2])
    assert code[0] == 0xC3 and len(code) <= 0x4000
    code[PAL_OFF:PAL_OFF + 32] = b"".join(next_colour(c) for c in pal)
    code[START_OFF:START_OFF + 4] = struct.pack("<HH", *START)
    if test_rows:
        code[TEST_OFF] = 1
    code[MUSIC_OFF] = music
    code[DEV_OFF] = 1
    blk = b"".join(bytes(b.T.ravel()) for b in blocks)        # column-major
    banks = dict(cb)
    banks.update({2: bytes(code), MAP_BANK: cells + coll})
    for i in range(0, len(blk), 0x4000):
        banks[BLK_BANK + i // 0x4000] = blk[i:i + 0x4000]
    if test_rows:
        banks[TEST_BANK] = test_script(test_rows)
    hero = hero_frames(files)
    for i in range(0, len(hero), 0x4000):
        banks[HERO_BANK + i // 0x4000] = hero[i:i + 0x4000]
    return nex(banks, pc=0x8000, sp=0x8000)


if __name__ == "__main__":
    import argparse
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("disk")
    ap.add_argument("out")
    ap.add_argument("level", nargs="?", default="1a")
    ap.add_argument("--music", type=int, default=1, help="soundtrack if the picker is not on the SD card: 0 off, 1 Amiga, 2 Roland, 3 SNES, 4 Mega Drive")
    a = ap.parse_args()
    Path(a.out).write_bytes(build(a.disk, a.level, music=a.music))
    print(f"wrote {sys.argv[2]} ({os.path.getsize(sys.argv[2])} bytes)")
