<p align="center">
  <img src="assets/readme/hero.svg" width="100%" alt="Gods - Fogjaw Edition. The Bitmap Brothers' 1991 platform game, rebuilt in new Z80N code for the ZX Spectrum Next, and more than a port, with your own disks supplying the levels. The original 16-bit game's 320 x 200 view is drawn beside the Next's taller 320 x 256 view.">
</p>

<p align="center"><a href="https://ko-fi.com/jonoverdoesit"><img src="https://img.shields.io/badge/Support%20JonOverDoesIt-Ko--fi-FF5E5B?logo=kofi&logoColor=white" alt="Support JonOverDoesIt on Ko-fi"></a></p>

<p align="center">
  <a href="#quick-start-from-a-clone-to-the-card"><b>Quick start</b></a>
  &nbsp;·&nbsp; <a href="#what-you-need">What you need</a>
  &nbsp;·&nbsp; <a href="#playing">Playing</a>
  &nbsp;·&nbsp; <a href="#known-issues-and-limits">Known issues</a>
  &nbsp;·&nbsp; <a href="#troubleshooting">Troubleshooting</a>
  &nbsp;·&nbsp; <a href="#more-documentation">Documentation</a>
</p>

<p align="center">
  <img src="assets/readme/board.png" width="100%" alt="Four screenshots of the game running on the Next. The taller 320 x 256 view, with the energy jar and score in the extra lines. A guardian fight in world two, with the hero's energy jar top left and the guardian's top right. The soundtrack picker, listing Amiga, Roland, Super Nintendo and Mega Drive. The pause panel, listing the last messages.">
  <br><sub>Screenshots of the game running.</sub>
</p>

- **The taller view.** 320 x 256 on the Next, against the original's 320 x 200. The energy jar and the score sit in the extra lines.
- **A guardian.** The world two fight. The hero's energy jar is top left; the guardian's is top right.
- **Four soundtracks.** Picked before the intro: Amiga, Roland, Super Nintendo or Mega Drive. Changeable later in the options.
- **Pause.** Lists the last messages from the message bar, newest first. Any key or fire plays on.

**Gods – Fogjaw Edition** is a rebuild of The Bitmap Brothers' 1991 platform game Gods for the ZX Spectrum Next. The
game's code is new, written in Z80N assembly, and it plays as the original does: hero movement, items, triggers,
puzzles, monsters, guardians, the shop and the scoring. It is more than a port. The Next's hardware is used to add:

- **The extended view.** The game always runs in the Next's 320 x 256 view: more of each level on screen than the
  original's 320 x 200, with the same layout and play.
- **Four soundtracks**, streamed from the SD card and chosen before the intro (and changeable in the options): the
  Amiga title song, the PC version's Roland LAPC-I score, the SNES score and the Mega Drive score, all at one loudness.
- **The Amiga's sampled sound effects**, mixed over the music in stereo: an effect is heard where it happens on
  screen. Separate volumes for the music and the effects.
- **Options and cheats**: infinite energy and lives, all weapons, and the world to start in; redefinable keys.
- **50 Hz by default, 60 Hz selectable**, with the game itself at the original's speed in both.
- **Save and continue**: save and quit in the middle of a level, carry on later from that exact moment.
- **Smooth movement, pause and an attract demo**: sprites and scrolling move every frame; the pause lists the last
  messages; left alone, the menu plays a demo of the first level.
- **Joysticks and Mega Drive pads** in either port, with a jump button.

**This repository contains none of the original game's files.** It holds the Next program's source, the scripts that
convert the original game's files, and a patcher. No levels, graphics files, sound or music from the original are in it:
the pictures on this page are screenshots of the game running. To play, you need your own copies of Gods: the Atari ST
disks, and optionally the Amiga, DOS, SNES and Mega Drive versions for the sound effects and the soundtracks. The scripts
make the game's files from them on your own computer.

To build your own copy from the source disk you supply
https://jattree.github.io/gods-fogjaw-edition/

## How it fits together

<p align="center">
  <img src="assets/readme/pipeline.svg" width="100%" alt="From your disks to the game folder. Your own copies of the original game (the Atari ST disks, and optionally the Amiga, DOS, SNES and Mega Drive versions) go through this repository's kit and patcher, which make the gods folder. You copy that folder to the Next's SD card and open gods.nex.">
</p>

## What you need

### A Next

