#!/usr/bin/env bash
# Test runs on JNEXT: a --dev bundle (no front end, straight into the start level) playing a demo script, with a
# screenshot and a RAM snapshot (read it by symbol: next/test.py run()) at each frame given. The runs go in parallel.
#
#   scripts/demo_run.sh OUTDIR DEMO.txt FRAME...
#
# DEMO.txt: 'passes keys' lines, keys from U D L R F (make_bundle.py --demo). CFG=gods.cfg starts another level (8
# bytes: soundtrack, sfx, refresh, border flash off, energy, lives, weapons cheats, start level 0-7 = 1a, 1b, 2a ...).
# JARGS="..." adds JNEXT arguments (e.g. --delayed-keypress-frames N key). The level is up by about frame 500.
set -e
G=$(cd "$(dirname "$0")/.." && pwd)
JNEXT=${JNEXT:-jnext}
out=$1; demo=$2; shift 2
mkdir -p "$out"; rm -rf "$out/bundle"
(cd "$G/next" && ./make.sh >/dev/null)
python3 -I "$G/scripts/make_bundle.py" "$out/bundle" "$G/out/zip/Gods (Disk 2 of 2).stx" --dev --demo "$demo" --sets --intro "$G/out/intro" >/dev/null
[ -n "${CFG:-}" ] && cp "$CFG" "$out/bundle/gods/gods.cfg"
python3 -I "$G/scripts/make_sd.py" "$HOME/.jnext/sdcard/cspect-next-1gb-fixed.img" "$out/base.img" --bundle "$out/bundle" >/dev/null
for f in "$@"; do
  cp --sparse=always "$out/base.img" "$out/r$f.img"
  ( timeout 900 "$JNEXT" --headless --silent --sdcard "$out/r$f.img" ${JARGS:-} \
      --delayed-screenshot "$out/s$f.png" --delayed-screenshot-frames "$f" \
      --delayed-snapshot "$out/s$f.nex" --delayed-snapshot-frames "$f" \
      --delayed-automatic-exit-frames $((f + 3)) > "$out/r$f.log" 2>&1
    rm -f "$out/r$f.img" ) &
done
wait
rm -f "$out/base.img"
