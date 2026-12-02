#!/usr/bin/env bash
# The patcher page (scripts/make_web.sh) in headless Chromium against this project's originals (scripts/web_check.js):
# every row lists the tested dumps with their MD5s; each row refuses and names a wrong file; zips; the right files tick
# their lines; an ST-only build and a full four-soundtrack build, each gods.zip the reference folder (make_bundle.py, the
# release's way) less what those originals can't give.
#   scripts/web_check.sh [OUTDIR]     needs node with playwright-core (NODE_PATH) and Chromium (CHROMIUM, default
#                                     /usr/bin/chromium); Pyodide comes from cdn.jsdelivr.net
set -euo pipefail
G=$(cd "$(dirname "$0")/.." && pwd)
out=$(realpath -m "${1:-$G/out/web_check}"); rm -rf "$out"; mkdir -p "$out"
Z="$G/out/zip"
(cd "$G/next" && ./make.sh >/dev/null)
python3 -I "$G/scripts/make_bundle.py" "$out/ref" "$Z/Gods (Disk 2 of 2).stx" --intro "$G/out/intro" \
  --sets lapc1="$G/music/dos/out/sets/lapc1" snes="$G/music/console/out/sets/snes" md="$G/music/console/out/sets/md" >/dev/null
"$G/scripts/make_web.sh" "$out/web" >/dev/null
(cd "$Z" && zip -q -j "$out/both.zip" "Gods (Disk 1 of 2).stx" "Gods (Disk 2 of 2).stx")
python3 -I "$G/scripts/stx.py" "$Z/Gods (Disk 2 of 2).stx" --st "$out/d2.st" >/dev/null
(cd "$out" && zip -q st_raw.zip d2.st && rm d2.st)
echo "not a disk" > "$out/notes.txt"
port=$(python3 -I -c "import socket; s = socket.socket(); s.bind(('127.0.0.1', 0)); print(s.getsockname()[1])")
python3 -I -m http.server --bind 127.0.0.1 "$port" -d "$out/web" > "$out/server.log" 2>&1 &
server=$!; trap 'kill $server 2>/dev/null' EXIT
sleep 1
fail=0
node "$G/scripts/web_check.js" "http://127.0.0.1:$port/" "$G" "$out" | grep -v '^   ' || fail=1
python3 -I "$G/scripts/check_web_zip.py" "$out/ref/gods" "$out/build_st.zip" "$out/build_all.zip" || fail=1
[ $fail = 0 ] && echo "web_check: PASS" || { echo "web_check: FAIL"; exit 1; }
