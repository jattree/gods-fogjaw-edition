#!/usr/bin/env python3
"""Make the soundtrack picker in the style of the ST menu, from the game's own art.

  picker_make.py AVI ASSETS OUTDIR        (ASSETS: out/assets/unpacked, with backscr.pi1 and godfont.pi1)

The ST menu is disk 1's backscr.pi1 with the GODS logo and lines of godfont (16x16 cells: A-T, then U-Z) under one
16-colour palette; MENU_PAL is that palette, read off the menu in the intro recording (frame 12500): every backdrop
and font colour number shows one colour there. Drawn this way the menu matches the recording exactly except at the
arrows, which are not godfont's, so the arrows come from the menu frame (frame 12500, at BEGIN QUEST).
`--check` redraws the menu and reports the differing pixels.

Writes OUTDIR/intro.gmi (intro_frames.py's format: an ST-style fade in from black, then a held frame to loop on),
OUTDIR/arrows.npy (the base screen without arrows, then the screen with the arrows at each option; ST colours) for
intro_pack.py --arrows, OUTDIR/menu_arrows.npy, the same for the ST menu's two lines plus OPTIONS (drawn at run time
on a third line), OUTDIR/blank/intro.gmi (backdrop and logo only: the options screens, text drawn at run time) and
OUTDIR/font.gfn (godfont's 40 cells, A-Z . .. 0-9 and two symbols, 256 bytes each, column-major, the menu's colour
numbers, for the game's text routine).
"""
import struct
import sys
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from intro_pics import planar    # noqa: E402
from intro_frames import frames     # noqa: E402

MENU_PAL = [0o000, 0o343, 0o111, 0o122, 0o334, 0o444, 0o554, 0o666,
            0o200, 0o420, 0o530, 0o641, 0o750, 0o031, 0o762, 0o233]
TOP = 28                         # the 320x200 picture in the 256-line frame
LOGO = (28, 84)                  # rows of the menu holding the GODS logo
MENU_LINE = 110                  # BEGIN QUEST's cell top in the menu; the arrows are on that line
ARROW_COLS = ((16, 48), (272, 304))
TITLE = "SELECT MUSIC"
OPTIONS = ["AMIGA", "ROLAND", "SUPER NINTENDO", "MEGA DRIVE"]   # the soundtracks, in the game's order (music.asm)
SET_DIRS = ["amiga", "lapc1", "snes", "md"]                     # their folders in /gods/music
TITLE_Y, FIRST_Y, PITCH = 88, 116, 24
FADE_STEP = 6                    # frames per level, as the ST's fades


def frame(avi, n):
    return next(img for _, img in frames(avi, n, n))


