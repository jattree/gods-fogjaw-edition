#!/usr/bin/env python3
"""Render the DOS Roland music set through Munt and cut each track to one seamless loop for the Next's SD stream.

  render_roland.py SMF2WAV ROMDIR OUTDIR [--machine cm32l|mt32_1_07]

For each bank: join the MIDI to itself at its end-of-track (midi_double.py), render through
the emulated module, take pass 2 ([L, 2L): it starts with pass 1's notes ringing, as the game's restart does), blend
the last 30 ms with the audio just before L so the jump back is continuous, and write OUTDIR/<role>.gms
(scripts/gms.py: format, and one loudness across all the soundtracks).
"""
import argparse
import subprocess
import sys
import tempfile
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
CASE = HERE.parent
sys.path.insert(0, str(CASE.parent.parent / "scripts"))
sys.path.insert(0, str(HERE))
import gms  # noqa: E402  (the track format and the shared loudness)
import midi_double  # noqa: E402
RATE = 15625
ROLES = {"title": "TITLE", "menu": "GODSRLE", "world1": "GODSRLA", "world2": "GODSRLB", "world3": "GODSRLC",
         "world4": "GODSRLD", "shop": "GODSRLG", "boss": "GODSRLF"}


def cut_loop(x, seconds):
    """Cut the second pass from a doubled MIDI render and blend its loop seam."""
    s, n = int(round(seconds * RATE)), int(0.03 * RATE)
    loop = x[s:2 * s].copy()
    if len(loop) != s:
        raise ValueError("Roland render ended before the second pass")
    ramp = np.linspace(0, 1, n)
    loop[-n:] = loop[-n:] * (1 - ramp) + x[s - n:s] * ramp
    return gms.data(loop, 0)


def tracks(mids, smf2wav, romdir, machine="cm32l", log=print):
    """{bank (TITLE, GODSRLA ...): its first MIDI file's bytes} -> {role: .gms bytes}, rendered with Munt's smf2wav
    from the ROMs in romdir, and resampled with ffmpeg's soxr."""
    out = {}
    with tempfile.TemporaryDirectory() as tmp:
        for role, bank in ROLES.items():
            if bank not in mids:
                continue
            dbl, wav = Path(tmp) / f"{role}.mid", Path(tmp) / f"{role}.wav"
            data, L = midi_double.double(mids[bank])
            dbl.write_bytes(data)
            subprocess.run([str(smf2wav), "-f", "-m", str(romdir), "-i", machine, "-o", str(wav), str(dbl)],
                           capture_output=True, check=True)
            raw = subprocess.run(["ffmpeg", "-v", "error", "-i", str(wav), "-ac", "1", "-ar", str(RATE),
                                  "-af", "aresample=resampler=soxr", "-f", "f32le", "-"],
                                 capture_output=True, check=True).stdout
            x = np.frombuffer(raw, np.float32).astype(np.float64)
            out[role] = cut_loop(x, L)
            log(f"{role:7s} {bank:8s} loop {L:8.3f} s, {len(out[role]) - 8} samples")
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("smf2wav")
    ap.add_argument("romdir")
    ap.add_argument("outdir")
    ap.add_argument("--machine", default="cm32l")
    a = ap.parse_args()
    out = Path(a.outdir)
    out.mkdir(parents=True, exist_ok=True)
    mids = {bank: (CASE / "out" / "mid" / f"{bank}_00.mid").read_bytes() for bank in ROLES.values()}
    for role, data in tracks(mids, a.smf2wav, a.romdir, a.machine).items():
        (out / f"{role}.gms").write_bytes(data)
    print(f"wrote {len(ROLES)} tracks to {out}")


if __name__ == "__main__":
    sys.exit(main())
