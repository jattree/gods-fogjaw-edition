#!/usr/bin/env python3
"""Put your own copies of Gods where this repository's build scripts read them, and make what the build needs from them.

  python3 -I scripts/originals.py SOURCE... [--no-music]

SOURCE: files or folders holding your originals (zips are opened). Each file is recognised by its contents, with the
patcher's own tests (patcher.identify, soundtracks.Found), so names don't matter. It writes:

  out/zip/Gods (Disk 1 of 2).stx, out/zip/Gods (Disk 2 of 2).stx     the ST disks (.stx or raw .st, as given)
  music/amiga/target/Gods (Europe) (Disk 1).ipf                       Amiga disk 1 (.ipf, .adf or Disk.1, as given)
  music/dos/target/disk01.img or music/dos/target/files/P*.RL         the DOS game's music banks
  music/dos/out/munt/roms/                                            the CM-32L ROMs
  music/console/target/snes/*.spc, music/console/target/md/*.flac     the SNES and Mega Drive music files
  out/intro/                                                          the intro, menu, picker and options screens
                                                                      (frontend.py, from ST disk 1) and the Fogjaw
                                                                      ident (ident.py, intro_pack.py, from brand/)
  music/dos/out/sets/lapc1, music/console/out/sets/snes, .../md       the soundtracks bundle.sh reads (soundtracks.py:
                                                                      the patcher's own functions; --no-music skips)

Then scripts/bundle.sh, scripts/make_release.sh, scripts/make_kit.sh and the checks run as release/BUILDING.md says.
"""
import argparse
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
G = HERE.parent
sys.path.insert(0, str(G / "next"))
sys.path.insert(0, str(HERE))
import frontend  # noqa: E402
import patcher  # noqa: E402
import picker_make  # noqa: E402
import soundtracks  # noqa: E402

ROLE_NAME = {"control": "cm32l_control.rom", "pcm_l": "pcm_l.rom", "pcm_h": "pcm_h.rom"}


def put(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(data)
    print(f"  {path.relative_to(G)} ({len(data)} bytes)")


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    ap.add_argument("sources", nargs="+")
    ap.add_argument("--no-music", action="store_true", help="leave out the Roland, SNES and Mega Drive soundtracks")
    a = ap.parse_args()
    found, music = {}, soundtracks.Found()
    for label, data in patcher.candidates(a.sources):
        kind = patcher.identify(data)
        if kind and kind not in found:
            found[kind] = data
        elif not kind:
            music.add(label, data)
    if "st1" not in found or "st2" not in found:
        sys.exit("not found: the ST disks 1 and 2 (everything else needs them)")
    print("originals:")
    put(G / "out/zip/Gods (Disk 1 of 2).stx", found["st1"])
    put(G / "out/zip/Gods (Disk 2 of 2).stx", found["st2"])
    if "am1" in found:
        put(G / "music/amiga/target/Gods (Europe) (Disk 1).ipf", found["am1"])
    for bank, data in music.rl.items():
        put(G / "music/dos/target/files" / f"P{bank}.RL", data)
    for role, data in music.roms.items():
        put(G / "music/dos/out/munt/roms" / ROLE_NAME[role], data)
    for num, data in music.spc.items():
        put(G / "music/console/target/snes" / f"{num}.spc", data)
    for num, data in music.flac.items():
        put(G / "music/console/target/md" / f"{num}.flac", data)

    sets, why = ({}, {}) if a.no_music else soundtracks.build(music)
    dirs = {"lapc1": "music/dos/out/sets/lapc1", "snes": "music/console/out/sets/snes", "md": "music/console/out/sets/md"}
    for name, tracks in sets.items():
        for role, data in tracks.items():
            put(G / dirs[name] / f"{role}.gms", data)
    for name, w in why.items():
        print(f"not made: the {name} soundtrack ({w})")

    installed = [d for d in picker_make.SET_DIRS if (d == "amiga" and "am1" in found) or d in sets]
    intro = G / "out/intro"
    intro.mkdir(parents=True, exist_ok=True)
    print("the intro, menu, picker and options screens from ST disk 1...")
    for f in frontend.make(found["st1"], intro, installed):
        print(f"  {f.relative_to(G)}")
    print("the Fogjaw ident...")
    subprocess.run([sys.executable, "-I", str(HERE / "ident.py"), str(G / "brand/ident-sound.mp4"), str(intro)], check=True,
                   stdout=subprocess.DEVNULL)
    subprocess.run([sys.executable, "-I", str(HERE / "intro_pack.py"), str(intro / "ident.gmi"), str(intro / "ident.gin")],
                   check=True, stdout=subprocess.DEVNULL)
    print("  out/intro/ident.gin, out/intro/ident.gms")


if __name__ == "__main__":
    main()
