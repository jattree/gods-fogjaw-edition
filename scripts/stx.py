#!/usr/bin/env python3
"""Parse a Pasti .stx Atari ST disk image.

usage: stx.py IMG [--st OUT.st] [--tracks]

--tracks  print one line per track: sector ids, sizes, FDC status, fuzzy bytes, image presence
--st      write a flat .st of sectors 1..N (512 bytes) per track/side, in track order, for
          tracks that read as a normal DOS layout; anything missing is zero-filled and reported
"""
import struct, sys, argparse

def parse(data):
    magic, ver, tool, _, ntracks, rev, _ = struct.unpack('<4sHHHBBI', data[:16])
    assert magic == b'RSY\0', magic
    p, tracks = 16, []
    for _ in range(ntracks):
        rec, nfuzzy, nsec, flags, tlen, tnum, ttype = struct.unpack('<IIHHHBB', data[p:p+16])
        body = data[p+16:p+rec]
        t = dict(track=tnum & 0x7f, side=tnum >> 7, flags=flags, mfm_len=tlen, type=ttype,
                 nfuzzy=nfuzzy, sectors=[], image=None)
        if not flags & 1:
            # no descriptors: nsec plain 512-byte sectors numbered 1..n
            for i in range(nsec):
                t['sectors'].append(dict(id=(tnum & 0x7f, tnum >> 7, i+1, 2), status=0, read_time=0,
                                         bitpos=None, data=body[i*512:(i+1)*512], fuzzy=None))
        else:
            descs = [struct.unpack('<IHHBBBBHBB', body[i*16:(i+1)*16]) for i in range(nsec)]
            q = nsec*16
            fuzzy = body[q:q+nfuzzy]; q += nfuzzy
            area = body[q:]
            if flags & 0x40:
                r = 0
                sync = None
                if flags & 0x80:
                    sync, = struct.unpack('<H', area[0:2]); r = 2
                isz, = struct.unpack('<H', area[r:r+2])
                t['image'] = area[r+2:r+2+isz]
                t['sync'] = sync
            fz = 0
            for off, bitpos, rtime, it, ih, isec, isz, crc, st, _ in descs:
                size = 128 << (isz & 3)
                d = area[off:off+size] if not st & 0x10 else b''   # 0x10 = record not found
                f = None
                if st & 0x80:                                      # fuzzy bits
                    f = fuzzy[fz:fz+size]; fz += size
                t['sectors'].append(dict(id=(it, ih, isec, isz), status=st, read_time=rtime,
                                         bitpos=bitpos, crc=crc, data=d, fuzzy=f))
        tracks.append(t)
        p += rec
    return dict(version=ver, tool=tool, revision=rev, tracks=tracks)

def describe(t):
    secs = []
    for s in t['sectors']:
        it, ih, isec, isz = s['id']
        tag = f"{isec}"
        if isz != 2: tag += f"/{128 << (isz & 3)}"
        if it != t['track'] or ih != t['side']: tag += f"@t{it}h{ih}"
        if s['status']: tag += f"!{s['status']:02x}"
        if s['fuzzy'] is not None: tag += "~"
        if s['read_time'] and abs(s['read_time'] - 16384) > 600: tag += f"t{s['read_time']}"
        secs.append(tag)
    img = f" img={len(t['image'])}" if t['image'] is not None else ''
    return f"T{t['track']:02d}.{t['side']} fl={t['flags']:02x} mfm={t['mfm_len']}{img} fz={t['nfuzzy']} [{' '.join(secs)}]"

def to_st(d, spt=10):
    """Flat .st (sectors 1..spt, 512 bytes, track/side order) from parse(); returns (bytes, missing)."""
    tr = d['tracks']
    maxt = max(t['track'] for t in tr)
    sides = 1 + max(t['side'] for t in tr)
    bytrack = {(t['track'], t['side']): t for t in tr}
    out, missing = bytearray(), []
    for tn in range(maxt + 1):
        for sd in range(sides):
            t = bytrack.get((tn, sd))
            for sn in range(1, spt + 1):
                s = None
                if t:
                    for c in t['sectors']:
                        if c['id'][2] == sn and c['id'][3] == 2 and len(c['data']) == 512 and not c['status'] & 0x18:
                            s = c; break
                if s: out += s['data']
                else: out += bytes(512); missing.append((tn, sd, sn))
    return bytes(out), missing

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('img'); ap.add_argument('--st'); ap.add_argument('--tracks', action='store_true')
    a = ap.parse_args()
    d = parse(open(a.img, 'rb').read())
    tr = d['tracks']
    print(f"version={d['version']} tool={d['tool']} rev={d['revision']} tracks={len(tr)}")
    if a.tracks:
        for t in tr: print(describe(t))
    if a.st:
        out, missing = to_st(d)
        open(a.st, 'wb').write(out)
        print(f"wrote {a.st}: {len(out)} bytes, {len(missing)} sectors missing/bad"
              + (f" e.g. {missing[:8]}" if missing else ''))

if __name__ == "__main__":
    main()
