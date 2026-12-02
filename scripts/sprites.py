#!/usr/bin/env python3
"""Sprite sheets -> Next 4-bit sprite patterns (.gsp), for next/sprites.asm. Used by make_bundle.py.

Frames are numbered as the game's global sprite list: always1 0-38,
always2 39-110, always3 111-127, godfont 128-169 (not sprites here: left empty), obj1 170-330, obj2 331-447, then the
level's monster sheets levelNa + levelNb from 448; the guardian sheets guardN1 + guardN2 have their own file and
numbering from GUARD_FIRST.

A .gsp file: "GS", version 2, first frame (u16), frame count (u16), then 4 bytes per frame: columns, rows (16x16
cells; 0, 0 = no frame), first pattern (u16, counted in 128-byte units from the start of the file); the patterns
follow the table (from the next 128-byte boundary), 128 bytes each (4-bit, two pixels a byte, high nibble left), so
pattern q is in the file's page q / 64 at (q % 64) * 128; a frame's cells are row-major (top-left, top-right, next row ...), each
pattern the cell's 16x16 pixels padded with colour 0. The frame's top-left is the ST sprite's top-left.

Also for the screens around the game (next/front2.asm, next/shop.asm): sprshop.gsp, the shop group (shopspr frames
0-42 then shopfnt 0-122, from SHOP_FIRST = 448: loaded into the level monsters' bank for the shop and its walker),
and smlfnt.gfn, the small font of the TOP TEN table (font_gfn).
"""
import struct
import sys
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from extract_levels import planar  # noqa: E402
from unpack_boot import unpack     # noqa: E402

FIXED = [("always1", 0), ("always2", 39), ("always3", 111), ("obj1", 170), ("obj2", 331)]
LEVEL_FIRST = 448
GUARD_FIRST = 600
SHOP_FIRST = 448                 # sprshop.gsp: shopspr 0-42, then shopfnt (ASCII c = SHOP_FIRST + 43 + c)
BLOCK_FIRST = 740           # moving blocks' graphics: block-sheet cell g at 740 + g (a map) / 840 + g (b map); guardians 600-739


def sheet_frames(files, name):
    """-> list of index arrays (h, w), one per frame of the sheet."""
    pic, _ = unpack(files[f"c{name}.pi1"], 0)
    img = planar(pic[34:], 200, 80)
    d = files[f"{name}.dat"]
    out = []
    for i in range(struct.unpack(">H", d[:2])[0]):
        w1, h1, _, x, y = struct.unpack(">5H", d[2 + 10 * i:12 + 10 * i])
        out.append(img[y:y + h1 + 1, x:x + w1 + 1])
    return out


