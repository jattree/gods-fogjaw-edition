#!/usr/bin/env python3
"""Cut the SNES set (target/snes/*.spc) into Next stream tracks (out/sets/snes/<role>.gms, roles as the Roland set).

The SPC files' ID666 tags hold one loop's length (verified: the waveform period found near each tag, spc_render.py). The
loop start is put one full loop in (past any intro), the period is refined there by FFT correlation, and the file holds
[0, start + loop) with the last 20 ms blended into the audio just before the loop start. Jingles (tag < 15 s) play once
(loop start = end of file). Written by scripts/gms.py (format, one loudness across the soundtracks).
"""
import sys
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from spc_render import RATE, render, tag_seconds, title  # noqa: E402
sys.path.insert(0, str(HERE.parent.parent.parent / "scripts"))
import gms  # noqa: E402  (the track format and the shared loudness)

OUT_RATE = 15625
# SPC number -> role (the game asks for the same names in every set; music/dos/scripts/render_roland.py)
ROLES = {"01": "logo1", "02": "logo2", "03": "title", "04": "menu", "05": "start", "06": "world1", "07": "gameover",
         "08": "hiscore", "09": "levelend", "10": "shop", "11": "boss", "12": "world2", "13": "world3",
         "14": "world4", "15": "complete", "b01": "jingle"}


def refine(x, sr, start, approx, search=1.5, win=8.0):
    """Period near `approx` s: the window at start+approx matched against windows around `start`."""
    w = int(win * sr)
    b = x[int((start + approx) * sr):int((start + approx) * sr) + w]
    b = b - b.mean()
    lo = int((start - search) * sr)
    seg = x[lo:lo + int(2 * search * sr) + w]
    n = 1 << int(np.ceil(np.log2(len(seg) + w)))
    corr = np.fft.irfft(np.fft.rfft(seg, n) * np.conj(np.fft.rfft(b, n)), n)[:len(seg) - w + 1]
    c1, c2 = np.concatenate([[0], np.cumsum(seg)]), np.concatenate([[0], np.cumsum(seg ** 2)])
    k = np.arange(len(corr))
    var = (c2[k + w] - c2[k]) - (c1[k + w] - c1[k]) ** 2 / w
    score = corr / (np.sqrt(np.maximum(var, 1e-9)) * np.linalg.norm(b) + 1e-9)
    i = int(np.argmax(score))
    return (int((start + approx) * sr) - (lo + i)) / sr, float(score[i])


def resample(x, src, dst):
    # Use floating-point sample positions: the source index times 32000 exceeds a 32-bit integer.
    t = np.arange(int(len(x) * dst / src), dtype=np.float64) * src / dst
    return np.interp(t, np.arange(len(x)), x)


def cut(spc, render_spc):
    tag, _ = tag_seconds(spc)
    if tag < 15:
        x = render_spc(spc, max(tag, 1) + 6).mean(axis=1)
        nz = np.nonzero(np.abs(x) > 30)[0]
        x = x[:nz[-1] + 1] if len(nz) else x
        return x, len(x), 0.0, 0.0
    x = render_spc(spc, int(2 * tag + 30)).mean(axis=1)
    L, score = refine(x, RATE, float(tag) + 2.0, float(tag))
    S = int(round(L * RATE)) + int(2.0 * RATE)
    body = x[:S + int(L * RATE)]
    k = int(0.02 * RATE)
    ramp = np.linspace(0, 1, k)
    body[-k:] = body[-k:] * (1 - ramp) + x[S - k:S] * ramp
    return body, S, L, score


def tracks(spcs, log=print, render_spc=render):
    """{SPC number: bytes} -> {role: .gms bytes}. Render and pack one track at a time."""
    out = {}
    for num, spc in sorted(spcs.items()):
        name = ROLES[num]
        body, S, L, score = cut(spc, render_spc)
        y = resample(body, RATE, OUT_RATE)
        del body
        s_out = int(round(S * OUT_RATE / RATE))
        out[name] = gms.data(y, None if L == 0 else s_out)
        log(f"{name:9s} {title(spc):16s} loop {L:8.3f} s (match {score:.3f}), loop start {s_out / OUT_RATE:7.2f} s, "
            f"file {len(y) / OUT_RATE:7.2f} s")
    return out


def main():
    out = HERE.parent / "out" / "sets" / "snes"
    out.mkdir(parents=True, exist_ok=True)
    spcs = {p.stem.split("-")[-1]: p.read_bytes() for p in sorted((HERE.parent / "target" / "snes").glob("*.spc"))}
    for name, data in tracks(spcs).items():
        (out / f"{name}.gms").write_bytes(data)


if __name__ == "__main__":
    main()
