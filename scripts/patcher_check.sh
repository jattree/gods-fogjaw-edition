#!/usr/bin/env bash
# The patcher against the bundle make_bundle.py makes from the same originals (the release's way). Each run starts
# from the folder we would ship (make_kit.sh: gods.nex, the Fogjaw ident, data/attract.gdm) and patches it from the
# originals given a different way; the result must be the release folder byte for byte, less what that run's
# originals can't give (the picker then lists only the soundtracks made: it differs, and is checked by hash in all).
# The originals are where scripts/originals.py puts them.
#   scripts/patcher_check.sh [OUTDIR]       (about 5 minutes: the "all" run renders the Roland set through Munt)
set -euo pipefail
G=$(cd "$(dirname "$0")/.." && pwd)
out=$(realpath -m "${1:-$G/out/patcher_check}"); rm -rf "$out"; mkdir -p "$out/src"
Z="$G/out/zip"
AM="$G/music/amiga/target"
(cd "$G/next" && ./make.sh >/dev/null)
python3 -I "$G/scripts/make_bundle.py" "$out/ref" "$Z/Gods (Disk 2 of 2).stx" --intro "$G/out/intro" \
  --sets lapc1="$G/music/dos/out/sets/lapc1" snes="$G/music/console/out/sets/snes" md="$G/music/console/out/sets/md" \
  >/dev/null
rm "$out/ref/gods/data/hero.gfr"                                     # (test builds only)
"$G/scripts/make_kit.sh" "$out/kit" >/dev/null
fail=0
run() {   # NAME "EXCLUDED PATHS" PATCHER ARGS...: the folder must be the reference less the excluded paths
  local name=$1 excl=$2; shift 2
  mkdir -p "$out/$name"; cp -r "$out/kit/gods" "$out/$name/"
  if python3 -I "$G/scripts/patcher.py" "$@" --gods "$out/$name/gods" > "$out/$name/log.txt" 2>&1; then
    mkdir -p "$out/$name/want" "$out/$name/got"; cp -r "$out/ref/gods" "$out/$name/want/"
    cp -r "$out/$name/gods" "$out/$name/got/"                         # (the patched folder stays whole)
    for p in $excl; do rm -rf "$out/$name/want/gods/$p" "$out/$name/got/gods/$p"; done
    if diff -rq "$out/$name/want/gods" "$out/$name/got/gods" > "$out/$name/diff.txt"; then
      echo "$name: $(find "$out/$name/gods" -type f | wc -l) files, the release folder exactly${excl:+ (less: $excl)}"
    else
      echo "$name: differs from the release folder"; sed 's/^/  /' "$out/$name/diff.txt"; fail=1
    fi
    grep -h "soundtracks in the game" "$out/$name/log.txt" | sed 's/^/  /'
  else
    echo "$name: patcher failed"; sed 's/^/  /' "$out/$name/log.txt"; fail=1
  fi
}
stops() {  # NAME PATCHER ARGS...: the patcher must stop
  local name=$1; shift
  mkdir -p "$out/$name"; cp -r "$out/kit/gods" "$out/$name/"
  if python3 -I "$G/scripts/patcher.py" "$@" --gods "$out/$name/gods" > "$out/$name/log.txt" 2>&1; then
    echo "$name: should have stopped"; fail=1
  else
    echo "$name: stopped ($(tail -1 "$out/$name/log.txt"))"
  fi
}
# everything: the .stx disks, the Amiga .ipf, the DOS floppy image, every Roland ROM, the SPCs, the FLACs
run all "" "$Z" "$AM/Gods (Europe) (Disk 1).ipf" "$G/music/dos/target" "$G/music/dos/out/munt/roms" \
  "$G/music/console/target/snes" "$G/music/console/target/md"
# the ST disks alone: no effects, no soundtracks
run st "data/sfx.gsx data/sfxfe.gsx music picker.gin" "$Z"
# raw .st and Amiga disk 1 as an ADF, renamed, in one zip; no music rendering
python3 -I "$G/scripts/stx.py" "$Z/Gods (Disk 1 of 2).stx" --st "$out/src/a.st" >/dev/null
python3 -I "$G/scripts/stx.py" "$Z/Gods (Disk 2 of 2).stx" --st "$out/src/b.st" >/dev/null
python3 -I -c "import sys; sys.path.insert(0, sys.argv[1]); import amiga; d = open(sys.argv[2], 'rb').read()
open(sys.argv[3], 'wb').write(amiga.ipf_image(d) if d[:4] == b'CAPS' else d)" "$G/scripts" "$AM/Gods (Europe) (Disk 1).ipf" "$out/src/w.bin"
(cd "$out/src" && cp a.st x.bin && cp b.st y.bin && zip -q z.zip x.bin w.bin y.bin && rm x.bin y.bin w.bin)
run zip "music/lapc1 music/snes music/md picker.gin" "$out/src/z.zip" "$G/music/console/target/snes" --no-music
stops "disk 2 alone" "$Z/Gods (Disk 2 of 2).stx"
am2=$(ls "$AM"/*"Disk 2"* 2>/dev/null | head -1 || true)               # (an Amiga disk 2, if you have one)
if [ -n "$am2" ]; then stops "Amiga disk 2 for ST disk 2" "$Z/Gods (Disk 1 of 2).stx" "$am2"
else echo "Amiga disk 2 for ST disk 2: not run (no Amiga disk 2 in $AM)"; fi
[ $fail = 0 ] && echo PASS || { echo FAIL; exit 1; }
