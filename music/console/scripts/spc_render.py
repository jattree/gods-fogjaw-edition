#!/usr/bin/env python3
"""Render SNES SPC files with libgme (Game Music Emu) and find each track's loop.

  spc_render.py SPC... --outdir DIR [--seconds 600]

Writes DIR/<name>.wav (32 kHz stereo, the S-DSP rate) and prints the ID666 title and the loop found: the repeat period
from the autocorrelation of a log band spectrogram (50 ms frames), then the first time the music settles into that
period (the intro). Cut with loopcut.py --intro/--loop. Jingles that end show no strong period.
"""
import argparse
import ctypes
import struct
import wave
from pathlib import Path

import numpy as np

RATE = 32000
_gme = None


def lib():
    """libgme through ctypes (loaded on first use; None if it isn't installed)."""
    global _gme
    if _gme is None:
        try:
            import ctypes.util
            names = ["libgme.so.0", ctypes.util.find_library("gme"), "libgme.dylib", "gme.dll", "libgme.dll"]
        except Exception:                                       # (no C libraries at all)
            return None
        for name in names:
            try:
                g = ctypes.CDLL(name)
                break
            except Exception:
                continue
        else:
            return None
        g.gme_open_data.argtypes = [ctypes.c_void_p, ctypes.c_long, ctypes.POINTER(ctypes.c_void_p), ctypes.c_int]
        g.gme_open_data.restype = ctypes.c_char_p
        g.gme_start_track.argtypes = [ctypes.c_void_p, ctypes.c_int]
        g.gme_start_track.restype = ctypes.c_char_p
        g.gme_play.argtypes = [ctypes.c_void_p, ctypes.c_int, ctypes.POINTER(ctypes.c_short)]
        g.gme_play.restype = ctypes.c_char_p
        g.gme_ignore_silence.argtypes = [ctypes.c_void_p, ctypes.c_int]
        g.gme_delete.argtypes = [ctypes.c_void_p]
        g.gme_set_autoload_playback_limit.argtypes = [ctypes.c_void_p, ctypes.c_int]
        _gme = g
    return _gme


def _bytes(spc):
    return spc if isinstance(spc, (bytes, bytearray)) else Path(spc).read_bytes()


def render(spc, seconds):
    """An SPC (path or bytes) played for `seconds` -> int16 stereo samples at RATE."""
    gme = lib()
    if gme is None:
        raise RuntimeError("libgme (Game Music Emu) is not installed")
    data = _bytes(spc)
    emu = ctypes.c_void_p()
    buf_in = ctypes.create_string_buffer(bytes(data), len(data))
    err = gme.gme_open_data(buf_in, len(data), ctypes.byref(emu), RATE)
    if err:
        raise RuntimeError(err.decode())
    gme.gme_ignore_silence(emu, 1)
    gme.gme_set_autoload_playback_limit(emu, 0)       # no fade-out at the tagged length: play the loop forever
    gme.gme_start_track(emu, 0)
    total = seconds * RATE * 2
    buf = (ctypes.c_short * total)()
    chunk = RATE * 2
    for off in range(0, total, chunk):
        n = min(chunk, total - off)
        sub = ctypes.cast(ctypes.byref(buf, off * 2), ctypes.POINTER(ctypes.c_short))
        err = gme.gme_play(emu, n, sub)
        if err:
            raise RuntimeError(err.decode())
    gme.gme_delete(emu)
    return np.frombuffer(buf, np.int16).reshape(-1, 2)


def title(spc):
    d = _bytes(spc)
    return d[0x2E:0x4E].split(b"\0")[0].decode("latin1").strip()


def tag_seconds(spc):
    """ID666 (text form): play length in seconds at $A9 (3 digits), fade in ms at $AC (5 digits)."""
    d = _bytes(spc)
    try:
        return int(d[0xA9:0xAC].split(b"\0")[0] or b"0"), int(d[0xAC:0xB1].split(b"\0")[0] or b"0") / 1000
    except ValueError:
        return 0, 0


def find_loop(stereo, hint=0):
    """Jingles (tag under 15 s) return (0, 0, 0): they play once.
    Waveform autocorrelation: a 10 s window near the end against everything before it (FFT, all lags at once);
    the loop is the shortest lag scoring within 2% of the best. -> (loop s, intro s, score)."""
    if hint and hint < 15:
        return 0.0, 0.0, 0.0
    x = stereo.mean(axis=1).astype(np.float64)[::4]            # 8 kHz is plenty to find the period
    sr = RATE // 4
    w = 10 * sr
    m = len(x) - 15 * sr
    a = x[m:m + w] - x[m:m + w].mean()
    seg = x[:m + w]
    nfft = 1 << int(np.ceil(np.log2(len(seg) + w)))
    corr = np.fft.irfft(np.fft.rfft(seg, nfft) * np.conj(np.fft.rfft(a, nfft)), nfft)[:m + 1]
    c1, c2 = np.concatenate([[0], np.cumsum(seg)]), np.concatenate([[0], np.cumsum(seg ** 2)])
    k = np.arange(m + 1)
    var = (c2[k + w] - c2[k]) - (c1[k + w] - c1[k]) ** 2 / w
    score = corr / (np.sqrt(np.maximum(var, 1e-9)) * np.linalg.norm(a) + 1e-9)
    lags = m - k                                               # how far back each start is
    ok = (lags >= 10 * sr)
    if hint:                                                   # one loop sits a little under the tagged length
        ok &= (lags >= 0.7 * hint * sr) & (lags <= 1.02 * hint * sr)
    top = score[ok].max()
    cand = np.where(ok & (score >= top * 0.98))[0]
    i = cand[np.argmin(lags[cand])]
    loop = lags[i] / sr
    # intro: earliest t whose next 10 s repeat one loop later
    L = lags[i]
    intro = 0.0
    for t in range(0, m - L, sr // 2):
        u, v = x[t:t + w], x[t + L:t + L + w]
        if len(v) < w:
            break
        if np.corrcoef(u, v)[0, 1] > 0.98 * top:
            intro = t / sr
            break
    return loop, intro, float(score[i])


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("spc", nargs="+")
    ap.add_argument("--outdir", required=True)
    ap.add_argument("--seconds", type=int, default=600)
    a = ap.parse_args()
    out = Path(a.outdir)
    out.mkdir(parents=True, exist_ok=True)
    for p in a.spc:
        st = render(p, a.seconds)
        name = Path(p).stem
        with wave.open(str(out / f"{name}.wav"), "wb") as w:
            w.setnchannels(2)
            w.setsampwidth(2)
            w.setframerate(RATE)
            w.writeframes(st.tobytes())
        tag, fade = tag_seconds(p)
        loop, intro, score = find_loop(st, tag)
        print(f"{name}\t{title(p)}\ttag {tag} s\tloop {loop:.2f} s\tintro {intro:.2f} s\tscore {score:.3f}")


if __name__ == "__main__":
    main()
