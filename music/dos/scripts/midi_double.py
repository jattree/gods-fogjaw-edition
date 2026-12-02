#!/usr/bin/env python3
"""Join a type-0 standard MIDI file to itself at its end-of-track, as the game's player loops it.

  midi_double.py IN.mid OUT.mid      prints the loop length in seconds (the end-of-track time)

The second copy's first event gets the end-of-track delta added, so pass 2 starts exactly where the game would restart
the track, with pass 1's notes still ringing (render with Munt, then cut [loop, 2 * loop) as the seamless loop).
"""
import struct
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from rl_bank import vlq  # noqa: E402


def enc_vlq(v):
    out = [v & 0x7F]
    v >>= 7
    while v:
        out.append(0x80 | (v & 0x7F))
        v >>= 7
    return bytes(reversed(out))


def split_events(trk):
    """-> list of (delta, raw event bytes without the delta), the EOT delta, ticks to EOT, tempo changes."""
    p, ev, st, ticks, tempos = 0, [], 0, 0, []
    while p < len(trk):
        dt, q = vlq(trk, p)
        ticks += dt
        b = trk[q]
        start = q
        if b & 0x80:
            st = b
            q += 1
        if st == 0xFF:
            typ = trk[q]
            n, r = vlq(trk, q + 1)
            if typ == 0x2F:
                return ev, dt, ticks, tempos
            if typ == 0x51:
                tempos.append((ticks, int.from_bytes(trk[r:r + 3], "big")))
            q = r + n
        elif st in (0xF0, 0xF7):
            n, q = vlq(trk, q)
            q += n
        else:
            q += 1 if st & 0xF0 in (0xC0, 0xD0) else 2
        raw = trk[start:q]
        if not raw[0] & 0x80:                   # running status: make it explicit for the join
            raw = bytes([st]) + raw
        ev.append((dt, raw))
        p = q
    raise ValueError("no end of track")


def seconds(ticks, div, tempos):
    sec, last, tempo = 0.0, 0, 500000
    for t, tp in tempos:
        if t >= ticks:
            break
        sec += (t - last) / div * tempo / 1e6
        last, tempo = t, tp
    return sec + (ticks - last) / div * tempo / 1e6


def double(d):
    """A type-0 MIDI file's bytes -> (the file joined to itself, the loop length in seconds)."""
    assert d[:4] == b"MThd" and struct.unpack(">H", d[8:10])[0] == 0, "type-0 MIDI expected"
    div = struct.unpack(">H", d[12:14])[0]
    p = 8 + struct.unpack(">I", d[4:8])[0]
    ln = struct.unpack(">I", d[p + 4:p + 8])[0]
    ev, eot_dt, ticks, tempos = split_events(d[p + 8:p + 8 + ln])
    body = b"".join(enc_vlq(dt) + raw for dt, raw in ev)
    first_dt, first_raw = ev[0]
    second = enc_vlq(eot_dt + first_dt) + first_raw + b"".join(enc_vlq(dt) + raw for dt, raw in ev[1:])
    trk = body + second + enc_vlq(eot_dt) + b"\xff\x2f\x00"
    return d[:14] + b"MTrk" + struct.pack(">I", len(trk)) + trk, seconds(ticks, div, tempos)


def main():
    out, secs = double(Path(sys.argv[1]).read_bytes())
    Path(sys.argv[2]).write_bytes(out)
    print(f"{secs:.6f}")


if __name__ == "__main__":
    main()
