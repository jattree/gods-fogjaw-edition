#!/usr/bin/env python3
"""Unpack every file on both Gods (ST) disks and convert every Degas picture to PNG.

usage: extract_all.py DISK1.st DISK2.st OUTDIR

OUTDIR/raw/<disk>/<name>       file as stored (whole sectors)
OUTDIR/unpacked/<name>         packed ('c'-prefixed) files expanded, others copied; one copy per name
                               (files present on both disks are checked to be identical)
OUTDIR/png/<name>.png          every .pi1 (320x200, its own palette)
"""
import os, struct, sys
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from unpack_boot import unpack                          # noqa: E402
from extract_levels import godsfs, planar, palette, save_png   # noqa: E402

def main():
    d1, d2, out = sys.argv[1:4]
    seen = {}
    for tag, path in (('d1', d1), ('d2', d2)):
        for name, data in godsfs(open(path, 'rb').read()).items():
            os.makedirs(f'{out}/raw/{tag}', exist_ok=True)
            open(f'{out}/raw/{tag}/{name}', 'wb').write(data)
            if name.startswith('c'):
                data, _ = unpack(data, 0)
                name = name[1:]
            if name in seen:
                if seen[name] != data: print('DIFFERS between disks:', name)
                continue
            seen[name] = data
    os.makedirs(f'{out}/unpacked', exist_ok=True); os.makedirs(f'{out}/png', exist_ok=True)
    for name, data in sorted(seen.items()):
        open(f'{out}/unpacked/{name}', 'wb').write(data)
        if name.endswith('.pi1') and len(data) >= 32034:
            pal = palette(struct.unpack('>16H', data[2:34]))
            save_png(pal[planar(data[34:], 200, 80)], f'{out}/png/{name}.png')
    print(len(seen), 'files;', sum(n.endswith('.pi1') for n in seen), 'pictures')

main()
