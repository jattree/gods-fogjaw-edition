#!/usr/bin/env bash
# The patcher as a web page: web/index.html and web/worker.js (Pyodide runs scripts/patcher.py in the browser on the
# player's files; nothing is uploaded) plus app.zip: the scripts it imports, in the repository's layout, and the kit
# (make_kit.sh: gods.nex, the Fogjaw ident, data/attract.gdm). No game data. Serve OUTDIR with any static web server.
#   scripts/make_web.sh [OUTDIR]       (default out/web)
set -euo pipefail
G=$(cd "$(dirname "$0")/.." && pwd)
out=$(realpath -m "${1:-$G/out/web}")
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
"$G/scripts/make_kit.sh" "$tmp/kit" >/dev/null
cd "$G"
files=(web/browser_audio.py web/audio_checksums.json scripts/{patcher,sources,amiga,soundtracks,frontend,picker_make,make_bundle,sfx_pack,sprites,hud,intro_credits,intro_pack}.py
       scripts/{intro_pics,intro_frames,stx,unpack_boot,extract_levels,gms}.py scripts/frontend_recipe.json next/build.py
       scripts/sfx_table.tsv music/amiga/scripts/sfx/{amsfx,export,render}.py music/amiga/scripts/sfx/names.json
       music/dos/scripts/{blast,rl_bank,midi_double,render_roland}.py
       music/console/scripts/{spc_render,cut_snes,cut_md,pack_md,loopcut}.py)
rm -rf "$out"; mkdir -p "$out"
zip -q -X "$out/app.zip" "${files[@]}"
(cd "$tmp" && zip -q -X -r "$out/app.zip" kit)
mkdir -p "$out/audio"
cp web/audio/{render.js,render.wasm,LICENSES.txt} "$out/audio/"
zip -q -X "$out/audio/source.zip" web/audio/render.cpp scripts/make_web_audio.sh
cp -R web/art web/fonts "$out/"
cp web/index.html web/patcher.css web/worker.js "$out/"
python3 -I scripts/sources.py --known-json "$out/known.json"      # (what each row looks for: the tested dumps)
echo "web: $out ($(du -sh "$out" | cut -f1)); try it: python3 -m http.server -d $out 8000"
