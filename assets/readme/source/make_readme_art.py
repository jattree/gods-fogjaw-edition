#!/usr/bin/env python3
"""The README's art for Gods - Fogjaw Edition. Regenerate it all with:

    python3 assets/readme/source/make_readme_art.py            (from the repository's top folder)

It writes, into assets/readme/:
  hero.svg      the title: pixel lettering, and the two views side by side (the original 16-bit game 320 x 200, the Next 320 x 256)
  pipeline.svg  your originals -> this repository's kit and patcher -> the game folder on the SD card
  board.png     four screenshots of the running game, each at exactly 2x with hard pixels
                (laid out as a temporary board.svg in this folder, rendered by rsvg-convert, then deleted)

Needs python3 and rsvg-convert (librsvg) for board.png. The hero and the pipeline are plain SVG: system fonts, no
scripts, no remote files.

The four frame-*.png files here are screenshots of the released build running, at the Next's own 320 x 256 picture
size (the picker and pause ones are cropped to 320 x 200). They were taken from a lossless recording with
    ffmpeg -ss SECONDS -i recording -frames:v 1 -vf scale=320:256:flags=neighbor frame.png
(a whole-number nearest-neighbour step down from the recording's 640 x 512, so every pixel is the game's own).
"""
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.dirname(HERE)

# Palette: night stone, steel, the HUD's bronze and gold digits, the Fogjaw lime, the Next's cyan.
BG, PANEL, PANEL2 = "#0a0c11", "#12151d", "#1a1e29"
MORTAR = "#10131a"
STEEL, STEEL_HI, STEEL_LO = "#8c95ab", "#d3d9e6", "#3a4152"
BRONZE, BRONZE_HI, BRONZE_LO = "#c07f35", "#e8a655", "#6e4219"
LIME, CYAN = "#c4f900", "#27d9d9"
GOLD_BANDS = ["#fff4b8", "#ffe070", "#f8c040", "#eea030", "#d98a24", "#bb7018", "#9a5812"]
SANS = "-apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, 'Helvetica Neue', Arial, sans-serif"
MONO = "ui-monospace, SFMono-Regular, Menlo, Consolas, 'DejaVu Sans Mono', monospace"

# A 5 x 7 pixel face for the lettering (the title and the edition line only).
GLYPHS = {
    "G": [" ### ", "#   #", "#    ", "# ###", "#   #", "#   #", " ### "],
    "O": [" ### ", "#   #", "#   #", "#   #", "#   #", "#   #", " ### "],
    "D": ["#### ", "#   #", "#   #", "#   #", "#   #", "#   #", "#### "],
    "S": [" ####", "#    ", "#    ", " ### ", "    #", "    #", "#### "],
    "F": ["#####", "#    ", "#    ", "#### ", "#    ", "#    ", "#    "],
    "J": ["    #", "    #", "    #", "    #", "    #", "#   #", " ### "],
    "A": [" ### ", "#   #", "#   #", "#####", "#   #", "#   #", "#   #"],
    "W": ["#   #", "#   #", "#   #", "# # #", "# # #", "## ##", "#   #"],
    "E": ["#####", "#    ", "#    ", "#### ", "#    ", "#    ", "#####"],
    "I": ["#####", "  #  ", "  #  ", "  #  ", "  #  ", "  #  ", "#####"],
    "T": ["#####", "  #  ", "  #  ", "  #  ", "  #  ", "  #  ", "  #  "],
    "N": ["#   #", "##  #", "# # #", "# # #", "#  ##", "#   #", "#   #"],
}


