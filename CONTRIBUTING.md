# Working on the code

Read `next/engine.md` before changing the engine.

## Build and check

```
python3 -I scripts/originals.py /path/to/your/originals     # once: your originals in place (docs/BUILD-AND-CHECKS.md)
cd next && ./make.sh && cd ..                               # assemble
python3 -I next/test.py "out/zip/Gods (Disk 2 of 2).stx"
python3 -I next/test_hero.py "out/zip/Gods (Disk 2 of 2).stx" next/test_hero_trace.tsv
scripts/attract_check.sh
```

All four must pass before a change to the engine is kept. Delete `out/next/test.img` after `test.py`. A change to the
patcher or the conversion scripts must also pass `scripts/patcher_check.sh`. Run Python as `python3 -I`.

## The engine's rules

- **Play as the original.** Each module keeps the original game's behaviour: the same order of work in a pass, the
  same numbers and rules. Where that behaviour is unclear, do the simplest thing that plays right, and say so in a
  comment.
- **The hero's variables.** Never insert variables inside `hero.asm`'s `h_vars` block: `test_hero.py` reads it by
  position.
- **Space.** Memory is tight: check each page's free bytes in `next/build/viewer.lst`. Fixed memory ends at `$BF00`
  (the IM2 table), and `suspend.asm`'s `sus_skip` asserts constrain the fixed-memory layout.
- **Calls between pages.** Fixed code reaches banked code only through a stub in `far.asm`; `make.sh` fails otherwise
  (`check_far.py`). A stub restores MMU3 only: re-map any data window you were reading through after a call.
- **Save and continue.** A new page that holds game state goes in `suspend.asm`'s `sus_pages` and `sus_src`, or a
  continued game loses it. Fixed-memory variables that belong to the machine rather than the game (interrupt state,
  file handles, settings) go in `sus_skip`.
- **Sprite data.** Anything that changes sprite data (a sprite bank, a frame table) must call `spr_flush`, or the
  pattern cache shows stale patterns. Nothing else writes the hardware pattern RAM in play.
- **DMA.** Keep DMA transfers to 128 bytes, with CONTINUE between, so the sample interrupt is never held up long.
- **Palettes and the copper.** Anything that writes a palette in play calls `sky_stop` first, and `sky_pass` and
  `sky_apply` after.
- **The music.** Anything that runs without frames for a while (card reads, long copies) keeps the music ring fed
  (`mus_feed`); the three card-read helpers already do.
- **New files.** Open game files by a path relative to the game's folder (`"data/..."`), never from `/`.
- **The attract demo** depends on the exact game. If a change alters how level 1a plays, `attract_check.sh` fails:
  re-time the moves in `next/attract.txt`.
- **The game's choices**: the 320 x 256 view only (no original framing), 50 Hz by default with 60 Hz at the same game
  speed, and the HUD inside the area a 60 Hz display shows (`docs/DESIGN.md`).

## Tests in the emulator

`scripts/demo_run.sh OUTDIR DEMO.txt FRAME...` builds a test bundle that plays an input script from the level start
and takes a screenshot and a RAM snapshot at each frame given; `next/test.py`'s `run()` shows how to read a snapshot
by symbol. `ASMDEFS="-D..."` adds test defines to `make.sh`; `next/engine.md` lists them.
