#!/usr/bin/env python3
"""The Amiga's sound effects for next/sfx.asm: /gods/data/sfx.gsx, loaded to pages 63-70 (64 KB) in the game.

Source: the effects rendered from the Amiga game (music/amiga/scripts/sfx/export.py: fxNN_*.wav, 15625 Hz u8,
normalised; scripts/amiga.py renders them from the disk and calls pack() and fe_gsx()); scripts/sfx_table.tsv says
which effect number uses which samples, and at what level). Each is resampled to RATE (the ISR steps the effect every third
tick of its 15625 Hz; most Amiga samples are 3-14 kHz anyway), scaled to its Amiga level plus 8 dB (peak dB; the Amiga played them over silence, the Next over the music), capped at
full scale,
stored signed. The game calls effects by the ST version's numbers; Amiga-only ones get 100+.

File: page 0: 128 x (variant count, first entry) by ST number, then entries of 5 bytes (page 1.., offset word in the
page, length word); samples from page 1 on, never crossing a page (an effect longer than a page is cut).
Only the effects in KEEP go in (gameplay first: the long fanfares, the game-over jingle and the guardians' effects are
left out for space), with at most the variants and seconds given there. Packed largest first, each into the fullest page it fits.
"""
import struct
import sys
import wave
from pathlib import Path

import numpy as np

PAGES = 8
PAGE = 0x2000
RATE = 15625 / 3
# ST number: (variants, seconds at most)
# (in packing order: the commonest in play first)
KEEP = {4: (1, 1), 15: (1, .6), 1: (1, 1), 2: (1, 1), 3: (1, 1), 6: (1, 1), 13: (1, 1), 21: (1, 1), 18: (1, .9),
        17: (1, .6), 30: (1, .8), 25: (1, 1), 26: (1, 1), 27: (1, .8), 28: (1, 1), 7: (1, 1), 11: (1, 1), 12: (1, 1),
        8: (1, 1), 51: (1, 1), 31: (1, 1), 50: (1, 1), 39: (1, 1), 43: (1, 1), 29: (1, 1), 19: (1, 1), 37: (1, 1),
        100: (1, 1), 101: (1, 1), 5: (1, .6), 14: (1, .3), 40: (1, .3)}


def table(path):
    """-> {effect number: (wavs, peak dB)} from sfx_table.tsv."""
    out = {}
    for line in Path(path).read_text().splitlines():
        if not line or line.startswith("#"):
            continue
        st, wavs, db = line.split("\t")
        out[int(st)] = (wavs.split(), int(db))
    return out


TABLE = Path(__file__).resolve().parent / "sfx_table.tsv"


def resample(u8, rate=15625):
    """u8 samples at rate -> float samples at RATE (centred on 0)."""
    x = np.asarray(u8, np.uint8).astype(np.float64) - 128
    t = np.arange(int(len(x) * RATE / rate)) * rate / RATE
    return np.interp(t, np.arange(len(x)), x)


def read_dir(sfxdir):
    """{file name: u8 samples at 15625 Hz} from the WAVs export.py writes."""
    out = {}
    for f in sorted(Path(sfxdir).glob("*.wav")):
        with wave.open(str(f)) as w:
            assert w.getframerate() == 15625 and w.getsampwidth() == 1
            out[f.name] = np.frombuffer(w.readframes(w.getnframes()), np.uint8)
    return out


def main():
    sfxdir, tsv, out = Path(sys.argv[1]), sys.argv[2], Path(sys.argv[3])
    out.write_bytes(pack(read_dir(sfxdir), tsv))


def fe_gsx(gsx):
    """sfxfe.gsx: the menus' two effects (19, 29) alone, from sfx.gsx (next/levels.asm load_fesfx)."""
    head, ents, samp = bytearray(256), b"", b""
    for k, st in enumerate((19, 29)):
        n, f = gsx[2 * st], gsx[2 * st + 1]
        pg, off, ln = struct.unpack("<BHH", gsx[256 + 5 * f:261 + 5 * f])
        head[2 * st:2 * st + 2] = bytes([1, k])
        ents += struct.pack("<BHH", 0, 256 + 5 * 64 + len(samp), ln)
        samp += gsx[pg * 0x2000 + off:pg * 0x2000 + off + ln]
    return (bytes(head) + ents).ljust(256 + 5 * 64, b"\0") + samp


def pack(wavs, tsv=TABLE, log=print):
    """{file name: u8 samples at 15625 Hz} (export.render_all) -> sfx.gsx's bytes."""
    tab = table(tsv)
    clips = {}
    for st, (names, db) in tab.items():
        if st not in KEEP:
            continue
        nv, secs = KEEP[st]
        g = min(1.0, 10 ** ((db + 8) / 20))     # (the Amiga had no music under them: 8 dB up, over ours)
        clips[st] = []
        for w in names[:nv]:
            y = resample(wavs[w])[:int(secs * RATE)]
            fade = min(len(y), int(0.03 * RATE))
            y[len(y) - fade:] *= np.linspace(1, 0, fade)
            clips[st].append(np.clip(np.round(y * g), -127, 127).astype(np.int8).tobytes()[:PAGE])
    order = sorted((st for st in KEEP if st in clips), key=lambda st: -max(map(len, clips[st])))   # largest first
    pages = [bytearray()]
    entries, head, left_out = [], [(0, 0)] * 128, []
    for st in order:
        if sum(map(len, clips[st])) > PAGE * (PAGES - 1):
            left_out.append(st)
            continue
        first = len(entries)
        placed = []
        for c in clips[st]:                                 # best fit (the fullest page it fits in)
            room = sorted((i for i, pg in enumerate(pages) if len(pg) + len(c) <= PAGE), key=lambda i: -len(pages[i]))
            if not room:
                if len(pages) == PAGES - 1:
                    break
                pages.append(bytearray())
                room = [len(pages) - 1]
            i = room[0]
            placed.append((i + 1, len(pages[i]), len(c)))
            pages[i] += c
        if not placed:
            left_out.append(st)
            continue
        entries += placed
        if st < 128:
            head[st] = (len(placed), first)
    page0 = b"".join(bytes(h) for h in head) + b"".join(struct.pack("<BHH", *e) for e in entries)
    assert len(page0) <= PAGE
    data = page0.ljust(PAGE, b"\0") + b"".join(bytes(p).ljust(PAGE, b"\0") for p in pages)
    log(f"sfx: {len(clips)} effects, {len(entries)} samples, {sum(map(len, pages))} bytes in {len(pages)} pages; "
        f"didn't fit: {left_out}")
    return data


if __name__ == "__main__":
    main()