def gsp(frames_at, first, count):
    """frames_at: {global frame: index array}. -> .gsp bytes for frames first .. first+count-1."""
    q0 = (8 + 4 * count + 127) // 128            # the patterns' first 128-byte unit
    table, pats = bytearray(), bytearray()
    for n in range(first, first + count):
        f = frames_at.get(n)
        if f is None:
            table += bytes(4)
            continue
        h, w = f.shape
        cols, rows = (w + 15) // 16, (h + 15) // 16
        box = np.zeros((rows * 16, cols * 16), np.uint8)
        box[:h, :w] = f
        table += bytes([cols, rows]) + struct.pack("<H", q0 + len(pats) // 128)
        for r in range(rows):
            for c in range(cols):
                cell = box[r * 16:r * 16 + 16, c * 16:c * 16 + 16]
                pats += bytes((cell[:, 0::2] << 4 | cell[:, 1::2]).ravel())
    head = b"GS" + struct.pack("<HHH", 2, first, count) + table
    return head.ljust(q0 * 128, b"\0") + bytes(pats)


SPIKE_FIRST = 128               # (godfont's unused slots) the rising spikes: object 50's
                                # pole h + 1 lines tall at 128 + h, object 117's at 144 + h (h 0-15, frame 220 / 287
                                # from its line 16), then their heads alone (the frames' top 16 lines) at 160, 161


def fixed_gsp(files):
    at = {}
    for name, base in FIXED:
        for i, f in enumerate(sheet_frames(files, name)):
            at[base + i] = f
    for k, frame in enumerate((220, 287)):
        f = at[frame]
        for h in range(16):
            at[SPIKE_FIRST + 16 * k + h] = f[16:17 + h]
        at[SPIKE_FIRST + 32 + k] = f[:16]
    return gsp(at, 0, LEVEL_FIRST)


def mblock_cells(files, level, part):
    """Block-sheet cells the level half's moving blocks use (calfils +6300: 25 x 28, byte 4 = cell)."""
    alf, _ = unpack(files[f"calfils.0{part}{level}"], 0)
    out = set()
    for i in range(25):
        r = alf[6300 + 28 * i:6300 + 28 * i + 28]
        if struct.unpack(">H", r[:2])[0] and any(struct.unpack(">H", r[o:o + 2])[0] for o in (6, 10, 14, 18)):
            out.add(r[4])
    return out


def level_gsp(files, level):
    """The level's monster frames from 448 (levelNa then levelNb) and its moving blocks' graphics from BLOCK_FIRST."""
    fr = sheet_frames(files, f"level{level}a") + sheet_frames(files, f"level{level}b")
    at = {LEVEL_FIRST + i: f for i, f in enumerate(fr)}
    for k, part in enumerate("ab"):
        pic, _ = unpack(files[f"cbits{level}{part}.pi1"], 0)
        sheet = planar(pic[34:], 200, 80)
        for g in mblock_cells(files, level, part) - {255}:
            if g >= 100:
                continue
            r, c = divmod(g, 10)
            at[BLOCK_FIRST + 100 * k + g] = sheet[r * 16:r * 16 + 16, c * 32:c * 32 + 32]
    return gsp(at, LEVEL_FIRST, BLOCK_FIRST + 200 - LEVEL_FIRST)


def guard_gsp(files, level):
    fr = sheet_frames(files, f"guard{level}1") + sheet_frames(files, f"guard{level}2")
    return gsp({GUARD_FIRST + i: f for i, f in enumerate(fr)}, GUARD_FIRST, len(fr))


def shop_gsp(files):
    """The shop group (ST load group "shop" = shopspr + shopfnt, base frame $410 = 448): shopspr's 43 frames (0-15
    the walking shopkeeper, 16-19 grid box / box selected / EXIT / EXIT selected, 33-40, 41-42 the scroller's caps),
    then shopfnt's glyphs, frame = ASCII code (only up to 'z'; its GODS logo frames are left out)."""
    fr = sheet_frames(files, "shopspr") + sheet_frames(files, "shopfnt")[:123]
    return gsp({SHOP_FIRST + i: f for i, f in enumerate(fr)}, SHOP_FIRST, len(fr))


def keeper_pat(files):
    """sprkpr.pat for next/keeper.asm: shopspr frames 0-15 (the walking shopkeeper, 32 x 48) as raw patterns, 6 a frame
    (2 x 3 cells, row-major), 12288 bytes; the game loads them into the guardian bank's top (sprites.asm KPR_PAGE)."""
    fr = sheet_frames(files, "shopspr")[:16]
    g = gsp({SHOP_FIRST + i: f for i, f in enumerate(fr)}, SHOP_FIRST, 16)
    pats = g[128:]
    assert len(pats) == 16 * 6 * 128 and all(f.shape == (48, 32) for f in fr)
    return pats


def font_gfn(files, name="smlfnt", first=32, last=95, w=10, h=10):
    """A small proportional-free font for the Z80's text routine: glyphs for ASCII first..last (the sheet's frame =
    ASCII code), each w x h pixels column-major (h bytes a column), colour numbers as in the sheet (0 = clear)."""
    fr = sheet_frames(files, name)
    out = bytearray()
    for c in range(first, last + 1):
        box = np.zeros((h, w), np.uint8)
        f = fr[c][:h, :w]
        box[:f.shape[0], :f.shape[1]] = f
        out += bytes(box.T.ravel())
    return bytes(out)
