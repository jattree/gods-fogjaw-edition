# Gods – Fogjaw Edition

The Bitmap Brothers' 1991 platform game, rebuilt for the ZX Spectrum Next from the Atari ST
version. This is version 2.1 (v2.1-20261205; the menu shows FOGJAW EDITION 2.1); `CHANGELOG.md` lists what
changed.

The game plays as the original: hero movement, items, triggers, puzzles, monsters, guardians,
the shop and the scoring. The Next's extra hardware is used to improve it:

- **Extended view.** The game always runs in the Next's 320 x 256 view: more of each level is on
  screen than the ST's 320 x 200, with the same layout and gameplay.
- **Four soundtracks**, streamed from the SD card. You pick one before the intro, and can change it
  later in the options:
  - Amiga: the title song (John Foxx's "Into the Wonderful", as the Amiga intro plays it).
  - Roland: the PC version's Roland LAPC-I score.
  - SNES.
  - Mega Drive.
- **The Amiga's sampled sound effects**, mixed into the music, in stereo: a monster dying on the left
  of the screen is heard on the left. The music stays in the middle. Separate volumes for each.
- **Options and cheats.** Infinite energy and lives, all weapons, and a choice of starting world.
- 50 Hz by default, with 60 Hz selectable. The game itself runs at the ST's speed in both modes.

## Installing

Copy the `gods` folder anywhere on the SD card, for example `/games/Next/gods` or the root (`/gods`), and
open `gods.nex` from the Browser.

The game loads its levels, graphics and music from its own folder while it runs, so keep the folder
whole: `gods.nex` with `data`, `music` and the `.gin` files beside it. If it can't find them it says so
instead of starting. The game uses a standard Next with 1 MB of RAM.

## Controls

| Key | Joystick | Action |
| --- | --- | --- |
| O / P | left / right | walk |
| Q / A | up / down | climb a ladder up / down |
| Q + O or Q + P | up + left or up + right (or the jump button) | jump left or right |
| SPACE | fire | fire |
| A (hold) | down (hold) | crouch: opens the inventory |
| SPACE while crouching over an item | fire while crouching over it | pick it up (it goes into the inventory and stays when you stand) |
| SPACE while crouching elsewhere | fire while crouching elsewhere | highlight the next inventory slot; standing up drops the highlighted item |
| H | START | options: music, sound effects, 50/60 Hz, cheats, quit or save and quit (also pauses the game) |
| ENTER or BREAK (CAPS SHIFT + SPACE) | | pause: shows the last messages from the message bar, newest first; any key or fire plays on |

A jump pressed a moment early still happens: just before you land, at the end of a shot, on a ladder,
or as a quick tap between the game's moves. It is remembered for about a quarter of a second, and
holding up, down or the other way by then cancels it.

Both joystick ports work. With a Mega Drive pad: **B** fires, **C** or **A** jumps (the way you hold,
or the way you last walked; off a ladder too), **START** opens the options. A and START need the
Next's joystick port in MD mode; in Kempston mode B and C still work, so a two-button joystick's second
button jumps. Up + left / right on the d-pad jumps as well, as on any joystick.

The keys can be changed: **Options → REDEFINE KEYS**, then press right, left, down, up and fire in
turn; they're saved with the other settings.

Leave the menu alone for 30 seconds and a demo of the first level plays; any key or the joystick goes back
to the menu. The demo saves nothing and doesn't touch your settings or a saved game.

In the menus, Q / A or the cursor keys (6 / 7) move and SPACE, ENTER or fire chooses. On the
letter grid (your name for the high scores, or a password) you can type, with DELETE (CAPS SHIFT +
0) to rub out and ENTER to finish, or move with the joystick or cursor keys and press fire. The joystick
reads as Kempston, so set the Next's joystick port to Kempston or MD (Sega pad) mode.

## Options and cheats

Press H (or START on a Mega Drive pad) during play, or choose Options on the menu.

- **Sound**: a page of its own.
  - **Music**: Amiga, Roland, SNES, Mega Drive or off. If a soundtrack has no version of a track,
    the Roland one plays instead.
  - **Music volume**: off, 1 to 7, or MAX (each step about 3 dB; MAX is the full level).
  - **Sound FX**: on or off.
  - **SFX volume**: off, 1 to 7, or MAX.
- **Refresh**: 50 Hz or 60 Hz. The game speed stays the same.
- **Smooth**: on or off. On, sprites and the scrolling move every frame; off, they move as the ST's did.
- **Border flash**: on or off. On, the frame round the picture glows when you are hurt, pick something up or
  kill a monster; off, play never lights it (the coloured bars behind the pause are the pause's own).
- **Cheats**: infinite energy, infinite lives, all weapons, and the world to start in.
- **Redefine keys**: press the keys you want for right, left, down, up and fire.
- **Quit game** (in the game only, not during a guardian fight): back to the menu, as ESC does on
  the ST.
- **Save and quit** (in the game only, not during a guardian fight or while the shopkeeper walks in):
  the game is saved to `suspend.dat` in the game's folder exactly as it is, and you go back to the menu. The menu
  then has **Continue quest**, which carries on from that moment: the same place, monsters, items,
  opened doors, inventory, weapons, score, lives and energy. There is one save, and it is used up
  when you continue (like a handheld's suspend), so it can't undo a lost life. A save only works
  with the release that made it. If the card can't be read when you continue (a game file missing,
  say), the save is kept and the menu says **CONTINUE FAILED**; put things right and choose
  Continue quest again. A damaged save is deleted.

Your choices are saved to `gods.cfg` in the game's folder and come back next time.

## Building it yourself

Everything in `gods/` was converted from the original game files by the scripts in this
project. `BUILDING.md` covers rebuilding the folder from your own originals: the Atari ST disks for
the game, plus the Amiga, PC, SNES and Mega Drive versions if you want their soundtracks. The patcher
(`scripts/patcher.py`) does it in one step from whichever of those you have.
