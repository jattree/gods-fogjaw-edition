#!/usr/bin/env python3
"""make.sh check: fixed code ($8000-$BFFF) must reach banked code ($6000-$7FFF, MMU3) only through far.asm's stubs."""
import re
import sys
from pathlib import Path

here = Path(__file__).resolve().parent
sym = {m[1]: int(m[2], 16) for m in re.finditer(r'^(\w+): EQU 0x([0-9A-F]+)', (here / "build/viewer.sym").read_text(), re.M)}
banked = {n for n, a in sym.items() if 0x6000 <= a < 0x8000 and "." not in n and not n.isupper()}
src = (here / "viewer.asm").read_text()                          # fixed code: viewer.asm and what it includes before
fixed = ["viewer.asm"] + re.findall(r'^\s+INCLUDE "([^"]+)"', src[:src.index("MMU 3,")], re.M)  # the first page
for f in list(fixed[1:]):                                                       # and what those include
    fixed += re.findall(r'^\s+INCLUDE "([^"]+)"', (here / f).read_text(), re.M)
bad = []
word = re.compile(r"[A-Za-z_][A-Za-z0-9_.]*")
for f in fixed:
    for i, line in enumerate((here / f).read_text().splitlines(), 1):
        code = line.split(";")[0]
        if f == "far.asm" and code.strip().startswith("dw "):
            continue                                            # a stub's target
        names = set(word.findall(code)) & banked
        label = code.strip().split(":")[0] if ":" in code else None
        for n in sorted(names - {label}):
            bad.append(f"{f}:{i}: {code.strip()}  ({n} is in a banked page; call it through a far.asm stub)")
print("\n".join(bad))
sys.exit(1 if bad else 0)