def pixel_text(text, x, y, unit, colours, shadow=None, gap=1):
    """Lettering as rectangles. colours: one fill per glyph row (7). shadow: (colour, dx, dy) drawn first."""
    cells = []
    cx = x
    for ch in text:
        if ch == " ":
            cx += 3 * unit
            continue
        for r, row in enumerate(GLYPHS[ch]):
            c = 0
            while c < 5:
                if row[c] == "#":
                    run = c
                    while run < 5 and row[run] == "#":
                        run += 1
                    cells.append((cx + c * unit, y + r * unit, (run - c) * unit, r))
                    c = run
                else:
                    c += 1
        cx += (5 + gap) * unit
    out = []
    if shadow:
        col, dx, dy = shadow
        out.append(f'<g fill="{col}">' + "".join(
            f'<rect x="{a + dx}" y="{b + dy}" width="{w}" height="{unit}"/>' for a, b, w, r in cells) + "</g>")
    for r in range(7):
        out.append(f'<g fill="{colours[r]}">' + "".join(
            f'<rect x="{a}" y="{b}" width="{w}" height="{unit}"/>' for a, b, w, rr in cells if rr == r) + "</g>")
    return "".join(out)


def pixel_width(text, unit, gap=1):
    w = 0
    for ch in text:
        w += 3 * unit if ch == " " else (5 + gap) * unit
    return w - gap * unit


