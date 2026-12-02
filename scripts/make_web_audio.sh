#!/usr/bin/env bash
# Rebuild the browser audio module with Emscripten, CMake, Ninja, make and pkg-config.
# The static site builder uses the resulting web/audio files directly.
set -euo pipefail
G=$(cd "$(dirname "$0")/.." && pwd)
T=${AUDIO_BUILD_DIR:-"$G/out/web-audio-tools"}
P="$T/prefix"
mkdir -p "$T" "$P"
checkout() {
  local dir=$1 url=$2 rev=$3
  if [[ ! -d "$dir/.git" ]]; then
    git init -q "$dir"
    git -C "$dir" fetch -q --depth 1 "$url" "$rev"
    git -C "$dir" checkout -q --detach FETCH_HEAD
  fi
  [[ $(git -C "$dir" rev-parse HEAD) == "$rev" ]]
}
checkout "$T/gme" https://github.com/libgme/game-music-emu 9e23d10f9fd2a6a2f33b10912dd8dc7153258995
checkout "$T/munt" https://github.com/munt/munt 6e7c01fba7e1d50c8fa705834889fd0eac136075
checkout "$T/ffmpeg" https://github.com/FFmpeg/FFmpeg 946fcce07b6dcd0331c8cc609192aeff5e1924f8
if [[ ! -f "$T/soxr.tar.xz" ]]; then
  curl -fLsS https://deb.debian.org/debian/pool/main/libs/libsoxr/libsoxr_0.1.3.orig.tar.xz -o "$T/soxr.tar.xz"
fi
echo "b111c15fdc8c029989330ff559184198c161100a59312f5dc19ddeb9b5a15889  $T/soxr.tar.xz" | sha256sum -c -
[[ -d "$T/soxr-0.1.3-Source" ]] || tar -xf "$T/soxr.tar.xz" -C "$T"
library() {
  local name=$1 src=$2
  shift 2
  emcmake cmake -G Ninja -S "$src" -B "$T/build-$name" -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_INSTALL_PREFIX="$P" -DCMAKE_POLICY_VERSION_MINIMUM=3.5 "$@"
  cmake --build "$T/build-$name" --target install -j4
}
formats=()
for f in AY GBS GYM HES KSS NSF NSFE SAP VGM; do formats+=("-DUSE_GME_$f=OFF"); done
library gme "$T/gme" -DGME_ZLIB=OFF -DGME_BUILD_SHARED=OFF -DGME_BUILD_EXAMPLES=OFF \
  -DGME_BUILD_TESTING=OFF "${formats[@]}"
library munt "$T/munt/mt32emu" -Dlibmt32emu_SHARED=OFF -Dlibmt32emu_C_INTERFACE=ON \
  -Dlibmt32emu_BUILD_TESTING=OFF
library soxr "$T/soxr-0.1.3-Source" -DBUILD_SHARED_LIBS=OFF -DBUILD_TESTS=OFF -DWITH_OPENMP=OFF \
  -DWITH_LSR_BINDINGS=OFF -DWITH_CR32S=OFF -DWITH_CR64S=OFF
mkdir -p "$T/build-av"
cd "$T/build-av"
export PKG_CONFIG_LIBDIR="$P/lib/pkgconfig"
"$T/ffmpeg/configure" --prefix="$P" --cc=emcc --cxx=em++ --ar=emar --ranlib=emranlib --nm=emnm \
  --extra-cflags="-I$P/include" --extra-ldflags="-L$P/lib" --enable-cross-compile --target-os=none --arch=wasm32 --disable-everything --disable-autodetect \
  --disable-programs --disable-doc --disable-debug --disable-asm --disable-network --disable-pthreads \
  --disable-avdevice --disable-avfilter --disable-swscale --enable-libsoxr --enable-swresample \
  --enable-decoder=flac --enable-demuxer=flac --enable-parser=flac --enable-protocol=file
make -j4 install
cd "$G"
em++ -O3 web/audio/render.cpp -I"$P/include" -L"$P/lib" -lgme -lmt32emu -lavformat -lavcodec \
  -lswresample -lavutil -lsoxr -Wl,--wrap=rand --no-entry -sMODULARIZE -sEXPORT_NAME=createGodsAudio \
  -sENVIRONMENT=worker -sEMULATE_FUNCTION_POINTER_CASTS -sALLOW_MEMORY_GROWTH -sEXPORTED_RUNTIME_METHODS=FS,UTF8ToString \
  -o web/audio/render.js
chmod 644 web/audio/render.wasm
{
  cat <<'NOTICES'
Browser soundtrack renderer, built with Emscripten.
Rebuild instructions and source pins are in scripts/make_web_audio.sh.
The bridge source is web/audio/render.cpp.

Game Music Emu 0.6.5 (SPC), copyright Shay Green and contributors
https://github.com/libgme/game-music-emu/tree/9e23d10f9fd2a6a2f33b10912dd8dc7153258995
Munt libmt32emu, copyright Dean Beeler, Jerome Fisher, Sergey V. Mikayev and contributors
https://github.com/munt/munt/tree/6e7c01fba7e1d50c8fa705834889fd0eac136075
FFmpeg n9.0.2, copyright the FFmpeg developers
https://github.com/FFmpeg/FFmpeg/tree/946fcce07b6dcd0331c8cc609192aeff5e1924f8
SoX Resampler 0.1.3, copyright 2007-18 robs@users.sourceforge.net
https://deb.debian.org/debian/pool/main/libs/libsoxr/libsoxr_0.1.3.orig.tar.xz
NOTICES
  cat "$T/soxr-0.1.3-Source/LICENCE" "$T/munt/mt32emu/COPYING.LESSER.txt" "$T/munt/mt32emu/COPYING.txt"
  emroot=$(dirname "$(realpath "$(command -v emcc)")")
  cat "$emroot/LICENSE" "$emroot/system/lib/libc/musl/COPYRIGHT"
} | sed -e 's/[[:blank:]]*$//' -e '${/^$/d;}' > web/audio/LICENSES.txt
