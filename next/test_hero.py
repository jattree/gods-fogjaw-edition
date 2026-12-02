#!/usr/bin/env python3
"""Check the Z80 hero (hero.asm) against a recording of the original, update by update.

  python3 -I test_hero.py DISK2 TRACE.tsv [START] [COUNT] [OUTDIR]

Assembles the viewer with -DHEROTEST (the test's code, viewer.asm run_test, is only in that build; the plain build
is made again afterwards), builds a test .nex (build.py test_script: the trace's hero variables at row START, then the recorded input
and half-rate toggles for COUNT updates), runs it on JNEXT, and compares the logged variables after each update
with the trace's next row. TRACE.tsv: e.g. next/test_hero_trace.tsv.
"""
import os
import re
import struct
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from build import HERO_VARS, build      # noqa: E402

JNEXT = os.environ.get("JNEXT", "jnext")      # (1.1.104 or later; JNEXT=path to use another)
BANK_ORDER = [5, 2, 0, 1, 3, 4] + list(range(6, 112))
LOG_PAGE = 58


def syms():
    out = {}
    for line in (HERE / "build" / "viewer.sym").read_text().splitlines():
        m = re.match(r"(\w+): EQU 0x([0-9A-F]+)", line)
        if m:
            out[m[1]] = int(m[2], 16)
    return out


def make(defs=""):
    """next/make.sh with these defines added to any in ASMDEFS."""
    env = dict(os.environ, ASMDEFS=(os.environ.get("ASMDEFS", "") + " " + defs).strip())
    subprocess.run([str(HERE / "make.sh")], env=env, stdout=subprocess.DEVNULL, check=True)


def main():
    make("-DHEROTEST")
    try:
        return run()
    finally:
        make()


def run():
    disk, tsv = sys.argv[1], sys.argv[2]
    start = int(sys.argv[3]) if len(sys.argv) > 3 else 0
    lines = open(tsv).read().splitlines()
    names = lines[0].split("\t")
    rows = [{n: int(v) for n, v in zip(names, ln.split("\t")) if v != ""} for ln in lines[1:]]
    count = int(sys.argv[4]) if len(sys.argv) > 4 else min(len(rows) - start - 1, 1500)
    out = Path(sys.argv[5]) if len(sys.argv) > 5 else HERE.parent / "out" / "next"
    out.mkdir(parents=True, exist_ok=True)
    nex = out / "hero-test.nex"
    nex.write_bytes(build(disk, test_rows=rows[start:start + count]))
    snap = out / "hero-test.snap.nex"
    subprocess.run([JNEXT, "--headless", "--silent", "--load", str(nex), "--delayed-snapshot", str(snap),
                    "--delayed-snapshot-frames", "100", "--delayed-automatic-exit-frames", "105"],
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=300, check=True)
    data = snap.read_bytes()
    present, pos, pages = data[18:130], 512, {}
    for b in BANK_ORDER:
        if present[b]:
            pages[2 * b], pages[2 * b + 1] = data[pos:pos + 0x2000], data[pos + 0x2000:pos + 0x4000]
            pos += 0x4000
    s = syms()
    if not pages[s["t_done"] >> 13][s["t_done"] & 0x1FFF]:
        raise SystemExit("the test did not finish")
    bad = 0
    for k in range(count):
        page, off = LOG_PAGE + k // 256, (k % 256) * 32
        got = dict(zip(HERO_VARS + ("cx", "cy"), struct.unpack("<16h", pages[page][off:off + 32])))
        want = rows[start + k + 1]
        diff = {f: (got[f], want[f]) for f in HERO_VARS + ("cx", "cy") if f in want and (got[f] - want[f]) & 0xFFFF}
        if diff:
            bad += 1
            if bad <= 10:
                r = rows[start + k]
                print(f"update {start + k}: inp {r['inp']:02x} state {r['state']} step {r['step']} "
                      f"x {r['x']} y {r['y']} -> Z80/ST {diff}")
    print(f"{count} updates from row {start}: {bad} mismatching")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
