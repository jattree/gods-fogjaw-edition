#!/usr/bin/env python3
"""Make the Gods SD card folder (the release bundle: only the converted files the game reads) and the code-only .nex.

  make_bundle.py OUTDIR DISK2.stx [--amiga AMIGA_DISK1] [--sets lapc1=DIR snes=DIR md=DIR] [--intro DIR]

OUTDIR/gods/gods.nex     our code (next/build/viewer.bin), no game data in it
OUTDIR/gods/data/levWP.gld   per level (W 1-4, P a/b): "GL", version 1, world, part (0 a, 1 b), block count, 0 x 10,
                         the 16-colour palette (32 bytes, NR $44 pairs), then the map (8 KB, page 26), the collision
                         layer (8 KB, page 27) and the blocks (512 bytes each from block 0, page 28 on), exactly as
                         next/build.py puts them in the .nex banks (its module docstring has the layouts)
OUTDIR/gods/data/levWP.gtb   the level's tables, raw (table_file)
OUTDIR/gods/data/hero.gfr    the hero frames (pages 48 on, build.py hero_frames; test builds)
OUTDIR/gods/data/hud.gfx     the HUD's graphics (scripts/hud.py), page 9
OUTDIR/gods/data/sfx.gsx     the Amiga's sound effects (scripts/amiga.py, sfx_pack.py), pages 63-70; sfxfe.gsx the
                         menus' two; with --amiga, which also gives music/amiga/title.gms (soundtrack 1)
OUTDIR/gods/data/spr*.gsp    sprite banks (scripts/sprites.py): sprfix, sprlevN (monsters), sprgrdN (guardians)
OUTDIR/gods/data/sprshop.gsp  the shop group (sprites.shop_gsp); smlfnt.gfn the TOP TEN font (sprites.font_gfn)
OUTDIR/gods/ident.gin, ident.gms  the Fogjaw ident and its sound (scripts/ident.py, from --intro's folder)
OUTDIR/gods/data/sprkpr.pat   the walking shopkeeper's 96 raw patterns (sprites.keeper_pat; next/keeper.asm)
OUTDIR/gods/data/attract.gdm  the attract demo's input script (next/attract.txt as (passes, keys) pairs, then 0, 0;
                         next/attract.asm)
OUTDIR/gods/data/backscr.gsc, shop.gsc, payoff.gsc  full screens (screen_file): "GC", version 1, colours n (16-32), the
                         palette (n x 2 bytes, NR $44 pairs), padded to 128 bytes; then 320 x 256 colour numbers,
                         column-major (256 bytes a column, as Layer 2's 320 mode), the ST's 320 x 200 picture from
                         line 28. Entries 16+ hold a raster's colours (the shop's sky, SHOP_RASTER)
OUTDIR/gods/music/SET/*.gms  the soundtracks; OUTDIR/gods/*.gin the picker, intro, menu and options screens and
                         OUTDIR/gods/data/font.gfn the menu font (picker_make.font_gfn, from godfont.pi1)

Copy OUTDIR/gods to the root of the SD card and run gods/gods.nex. Everything here is made from the original disks and music by
these scripts; the folder is what a release ships.
"""
import argparse
import shutil
import struct
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
AMIGA_IPF = HERE.parent / "music" / "amiga" / "target" / "Gods (Europe) (Disk 1).ipf"
sys.path.insert(0, str(HERE.parent / "next"))
sys.path.insert(0, str(HERE))
import build  # noqa: E402
import sprites  # noqa: E402
import picker_make  # noqa: E402
import hud  # noqa: E402
from extract_levels import godsfs  # noqa: E402
from unpack_boot import unpack  # noqa: E402

LEVELS = [(w, p) for w in (1, 2, 3, 4) for p in "ab"]


