#!/usr/bin/env python3
"""The front end (intro, menu, picker and options screens) made from ST disk 1 alone, without a recording.

  frontend.py DISK1 OUTDIR        (DISK1: Pasti .stx or raw .st) -> OUTDIR/intro.gin, menu.gin, picker.gin, options.gin

The ST intro and the menu's attract loop are drawn here frame by frame from disk 1's own data, exactly as the ST shows
them (checked against a recording of the ST running in Hatari):

- the intro program (packed on disk 1 at sector 820, unpack_boot.py) holds three pictures (the helmet backdrop, a
  sheet of fonts with the GODS logo, the hero), the strings (titles, story pages, credits) and the palette tables;
- the game's files on disk 1 give the menu: backscr.pi1, godfont.pi1 (the menu font, logo and arrows), smlfnt.
A frame is a scene (a picture with text or the logo drawn on it, SCENES below) shown through a palette, and every
palette is the scene's own one with one of a few ST fade steps applied to each colour (OPS). Which scene and which
steps, frame by frame, is the recipe (frontend_recipe.json, worked out from that recording): scene names
and small numbers, none of the game's pictures or colours. The frames then go through the encoder
(intro_frames.encode), the credits (intro_credits.py), the packer (intro_pack.py) and the picker (picker_make.py), and the
files are byte for byte the release's.
"""
import contextlib
import io
import json
import struct
import sys
import tempfile
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "next"))
sys.path.insert(0, str(HERE))
import build  # noqa: E402
import intro_credits  # noqa: E402
import intro_pack  # noqa: E402
import intro_frames  # noqa: E402
import picker_make  # noqa: E402
import sprites  # noqa: E402
from extract_levels import godsfs  # noqa: E402
from intro_pics import planar  # noqa: E402
from unpack_boot import unpack  # noqa: E402

RECIPE = HERE / "frontend_recipe.json"
INTRO_SECTOR, INTRO_END, INTRO_STREAM = 820, 1400, 0x2FD3A - 0x2F800   # (BUILDING.md section 3)
SHEET_AT, HERO_AT, HELMET_AT = 351906, 383920, 319872     # pictures in the intro program
TITLE_PAL_AT, HELMET_PAL_AT = 4916, 4884                   # its palette tables
TITLES_AT, STORY_AT, CREDITS_AT = 6058, 4292, 3556         # its strings
TOP = 28                                                    # the 320x200 picture in the 256-line frame
OPS = ("id", "min", "max", "add", "sub", "flat")


def st9(w):
    """ST palette word (0RGB, 3 bits each) -> 9-bit colour."""
    return ((w >> 8) & 7) << 6 | ((w >> 4) & 7) << 3 | (w & 7)


def step(op, p, c):
    """An ST fade step applied to colour c: the colour (id), each component capped at p (min), raised to p (max),
    plus p (add), minus p (sub), or the grey p (flat)."""
    r, g, b = c >> 6, (c >> 3) & 7, c & 7
    f = {"id": lambda v: v, "min": lambda v: min(v, p), "max": lambda v: max(v, p),
         "add": lambda v: min(7, v + p), "sub": lambda v: max(0, v - p), "flat": lambda v: p}[OPS[op]]
    return f(r) << 6 | f(g) << 3 | f(b)


def strings(blob, at, n):
    return [s.decode("latin1") for s in blob[at:].split(b"\0")[:n]]


