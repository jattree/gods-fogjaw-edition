#!/usr/bin/env python3
"""List / extract files from a Gods (ST) disk's own filesystem.

usage: godsfs.py DISK.st [OUTDIR]

The game reads LSN 22-26 (5 sectors) before every load. Layout, found from the FDC trace and the data:
  6 bytes   disk id ("godsd1" / "godsd2")
  6 x u16   header (meaning not yet known)
  n x (u16 start_lsn, u16 sector_count)   terminated by (0, 0)
  n x (u8 len, name bytes incl. NUL)      same order as the extents
LSN = track*20 + side*10 + sector-1. File sizes are whole sectors (true length is inside packed files).
"""
import os, struct, sys

def listing(img):
    d = img[22*512:27*512]
    disk = d[:6].decode('latin1')
    hdr = struct.unpack('>6H', d[6:18])
    p, ext = 18, []
    while True:
        s, n = struct.unpack('>HH', d[p:p+4]); p += 4
        if s == 0 and n == 0: break
        ext.append((s, n))
    names = []
    while len(names) < len(ext):
        ln = d[p]; names.append(d[p+1:p+ln].split(b'\0')[0].decode('latin1')); p += 1 + ln
    return disk, hdr, list(zip(names, ext))

def main():
    img = open(sys.argv[1], 'rb').read()
    out = sys.argv[2] if len(sys.argv) > 2 else None
    disk, hdr, files = listing(img)
    print(disk, 'header', ' '.join(f'{h:04x}' for h in hdr), f'{len(files)} files')
    for name, (s, n) in files:
        data = img[s*512:(s+n)*512]
        tag = data[:4].hex()
        print(f'  {name:16s} LSN {s:4d} +{n:3d}  {n*512:7d} bytes  starts {tag}')
        if out:
            os.makedirs(out, exist_ok=True)
            open(os.path.join(out, name), 'wb').write(data)

main()