def table_file(files, world, part):
    """levWP.gtb: six 8 KB pages for pages 0, 1, 2, 3, 6, 7 (next/engine.md): calfils (8760, pages 0-1), the map
    file's tail (5440: placements, messages, events; page 2), objects (page 3), weapons (page 6), flight paths
    (page 7). Raw, big-endian, as on the disk; and the .map header's sky ramp in page 1
    at +$0300 (n, band lines, n colours as NR $44 pairs)."""
    alf, _ = unpack(files[f"calfils.0{part}{world}"], 0)
    mp, _ = unpack(files[f"clev{world}{part}.map"], 0)
    tail = mp[4 + 2 * struct.unpack(">H", mp[:2])[0] + 0x4000:]
    obj, _ = unpack(files[f"cobjects.00{world}"], 0)
    wpn, _ = unpack(files[f"cweapons.00{world}"], 0)
    pat, _ = unpack(files[f"cgod0{world}.pat"], 0)
    assert len(alf) == 8760 and len(tail) == 5440, (len(alf), len(tail))
    n, h = struct.unpack(">HH", mp[:4])                 # the sky ramp (next/sky.asm) at page 1 + $0300: n, h, colours
    ramp = bytes([n, h]) + b"".join(build.next_colour(c) for c in struct.unpack(f">{n}H", mp[4:4 + 2 * n]))
    page1 = alf[0x2000:].ljust(0x300, b"\0") + ramp
    pages = [alf[:0x2000], page1, tail, obj, wpn, pat]
    return b"".join(p.ljust(0x2000, b"\0") for p in pages)


SHOP_RASTER = [(0, 0x247), (81, 0x357), (85, 0x467), (89, 0x577), (93, 0x677), (97, 0x777)]


def screen_file(files, name, pal=None, raster=()):
    """A Degas picture as a .gsc full screen: the picture's own palette, or pal (ST colour words: the menu's, picker_make
    .MENU_PAL, for backscr). Lines outside the ST's 200 are the palette's darkest colour. raster: (first line, colour)
    for colour 1 from that line on, as the original changes it (the shop's sky: the game program's table at $1491A, a
    word every 4 lines, from line 1); colour-1 pixels then use entries 16+."""
    import numpy as np
    from extract_levels import planar
    pic, _ = unpack(files[f"c{name}.pi1"], 0)
    words = pal or list(struct.unpack(">16H", pic[2:34]))
    dark = min(range(16), key=lambda i: sum(words[i] >> s & 7 for s in (8, 4, 0)))
    img = np.full((256, 320), dark, np.uint8)
    pic_idx = planar(pic[34:], 200, 80)
    words = list(words)
    for k, (line, colour) in enumerate(raster):
        end = raster[k + 1][0] if k + 1 < len(raster) else 200
        band = pic_idx[line:end]
        band[band == 1] = 16 + k
        words.append(colour)
    img[28:228] = pic_idx
    head = b"GC" + bytes([1, len(words)]) + b"".join(build.next_colour(c) for c in words)
    return head.ljust(128, b"\0") + img.T.tobytes()


def level_file(files, world, part):
    cells, blocks, pal, coll = build.level_data(files, world, part)
    blk = b"".join(bytes(b.T.ravel()) for b in blocks)
    head = b"GL" + bytes([1, world, "ab".index(part), len(blocks) - 1]) + bytes(10)
    head += b"".join(build.next_colour(c) for c in pal)
    assert len(cells) == 0x2000 and len(coll) == 0x2000
    return head + cells + coll + blk


def demo_script(path):
    """'passes keys' lines (keys from U D L R F, '#' comments) -> (passes, keys 000FUDLR) byte pairs, the format
    engine.asm demo_keys plays (test builds' --demo, and the attract demo's data/attract.gdm)."""
    script = bytearray()
    for line in Path(path).read_text().splitlines():
        line = line.split("#")[0].split()
        if not line:
            continue
        n, keys = int(line[0]), (line[1] if len(line) > 1 else "")
        k = sum(bit for ch, bit in zip("RLDUF", (1, 2, 4, 8, 16)) if ch in keys.upper())
        while n > 0:
            script += bytes([min(n, 255), k])
            n -= 255
    return script


