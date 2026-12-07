#!/usr/bin/env bash
# The release: out/release/gods-fogjaw-edition-N/ (the gods/ SD folder from bundle.sh, README, CHANGELOG,
# BUILDING) and a zip of it. N = the release's name (default: next/version.asm's VER_FULL). Runs bundle.sh first
# (all four soundtracks).
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
cd "$here"
n=${1:-$(sed -n 's/^[[:blank:]]*DEFINE[[:blank:]]\{1,\}VER_FULL[[:blank:]]\{1,\}"\([^"]*\)".*/\1/p' \
  next/version.asm)}
case "$n" in ""|*[!A-Za-z0-9._-]*)
  echo "make_release: the release's name is '$n': none, or not of letters, digits, '.', '_' and '-'" >&2; exit 1;;
esac
scripts/bundle.sh
name=gods-fogjaw-edition-$n
rel=out/release/$name
rm -rf "$rel" "out/release/$name.zip"
mkdir -p "$rel"
cp -r out/bundle/gods "$rel/"
rm -f "$rel/gods/gods.cfg" "$rel/gods/data/hero.gfr"     # (no saved settings; hero.gfr is for test builds)
cp release/README.md release/CHANGELOG.md "$rel/"
[ -f release/BUILDING.md ] && cp release/BUILDING.md "$rel/"
(cd "$rel" && find gods -type f -print0 | sort -z | xargs -0 sha256sum > SHA256SUMS)
(cd out/release && zip -qr "$name.zip" "$name")
du -sh "$rel" "out/release/$name.zip"