def font_gfn(godfont_pi1):
    """font.gfn from godfont.pi1 (unpacked; on either disk): its 40 cells, A-Z . .. 0-9 and two symbols, 256 bytes
    each, column-major, the menu's colour numbers."""
    font = planar(godfont_pi1[34:34 + 32000])
    cells = [font[(n // 20) * 16:(n // 20) * 16 + 16, (n % 20) * 16:(n % 20) * 16 + 16] for n in range(40)]
    return b"".join(bytes(c.T.astype(np.uint8).ravel()) for c in cells)


class Screen:
    def __init__(self, assets):
        self.font = planar((assets / "godfont.pi1").read_bytes()[34:34 + 32000])
        self.idx = np.zeros((256, 320), np.int16)
        self.idx[TOP:TOP + 200] = planar((assets / "backscr.pi1").read_bytes()[34:34 + 32000])

    def put(self, cell, x, y):
        m = cell != 0
        self.idx[y:y + 16, x:x + 16][m] = cell[m]

    def line(self, text, y):
        x = (320 - 16 * len(text)) // 2
        for i, ch in enumerate(text):
            if ch != " ":
                n = ord(ch) - ord("A")
                r, c = divmod(n, 20)
                self.put(self.font[r * 16:r * 16 + 16, c * 16:c * 16 + 16], x + 16 * i, y)

    def colours(self):
        return np.array(MENU_PAL)[self.idx]


def lift_arrows(menu, bare):
    """The arrow pixels (ST colours, -1 elsewhere) on the menu's BEGIN QUEST line."""
    arrows = np.full_like(menu, -1)
    for x0, x1 in ARROW_COLS:
        band = (slice(MENU_LINE - 8, MENU_LINE + 24), slice(x0, x1))
        d = menu[band] != bare[band]
        arrows[band][d] = menu[band][d]
    return arrows


def menu_screen(assets, menu):
    s = Screen(assets)
    s.line("BEGIN QUEST", MENU_LINE)
    s.line("ENTER PASSWORD", MENU_LINE + 32)
    img = s.colours()
    img[LOGO[0]:LOGO[1]] = menu[LOGO[0]:LOGO[1]]
    return img


def with_arrows(img, arrows, dy):
    out = img.copy()
    a = np.roll(arrows, dy, axis=0)
    out[a >= 0] = a[a >= 0]
    return out


def next_pal(c):
    r, g, b = c >> 6, (c >> 3) & 7, c & 7
    return bytes([(r << 5) | (g << 2) | (b >> 1), b & 1])


def write_gmi(path, shown):
    inv = {c: i for i, c in enumerate(MENU_PAL)}
    lab = np.vectorize(inv.get)(shown)
    seq = []
    for step in range(8):                       # ST-style fade in: every component rises a level a step
        pal = [min(c >> 6, step) << 6 | min((c >> 3) & 7, step) << 3 | min(c & 7, step) for c in MENU_PAL]
        seq += [pal] * (FADE_STEP if step < 7 else 1)
    path.parent.mkdir(parents=True, exist_ok=True)
    with open(path, "wb") as f:
        f.write(b"GI" + struct.pack("<HHH", 1, 1, len(seq)))
        for pal in seq:
            f.write(struct.pack("<H", 0) + b"".join(next_pal(c) for c in pal))
        f.write(lab.astype(np.uint8).T.tobytes())
    return len(seq)


def main(argv=None):
    argv = sys.argv[1:] if argv is None else argv
    avi, assets, out = argv[0], Path(argv[1]), Path(argv[2])
    build(frame(avi, 12500), assets, out, "--check" in argv)


def build(menu, assets, out, check=False, options=OPTIONS):
    """menu: the ST menu at BEGIN QUEST (9-bit colours, 256 x 320; the recording's frame 12500, or frontend.py's).
    options: the soundtracks to list (the installed ones, in OPTIONS' order: the game lists what is on the card)."""
    out = Path(out)
    bare_menu = menu_screen(assets, menu)
    arrows = lift_arrows(menu, bare_menu)
    if check:
        d = with_arrows(bare_menu, arrows, 0) != menu
        print(f"menu redrawn from the disk 1 art: {int(d.sum())} of 81920 pixels differ")
        return
    out.mkdir(parents=True, exist_ok=True)
    s = Screen(assets)
    s.line(TITLE, TITLE_Y)
    for i, t in enumerate(options):
        s.line(t, FIRST_Y + PITCH * i)
    base = s.colours()
    base[LOGO[0]:LOGO[1]] = menu[LOGO[0]:LOGO[1]]
    variants = [with_arrows(base, arrows, FIRST_Y + PITCH * i - MENU_LINE) for i in range(len(options))]
    shown = variants[0]
    nseq = write_gmi(out / "intro.gmi", shown)
    np.save(out / "arrows.npy", np.stack([base] + variants))
    np.save(out / "menu_arrows.npy", np.stack([bare_menu] + [with_arrows(bare_menu, arrows, dy) for dy in (0, 32, 64)]))
    blank = Screen(assets).colours()
    blank[LOGO[0]:LOGO[1]] = menu[LOGO[0]:LOGO[1]]
    write_gmi(out / "blank" / "intro.gmi", blank)
    (out / "font.gfn").write_bytes(font_gfn((assets / "godfont.pi1").read_bytes()))
    rgb = np.stack([(shown >> 6) * 36, ((shown >> 3) & 7) * 36, (shown & 7) * 36], -1).astype(np.uint8)
    (out / "picker.ppm").write_bytes(b"P6 320 256 255\n" + rgb.tobytes())
    print(f"picker: {nseq} frames (fade in, then hold; loop at {nseq - 1}); blank screen and font.gfn too")


if __name__ == "__main__":
    main()