def st_data(disk1, disk2):
    """The data/ files made from the two ST disks alone (each a path or the image's bytes, Pasti .stx or raw .st):
    {name: bytes}. Shared by this script and patcher.py, so a release and a patched folder are made the same way."""
    files = godsfs(build.disk_image(disk2))
    out = {}
    for w, p in LEVELS:
        out[f"lev{w}{p}.gld"] = level_file(files, w, p)
        out[f"lev{w}{p}.gtb"] = table_file(files, w, p)
    out["sprfix.gsp"] = sprites.fixed_gsp(files)
    out["hud.gfx"] = hud.hud_gfx(files, hud.game_font(disk1))   # (the message font is in disk 1's game program)
    for lv in (1, 2, 3, 4):
        out[f"sprlev{lv}.gsp"] = sprites.level_gsp(files, lv)
        out[f"sprgrd{lv}.gsp"] = sprites.guard_gsp(files, lv)
    out["sprshop.gsp"] = sprites.shop_gsp(files)
    out["sprkpr.pat"] = sprites.keeper_pat(files)
    out["smlfnt.gfn"] = sprites.font_gfn(files)
    out["shop.gsc"] = screen_file(files, "shop", raster=SHOP_RASTER)
    menu_pal = [(c >> 6) << 8 | ((c >> 3) & 7) << 4 | (c & 7) for c in picker_make.MENU_PAL]
    out["backscr.gsc"] = screen_file(files, "backscr", menu_pal)
    out["payoff.gsc"] = screen_file(files, "payoff")         # the ending's picture
    out["font.gfn"] = picker_make.font_gfn(unpack(files["cgodfont.pi1"], 0)[0])   # the menu font
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("out")
    ap.add_argument("disk2")
    ap.add_argument("--sets", nargs="*", default=[])
    ap.add_argument("--intro")
    ap.add_argument("--amiga", default=str(AMIGA_IPF), help="Amiga disk 1 (.ipf, .adf or WHDLoad Disk.1): the sound "
                    "effects and the intro song (default: music/amiga/target's .ipf; 'none': without them)")
    ap.add_argument("--demo", help="test builds: a text file of 'passes keys' lines (keys from U D L R F) the game plays")
    ap.add_argument("--dev", action="store_true", help="test builds: no front end, straight into the level; T tour, M, 5, 6 keys")
    a = ap.parse_args()
    out = Path(a.out)
    data = out / "gods" / "data"
    data.mkdir(parents=True, exist_ok=True)
    disk1 = Path(a.disk2.replace("2 of 2", "1 of 2"))
    for name, b in st_data(disk1, a.disk2).items():
        (data / name).write_bytes(b)
    (data / "hero.gfr").write_bytes(build.hero_frames(godsfs(build.disk_image(a.disk2))))   # (test builds)
    if a.amiga != "none" and Path(a.amiga).exists():    # the sound effects and soundtrack 1 (amiga.py)
        import amiga
        files = amiga.disk_files(Path(a.amiga).read_bytes())
        for name, b in amiga.sfx_data(files).items():
            (data / name).write_bytes(b)
        (out / "gods" / "music" / "amiga").mkdir(parents=True, exist_ok=True)
        (out / "gods" / "music" / "amiga" / "title.gms").write_bytes(amiga.title_gms(files))
    else:
        print("no Amiga disk 1: no sound effects, no Amiga soundtrack")
    (out / "gods" / "gods.nex").write_bytes(build.nex(build.code_banks(), pc=0x8000, sp=0x5B00))
    banks = build.code_banks()
    att = HERE.parent / "next" / "attract.txt"          # the attract demo's input script (next/attract.asm)
    script = demo_script(att)
    assert len(script) + 2 <= 0x1000 - 2, len(script)
    (data / "attract.gdm").write_bytes(bytes(script) + b"\0\0")
    if a.demo:
        script = demo_script(Path(a.demo))
        code = bytearray(banks[2])
        code[build.DEMO_OFF] = 1
        banks[2] = bytes(code)
        b6 = bytearray(banks.get(6, bytes(0x4000)).ljust(0x4000, b"\0"))   # page 13 + $1000 = bank 6 + $3000
        b6[0x3000:0x3000 + len(script) + 2] = bytes(script) + b"\0\0"
        banks[6] = bytes(b6)
    if a.dev:
        code = bytearray(banks[2])
        code[build.DEV_OFF] = 1
        banks[2] = bytes(code)
    (out / "gods" / "gods.nex").write_bytes(build.nex(banks, pc=0x8000, sp=0x5B00))
    for spec in a.sets:
        name, src = spec.split("=")
        d = out / "gods" / "music" / name
        d.mkdir(parents=True, exist_ok=True)
        for f in sorted(Path(src).glob("*.gms")):
            shutil.copyfile(f, d / f.name)
    if a.intro:
        for n in ("picker", "intro", "menu", "options"):
            shutil.copyfile(Path(a.intro) / f"{n}.gin", out / "gods" / f"{n}.gin")
    if a.intro:                                         # the Fogjaw ident (ident.py + intro_pack.py), if made
        for n in ("ident.gin", "ident.gms"):
            if (Path(a.intro) / n).exists():
                shutil.copyfile(Path(a.intro) / n, out / "gods" / n)
    total = sum(f.stat().st_size for f in out.rglob("*") if f.is_file())
    print(f"bundle in {out}: {total / 1e6:.1f} MB")


if __name__ == "__main__":
    main()
