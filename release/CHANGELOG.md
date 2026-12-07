# Changelog

## Gods – Fogjaw Edition 2.1 (v2.1-20261205)

- The game has a version number: the menu shows it (FOGJAW EDITION 2.1), and the builder page says which version
  it builds.
- Fixed: in the shop, the scroller under the items lost the letters m to z ("Food" read "F  d"), or drew
  columns of garbage down the screen in their place once a guardian had been met (and at any time on some
  machines). Found and fixed by rygelda16th.
- Fixed: once the same scroller had filled with letters, every other frame showed it half drawn, with letters
  over the ends of its box. It is drawn whole, inside the box, every frame.
- Border flash: a BORDER FLASH line in the options turns off the glow of the frame round the picture (red when
  you're hurt, gold for treasure, orange for a kill). On by default; saved with the other settings.
- Smoother at 60 Hz: in busy scenes the work of a frame with a move in it did not fit the frame at 60 Hz and
  ran into the next. In the world 2 guardian fight that happened for two moves in three, and for more than a
  third by enough that the picture was switched after the screen had begun to draw it. Part of each move's work
  is now done in the spare time of the frame before, the sound costs less, and the music's reading from the
  card keeps out of the busiest frame: in that fight it now happens for about one move in two hundred, and by
  so little that the picture is switched in time. At 50 Hz, where it happened for a few, it no longer does
  there.
- Now and then a frame that was ready in time was shown a scan line late: the wait for the frame's start looked
  a moment too late. It no longer does.

## Gods – Fogjaw Edition 2

- Smooth movement: sprites and the scrolling move every frame instead of every third, at 50 and 60 Hz. The game
  itself still runs at the ST's pace. On by default; SMOOTH in the options switches it off.
- Save and quit: SAVE AND QUIT in the in-game options saves the game to the SD card and goes back to the menu,
  where CONTINUE QUEST carries on from exactly the same moment (the save is then used up). If the card can't be
  read when you continue, the save is kept and the menu says CONTINUE FAILED; only a damaged save is deleted.
- Jumps answer sooner: a jump pressed a moment early (just before landing, at the end of a shot, on a ladder,
  or tapped between the game's moves, which the ST lost) is remembered for about a quarter of a second and
  happens as soon as the hero can jump. Holding up, down or the other way by then cancels it.
- Mega Drive pad: C or A jumps (the way you hold, or the way you last walked), B fires, START opens the options.
  A two-button joystick's second button jumps too.
- Pause: ENTER or BREAK stops the game and lists the last messages of the bar, newest first, so a long hint
  that scrolled past can be read again. Any key or fire plays on.
- Attract demo: left alone for 30 seconds, the menu plays a demo of the first level; any key goes back.
- Fixed: holding H or START as the options screen closed opened it again.
- Fixed: opening the options during a sound effect played a second of noise while the screen loaded.
- The message bar scrolls a pixel a frame, as smoothly as the ST's, and a band of light rolls down it.
- Fixed: a scrolling message showed the level through the top of the bar; inventory icons sat too far right
  (a key overlapped its box).
- Stereo sound effects: each effect is placed left or right by where it happens on screen (monsters, their
  deaths and shots, bombs, items, guardians), in five steps from hard left to hard right. The music and the
  hero's own sounds stay in the middle, as loud as before.
- Music and sound effect volumes (off, 1-7, MAX), on a new SOUND page of the options with the soundtrack and the
  effects switch; saved in `gods.cfg` (older settings files still load, at full volume).
- The frame round the picture (the edge of the HDMI picture, on a TV that shows it) is black instead of magenta,
  and glows with the game, swelling and fading: red when you're hurt, gold for treasure, green for a potion,
  orange for a kill.
- Pause: at 50 Hz, a word snake runs round the paused panel: the world you're in and the pause message, reading
  along the bottom, up the left side, upside down along the top and down the right, out into the TV's frame
  above and below the picture. At 60 Hz (no frame to draw in), Amiga-style copper bars roll behind the panel.
- Fixed: the music stuttered (a quarter of a second played again) going into the menus, opening the options and
  starting a level. Loading now keeps the music fed, and if it ever runs dry it pauses instead of repeating.
- The `gods` folder can go anywhere on the SD card (`/games/Next/gods`, say): the game finds its files beside
  `gods.nex`. Before, it only looked in `/gods`, and from anywhere else it started with no graphics. If its files
  aren't there it now says so.
- The soundtrack picker and the options list only the soundtracks on the SD card; with none, the game starts
  without the picker and plays silently.
- The Amiga intro song is now played from the Amiga disk's own module by this project's player (release 1's was
  rendered with libopenmpt), and the sound effects are resampled the same way, so a rebuild gives the same files.
- A patcher (`scripts/patcher.py`) builds the game's folder from your own originals: the ST disks, the Amiga disk 1
  and the DOS, SNES and Mega Drive music. `BUILDING.md` has it.

## Gods – Fogjaw Edition 1

First release.

- The Atari ST game's logic rebuilt for the Spectrum Next: hero movement (checked against traces
  of the ST game), items and the inventory, triggers, puzzles, doors, levers, moving blocks,
  teleports, flying monsters, patrol and "intelligent" monsters, guardians, weapons and power-ups,
  the shop and the shopkeeper who walks in to open it, the familiar, breakable walls, the
  end-of-world tallies, passwords and high scores.
- The whole ending: the last guardian, the gift, the payoff picture and the harder second quest.
- The ST's scrolling hints and messages and its sky colour gradients, done with the Next's copper.
  (The ST's LOADING LEVEL screen is left out: the SD card loads a level at once.)
- The Fogjaw ident at start-up, and the intro's credits updated for this edition (the original team,
  the Next code, and the PC, SNES and Mega Drive musicians whose soundtracks it plays).
- The HUD moved into the extended view's extra lines, off the playfield (and kept inside the
  picture at 60 Hz); redefinable keys; both joystick ports and Mega Drive pads.
- Picking an item up moves the inventory highlight on to a free slot, so standing up no longer drops what you
  just took (on the ST you had to press fire again first).
- Names and passwords can be typed, as well as picked from the letter grid.
- Always the extended 320 x 256 view.
- Four soundtracks streamed from the SD card (Amiga title song, Roland LAPC-I, SNES, Mega Drive),
  chosen before the intro and changeable in the options.
- The Amiga's sampled sound effects, mixed over the music.
- The ST intro and menu, with an options screen and cheats (infinite energy and lives, all
  weapons, start world). Settings are saved to `/gods/gods.cfg`.
- 50 Hz by default; 60 Hz selectable, with the game speed unchanged.
