#!/usr/bin/env bash
# The kit: the game's folder with only this repository's own files, made without any original. The patcher fills it in.
#   scripts/make_kit.sh [OUTDIR]     -> OUTDIR/gods: gods.nex, ident.gin, ident.gms, data/attract.gdm (default out/kit)
# Then: python3 -I scripts/patcher.py YOUR_ORIGINALS... --gods OUTDIR/gods, and copy OUTDIR/gods to the SD card (anywhere).
set -euo pipefail
G=$(cd "$(dirname "$0")/.." && pwd)
out=$(realpath -m "${1:-$G/out/kit}")
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
(cd "$G/next" && ./make.sh >/dev/null)
rm -rf "$out"; mkdir -p "$out/gods/data"
python3 -I - "$G" "$out/gods" <<'PY'
import sys
from pathlib import Path
G, out = Path(sys.argv[1]), Path(sys.argv[2])
sys.path.insert(0, str(G / "next"))
sys.path.insert(0, str(G / "scripts"))
import build                                             # noqa: E402
from make_bundle import demo_script                      # noqa: E402
(out / "gods.nex").write_bytes(build.nex(build.code_banks(), pc=0x8000, sp=0x5B00))     # the code, as make_bundle.py
(out / "data" / "attract.gdm").write_bytes(bytes(demo_script(G / "next" / "attract.txt")) + b"\0\0")
PY
python3 -I "$G/scripts/ident.py" "$G/brand/ident-sound.mp4" "$tmp" >/dev/null      # the Fogjaw ident (ffmpeg)
python3 -I "$G/scripts/intro_pack.py" "$tmp/ident.gmi" "$out/gods/ident.gin" >/dev/null
cp "$tmp/ident.gms" "$out/gods/"
echo "kit: $out/gods ($(du -sh "$out/gods" | cut -f1))"