A ZX Spectrum Next (or a Next-compatible board) with 1 MB of RAM and an SD card, or the Overspec emulator.

### Your originals

The Atari ST disks are required; each of the others adds something. File names don't matter: every file is
recognised by its contents, and zip files are opened.

| Original | What it gives | Required |
|---|---|---|
| Atari ST Gods, disk 1: a Pasti `.stx` or raw `.st` image | the intro, menus, fonts, the game program's tables | yes |
| Atari ST Gods, disk 2: a Pasti `.stx` or raw `.st` image | the levels, sprites, HUD and screens | yes |
| Amiga Gods, disk 1: an `.ipf` or `.adf` image, or a WHDLoad install's `Disk.1` | the sound effects, and soundtrack 1 (the Amiga title song) | no |
| DOS Gods, the full release: its disk 1 image, or the files `PTITLE.RL` and `PGODSRLA.RL` to `PGODSRLG.RL`; and the Roland CM-32L ROMs (the control ROM and the two halves of the PCM ROM) | soundtrack 2, Roland LAPC-I | no |
| The SNES game's music as SPC files (16 files) | soundtrack 3 | no |
| The Mega Drive game's music recorded to FLAC (13 files, with their title tags) | soundtrack 4 | no |

A different copy of the same disk or music is accepted when its contents are recognised; everything made from it is
then checked against the files the release was tested with ([Troubleshooting](#troubleshooting) says what a difference
means). The copies the game was built and tested with are listed by size and MD5 in
[docs/ORIGINALS.md](docs/ORIGINALS.md).

`release/BUILDING.md` lists every accepted file with its MD5 and SHA-256, including the eight DOS music banks, the
other accepted control ROM, the 16 SPC files and the 13 FLAC files.

### Tools

Tested on Arch Linux with the versions below (the Arch package names are given; other distributions have the same
programs under similar names). Python with numpy, sjasmplus and ffmpeg are needed for the game itself; the rest are
for the extra soundtracks and the checks.

| Tool | Tested version | Arch package | Needed for |
|---|---|---|---|
| Python 3 with numpy | 3.14.8, numpy 2.5.4 | `python`, `python-numpy` | everything |
| sjasmplus (Z80N assembler) | 1.23.1 | built from its source | assembling the game, the kit |
| ffmpeg (with the soxr resampler) | 9.0.2 | `ffmpeg` | the Fogjaw ident (so the kit and every build), the Roland and Mega Drive soundtracks |
| Munt's `mt32emu-smf2wav`, on your `PATH` | 2.8.3 | built from Munt's source | the Roland soundtrack |
| libgme (Game Music Emu), as `libgme.so.0` | 0.6.5 | `libgme` | the SNES soundtrack |
| mtools | 4.0.49 | `mtools` | SD card images for the emulator checks |
| zip | 3.0 | `zip` | `make_release.sh` |
| JNEXT (the Next emulator), as `jnext` on your `PATH` or `JNEXT=path` | 1.1.71 with its first-line Layer 2 fix (in upstream JNEXT from 1.1.104) | built from its source | the checks |

The JNEXT checks also need JNEXT's NextZXOS SD card image at `~/.jnext/sdcard/cspect-next-1gb-fixed.img`.

## Quick start: from a clone to the card

Put your originals in one folder (any names, zips allowed). Then, from the repository's top folder:

```
scripts/make_kit.sh
python3 -I scripts/patcher.py /path/to/your/originals --gods out/kit/gods
```

`make_kit.sh` assembles the game and makes `out/kit/gods` from this repository alone: the program (`gods.nex`), the
Fogjaw ident (from `brand/`) and the attract demo's moves, about 800 KB (a few seconds). It prints `kit: .../out/kit/gods (796K)`.

`patcher.py` fills that folder in from your originals (about 3 minutes with all of them; the Roland soundtrack is
the slow part, and `--no-music` leaves the Roland, SNES and Mega Drive soundtracks out). It prints what it found and
what it made; from a run with every original (one "found" line per file it recognises, shortened here):

```
found Gods (Disk 1 of 2).stx: ST disk 1 (the tested copy)
found Gods (Disk 2 of 2).stx: ST disk 2 (the tested copy)
found disk01.img: DOS Gods floppy image (8 music banks)
   ...
making the lapc1 soundtrack...
making the snes soundtrack...
making the md soundtrack...
making the levels, sprites, HUD and screens from the ST disks...
making the sound effects and the Amiga intro song from Amiga disk 1...
making the intro, menu, picker and options screens from disk 1...
checking every file against the release...
made 77 files in out/kit/gods
soundtracks in the game: AMIGA, ROLAND, SUPER NINTENDO, MEGA DRIVE
```

**How to tell it worked:** it ends with `made N files` and the list of soundtracks, with no line beginning
`these differ from the files the game was tested with`, and exits with status 0. Every file it writes has been
compared with the SHA-256 of the file the game was tested with; a data file that differs is reported as an error
([Troubleshooting](#troubleshooting)).

Then copy `out/kit/gods` anywhere on the Next's SD card (the root, or `/games/Next`), keeping the folder whole, and
open `gods.nex` from the Browser.

To build the game step by step instead, and to run the checks, see [docs/BUILD-AND-CHECKS.md](docs/BUILD-AND-CHECKS.md).

## Playing

The game starts with the Fogjaw ident, then the soundtrack picker (it lists only the soundtracks in the folder; with
none, there is no picker and the game plays silently), then the original's intro and menu.

### Controls

| Key | Joystick or pad | Action |
| --- | --- | --- |
| O / P | left / right | walk |
| Q / A | up / down | climb a ladder up / down |
| Q + O or Q + P | up + left or up + right (or the jump button) | jump left or right |
| SPACE | fire | fire |
| A (hold) | down (hold) | crouch: opens the inventory |
| SPACE while crouching over an item | fire while crouching over it | pick it up |
| SPACE while crouching elsewhere | fire while crouching elsewhere | highlight the next inventory slot; standing up drops the highlighted item |
| H | START | options (also pauses the game) |
| ENTER or BREAK | | pause: shows the last messages, newest first; any key or fire plays on |

A jump pressed a moment early still happens (it is remembered for about a quarter of a second). Both joystick ports
work, read as Kempston; set the Next's joystick port to Kempston or MD (Mega Drive pad) mode. With a Mega Drive pad,
B fires, C or A jumps, START opens the options (A and START need MD mode; in Kempston mode a two-button joystick's
second button jumps). In the menus, Q / A or the cursor keys move and SPACE, ENTER or fire chooses; names and
passwords can be typed or picked from the letter grid.

### The menu and the options

The menu has Begin quest, Enter password, Options and, when a game is saved, Continue quest. Left alone for 30
seconds it plays a demo of the first level; any key goes back.

The options (H or START in play, or Options on the menu): **Sound** (the soundtrack, the music volume, the sound
effects on or off, their volume), **Refresh** (50 or 60 Hz, at the same game speed), **Smooth** movement on or off, **Border flash** (the glow of the
frame round the picture) on or off,
**Cheats** (infinite energy, infinite lives, all weapons, the starting world), **Redefine keys**, and in play **Quit
game** and **Save and quit**. Settings are kept in `gods.cfg` in the game's folder.

### Save and continue

Save and quit (not during a guardian fight or while the shopkeeper walks in) writes the game to `suspend.dat` in the
game's folder and returns to the menu; Continue quest carries on from that exact moment. There is one save, used up
when you continue. A save only loads in the build that made it. If the card can't be read when you continue, the save
is kept and the menu says CONTINUE FAILED; a damaged save is deleted.

`release/README.md` is the full player's guide.

## Known issues and limits

- The world 2 guardian fight misses frames at 60 Hz (its pass would need its display work spread over frames). At
  50 Hz it keeps up.
- Code page 80 (the front end, options, save and continue, the attract demo) is nearly full.
- Edition 1 ran on a real Next; Edition 2 has been checked in the JNEXT emulator.
- The folder made by `make_kit.sh`, before the patcher fills it in, starts and shows only "The game's files are not
  here", with advice meant for a folder that lost its files; it does not mention the patcher.
- If a soundtrack lacks a track, the game plays that track from the Roland set. Without the Roland set, what plays
  for those tracks hasn't been tested (probably silence). The Amiga set has only its title song.
- The patcher's checks compare against the files the game was tested with. A soundtrack made with another version of
  Munt, ffmpeg or libgme can differ in a few samples: it is noted, not refused.
- `scripts/patcher_check.sh` expects the ST disks as `.stx` images (it makes the raw `.st` copies itself), and runs
  its "Amiga disk 2" case only when an Amiga disk 2 image is in `music/amiga/target/`.
- Older emulators that change the layer order or the tilemap scroll for the whole frame (JNEXT before 1.1.x) draw
  sprites over the inventory and freeze the message bar. The Next latches them per line.

## Troubleshooting

| What you see | What it means | What to do |
|---|---|---|
| `not found: ST disk 1. The ST disks are needed for everything else.` (or disk 2) | no file was recognised as that disk | check the image is Gods for the Atari ST, as Pasti `.stx` or raw `.st`; an Amiga disk is not accepted in its place |
| `not made: the lapc1 soundtrack (missing Munt's mt32emu-smf2wav)` (or `ffmpeg`, `libgme`, `the CM-32L ROMs`, `the DOS banks`, `the SPC set`, `the FLAC set`) | a tool or some of the soundtrack's files are missing | install the tool, or add the missing files; the game is still made, without that soundtrack |
| `these soundtrack files differ from the tested ones (other tool versions?); they play the same way: ...` | a different version of Munt, ffmpeg or libgme made slightly different samples | nothing: the soundtrack plays the same |
| `these differ from the files the game was tested with (another version of the originals?): ...` | a data file (levels, sprites, screens, effects) is not the tested one | use a different copy of that original; the patcher exits with status 1 |
| The Next shows "The game's files are not here." | `gods.nex` can't find `data/lev1a.gld` beside it (or in `/gods`) | run the patcher on the folder, and copy the whole `gods` folder to the card |
| `make.sh: assembly failed` or `fixed code calls banked code directly` | an error in the source, or a direct call across pages | fix the line the listing reports; call banked code through a `far.asm` stub |
| A check fails at once with `No such file or directory: 'jnext'` | JNEXT is not on your `PATH` | put `jnext` on your `PATH`, or set `JNEXT=/path/to/jnext` |
| The emulator checks can't make an SD image | mtools, or JNEXT's card image, is missing | install mtools; check `~/.jnext/sdcard/cspect-next-1gb-fixed.img` |
| The SNES soundtrack is not made though libgme is installed | `spc_render.py` loads it by the name `libgme.so.0` | install a libgme that provides that name |

## More documentation

| Document | What it holds |
|---|---|
| [release/README.md](release/README.md) | the full player's guide |
| [release/CHANGELOG.md](release/CHANGELOG.md) | what changed in each release |
| [release/BUILDING.md](release/BUILDING.md) | the build in detail, and every accepted original with its MD5 and SHA-256 |
| [docs/ORIGINALS.md](docs/ORIGINALS.md) | the copies of the originals the game was tested with, by size and MD5 |
| [docs/BUILD-AND-CHECKS.md](docs/BUILD-AND-CHECKS.md) | building from source, step by step, and the checks |
| [docs/LAYOUT.md](docs/LAYOUT.md) | the repository layout, path by path |
| [docs/HOW-IT-WORKS.md](docs/HOW-IT-WORKS.md) | how it works: modules, passes and frames, memory, display, sound, data |
| [docs/DESIGN.md](docs/DESIGN.md) | the decisions behind this edition |
| [docs/FORMATS.md](docs/FORMATS.md) | every file the game reads from the SD card |
| [docs/SOUNDTRACKS.md](docs/SOUNDTRACKS.md) | how the sound effects and the four soundtracks are made |
| [CONTRIBUTING.md](CONTRIBUTING.md) | how to work on the code: the build, the checks, the engine's rules |
| [next/engine.md](next/engine.md) | the engine: memory map, pages, far calls, shared state, APIs, sprites, copper, sound feeding |

## Credits and licence

Gods (1991) by The Bitmap Brothers: original code by Steve Tall and Mike Montgomery, graphics by Mark Coleman, design
by Eric Matthews and Steve Tall, music by Nation XII and John Foxx, sound effects by Richard Joseph. The console
soundtracks by David Whittaker (SNES) and Jason Page (Mega Drive). Gods is the property of its rights holders; this
project is not affiliated with them.

The Fogjaw Edition for the ZX Spectrum Next is by Fogjaw; the game's own credits name its Next code's author.

**Code licence.** The original Z80N engine, patcher, and build scripts are licensed under the GNU General Public License, version 3 or any later version (`GPL-3.0-or-later`). See [LICENSE](LICENSE).

The original Gods game code and assets, including levels, graphics, music and sound, remain the property of their respective rights holders. The code licence grants no rights to redistribute those materials, including copies extracted by the patcher. The Fogjaw branding and ident are outside the scope of the code licence.
