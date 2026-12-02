#!/usr/bin/env bash
# Rebuild the code and the whole bundle (out/bundle), then an SD image for JNEXT ($1). NOMUSIC=1: no soundtracks;
# DEMO=file: a test build that plays that input script from the level start (make_bundle.py --demo).
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
cd "$here"
next/make.sh
if [ -n "${NOMUSIC:-}" ]; then sets=(); else
  sets=(lapc1=music/dos/out/sets/lapc1 snes=music/console/out/sets/snes md=music/console/out/sets/md); fi
python3 -I scripts/make_bundle.py out/bundle "out/zip/Gods (Disk 2 of 2).stx" --sets "${sets[@]}" --intro out/intro \
  ${DEMO:+--demo "$DEMO"}                # (the effects and soundtrack 1: --amiga, by default music/amiga/target's .ipf)
if [ -n "${1:-}" ]; then
  python3 -I scripts/make_sd.py ~/.jnext/sdcard/cspect-next-1gb-fixed.img "$1" --bundle out/bundle >/dev/null
  echo "SD image: $1"
fi
