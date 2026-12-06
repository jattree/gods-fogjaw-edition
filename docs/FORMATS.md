# The game's files

Everything the game reads at run time is in its `gods` folder on the SD card. `gods.nex` holds only the program; every
other file is converted from your originals by the scripts named below (`scripts/make_bundle.py`'s docstring is the
reference). All multi-byte numbers in these formats are little-endian unless the format says otherwise.

```
gods/gods.nex                    the program
gods/ident.gin, ident.gms        the Fogjaw ident: pictures and sound
gods/picker.gin intro.gin menu.gin options.gin     the soundtrack picker, the intro, the menu, the options screen
gods/data/lev1a.gld ... lev4b.gld                  the levels
gods/data/lev1a.gtb ... lev4b.gtb                  the levels' tables
gods/data/hud.gfx font.gfn smlfnt.gfn              the HUD's graphics, the menu font, the TOP TEN font
gods/data/sprfix.gsp sprlev1-4.gsp sprgrd1-4.gsp sprshop.gsp sprkpr.pat     the sprite banks
gods/data/backscr.gsc shop.gsc payoff.gsc          full screens
gods/data/sfx.gsx sfxfe.gsx                        the sound effects (from Amiga disk 1)
gods/data/attract.gdm                              the attract demo's moves
gods/music/amiga|lapc1|snes|md/*.gms               the soundtracks
gods/gods.cfg, hiscore.dat, suspend.dat            written by the game: settings, high scores, a saved game
```

## gods.nex

A standard NEX file made by `next/build.py` from `next/build/` (the assembled fixed code and the code pages). It holds
none of the original game's data: the game loads levels, graphics and sound from the files below while it runs. At
start it looks for `data/lev1a.gld` beside itself (the folder the Browser started it in), then in `/gods`; with
neither, it shows a message and stops (`next/folder.asm`).

## Levels: levWP.gld and levWP.gtb

One pair per level (W the world 1-4, P the part a or b), from ST disk 2 (`scripts/make_bundle.py`, `next/build.py`).

`.gld`: "GL", version 1, the world, the part (0 a, 1 b), the block count, 10 zero bytes, the 16-colour palette (32
bytes, NR `$44` pairs), then the map (8 KB, 128 x 64 block numbers, loaded to page 26), the collision layer (8 KB,
page 27) and the blocks (512 bytes each from block 0, page 28 on), exactly as the engine maps them
(`next/engine.md`, "Memory").

`.gtb`: the level's tables, raw: the ST's trigger, wave, switch, teleport, trapdoor and moving-block tables, the item
placements, messages and event records, the objects and the weapons, each loaded to its page (`next/engine.md` lists
which page holds which table, and the ST data is big-endian there: words high byte first).

## Graphics

- `hud.gfx`: the HUD's pieces (helmets, the energy jar and its ripple frames, the score panel and digits, the
  inventory slots, the message font), made by `scripts/hud.py`, loaded to page 9.
- `spr*.gsp`: sprite banks made by `scripts/sprites.py`: `sprfix` the fixed frames (the hero, items, shots, effects),
  `sprlevN` world N's monsters, `sprgrdN` world N's guardian, `sprshop` the shop's group. Frames are the game's global
  frame numbers (`next/engine.md`, "Sprites"). `sprkpr.pat` is the walking shopkeeper's 96 raw patterns.
- `font.gfn`: the menu font, from the game's own font picture; `smlfnt.gfn`: the TOP TEN font.
- `.gsc`, full screens (the menu backdrop, the shop, the ending's picture): "GC", version 1, the colour count n
  (16-32), the palette (n x 2 bytes, NR `$44` pairs), padded to 128 bytes; then 320 x 256 colour numbers, column-major
  (256 bytes a column, as Layer 2's 320 mode), the ST's 320 x 200 picture from line 28. Entries 16 and up hold a
  raster's colours (the shop's sky).

## The intro, menu, picker and options screens: .gin

Made from ST disk 1 by `scripts/frontend.py`, encoded by `scripts/intro_frames.py` and packed by
`scripts/intro_pack.py`; played by `next/intro.asm`. The Next shows keyframes from two Layer 2 buffers in turn (pixels
are colour numbers 0-15; buffer 0 uses palette entries 0-15 and buffer 1 entries 16-31, so a flip changes picture and
colours together). Keyframe k is built in the hidden buffer while k-1 shows, either over what that buffer holds
(keyframe k-2) or over a copy of the shown one, whichever moves fewer bytes; then only the changed column spans are
written. A palette stream gives each 50 Hz ST frame's colour changes; at 60 Hz five ST frames play per six.

File: "GN", version 2, keys (u16), frames (u16), palette stream length (u32), loop frame (u16, `$FFFF` none), loop key
(u16), loop palette offset (u32), loop data offset (u32), arrows block length (u16, 0 none); then the palette stream
(per frame: n (0-16), then n x (entry 0-15, RRRGGGBB, 0000000B); n = 16 on a keyframe's first frame), the key table
(keys x (first frame u16, base u8: 0 the same buffer, 1 a copy, chunks u8)), the arrows block (the menu and picker:
per option, the column spans that erase and draw its arrows), and the chunks (u16 length, then spans: column u16,
first line u8, count u8 (0 = 256), the bytes; each chunk at most 8 KB).

`ident.gin` is the same format, made from `brand/ident-sound.mp4` by `scripts/ident.py`; `ident.gms` is its sound.

## Sound

- `.gms`, a streamed soundtrack track (`scripts/gms.py`; played by `next/sdstream.asm` and `next/music.asm`): "GM",
  version 1, 0, the loop start (u32, a byte offset in the file including this 8-byte header), then 8-bit unsigned mono
  samples at 15,625 Hz. A jingle has loop start = file size. Each set's folder holds one file per role (`title`,
  `menu`, `world1` to `world4`, `shop`, `boss`, and per set some of `levelend`, `worldend`, `complete`, `gameover`,
  `hiscore`, `start`, `jingle`, `logo1`, `logo2`). The game lists a set when its `title.gms` is there; a missing role
  plays from the Roland set.
- `sfx.gsx`, the effects, loaded to pages 63-70 (`scripts/sfx_pack.py`): page 0 holds 128 x (variant count, first
  entry) by the game's effect number, then entries of 5 bytes (page, offset word in the page, length word); the samples,
  signed, from page 1 on, never crossing a page. `sfxfe.gsx` holds the menus' two effects.

## attract.gdm

The attract demo's input: `next/attract.txt` as (passes, keys) byte pairs, then 0, 0 (`next/attract.asm`). Its moves
depend on the exact game: `scripts/attract_check.sh` checks it still plays to the same state.

## Written by the game

- `gods.cfg`: the settings (soundtrack, effects, refresh, border flash, smooth movement, volumes, cheats, keys), `next/options.asm`.
- `hiscore.dat`: the high score table and the known passwords, in the ST's own layout (`next/front2.asm`).
- `suspend.dat`: a saved game: fixed memory and the pages that hold game state, each XORed with the page as loaded
  and packed, with the build's id; it loads only in the build that wrote it (`next/suspend.asm`, `next/engine.md`).