def masonry(x, y, w, h, brick_w, brick_h, line=MORTAR, bg=None):
    """A course of bricks as hard mortar lines, clipped by the caller."""
    parts = []
    if bg:
        parts.append(f'<rect x="{x}" y="{y}" width="{w}" height="{h}" fill="{bg}"/>')
    d = []
    rows = h // brick_h + 1
    for r in range(rows):
        yy = y + r * brick_h
        d.append(f"M{x} {yy}h{w}")
        off = (brick_w // 2) if r % 2 else 0
        xx = x - off
        while xx < x + w:
            if xx > x:
                d.append(f"M{xx} {yy}v{brick_h}")
            xx += brick_w
    parts.append(f'<path d="{"".join(d)}" stroke="{line}" stroke-width="2" fill="none"/>')
    return "".join(parts)


def frame(x, y, w, h, hi, mid, lo, t=6):
    """A bevelled frame round a picture: light top and left, dark bottom and right."""
    return (f'<rect x="{x}" y="{y}" width="{w}" height="{h}" fill="{mid}"/>'
            f'<path d="M{x} {y}h{w}v{t}h-{w - t}v{h - 2 * t}h-{t}z" fill="{hi}"/>'
            f'<path d="M{x + w} {y + h}h-{w}v-{t}h{w - t}v-{h - 2 * t}h{t}z" fill="{lo}"/>')


def bronze_frame(x, y, w, h):
    """The HUD's bevelled bronze frame."""
    return frame(x, y, w, h, BRONZE_HI, BRONZE, BRONZE_LO)


def hero():
    W, H = 1200, 432
    title = pixel_text("GODS", 64, 92, 16, GOLD_BANDS, shadow=("#000000", 6, 6))
    edition = pixel_text("FOGJAW EDITION", 64, 236, 6, [LIME] * 7)
    # The two views, drawn at one scale, standing on one line.
    st_x, st_w, st_h = 670, 200, 125
    nx_x, nx_w, nx_h = 930, 200, 160
    base = 286
    st_y, nx_y = base - st_h, base - nx_h
    rail = (f'<rect x="0" y="{{y}}" width="{W}" height="10" fill="{BRONZE}"/>'
            f'<rect x="0" y="{{y}}" width="{W}" height="4" fill="{BRONZE_HI}"/>'
            f'<rect x="0" y="{{y2}}" width="{W}" height="4" fill="{BRONZE_LO}"/>')
    lines = ["Rebuilt for the ZX Spectrum Next in", "new Z80N code, and more than a port.", "Your own disks bring the levels."]
    desc = "".join(f'<text x="64" y="{328 + i * 36}" font-family="{SANS}" font-size="26" fill="{STEEL_HI}">{t}</text>'
                   for i, t in enumerate(lines))
    return f'''<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {W} {H}" role="img" aria-labelledby="title desc">
  <title id="title">Gods - Fogjaw Edition</title>
  <desc id="desc">Gods, the Bitmap Brothers' 1991 platform game, rebuilt in new Z80N code for the ZX Spectrum Next, and more than a port. The picture shows the original 16-bit game's 320 x 200 view beside the Next's taller 320 x 256 view, at one scale.</desc>
  <defs>
    <clipPath id="stc"><rect x="{st_x}" y="{st_y}" width="{st_w}" height="{st_h}"/></clipPath>
    <clipPath id="nxc"><rect x="{nx_x}" y="{nx_y}" width="{nx_w}" height="{nx_h}"/></clipPath>
  </defs>
  <rect width="{W}" height="{H}" fill="{BG}"/>
  <g shape-rendering="crispEdges">
    {masonry(0, 0, W, H, 96, 32)}
    {rail.format(y=0, y2=6)}{rail.format(y=H - 10, y2=H - 4)}
    <rect x="620" y="48" width="4" height="{H - 96}" fill="{PANEL2}"/>
  </g>
  <text x="64" y="68" font-family="{MONO}" font-size="21" letter-spacing="2" fill="{STEEL}">THE BITMAP BROTHERS, 1991</text>
  <g shape-rendering="crispEdges">{title}{edition}</g>
  {desc}
  <text x="900" y="68" text-anchor="middle" font-family="{MONO}" font-size="21" letter-spacing="2" fill="{BRONZE_HI}">THE VIEW, AT ONE SCALE</text>
  <g shape-rendering="crispEdges">
    {frame(st_x - 6, st_y - 6, st_w + 12, st_h + 12, STEEL, STEEL_LO, "#222735")}
    <g clip-path="url(#stc)">{masonry(st_x, st_y, st_w, st_h, 40, 20, line=STEEL_LO, bg=PANEL)}</g>
    {bronze_frame(nx_x - 6, nx_y - 6, nx_w + 12, nx_h + 12)}
    <g clip-path="url(#nxc)">{masonry(nx_x, nx_y, nx_w, nx_h, 40, 20, line=BRONZE_LO, bg=PANEL)}</g>
  </g>
  <text x="{st_x + st_w // 2}" y="{base + 50}" text-anchor="middle" font-family="{MONO}" font-size="21" letter-spacing="1" fill="{STEEL}">ORIGINAL, 16-BIT</text>
  <text x="{st_x + st_w // 2}" y="{base + 88}" text-anchor="middle" font-family="{SANS}" font-size="30" font-weight="700" fill="{STEEL_HI}">320 x 200</text>
  <text x="{nx_x + nx_w // 2}" y="{base + 50}" text-anchor="middle" font-family="{MONO}" font-size="21" letter-spacing="1" fill="{CYAN}">SPECTRUM NEXT</text>
  <text x="{nx_x + nx_w // 2}" y="{base + 88}" text-anchor="middle" font-family="{SANS}" font-size="30" font-weight="700" fill="#ffffff">320 x 256</text>
</svg>
'''


def block(x, y, w, h, head, colour, lines):
    """One panel of the pipeline: a bar, a mono heading, then (dy, size, weight, fill, family, text) lines."""
    out = [f'<rect x="{x}" y="{y}" width="{w}" height="{h}" fill="{PANEL}" shape-rendering="crispEdges"/>',
           f'<rect x="{x}" y="{y}" width="{w}" height="8" fill="{colour}" shape-rendering="crispEdges"/>',
           f'<text x="{x + 24}" y="{y + 48}" font-family="{MONO}" font-size="21" letter-spacing="1.5" fill="{colour}">{head}</text>']
    for dy, size, weight, fill, family, text in lines:
        out.append(f'<text x="{x + 24}" y="{y + dy}" font-family="{family}" font-size="{size}" font-weight="{weight}" fill="{fill}">{text}</text>')
    return "".join(out)


def arrow(x, y, colour):
    """A hard-pixel arrow pointing right, 8 units per pixel."""
    rows = ["....#...", "....##..", "#######.", "#######.", "....##..", "....#..."]
    p = []
    for r, row in enumerate(rows):
        for c, ch in enumerate(row):
            if ch == "#":
                p.append(f'<rect x="{x + c * 6}" y="{y + r * 6}" width="6" height="6"/>')
    return f'<g fill="{colour}" shape-rendering="crispEdges">{"".join(p)}</g>'


def pipeline():
    W, H, bw, bh = 1200, 450, 340, 330
    S, M = SANS, MONO

    def title(dy, text, fill=STEEL_HI):
        return (dy, 30, 700, fill, S, text)

    def sub(dy, text):
        return (dy, 23, 400, STEEL, S, text)

    b1 = block(40, 40, bw, bh, "YOUR ORIGINALS", STEEL, [
        title(102, "Atari ST disks"), sub(134, "required"),
        title(200, "Amiga, DOS, SNES,"), title(236, "and Mega Drive"), sub(268, "optional: effects, music")])
    b2 = block(430, 40, bw, bh, "THIS REPOSITORY", BRONZE_HI, [
        title(102, "Z80N source"), sub(134, "the game's code"),
        (200, 28, 700, BRONZE_HI, M, "make_kit.sh"), sub(232, "assembles the game"),
        (280, 28, 700, BRONZE_HI, M, "patcher.py"), sub(312, "adds what your disks give")])
    b3 = block(820, 40, bw, bh, "YOUR SD CARD", CYAN, [
        title(102, "The gods folder"), sub(134, "copied whole to the card"),
        title(200, "gods.nex", "#ffffff"), sub(232, "opened from the Browser")])
    return f'''<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {W} {H}" role="img" aria-labelledby="title desc">
  <title id="title">From your disks to the game folder</title>
  <desc id="desc">Your own copies of the original game (the Atari ST disks, and optionally the Amiga, DOS, SNES and Mega Drive versions) go through this repository's kit and patcher, which make the gods folder. You copy that folder to the Next's SD card and open gods.nex.</desc>
  <rect width="{W}" height="{H}" fill="{BG}"/>
  {b1}{b2}{b3}
  {arrow(773, 166, BRONZE_HI)}{arrow(383, 166, BRONZE_HI)}
  <text x="40" y="418" font-family="{SANS}" font-size="23" fill="{STEEL}">Nothing from the originals is stored here: the patcher makes the game's files on your own computer.</text>
</svg>
'''


def board():
    W = 1400
    frames = [  # file, x, y, heading (the sentences that go with them are in the README's Markdown)
        ("frame-view.png", 40, 92, "THE TALLER VIEW"),
        ("frame-guardian.png", 720, 92, "A GUARDIAN"),
        ("frame-picker.png", 40, 720, "FOUR SOUNDTRACKS"),
        ("frame-pause.png", 720, 720, "PAUSE"),
    ]
    sizes = {"frame-view.png": (320, 256), "frame-guardian.png": (320, 256),
             "frame-picker.png": (320, 200), "frame-pause.png": (320, 200)}
    parts = []
    for name, x, y, head in frames:
        w, h = sizes[name]
        w, h = w * 2, h * 2
        parts.append(f'<g shape-rendering="crispEdges">{bronze_frame(x - 6, y - 6, w + 12, h + 12)}</g>')
        parts.append(f'<image x="{x}" y="{y}" width="{w}" height="{h}" href="{name}" image-rendering="optimizeSpeed"/>')
        parts.append(f'<text x="{x}" y="{y - 26}" font-family="{MONO}" font-size="34" letter-spacing="2" font-weight="700" fill="{BRONZE_HI}">{head}</text>')
    H = 720 + 400 + 40
    return f'''<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="{W}" height="{H}" viewBox="0 0 {W} {H}" role="img" aria-labelledby="title desc">
  <title id="title">Gods - Fogjaw Edition running on the Next</title>
  <desc id="desc">Four screenshots of the game running: the taller 320 x 256 view, a guardian fight, the soundtrack picker with its four choices, and the pause panel.</desc>
  <rect width="{W}" height="{H}" fill="{BG}"/>
  {"".join(parts)}
</svg>
'''


def main():
    for name, text in (("hero.svg", hero()), ("pipeline.svg", pipeline())):
        with open(os.path.join(OUT, name), "w", encoding="utf-8", newline="\n") as f:
            f.write(text)
    svg = os.path.join(HERE, "board.svg")
    try:
        with open(svg, "w", encoding="utf-8", newline="\n") as f:
            f.write(board())
        subprocess.run(["rsvg-convert", "-w", "1400", svg, "-o", os.path.join(OUT, "board.png")], check=True, cwd=HERE)
    finally:
        if os.path.exists(svg):
            os.remove(svg)


if __name__ == "__main__":
    main()
