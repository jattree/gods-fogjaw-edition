#!/usr/bin/env python3
"""Amiga Gods, disk 1: the sound effects and the intro song (soundtrack 1), made from the disk alone.

  amiga.py DISK1 OUTDIR        -> OUTDIR/sfx.gsx, sfxfe.gsx (data/) and title.gms (music/amiga/)

DISK1: an .ipf (CAPS/IPF image), an .adf, or a WHDLoad install's Disk.1. The Amiga game keeps the ST's own file system (512-byte
sectors, the directory at sector 22) on standard AmigaDOS tracks, so an .ipf is read by
decoding those tracks' sectors (track 1 is a custom one that holds no file; WHDLoad fills it with "TDIC") and an
.adf or Disk.1 is already that image. From its files:

- bm.2 (the game program, unpacked with the ST's unpacker) and sound1.bin-sound3.bin: the effects, rendered with
  music/amiga/scripts/sfx (a model of bm.2's sound driver) and packed by sfx_pack.py.
- bm.1 (the intro program, unpacked): the ProTracker module gods17 at $1B66E (A5), played by mod_render() below.
  It needs little: speed 3 at tempo 125 (20 ms ticks), set volume (C), portamento up and down (1, 2), no finetune.
  Paula plays each sample to its end, then its loop if it has one (repeat length over 2 bytes); no interpolation,
  as Paula. The four channels are mixed to mono at 62.5 kHz, filtered down to 15,625 Hz and written at the
  soundtracks' loudness (gms.py), to play once.

Every step is numpy, no other programs, so the release (make_bundle.py --amiga) and the patcher make the same bytes.
"""
import struct
import sys
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
sys.path.insert(0, str(HERE.parent / "music" / "amiga" / "scripts" / "sfx"))
import gms  # noqa: E402
import sfx_pack  # noqa: E402
from extract_levels import godsfs  # noqa: E402
from unpack_boot import unpack  # noqa: E402

SECTORS = 1760                   # a double-density disk: 80 cylinders x 2 sides x 11 sectors
MOD_AT, MOD_LEN = 0x1B66E, 320044
PAL = 3546895                    # Paula's clock (PAL): a period P plays PAL / P samples a second
FS = 62500


def _nibbles(o, e):
    """Odd and even 4-bit groups -> the byte o3 e3 o2 e2 o1 e1 o0 e0."""
    r = 0
    for k in (3, 2, 1, 0):
        r = (r << 2) | (((o >> k) & 1) << 1) | ((e >> k) & 1)
    return r


_OE = [[_nibbles(o, e) for e in range(16)] for o in range(16)]


def _odd_even(b):
    """An Amiga odd/even-split field (the odd bits' half, then the even bits') -> its bytes."""
    h = len(b) // 2
    out = bytearray()
    for o, e in zip(b[:h], b[h:]):
        out.append(_OE[o >> 4][e >> 4])
        out.append(_OE[o & 15][e & 15])
    return bytes(out)


def ipf_image(d):
    """An .ipf (CAPS/IPF image) -> the disk's sectors (SECTORS x 512 bytes; sectors on tracks of another format left zero).

    IPF records: a 4-byte name, length and CRC (big-endian), then the body. IMGE (one a track): cylinder, head, ...,
    block count, ..., data key; DATA: length, bit size, CRC, data key, then that many bytes: block descriptors (32
    bytes each; flag 4 = sizes in bits; the stream's offset last), each pointing at a stream of elements (a byte:
    type in the low 5 bits, size-of-size in the top 3; the size; the bytes). An AmigaDOS sector is a data element
    of 540 bytes, as written before MFM: the info long (format, track, sector, to gap), the label, two checksums,
    then the 512 data bytes, each field odd/even split."""
    assert d[:4] == b"CAPS"
    p, imge, data = 0, {}, {}
    while p + 12 <= len(d):
        name, ln = d[p:p + 4], struct.unpack(">I", d[p + 4:p + 8])[0]
        if name == b"IMGE":
            f = struct.unpack(">14I", d[p + 12:p + 68])
            imge[f[13]] = f
            p += ln
        elif name == b"DATA":
            dl, _, _, key = struct.unpack(">4I", d[p + 12:p + 28])
            data[key] = d[p + 28:p + 28 + dl]
            p += ln + dl
        else:
            p += ln
    img = bytearray(SECTORS * 512)
    for key, f in imge.items():
        blk = data.get(key, b"")
        for b in range(f[10]):
            desc = struct.unpack(">8I", blk[32 * b:32 * b + 32])
            q = desc[7]
            while q < len(blk):
                h = blk[q]
                q += 1
                if h & 31 == 0:
                    break
                n = int.from_bytes(blk[q:q + (h >> 5)], "big")
                q += h >> 5
                n = (n + 7) // 8 if desc[5] & 4 else n
                el = blk[q:q + n]
                q += n
                if h & 31 == 2 and n == 540:
                    info = _odd_even(el[0:4])
                    lsn = info[1] * 11 + info[2]
                    if info[0] == 0xFF and info[2] < 11 and lsn < SECTORS:
                        img[lsn * 512:lsn * 512 + 512] = _odd_even(el[28:540])
    return bytes(img)


