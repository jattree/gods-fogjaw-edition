#!/usr/bin/env python3
"""The HUD's graphics for next/hud.asm: /gods/data/hud.gfx, one 8 KB page (loaded to page 9).

All 4-bit, row-major, two pixels a byte (high nibble left), in the world palette's colour numbers (the sheets share
it). Colour 1 is never used by these graphics, so the tilemap makes it transparent (NR $4C = 1)
and HUD tiles' empty pixels are 1. Offsets:

  +0     helmet (obj1 frame 42), 16 x 16                      lives
  +128   jar empty (always3 126), 24 x 24 (left 24 of 32)     energy
  +416   jar full, 4 ripple phases (always3 122-125), 24 x 24 each
  +1568  score panel (always3 121), 80 x 15
  +2168  digits 0-9 (always3 127), 80 x 7 (8 px each)
  +2448  empty inventory slot (always3 119), 32 x 24
  +2832  slot boxes 0-3 (always3 115-118), 32 x 24 each
  +4368  message font: the ST's 8x8 font (the game program's $1F3E2, game_font()), characters 0-127, 8 bytes each,
         1 bit a pixel, bit 7 the left
"""
import sys
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import sprites  # noqa: E402


def nib(img):
    img = np.asarray(img, np.uint8)
    if img.shape[1] % 2:
        img = np.pad(img, ((0, 0), (0, 1)))
    return bytes((img[:, 0::2] << 4 | img[:, 1::2]).ravel())


def fit(img, h, w, fill=0):
    out = np.full((h, w), fill, np.uint8)
    hh, ww = min(h, img.shape[0]), min(w, img.shape[1])
    out[:hh, :ww] = img[:hh, :ww]
    return out


MSG_BG = 13     # the message bar's background: the one colour no HUD graphic uses; hud.asm sets it to the ST's
                # green ($021, the middle of the bar's $010 $021 $030 $041)


def see(img):
    """Colour 0 -> 1, the tilemap's transparent colour: the ST draws these as masked sprites, so their colour-0 pixels
    show the level (the inventory boxes' insides, round the helmet and the jar)."""
    img = img.copy()
    img[img == 0] = 1
    return img


GAME_SECTOR = 1400          # disk 1: the game program, packed as the intro (unpack_boot.py), loaded at $140
FONT_AT = 0x1F3E2 - 0x140   # its 8x8 message-bar font, 8 bytes a character


def game_font(disk1):
    """The ST's 8x8 font, characters 0-127 (1024 bytes; 17 is the diamond round item names), from disk 1's game
    program (disk1: a path, or the image's bytes)."""
    sys.path.insert(0, str(HERE.parent / "next"))
    import build                        # noqa: E402
    from unpack_boot import unpack      # noqa: E402
    prog, _ = unpack(build.disk_image(disk1), GAME_SECTOR * 512)
    return prog[FONT_AT:FONT_AT + 8 * 128]


def hud_gfx(files, font):
    a3 = sprites.sheet_frames(files, "always3")
    o1 = sprites.sheet_frames(files, "obj1")
    sm = sprites.sheet_frames(files, "smlfnt")
    out = bytearray()
    out += nib(see(fit(o1[42], 16, 16)))
    out += nib(see(fit(a3[126 - 111], 24, 24)))
    for f in range(122, 126):
        out += nib(see(fit(a3[f - 111], 24, 24)))
    out += nib(see(fit(a3[121 - 111], 15, 80)))
    out += nib(fit(a3[127 - 111], 7, 80))             # (the digits keep 0: hud.asm lays them over the panel)
    out += nib(see(fit(a3[119 - 111], 24, 32)))
    for f in range(115, 119):
        out += nib(see(fit(a3[f - 111], 24, 32)))
    assert len(out) == 4368, len(out)
    out += font
    assert len(out) <= 0x2000, len(out)
    return bytes(out).ljust(0x2000, b"\0")
