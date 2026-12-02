#!/usr/bin/env python3
"""Split DOS Gods music banks (unpacked .RL / .MUS) into their embedded standard MIDI files.

usage: rl_bank.py FILE [OUTDIR]   lists every MThd (offset, size, tracks, division, events, duration) and,
with OUTDIR, writes each as OUTDIR/<name>_NN.mid
"""
import os
import struct
import sys


def vlq(d, p):
    v = 0
    while True:
        b = d[p]
        p += 1
        v = (v << 7) | (b & 0x7F)
        if not b & 0x80:
            return v, p


def midi_info(d, p):
    """MThd at p -> (end, format, ntracks, division, notes, ticks, tempo us/qn)."""
    fmt, ntr, div = struct.unpack(">HHH", d[p + 8:p + 14])
    q = p + 8 + struct.unpack(">I", d[p + 4:p + 8])[0]
    notes, ticks, tempo = 0, 0, 500000
    for _ in range(ntr):
        assert d[q:q + 4] == b"MTrk", hex(q)
        ln = struct.unpack(">I", d[q + 4:q + 8])[0]
        r, end, t, status = q + 8, q + 8 + ln, 0, 0
        while r < end:
            dt, r = vlq(d, r)
            t += dt
            b = d[r]
            if b & 0x80:
                status = b
                r += 1
            if status == 0xFF:
                typ = d[r]
                n, r2 = vlq(d, r + 1)
                if typ == 0x51:
                    tempo = int.from_bytes(d[r2:r2 + 3], "big")
                r = r2 + n
            elif status in (0xF0, 0xF7):
                n, r = vlq(d, r)
                r += n
            else:
                hi = status & 0xF0
                if hi == 0x90 and d[r + 1]:
                    notes += 1
                r += 1 if hi in (0xC0, 0xD0) else 2
        ticks = max(ticks, t)
        q = end
    return q, fmt, ntr, div, notes, ticks, tempo


def first_midi(d):
    """The first standard MIDI file in a bank (entry 0, what the game plays): its bytes."""
    p = d.find(b"MThd")
    return d[p:midi_info(d, p)[0]]


def main():
    path = sys.argv[1]
    d = open(path, "rb").read()
    out = sys.argv[2] if len(sys.argv) > 2 else None
    p, k = d.find(b"MThd"), 0
    while p >= 0:
        end, fmt, ntr, div, notes, ticks, tempo = midi_info(d, p)
        secs = ticks / div * tempo / 1e6 if div and not div & 0x8000 else 0
        print(f"{k:2d} @{p:6d} {end - p:6d} bytes fmt {fmt} tracks {ntr} div {div} notes {notes:5d} "
              f"ticks {ticks:6d} ~{secs:6.1f}s")
        if out:
            os.makedirs(out, exist_ok=True)
            name = os.path.splitext(os.path.basename(path))[0]
            open(os.path.join(out, f"{name}_{k:02d}.mid"), "wb").write(d[p:end])
        p, k = d.find(b"MThd", end), k + 1


if __name__ == "__main__":
    main()
