#!/usr/bin/env bash
# The release: out/release/gods-fogjaw-edition-N/ (the gods/ SD folder from bundle.sh, README, CHANGELOG,
# BUILDING) and a zip of it. N = the release number (default 1). Runs bundle.sh first (all four soundtracks).
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
cd "$here"
n=${1:-1}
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
