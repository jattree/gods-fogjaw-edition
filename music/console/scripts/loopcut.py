#!/usr/bin/env python3
"""Cut one seamless loop out of a game-music recording for the Next's streamed music.

  loopcut.py IN OUT.u8 --intro SECONDS --loop SECONDS [--search S] [--tail SECONDS] [--once]

Output: 8-bit unsigned mono at 15625 Hz holding the intro and exactly one loop; prints the loop start (in output
samples) and the exact loop length found. Playback: from 0, and at the end jump back to the loop start.

Modes:
  default  the recording plays the loop at least twice (VGM/SPC renders): the loop length is refined to the sample by
           matching the second pass against the first (+-SEARCH s around --loop).
  --tail   the recording is a single pass that ends with notes ringing on (the MT-32 takes): the loop is taken as given
           and the TAIL seconds after its end are mixed over the loop start, as they would ring into the repeat.
  --once   jingles: no loop, the whole recording (loop start = end).
"""
import argparse
import subprocess
import sys

import numpy as np

RATE = 15625
WORK = 31250                    # analysis rate (2x the output rate)


def load(path, rate):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-ac", "1", "-ar", str(rate), "-f", "f32le", "-"],
                         capture_output=True, check=True).stdout
    return np.frombuffer(raw, np.float32).astype(np.float64)


def refine_loop(x, intro, loop, search):
    """-> exact loop length (samples at WORK) maximising the match of [s, s+w) with [s+L, s+L+w)."""
    s = int((intro + 0.5) * WORK)
    w = int(min(8.0, loop / 2) * WORK)
    a = x[s:s + w] - x[s:s + w].mean()
    lo, hi = int((loop - search) * WORK), int((loop + search) * WORK)
    seg = x[s + lo:s + hi + w]
    if len(seg) < hi - lo + w:
        raise SystemExit("recording too short for one repeat of the loop")
    # all lags at once: correlation by FFT, normalised by the energy of each window of seg
    n = 1 << int(np.ceil(np.log2(len(seg) + w)))
    corr = np.fft.irfft(np.fft.rfft(seg, n) * np.conj(np.fft.rfft(a, n)), n)[:hi - lo]
    c2 = np.concatenate([[0.0], np.cumsum(seg ** 2)])
    c1 = np.concatenate([[0.0], np.cumsum(seg)])
    k = np.arange(hi - lo)
    var = (c2[k + w] - c2[k]) - (c1[k + w] - c1[k]) ** 2 / w
    score = corr / (np.sqrt(np.maximum(var, 1e-12)) * np.sqrt(np.dot(a, a)) + 1e-12)
    i = int(np.argmax(score))
    return lo + i, float(score[i])


def to_u8(x):
    peak = np.percentile(np.abs(x), 99.95) + 1e-12
    y = np.clip(x / peak, -1, 1)
    return np.clip(np.round(y * 120 + 128), 0, 255).astype(np.uint8)


def cut(inp, intro=0.0, loop=0.0, search=1.5, tail=0.0, once=False, load_audio=load):
    """The modes above on the recording at path inp -> (u8 bytes, loop start in samples, a report line)."""
    if once:
        y = load_audio(inp, RATE)
        nz = np.nonzero(np.abs(y) > 1e-3)[0]
        y = y[: (nz[-1] + 1) if len(nz) else len(y)]
        return to_u8(y).tobytes(), len(y), f"once: {len(y)} samples ({len(y) / RATE:.2f} s), loop start {len(y)}"
    if tail:
        y = load_audio(inp, RATE)
        s, L, t = int(intro * RATE), int(round(loop * RATE)), int(tail * RATE)
        body = y[: s + L].copy()
        tl = y[s + L: s + L + t]
        fade = np.linspace(1.0, 0.0, len(tl)) ** 2
        body[s:s + len(tl)] += tl * fade
        return (to_u8(body).tobytes(), s,
                f"tail: loop start {s} samples, loop {L} samples ({L / RATE:.3f} s), {len(tl)} tail samples mixed in")
    x = load_audio(inp, WORK)
    Lw, score = refine_loop(x, intro, loop, search)
    y = load_audio(inp, RATE)
    s = int(round((intro + 0.5) * RATE))
    L = int(round(Lw * RATE / WORK))
    body = y[: s + L]
    # match the levels at the seam: blend the last 20 ms into the samples just before the loop start
    n = int(0.02 * RATE)
    ramp = np.linspace(0, 1, n)
    body[-n:] = body[-n:] * (1 - ramp) + y[s - n:s] * ramp
    return (to_u8(body).tobytes(), s,
            f"loop: start {s} samples ({s / RATE:.3f} s), length {L} samples ({Lw / WORK:.4f} s), match {score:.4f}")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("inp")
    ap.add_argument("out")
    ap.add_argument("--intro", type=float, default=0.0)
    ap.add_argument("--loop", type=float, default=0.0)
    ap.add_argument("--search", type=float, default=1.5)
    ap.add_argument("--tail", type=float, default=0.0)
    ap.add_argument("--once", action="store_true")
    a = ap.parse_args()
    data, _, msg = cut(a.inp, a.intro, a.loop, a.search, a.tail, a.once)
    open(a.out, "wb").write(data)
    print(msg)


if __name__ == "__main__":
    sys.exit(main())
