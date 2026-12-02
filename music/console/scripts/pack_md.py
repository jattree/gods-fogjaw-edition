#!/usr/bin/env python3
"""Package the cut Mega Drive set (out/md/NN.u8 + loops.txt, cut_md.py) as Next stream tracks: out/sets/md/<role>.gms.

Each .u8 is the intro then one loop; loops.txt gives the loop start in samples (jingles: the end). Written by
scripts/gms.py (format, one loudness across the soundtracks).
"""
import re
import sys
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
sys.path.insert(0, str(HERE.parent.parent.parent / "scripts"))
import gms  # noqa: E402
ROLES = {"01": "title", "02": "menu", "03": "world1", "04": "world2", "05": "world3", "06": "world4", "07": "shop",
         "08": "boss", "09": "worldend", "10": "levelend", "11": "gameover", "12": "hiscore", "13": "complete"}


def track(u8, start):
    """A cut track (u8 bytes, loop start) -> .gms bytes."""
    return gms.data(np.frombuffer(u8, np.uint8).astype(np.float64) - 128, start)


def tracks(flacs, log=print, load_audio=None):
    """{track number "01" ... "13": a path to its FLAC} -> {role: .gms bytes} (cut_md.py's cuts, needs ffmpeg)."""
    import cut_md
    import loopcut
    out = {}
    for name, tot, loop in cut_md.TRACKS:
        num = name[:2]
        if num not in flacs:
            continue
        args = dict(once=True) if tot is None else dict(intro=max(0, cut_md.sec(tot) - cut_md.sec(loop)),
                                                         loop=cut_md.sec(loop))
        u8, start, msg = loopcut.cut(flacs[num], load_audio=load_audio or loopcut.load, **args)
        out[ROLES[num]] = track(u8, start)
        log(f"{name}\t{msg}")
    return out


def main():
    md = HERE.parent / "out" / "md"
    out = HERE.parent / "out" / "sets" / "md"
    out.mkdir(parents=True, exist_ok=True)
    for line in (md / "loops.txt").read_text().splitlines():
        num = line[:2]
        start = int(re.search(r"(?:start|loop start) (\d+)", line).group(1))
        data = (md / f"{num}.u8").read_bytes()
        (out / f"{ROLES[num]}.gms").write_bytes(track(data, start))
        print(f"{ROLES[num]:9s} {len(data) / 15625:7.2f} s, loop from {start / 15625:6.2f} s")


if __name__ == "__main__":
    main()
