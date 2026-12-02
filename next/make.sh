#!/usr/bin/env bash
# Assemble the viewer (sjasmplus, Z80N), failing on any error. ASMDEFS="-DNAME ..." adds test defines.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
cd "$here"
mkdir -p build
sjasmplus --zxnext --nologo --msg=war ${ASMDEFS:-} --lst=build/viewer.lst --sym=build/viewer.sym viewer.asm
# sjasmplus can write the binary even after an error, so check the listing too.
if grep -q -i "error:" build/viewer.lst; then
  grep -i -n "error:" build/viewer.lst | head; echo "make.sh: assembly failed" >&2; exit 1
fi
python3 -I check_far.py || { echo "make.sh: fixed code calls banked code directly" >&2; exit 1; }
# The build id for suspend.asm's saves (a save holds code pages, so only the build that wrote it may load it): a
# hash of the assembled code, patched into page80.bin's sus_build.
python3 -I - <<'PY'
import hashlib, re
from pathlib import Path
b = Path("build")
sym = {m[1]: int(m[2], 16) for m in re.finditer(r"^(\S+): EQU 0x([0-9A-F]+)", (b / "viewer.sym").read_text(), re.M)}
h = hashlib.sha1()
for f in [b / "viewer.bin"] + sorted(b.glob("page*.bin")):
    h.update(f.name.encode() + f.read_bytes())
p = b / "page80.bin"
d = bytearray(p.read_bytes())
o = sym["sus_build"] - 0x6000
assert d[o:o + 4] == bytes(4)
d[o:o + 4] = h.digest()[:4]
p.write_bytes(bytes(d))
PY
