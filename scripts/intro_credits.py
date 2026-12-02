#!/usr/bin/env python3
"""The Fogjaw Edition's production credits in the ST intro (intro_frames.py's intro.gmi format).

  intro_credits.py IN.gmi INTRO.bin OUT.gmi      (INTRO.bin: the unpacked intro program, out/intro_140.bin)

The ST shows seven credit slides on the helmet backdrop (keyframes 16-25 of the intro: PRODUCTION TEAM, then CODE,
GRAPHICS, DESIGN, MUSIC, MUSIC CODE AND SFX, ADDITIONAL CODE), one every 96 frames (16 rows of the song), each
flashing in. This keeps PRODUCTION TEAM and replaces the six role slides with CREDITS below, drawn in the intro's own
credits font (the font sheet at INTRO.bin + 351906, cells of 16x16) at the ST's places: the role centred on line 98,
names on lines 128 and 150. Every new slide is the CODE slide's layout (its backdrop from keyframe 15, where the
backdrop fades in with no text) with the CODE slide's 96 palettes, so it flashes in the same way. The extra slide's
96 frames come out of the GODS logo screen's hold, so the logo and the rest stay on the song's 16-row grid and the
intro ends on the same frame.
"""
import struct
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from intro_pics import planar  # noqa: E402

CREDITS = [
    ("ORIGINAL CODE", "STEVE TALL", "MIKE MONTGOMERY"),
    ("NEXT CODE", "JON ATTREE"),
    ("GRAPHICS", "MARK COLEMAN"),
    ("DESIGN", "ERIC MATTHEWS", "STEVE TALL"),
    ("MUSIC", "NATION XII", "JOHN FOXX"),          # the Amiga's title song; the PC's Roland pieces (READ.ME)
    ("SOUND EFFECTS", "RICHARD JOSEPH"),           # the Amiga's samples (its credits: MUSIC CODE AND SFX)
    ("CONSOLE MUSIC", "DAVID WHITTAKER", "JASON PAGE"),   # SNES (SPC tags), Mega Drive (the VGM pack's notes)
]
SHEET_AT = 351906
ROWS = (98, 128, 150)
FIRST_ROLE, LAST_ROLE, PROD, CODE, BACKDROP, LOGO = 6632, 7202, 16, 17, 15, 26
SLIDE = 96


def main(argv=None):
    src, intro, out = (sys.argv[1:] if argv is None else argv)[:3]
    d = Path(src).read_bytes()
    assert d[:2] == b"GI"
    nk, nf = struct.unpack("<HH", d[4:8])
    frames = [(struct.unpack("<H", d[8 + 34 * i:10 + 34 * i])[0], d[10 + 34 * i:8 + 34 * (i + 1)]) for i in range(nf)]
    base = 8 + 34 * nf
    keys = [np.frombuffer(d[base + k * 81920:base + (k + 1) * 81920], np.uint8).reshape(320, 256).T for k in range(nk)]
    assert frames[FIRST_ROLE - 1][0] == PROD and frames[FIRST_ROLE][0] == CODE and frames[LAST_ROLE][0] == LOGO

    code, back = keys[CODE], keys[BACKDROP]
    lut = np.zeros(16, np.uint8)                       # the backdrop's colours as the CODE slide numbers them
    for g in range(16):
        sel = back == g
        if sel.any():
            v, c = np.unique(code[sel], return_counts=True)
            lut[g] = v[np.argmax(c)]
    clean = lut[back]

    b = Path(intro).read_bytes()
    sheet = planar(b[SHEET_AT + 34:SHEET_AT + 34 + 32000])

    def glyph(ch):
        n = ord(ch) - ord("A")
        return sheet[16 * (n // 20):16 * (n // 20) + 16, 16 * (n % 20):16 * (n % 20) + 16]

    font = np.zeros(16, np.uint8)                      # the sheet's colours -> the CODE slide's, from its "CODE"
    for i, ch in enumerate("CODE"):
        g, k = glyph(ch), code[ROWS[0]:ROWS[0] + 16, 128 + 16 * i:144 + 16 * i]
        for s in np.unique(g[g != 0]):
            v, c = np.unique(k[g == s], return_counts=True)
            font[s] = v[np.argmax(c)]

    def slide(lines):
        img = clean.copy()
        for line, y in zip(lines, ROWS):
            x = 160 - 8 * len(line)
            for i, ch in enumerate(line):
                if ch == " ":
                    continue
                g = glyph(ch)
                cell = img[y:y + 16, x + 16 * i:x + 16 * i + 16]
                cell[g != 0] = font[g[g != 0]]
        return img

    assert np.array_equal(slide(("CODE", "STEVE TALL")), code), "the CODE slide doesn't redraw exactly"

    code_pals = [p for k, p in frames if k == CODE]
    assert len(code_pals) == SLIDE
    new_keys = keys[:CODE] + [slide(c) for c in CREDITS] + keys[LOGO:]
    shift = len(CREDITS) - (LOGO - CODE)               # keyframe numbers after the slides move by this
    new_frames = frames[:FIRST_ROLE]
    for i in range(len(CREDITS)):
        new_frames += [(CODE + i, p) for p in code_pals]
    logo = [(k + shift, p) for k, p in frames[LAST_ROLE:] if k == LOGO]
    cut = len(new_frames) + len(logo) + sum(1 for k, _ in frames[LAST_ROLE:] if k != LOGO) - nf
    assert 0 <= cut < len(logo) - 36, cut             # (the logo's flash-in kept)
    new_frames += logo[:len(logo) - cut]
    new_frames += [(k + shift, p) for k, p in frames[LAST_ROLE:] if k != LOGO]
    assert len(new_frames) == nf

    o = bytearray(b"GI" + d[2:4] + struct.pack("<HH", len(new_keys), len(new_frames)))
    for k, p in new_frames:
        o += struct.pack("<H", k) + p
    for k in new_keys:
        o += k.T.astype(np.uint8).tobytes()
    Path(out).write_bytes(o)
    print(f"{out}: {len(new_keys)} keyframes, {len(new_frames)} frames; the logo screen {cut} frames shorter")


if __name__ == "__main__":
    main()
