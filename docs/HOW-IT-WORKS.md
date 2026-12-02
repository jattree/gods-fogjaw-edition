# How it works

From the [README](../README.md). Why things are as they are is in [DESIGN.md](DESIGN.md).

**One module per system.** Each of the game's systems (the hero, items, weapons, monsters, the "intelligent" wave
monsters, guardians, triggers and events, the shop) is a Z80N module of its own. The game keeps the original's order of
work in a pass, its numbers and rules, quirks a player can see included. Two checks hold it there: `test_hero.py`
replays a recording of the original game's hero pass for pass, and the attract demo's input script must play to the
same state.

**Passes and frames.** One pass is one update of the original game's: three frames at 50 Hz, 16.7 passes a second. The frame
interrupt adds 6 (50 Hz) or 5 (60 Hz) to an accumulator each frame and a pass runs when it reaches 18, so the game runs
at the original's speed at either rate. Positions change per pass; the display (the camera, sprite positions, smooth
movement's in-between steps) is updated every frame. `next/engine.md`, "Timing".

**Memory and paging.** The Next's 8K pages are mapped into six slots. Fixed code and all shared state live at
`$8000-$BEFF`; banked code runs in the window at `$6000-$7FFF`, one module's page at a time; `$C000-$FFFF` maps data
pages as needed. Fixed code calls banked code only through 6-byte stubs (`far.asm`), which `check_far.py` enforces.
`next/engine.md`, "Memory" and "Calling between pages", has the full page map.

**Display.** The playfield is Layer 2 at 320 x 256, double-buffered and scrolled; the characters are hardware sprites,
whose patterns a cache uploads by DMA only when they are missing; the HUD and the message bar are on the tilemap, in
front of everything. The copper draws the sky's colour gradients and the message bar's glint and scroll, line by
line. `next/engine.md`, "Sprites", "The copper list" and "The frame round the picture".

**Sound.** The soundtracks are streamed from the SD card: a sample interrupt plays 8-bit samples at 15,625 Hz from a
4 KB ring that the main loop refills every frame, and anything that reads the card for longer keeps the ring fed. The
effects are mixed in from a second ring and panned by where they happen. `next/engine.md`, "Feeding the music";
`docs/SOUNDTRACKS.md` for how the files are made.

**Data.** Everything from the originals is converted ahead of time to the Next's formats (`docs/FORMATS.md`): levels
in the layout the engine maps straight into its pages, sprite banks, full screens, and the intro and menu as
keyframes plus palette streams, played back frame by frame.

**Screens around the game, save and continue, pause, the attract demo:** `next/engine.md`, the sections of those
names. **Why things are as they are:** `docs/DESIGN.md`.
