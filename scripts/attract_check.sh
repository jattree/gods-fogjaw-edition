#!/usr/bin/env bash
# Check the attract demo's script (next/attract.txt) still plays as recorded: a dev bundle runs it from the level
# start (scripts/demo_run.sh, the same start as the attract: new game, level 1a, rnd_seed $1234) and the state after
# its last pass is compared with what it was when it was recorded. The level runs on its own clock, so any engine
# change to the hero, monsters, items or events can shift it; then re-time the script.
#   scripts/attract_check.sh [OUTDIR]          (CFG=gods.cfg as demo_run.sh, e.g. 60 Hz: the result must not change)
set -euo pipefail
G=$(cd "$(dirname "$0")/.." && pwd)
out=${1:-$G/out/attract_check}
rm -rf "$out"
nice -n 19 "$G/scripts/demo_run.sh" "$out" "$G/next/attract.txt" 4800 >/dev/null 2>&1 || true
python3 -I - "$out/s4800.nex" "$G/next/build/viewer.sym" <<'PY'
import re, sys
from pathlib import Path
data = Path(sys.argv[1]).read_bytes()
order = [5, 2, 0, 1, 3, 4] + list(range(6, 112))
present, pos, pages = data[18:130], 512, {}
for b in order:
    if present[b]:
        pages[2 * b], pages[2 * b + 1] = data[pos:pos + 0x2000], data[pos + 0x2000:pos + 0x4000]
        pos += 0x4000
sym = {m[1]: int(m[2], 16) for m in re.finditer(r"^(\S+): EQU 0x([0-9A-F]+)", Path(sys.argv[2]).read_text(), re.M)}
byte = lambda a: pages[a >> 13][a & 0x1FFF]
word = lambda a: byte(a) | byte(a + 1) << 8
got = dict(x=word(sym["h_x"]), y=word(sym["h_y"]), energy=byte(sym["g_energy"]), lives=byte(sym["g_lives"]),
           score=word(sym["g_score"]), gold=word(sym["g_gold"]), script_left=byte(sym["demoflag"]))
want = dict(x=268, y=784, energy=10, lives=2, score=1286, gold=700, script_left=0)
print("after the script:", got)
print("PASS" if got == want else f"FAIL (recorded: {want})")
sys.exit(got != want)
PY