def disk_files(d):
    """The game's files on an Amiga disk (.ipf, .adf or WHDLoad Disk.N bytes): {name: bytes}."""
    return godsfs(ipf_image(d) if d[:4] == b"CAPS" else d)


def is_disk1(files):
    return all(n in files for n in ("bm.1", "bm.2", "sound1.bin", "sound2.bin", "sound3.bin"))


def sfx_data(files):
    """{'sfx.gsx', 'sfxfe.gsx'} from disk 1's files."""
    import export                                       # (music/amiga/scripts/sfx)
    wavs, _ = export.render_all(unpack(files["bm.2"], 0)[0], files["sound1.bin"], files["sound2.bin"],
                                files["sound3.bin"])
    gsx = sfx_pack.pack(wavs, log=lambda *a: None)
    return {"sfx.gsx": gsx, "sfxfe.gsx": sfx_pack.fe_gsx(gsx)}


def mod_render(m, fs=FS):
    """A 4-channel M.K. module -> float mono samples at fs (full scale 4 x 128). Only what gods17 uses (above)."""
    assert m[1080:1084] == b"M.K."
    songlen, order = m[950], m[952:952 + m[950]]
    npat = max(m[952:1080]) + 1
    smp, o = [None], 1084 + npat * 1024
    for i in range(31):
        h = m[20 + 30 * i:50 + 30 * i]
        ln, vol, rs, rl = struct.unpack(">H", h[22:24])[0] * 2, h[25], *(x * 2 for x in struct.unpack(">HH", h[26:30]))
        smp.append((np.frombuffer(m[o:o + ln], np.int8).astype(np.float64), min(vol, 64), rs, rl))
        o += ln
    chans = [dict(s=0, vol=0, per=0, pos=0.0, on=False) for _ in range(4)]
    speed, tempo, acc, out = 6, 125, 0.0, []
    for pat in order[:songlen]:
        for row in range(64):
            notes = []
            for c in range(4):
                b = m[1084 + pat * 1024 + row * 16 + c * 4:1088 + pat * 1024 + row * 16 + c * 4]
                s, per, eff, par = (b[0] & 0xF0) | (b[2] >> 4), ((b[0] & 15) << 8) | b[1], b[2] & 15, b[3]
                assert eff in (0, 1, 2, 12, 15), f"effect {eff:X} not played"
                notes.append((s, per, eff, par))
                if eff == 15 and par:
                    speed, tempo = (par, tempo) if par < 32 else (speed, par)
            for tick in range(speed):
                acc += fs * 2.5 / tempo
                n = int(acc)
                acc -= n
                mix = np.zeros(n)
                for ch, (s, per, eff, par) in zip(chans, notes):
                    if tick == 0:
                        if s:
                            ch["s"], ch["vol"] = s, smp[s][1]
                        if per:
                            ch["per"], ch["pos"], ch["on"] = per, 0.0, True
                        if eff == 12:
                            ch["vol"] = min(par, 64)
                    elif eff == 1:
                        ch["per"] = max(113, ch["per"] - par)
                    elif eff == 2:
                        ch["per"] = min(856, ch["per"] + par)
                    if not ch["on"] or not ch["s"] or not ch["per"]:
                        continue
                    x, _, rs, rl = smp[ch["s"]]
                    step = PAL / ch["per"] / fs
                    idx = ch["pos"] + step * np.arange(n)
                    ch["pos"] += step * n
                    k = idx.astype(np.int64)
                    if rl > 2:                              # to the end, then round the loop
                        late = k >= len(x)
                        k[late] = rs + (k[late] - len(x)) % rl
                        play = np.ones(n, bool)
                    else:
                        play = k < len(x)
                        if not play[-1]:
                            ch["on"] = False
                    mix[play] += x[k[play]] * ch["vol"] / 64
                out.append(mix)
    return np.concatenate(out)


def title_gms(files):
    """music/amiga/title.gms's bytes from disk 1's files."""
    import render                                       # (music/amiga/scripts/sfx: the 62.5 kHz -> 15,625 Hz filter)
    m = unpack(files["bm.1"], 0)[0][MOD_AT:MOD_AT + MOD_LEN]
    x = render.to_15625(mod_render(m))
    end = np.nonzero(np.abs(x) > 0.5)[0]              # the song ends in silence: cut it
    return gms.data(x[:end[-1] + 1] / 512, None)


def main():
    d1, out = Path(sys.argv[1]), Path(sys.argv[2])
    files = disk_files(d1.read_bytes())
    if not is_disk1(files):
        sys.exit(f"{d1}: not Amiga Gods disk 1")
    out.mkdir(parents=True, exist_ok=True)
    for name, b in {**sfx_data(files), "title.gms": title_gms(files)}.items():
        (out / name).write_bytes(b)
        print(out / name, len(b))


if __name__ == "__main__":
    main()
