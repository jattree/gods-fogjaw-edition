# Building from source and the checks

From the [README](../README.md). The quick way to a playable folder is its [Quick start](../README.md#quick-start-from-a-clone-to-the-card); this is the full build, step by step.

`release/BUILDING.md` has every step in detail. The full build makes the same folder as the patcher, step by step, and
is what the checks run against.

```
python3 -I scripts/originals.py /path/to/your/originals
scripts/bundle.sh
scripts/make_release.sh 2
```

1. **`scripts/originals.py`** reads your originals (recognised by content) and writes them where the build reads them:
   `out/zip/` (the ST disks), `music/amiga/target/` (Amiga disk 1), `music/dos/target/files/` and
   `music/dos/out/munt/roms/` (the DOS music banks and the ROMs), `music/console/target/snes|md/`. It then makes the
   intro, menu, picker and options screens from ST disk 1 (`out/intro/`, by `scripts/frontend.py`), the Fogjaw ident
   from `brand/ident-sound.mp4` (`scripts/ident.py`, `scripts/intro_pack.py`), and the soundtracks
   (`music/dos/out/sets/lapc1/`, `music/console/out/sets/snes/` and `md/`, by `scripts/soundtracks.py`).
   About 3 minutes with every original.
2. **`next/make.sh`** assembles `next/viewer.asm` and its modules with sjasmplus into `next/build/` (`viewer.bin`,
   the code pages `page*.bin`, the listing `viewer.lst` and symbols `viewer.sym`), fails on any error, and refuses
   fixed code that calls banked code directly (`check_far.py`).
3. **`scripts/make_bundle.py`** (run by `bundle.sh`) builds `out/bundle/gods/`: `gods.nex` from `next/build/` (code
   only, `next/build.py`), the level, sprite, HUD, font and screen files from ST disk 2 (`data/`), the sound effects
   and the Amiga title song from Amiga disk 1 (`scripts/amiga.py`, `scripts/sfx_pack.py`), and copies in the screens
   and soundtracks made in step 1. `docs/FORMATS.md` describes every file.
4. **`scripts/make_release.sh N`** runs `bundle.sh` and lays out `out/release/gods-fogjaw-edition-N/`: the `gods`
   folder (less the test build's `hero.gfr`), `README.md`, `CHANGELOG.md`, `BUILDING.md` and a `SHA256SUMS`, and a
   zip of it. With every original it is 81 files, about 117 MB.
5. **`scripts/make_kit.sh`** makes `out/kit/gods` from this repository alone, with none of the original's data ([README, Quick start](../README.md#quick-start-from-a-clone-to-the-card)).

## The checks

```
cd next && ./make.sh && cd ..
python3 -I next/test.py "out/zip/Gods (Disk 2 of 2).stx"
python3 -I next/test_hero.py "out/zip/Gods (Disk 2 of 2).stx" next/test_hero_trace.tsv
scripts/attract_check.sh
scripts/patcher_check.sh
```

| Check | What it proves | Time |
|---|---|---|
| `next/make.sh` | the game assembles with no errors, and fixed code reaches banked code only through its stubs | seconds |
| `next/test.py` | the scrolling playfield, at nine points of a tour of level 1a in JNEXT, matches a PC render of the same level from the disk, pixel for pixel (also `--hz60`) | about 6 minutes |
| `next/test_hero.py` | the hero's position, state and counters match a recording of the original game, pass for pass, over 1500 updates (`next/test_hero_trace.tsv`, recorded in the Hatari emulator under a fixed input script) | seconds |
| `scripts/attract_check.sh` | the attract demo's input script still plays to the same state (position, energy, lives, score, gold) | about 1.5 minutes |
| `scripts/patcher_check.sh` | the patcher, from the kit, makes the full build's folder exactly; from the ST disks alone and from renamed raw images in a zip, that folder less what those originals can't give; ST disk 2 alone stops with a message | about 5 minutes |

`test.py` leaves an SD image at `out/next/test.img`; delete it afterwards. The first four must pass before a change to
the engine is kept (`CONTRIBUTING.md`).