class Disk1:
    def __init__(self, disk1):
        raw = build.disk_image(disk1)
        self.intro = unpack(raw[INTRO_SECTOR * 512:INTRO_END * 512], INTRO_STREAM)[0]
        files = godsfs(raw)
        self.files = files
        d = self.intro
        self.sheet = planar(d[SHEET_AT + 34:SHEET_AT + 34 + 32000])
        self.hero = self.picture(planar(d[HERO_AT + 54:HERO_AT + 54 + 32000]))
        self.helmet = self.picture(planar(d[HELMET_AT + 34:HELMET_AT + 34 + 32000]))
        self.godfont_pi1 = unpack(files["cgodfont.pi1"], 0)[0]
        self.backscr_pi1 = unpack(files["cbackscr.pi1"], 0)[0]
        self.godfont = planar(self.godfont_pi1[34:34 + 32000])
        self.backscr = self.picture(planar(self.backscr_pi1[34:34 + 32000]))
        self.sml = sprites.sheet_frames(files, "smlfnt")
        pal = lambda b: np.array([st9(w) for w in struct.unpack(">16H", b)])
        self.palettes = {"title": pal(d[TITLE_PAL_AT:TITLE_PAL_AT + 32]), "hero": pal(d[HERO_AT + 22:HERO_AT + 54]),
                         "helmet": pal(d[HELMET_PAL_AT:HELMET_PAL_AT + 32]),
                         "menu": pal(self.backscr_pi1[2:34])}
        self.scenes = {}

    @staticmethod
    def picture(img):
        idx = np.zeros((256, 320), np.int64)
        idx[TOP:TOP + 200] = img
        return idx

    # ---- drawing ------------------------------------------------------------------------------------------------
    @staticmethod
    def put(idx, g, y, x):
        sub = idx[y:y + g.shape[0], x:x + g.shape[1]]      # (clipped at the screen's edges)
        g = g[:sub.shape[0], :sub.shape[1]]
        m = g != 0
        sub[m] = g[m]

    def text16(self, idx, s, y, sheet_y, h):
        """The intro sheet's 16-pixel fonts, A.. on a 16-pixel grid of 20 a row from line sheet_y, h lines of each
        cell drawn (the titles font: lines 1-14), centred."""
        x = 160 - 8 * len(s)
        for c in s:
            if c != " ":
                i = ord(c) - 0x41
                self.put(idx, self.sheet[sheet_y + 16 * (i // 20):sheet_y + 16 * (i // 20) + h,
                                         16 * (i % 20):16 * (i % 20) + 16], y, x)
            x += 16

    def story(self, idx, lines):
        """The story font (the sheet from line 112, 16-pixel cells, glyph = code - $40: a-z on the capitals, 'G' the
        apostrophe), 8 pixels a character, centred on x 250, from line 48, 12 lines apart. The ST draws the first
        row's glyphs four lines high."""
        for li, t in enumerate(lines):
            x = 250 - 8 * len(t) // 2
            for c in t:
                if c != " ":
                    i = ord(c) - 0x40
                    g = self.sheet[112 + 16 * (i // 20):128 + 16 * (i // 20), 16 * (i % 20):16 * (i % 20) + 16]
                    if i < 20:
                        g = g.copy()
                        g[4:] = 0
                    self.put(idx, g, 48 + 12 * li, x)
                x += 8

    def gfline(self, idx, s, y):
        """godfont (the menu's), A-T then U-Z on a 16-pixel grid, centred."""
        x = (320 - 16 * len(s)) // 2
        for i, ch in enumerate(s):
            if ch != " ":
                n = ord(ch) - 0x41
                self.put(idx, self.godfont[(n // 20) * 16:(n // 20) * 16 + 16, (n % 20) * 16:(n % 20) * 16 + 16],
                         y, x + 16 * i)

    # ---- scenes -------------------------------------------------------------------------------------------------
    def scene(self, name):
        """-> (colour number image, palette kind)."""
        if name not in self.scenes:
            self.scenes[name] = self._scene(name)
        return self.scenes[name]

    def _scene(self, name):
        d = self.intro
        if name.startswith("title"):
            idx = np.zeros((256, 320), np.int64)
            self.text16(idx, strings(d, TITLES_AT, 4)[int(name[5:])], 108, 81, 14)
            return idx, "title"
        if name.startswith("hero"):
            idx = self.hero.copy()
            if name != "hero":
                pages = [[]]
                for s in d[STORY_AT:].split(b"\0"):
                    if s[:1] == b"\xff":
                        pages.append([])
                        s = s[1:]
                        if len(pages) > 8:
                            break
                    if s:
                        pages[-1].append(s.decode("latin1"))
                pages[0] = pages[0][1:]                 # ("the challenge" isn't shown)
                self.story(idx, pages[int(name[len("hero+page"):])])
            return idx, "hero"
        if name.startswith("helmet") or name.startswith("credits"):
            idx = self.helmet.copy()
            if "logo" in name:
                self.put(idx, self.sheet[32:78, 1:199], 44, 61)
            if name.endswith("wonderful"):
                self.text16(idx, "INTO THE WONDERFUL", 128, 0, 16)
            if name.startswith("credits"):
                c = strings(d, CREDITS_AT, 14)
                n = int(name[7:])
                slide = [[c[0]], c[1:3], c[3:5], c[5:8], c[8:10], c[10:12], c[12:14]][n]
                for line, y in zip(slide, (108,) if n == 0 else (98, 128, 150)):
                    self.text16(idx, line, y, 0, 16)
            return idx, "helmet"
        if name == "menu":
            idx = self.backscr.copy()
            self.gfline(idx, "BEGIN QUEST", 110)
            self.gfline(idx, "ENTER PASSWORD", 142)
            self.put(idx, self.godfont[32:78, 0:200], 33, 64)
            idx[44:46, 96] = 15                         # (the menu's logo shows colour 15 at these two pixels)
            self.put(idx, self.godfont[32:48, 288:304], 110, 24)
            self.put(idx, self.godfont[16:32, 288:304], 110, 280)
            return idx, "menu"
        if name == "topten":
            idx = self.backscr.copy()
            self.gfline(idx, "TOP TEN GODS", 36)
            for r in range(10):                         # the shipped table: ten blank names, score 0
                x = 220
                for _ in range(8):
                    self.put(idx, self.sml[ord("0")], 68 + 13 * r, x)
                    x += 10
            return idx, "menu"
        raise KeyError(name)

    def frames(self, runs):
        """The recipe's runs [scene, frames, ops] -> 9-bit colour images."""
        for name, n, ops in runs:
            idx, kind = self.scene(name)
            nat = self.palettes[kind]
            pal = np.array([step(op[0], op[1], int(nat[i])) if op else int(nat[i]) for i, op in enumerate(ops)])
            img = pal[idx]
            for _ in range(n):
                yield img


def make(disk1, out, sets=None):
    """The four front-end files into out (from a disk 1 path or image bytes). sets: the soundtrack folders the picker
    lists (picker_make.SET_DIRS' names; by default all four)."""
    options = [o for o, d in zip(picker_make.OPTIONS, picker_make.SET_DIRS) if sets is None or d in sets]
    out = Path(out)
    out.mkdir(parents=True, exist_ok=True)
    d1 = Disk1(disk1)
    recipe = json.loads(RECIPE.read_text())
    quiet = contextlib.redirect_stdout(io.StringIO())
    with tempfile.TemporaryDirectory() as tmp, quiet:
        t = Path(tmp)
        (t / "intro_140.bin").write_bytes(d1.intro)
        (t / "assets").mkdir()
        (t / "assets" / "godfont.pi1").write_bytes(d1.godfont_pi1)
        (t / "assets" / "backscr.pi1").write_bytes(d1.backscr_pi1)
        intro_frames.write_gmi(t / "intro.gmi", *intro_frames.encode(d1.frames(recipe["intro"])))
        intro_credits.main([str(t / "intro.gmi"), str(t / "intro_140.bin"), str(t / "fogjaw.gmi")])
        intro_pack.main([str(t / "fogjaw.gmi"), str(out / "intro.gin")])
        menu = list(d1.frames(recipe["menu"]))
        picker_make.build(menu[recipe["menu_at_begin_quest"]], t / "assets", t / "picker", options=options or ["OFF"])
        intro_pack.main([str(t / "picker" / "intro.gmi"), str(out / "picker.gin"), "--loop", "42",
                         "--arrows", str(t / "picker" / "arrows.npy"), "--menu-numbers"])
        intro_pack.main([str(t / "picker" / "blank" / "intro.gmi"), str(out / "options.gin"), "--loop", "42",
                         "--menu-numbers"])
        intro_frames.write_gmi(t / "menu.gmi", *intro_frames.encode(menu))
        intro_pack.main([str(t / "menu.gmi"), str(out / "menu.gin"), "--loop", "1704",
                         "--arrows", str(t / "picker" / "menu_arrows.npy"), "--menu-numbers"])
    return [out / f"{n}.gin" for n in ("intro", "menu", "picker", "options")]


if __name__ == "__main__":
    for p in make(sys.argv[1], sys.argv[2]):
        print(p, p.stat().st_size)
