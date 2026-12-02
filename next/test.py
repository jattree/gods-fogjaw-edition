#!/usr/bin/env python3
"""Check the Gods level viewer on JNEXT against a PC render of the same level.

  python3 -I test.py DISK2 [OUTDIR] [--hz60]

Builds a test bundle (make_bundle.py --dev: no music, no front end, straight into level 1a) on an SD image, boots it
headless, presses T for the tour (Layer 2 alone: sprites and the HUD off), and at
several frames takes a Layer 2 screenshot and a RAM snapshot. The camera comes from the
snapshot (shownx, showny: set when the buffer is shown); the reference is the level rendered on the PC from the same disk (map, blocks and
palette parsed from the disk). Every one of the
320x256 pixels must match. Also reports the most raster lines one frame's drawing took (312 lines a frame at 50 Hz, 262 at 60).
"""
import os
import re
import subprocess
import sys
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from build import disk_image, level_data         # noqa: E402
from extract_levels import godsfs                 # noqa: E402

JNEXT = os.environ.get("JNEXT", "jnext")      # (1.1.104 or later; JNEXT=path to use another)
BANK_ORDER = [5, 2, 0, 1, 3, 4] + list(range(6, 112))
T_FRAME = 560                   # (the level is up by frame 500 from boot)
SHOTS = [T_FRAME - 60 + int(f) for f in os.environ.get("SHOTS", "100,500,1100,1300,2100,2600,3200,3600,4400").split(",")]
SD_BASE = Path.home() / ".jnext/sdcard/cspect-next-1gb-fixed.img"


def syms():
    out = {}
    for line in (HERE / "build" / "viewer.sym").read_text().splitlines():
        m = re.match(r"(\w+): EQU 0x([0-9A-F]+)", line)
        if m:
            out[m[1]] = int(m[2], 16)
    return out


def png_rgb(path):
    ppm = subprocess.run(["magick", str(path), "ppm:-"], check=True, capture_output=True).stdout
    head = ppm.split(b"\n", 3)
    w, h = map(int, head[1].split())
    return np.frombuffer(head[3], np.uint8)[:w * h * 3].reshape(h, w, 3)


def run(nex, out, name, frame, extra=()):
    shot, snap = out / f"{name}.png", out / f"{name}.snap.nex"
    cmd = [JNEXT, "--headless", "--silent", "--sdcard", str(nex),
           "--delayed-keypress-frames", str(T_FRAME), "t", *extra,
           "--delayed-screenshot", str(shot), "--delayed-screenshot-frames", str(frame),
           "--delayed-screenshot-layers", "layer2",
           "--delayed-snapshot", str(snap), "--delayed-snapshot-frames", str(frame),
           "--delayed-automatic-exit-frames", str(frame + 5)]
    with open(out / f"{name}.log", "w") as fh:
        subprocess.run(cmd, stdout=fh, stderr=subprocess.STDOUT, timeout=900, check=True)
    data = snap.read_bytes()
    present, pos, pages = data[18:130], 512, {}
    for b in BANK_ORDER:
        if present[b]:
            pages[2 * b], pages[2 * b + 1] = data[pos:pos + 0x2000], data[pos + 0x2000:pos + 0x4000]
            pos += 0x4000
    return png_rgb(shot), pages


def main():
    disk = sys.argv[1]
    out = Path(sys.argv[2] if len(sys.argv) > 2 and not sys.argv[2].startswith("--") else HERE.parent / "out" / "next")
    out.mkdir(parents=True, exist_ok=True)
    hz60 = "--hz60" in sys.argv
    nex = out / "test.img"                                      # (the SD image, passed as nex to run)
    subprocess.run([sys.executable, "-I", str(HERE.parent / "scripts" / "make_bundle.py"), str(out / "testbundle"), disk,
                    "--dev"], check=True, stdout=subprocess.DEVNULL)
    subprocess.run([sys.executable, "-I", str(HERE.parent / "scripts" / "make_sd.py"), str(SD_BASE), str(nex), "--bundle",
                    str(out / "testbundle")], check=True, stdout=subprocess.DEVNULL)
    cells, blocks, _, _ = level_data(godsfs(disk_image(disk)), 1, "a")
    grid = np.frombuffer(cells, np.uint8).reshape(64, 128)
    level = np.zeros((1024, 4096), np.uint8)
    for r in range(64):
        for c in range(128):
            level[r * 16:(r + 1) * 16, c * 32:(c + 1) * 32] = blocks[grid[r, c]]
    s = syms()
    byte = lambda pages, a: pages[a >> 13][a & 0x1FFF]          # code bank 2 = pages 4, 5 at $8000-$BFFF
    word = lambda pages, a: byte(pages, a) | byte(pages, a + 1) << 8
    extra = ("--delayed-keypress-frames", str(T_FRAME - 20), "6") if hz60 else ()
    failed = 0
    for f in SHOTS:
        name = f"tour{'60' if hz60 else ''}_{f:05d}"
        rgb, pages = run(nex, out, name, f, extra)
        cx, cy, frames = (word(pages, s[k]) for k in ("shownx", "showny", "frames"))
        work = byte(pages, s["worklines"])
        hz = 60 if byte(pages, s["nr05"]) & 4 else 50
        shot = rgb[::rgb.shape[0] // 256, ::rgb.shape[1] // 320][:256, :320]
        ref = level[cy:cy + 256, cx:cx + 320]
        # index -> colour must be one-to-one with the screenshot, pixel for pixel
        key = ref.astype(np.uint32)
        col = shot[..., 0].astype(np.uint32) << 16 | shot[..., 1].astype(np.uint32) << 8 | shot[..., 2]
        bad = 0
        for i in np.unique(key):
            vals, counts = np.unique(col[key == i], return_counts=True)
            bad += int(counts.sum() - counts.max())
        failed += bad > 0 or hz != (60 if hz60 else 50) or frames == 0
        print(f"frame {f:5d} ({hz} Hz): camera ({cx:4d},{cy:4d}) viewer frames {frames:5d} "
              f"most work {work:3d} lines  mismatched pixels {bad}")
    print("PASS" if not failed else f"FAIL ({failed} shots)")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
