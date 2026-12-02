# Design decisions

How the Fogjaw Edition is built, and why. The technical detail is in `next/engine.md`.

## The game

- The Next version is Z80N assembly, one module per game system. The hero is checked pass for pass against a
  recording of the original game (`next/test_hero.py`).
- One pass of the game is one update of the original's (three frames at 50 Hz, 16.7 passes a second). The game runs
  at that pace at 50 Hz and at 60 Hz; only the display runs at the frame rate.
- Where the original's behaviour is the game itself (movement, timing, monster behaviour, items, scoring), it is
  kept, quirks a player can see included: how the wave B monsters choose to home in, where a teleport puts the hero.
- The improvements are part of the game rather than a separate "original" mode: smooth movement, a jump buffer,
  stereo effects, pause with the message history, save and continue.

## The screen

- The game always runs in the Next's 320 x 256 view, which shows more of each level than the ST's 320 x 200, with the
  same layout and play. There is no original-framing mode.
- The HUD sits in the extra lines, off the playfield: the energy jar top left, the score above the lives, the
  inventory and the message bar at the bottom, all inside the area a 60 Hz display shows.
- The HUD is in front of every sprite. The Next orders its layers per line, not per sprite, so a sprite in front of
  the jar would also have been in front of the score.
- 50 Hz is the default; 60 Hz is selectable at the same game speed.
- The frame round the picture (the edge of an HDMI picture) is black, and in play it glows with the game's events.

## The front end and the credits

- The intro and the menu are the ST version's own, drawn frame by frame from ST disk 1's data on the player's computer
  (`scripts/frontend.py`), and played back on the Next from the SD card.
- The Fogjaw ident plays first. The intro's credit slides are redrawn for this edition in the intro's own credits
  font: the original team, the console musicians whose soundtracks it plays, and the Next code.

## Sound

- Four soundtracks, streamed from the SD card: the Amiga title song, the PC version's Roland LAPC-I score, the SNES
  score and the Mega Drive score, all at one loudness. One is picked before the intro and saved; the options change
  it. The picker lists only the soundtracks on the card.
- The sound effects are the Amiga version's samples, mixed over the music and placed left or right by where they
  happen on screen.

## Small changes to the game

- Picking an item up moves the inventory highlight to a free slot, so standing up doesn't drop what was just taken
  (on the ST, fire had to be pressed again first).
- Names and passwords can be typed as well as picked from the letter grid.
- The dark-grey and light-grey balustrade pillars standing side by side are in the ST's own art.

## Known limits

- The world 2 guardian fight misses frames at 60 Hz (its pass would need its display work split across frames); at
  50 Hz it keeps up.
- Code page 80 is nearly full.
- Older emulators that change layer order or tilemap scroll for the whole frame draw sprites over the inventory and
  freeze the message bar; the Next latches them per line.
