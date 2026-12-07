# Gods for the Next: engine conventions (read before adding a module)

One Z80N module per game system. Keep the game playing as the original does: the same order of work in a pass, the
same numbers, the same rules. Where the original's behaviour is unclear, do the simplest thing that plays right and
say so in a comment.

## Timing

One **pass** = one game update = 3 frames at 50 Hz (16.7 Hz), the original's rate. The frame interrupt counts frames; each frame
adds 6 (50 Hz) or 5 (60 Hz) ticks per elapsed frame to an accumulator and a pass runs when it reaches 18, so 16.7
passes a second at either rate (five passes per 18 frames at 60 Hz), at most one pass per display frame.
`game_pass` (game.asm) runs a pass: `spr_begin`, then the systems in the original's order, the hero in
the middle, `spr_commit` last. Everything moves and animates per pass. The camera scroll and the sprite
positions update every display frame.

A pass is run in two parts. Everything before the hero (`pass_first`: the toggles, `spr_begin`, walls, moving
blocks, items, shots, patrol monsters) reads no input, so the main loop runs it at the end of the frame *before*
the pass's (`pass_early`, after that frame's drawing, when the accumulator is within a frame of 18) and sets
`pass_pre`; `game_pass` then runs only the rest. If `pass_early` did not run (a late frame, the last pass's list
still waiting for `spr_show`), `game_pass` runs both parts as before. Rules that keep it the same game: nothing of
the game may run between the two parts (a pause or options press with `pass_pre` set is kept, $80 in `pzprev` /
`pprev`, and its screen opens the next frame, when the pass is whole and no new first part has run. The kept press
outlasts a redraw in play, `hud_init` after a teleport or a new life, and `boot` drops it with `pass_pre`; as the
options open H / START count as held. `keys` leaves the test viewer's T, M, 5 and 6 for the next frame, not kept:
those want a key down two frames or more, as the tests' are; the tour runs no early part), nothing in `pass_first`
may read the pass's input (`key_fire`, `h_in`: the fire latch's clearing moved from `wpn_pass` to `game_pass` for
that), and the draw list being built must not be touched by the display (`spr_show` and `spr_idle` use `spr_live`;
a text the first part posts is in `msg_big` a frame before `hud_msg` puts it up, so `hud_frame` does not scroll the
old one while `g_hud` bit 4 is set). Sounds and border flashes from the first part start a frame early (a pickup's
flash swells from the frame before its picture changes), so which of two effects wins (`sfx`'s priority) can
differ: the sound has its own random seed for that reason; an effect's pan is worked out from the view a frame
older, and as `sfx_pan` sets it at once it also moves what is left in the ring of the effect before it (as any new
effect's pan does, a frame sooner here).

Toggles: `h_half` (0 / -1) and `h_alt` (0 / 1) (hero.asm) flip each pass, for things that move every other pass.

Input: viewer.asm `keys` reads the keyboard (key_tab) and both joystick ports each frame (00JFUDLR, J a pad's C or
A; `joy_start` a pad's START, which the main loop treats as H). `hero_tick` turns J into up + a direction
(`jump_button`), runs the jump buffer (hero.asm `jb_frame` every frame, `jb_apply` on the pass's keys, `jb_after`
after it: not in the original) and sets `h_in` for the pass. `test_hero.py` replays its trace through the
buffer too.

## Memory

| Where | What |
|---|---|
| `$0000-$3FFF` | ROM (esxDOS calls need it) |
| `$4000-$4FFF` | music ring (ISR reads it) |
| `$5000-$50FF` | sound effect ring (ISR); `$5100-$52FF` the music and effect volume tables (music.asm `vol_set`) |
| `$4000-$5AFF` | stack top at `$5B00` (grows down from there, above the ring) |
| `$5B00-$5FFF` | NextZXOS system variables: don't touch |
| `$6000-$7FFF` (MMU3) | **banked code window**: your module's page while it runs; the map (`MAP_PAGE`) for the drawing code otherwise |
| `$8000-$BEFF` | fixed code and all shared state (viewer.asm, hero.asm, music.asm, sprites.asm, engine.asm, far.asm ...) |
| `$BF00` | IM2 table |
| `$C000-$DFFF` (MMU6), `$E000-$FFFF` (MMU7) | data windows: map any page you need, any time; nobody expects them to stay |

8K pages (`nextreg $50+slot, page`):

| Pages | Contents |
|---|---|
| 0-1 | `calfils.0xN` (8760 bytes, raw big-endian): flyer waves +0, trigger table +800 (4-byte header, then (kind, param) words for collision values 3..255), patrol waves +1816, wave B descriptors +3416, wave A descriptors +4516, switches +5616, teleports +6000, trapdoors +6180, mblocks +6300, hints +7000. Page 1 +$0400-+$0D5F: wave B's leader trails (6 x 400 bytes, waves.asm `WB_TRAILS`, mapped at MMU7 `$E400`); test builds (WVTEST) use +$0D70 on |
| 2 | the map file's tail (raw): item placements +0 (200 x 6), messages +1200, event records +3040 (100 x 24) |
| 3 | `objects.00N` (132 x 48, raw) |
| 6 | `weapons.00N` (11 x 80, raw); from +$0400 the sprite pattern cache's tables (sprcache.asm: frame maps, slot tables, +$1000 its gen and stamps, +$1100 a pass's new frames), +$11F0 the guardian jar's 5 pictures (guardian2.asm `gj_img`); levWP.gtb zero-fills the rest of the page, which empties them (not in a save) |
| 7 | `god0N.pat` (flyer paths, raw) |
| 12 | shot map (weapons write, monsters read): `SHOT_PAGE`. Bytes 0-1599: the 8x8 hit grid, cell of (sx, sy) at 100 + (sx >> 3) + 48 * (sy >> 3), (sx, sy) = world - the pass's camera (words at +$1F00 / +$1F02); weapons.asm has the values. Use `x_shot_hit`. +$1000-$11C7: breakable walls' list and log (walls.asm) |
| 62 | code: tally, shop, passwords, high scores, game over (`PG_FRONT2`) |
| 14 | data: monsters.asm's state (slots, records, shot lists), MMU7 while its code runs (`MN_DPAGE`) |
| 15 | waves: the state of waves A/B (6 wave B records), helpers both wave code pages call and the wave A path search code (waves3.asm, assembled at $C000), in MMU6 while pages 84 / 95 run (`WD_PAGE`); ends at $DF96, so new wave data goes to page 1 or fixed memory |
| 63-70 | sound effects (sfx.gsx), the front end's data when not in play: never use in play |
| 13 | item list (`ITEM_PAGE`, items.asm, to +$0767); the pause's message history at +$0800-$0FFF (engine.asm `msg_hist`, 8 x 256); the demo script at +$1000 (test builds' `--demo`, or the attract demo's, loaded by attract.asm) |
| 16-25 / 36-45 | Layer 2 buffers (don't touch; suspend.asm stages through 36-39 while it saves or loads, the screen black) |
| 26 | map: 128 x 64 block numbers (`MAP_PAGE`); 27: collision, 128 x 64 (`COLL_PAGE`): cell (c, r) at r*128 + c, c = x >> 5, r = y >> 4 |
| 28-35 | blocks (drawing) |
| 46-61 | sprite bank: fixed frames (hero, items, shots, effects) |
| 71-78 | sprite bank: this level's monsters |
| 79 | code: triggers, events, flow (`PG_LOGIC`); breakable walls (walls.asm); the smooth movement's matching (smmatch.asm, `x_sm_match`); the copper list's builder and patcher (skyb.asm, `x_sky_build` / `x_sky_patch`, called by sky.asm only) |
| 80 | code: front end, options, loading, the shopkeeper walking in (keeper.asm), suspend and resume (suspend.asm), the attract demo (attract.asm) (`PG_FRONT`) |
| 81 | code: items (`PG_ITEMS`), and the familiar (familiar.asm, included after items.asm) |
| 82 | code: weapons (`PG_WEAPONS`) |
| 83 | code: flyers + patrol waves + monster shots (`PG_MON`); the sprite pattern cache (sprcache.asm, `x_sc_commit` / `x_sc_idle`) |
| 84 | code: waves A and B ("intelligent" monsters) (`PG_WAVES`); the pause's word snake (snake.asm) |
| 85 | code: guardians (`PG_GUARD`) |
| 8 | code: the HUD (hud.asm, `PG_HUD`, $6000 to its buffer's end), then the guardians' second file (guardian2.asm: world 2's leg chain and claw, world 1's sparks, world 3's shake, the guardian's jar in the HUD), then the pause (pause.asm) |
| 86-94 | sprite bank: this level's guardian (sprgrd2, the largest, is 68480 bytes); the walking shopkeeper's patterns (sprkpr.pat) go in its top 12 KB (page 93 + $1000 on) while he walks in, and keeper.asm reads the guardian's file again afterwards if one was loaded |
| 95 | code: wave A movement handlers and the path search's work areas, the item- and map-spawned monsters and their lists (waves2.asm, `PG_WAVES2`) |

The level data is big-endian, as on the disk: read words high byte first.

## Calling between pages

Fixed code reaches banked code only through a 6-byte stub in `far.asm`: `x_name: call far_call / db PAGE / dw name`
(IX and IY are the caller's again afterwards) or `call far_callr / db PAGE / dw name` (IX and IY come back from the
callee: use it for an API that returns a pointer in IX/IY, e.g. `x_shot_hit`). `make.sh` fails if fixed code calls a
banked label directly. Banked code calls fixed code directly, and other pages' code through their stubs. Registers
and flags pass both ways unchanged. A stub restores MMU3 only: MMU6 and MMU7 are whatever the callee left, so after a
call re-map any data window you were reading through (logic.asm's events in MMU7 after `x_obj_class`, for one).

## Shared state (engine.asm, fixed memory)

`h_x`, `h_y` hero top-left; `h_st` hero state; `c_x`, `c_y` the game camera (the 320x192 view's top-left): use it
for every "on screen" rule, as the original's view (the Next shows 32 more lines above and below: `shownx`/`showny`
are the displayed view, don't use them for game rules).

`g_energy` (target 0..24), `g_energy_shown`, `g_lives`, `g_score` (4 bytes, binary), `g_gold` (4 bytes), `g_inv`
(4 slots, $FF = empty), `g_inv_sel`, `g_weapon` (3 slots, weapon number or $FF) and `g_power` (3 bytes, their power
level), `g_freeze`, `g_invuln` / `g_invuln_t`, `g_difficulty`, `g_guardian`, `g_level` (1..4), `g_half` (0 a, 1 b),
`g_dying`, `key_fire` (fire held this pass), `g_firelatch`. The familiar (familiar.asm): `fam_x`/`fam_y`,
`fam_energy` (word, < 0 = none), `fam_dmg`, `fam_speed` (wings), `fam_bank` (the bank it fires, $FF none) and the
rest of its state, next to `g_password_start`.

## Files on the SD card (folder.asm)

Every file is opened by a path relative to the current folder: `"data/lev1a.gld"`, `"music/" + set + "/" + role +
".gms"`, `"gods.cfg"`. The Browser starts `gods.nex` in its own folder, so the game runs from anywhere; `gods_find`
(at start, before `music_init`) falls back to `/gods` (the test images' `.nexload /gods/gods.nex` starts at the root)
and, with neither holding `data/lev1a.gld`, shows a message on the ULA screen and stops. A new path: no leading `/`.
Comments that say `/gods/...` mean the game's folder.

## APIs (fixed, callable from anywhere)

| Routine | In | Does |
|---|---|---|
| `spr_add` | HL = world x, DE = world y, BC = global frame | draw this pass (on top of earlier adds). BC lost |
| `rand16` | | HL = random |
| `score_add` | HL = points | binary add, marks the HUD |
| `score_add_hundreds` | A = v | score += v * 100 (monster kills: (hp >> 1) + 1) |
| `hurt_hero` | A = energy | subtract unless invulnerable (no knockback) |
| `heal_hero` | A = energy | add, cap 24 |
| `sfx` | A = effect number, C = priority | play a sound effect, centred |
| `sfx_at` | as `sfx`, HL = world x of the source's left edge | the same, panned left/right by where x is in the view (`shownx`, 64 px bands); for things away from the hero (weapons.asm `w_sfx_at` / `w_sfx_hx`, guardian.asm `g_sfx`) |
| `msg_post` | HL = text (0-terminated, anywhere mapped now: it is copied, 255 characters at most), A = priority | message bar: up to 32 characters centred for 100 passes; longer ones scroll in from the right, 3 px a pass; `msg_prio` is 0 again when it has gone. Every text taken goes into the pause's history (`msg_hist`); priority 255 is the attract demo's DEMO |
| `coll_at` | HL = x, DE = y | A = collision value at that pixel (maps COLL_PAGE in MMU7) |
| `x_item_spawn` | HL = x, DE = y, A = type (0..131 object, 192+n weapon n) | an item appears (falls to the floor) |
| `x_item_drop` | HL = x, DE = y, A = drop code | a monster's drop, bouncing |
| `x_weapon_pickup` | A = weapon number | the hero takes a weapon |
| `x_wav_hatch` | HL = x, DE = y, A = item type | a class-4 item hatches (96 spore plant, 115 pot turret in world 2, other class-4 types a homing bat; 50/117/130 never): carry = taken, remove the item; the items module calls it for each active class-4 item it processes. Keeps the caller's MMU6 |
| `x_wav_bomb` / `x_wav_bombs` | HL = x, DE = y / - | a falling bomb (+11 to x; the world 4 bomber, monsters.asm) / their pass in guardian fights (game.asm; `wav_pass` runs them otherwise). Keep the caller's MMU6 |
| `x_grd_respawn` | | every respawn: the camera lock off; in a guardian fight the guardian back to its start (not its hit points) |
| `dot_add` | HL = world x, DE = world y | a 2x2 dot of colour 7 this pass (world 1's sparks), in the hardware sprites the draw list leaves (pattern 127; up to 40). BC lost |
| `x_shot_hit` | HL = x, DE = y (box top-left), B = w, C = h, IX = hp | a monster against the shot map: A = 0 no hit; else A = the cell value, IX = hp after it (-1 = dead, sound (4,15) played), HL = damage taken. Removes shots that die on hits, lists hunter targets, sparks a surviving monster. IX < 0 on entry: (4,15), A = 0 |
| `x_wpn_power_up` | A = 1 or 2 | item types 2 / 3: power + A for every held weapon, sound (50,10) |
| `x_wpn_spread` | A = 0 / 1 / 2 (or item type 51 / 52 / 53) | normal / narrow / wide spread |
| `x_wpn_starburst` | HL = x, DE = y | a starburst (item 36: hero x + 8, y + 32) |
| `x_wpn_shield` | | orbit shield (item 38, level start / respawn), sound (39,2); sets `g_invuln` for 256 passes |
| `x_wpn_clear` | | new game / continue: no weapons, normal spread |
| `x_wpn_spark` | HL = x, DE = y, B = dx, C = dy | a spark effect (frames 58-68) |
| `x_mon_shot_straight` | HL = x, DE = y, A = vx (< 0 left) | a monster's straight shot |
| `x_mon_shot_hero` | HL = x, DE = y, A = speed | an aimed shot at the hero's (x+8, y+6) |
| `x_mon_shot_aimed` | HL = x, DE = y, BC = target x, IX = target y, A = speed | an aimed shot at a point |
| `x_mon_sparkle` | HL = x, DE = y | appear sound + sparkle; carry if the list was full (then no 5-pass wait) |
| `x_mon_spark` | HL = x, DE = y, B = vx, C = vy | a hit spark |
| `x_mon_hit` | HL = x, DE = y, B = w, C = h, IX = hp | contact + weapon hit test: IX = new hp, carry if killed (-1); the caller scores |
| `x_wall_shot` / `x_wall_bomb` | HL = x, DE = y; A = bank / - | breakable walls (walls.asm): a projectile's solid wall-test point (damage = the bank's power, worlds 3-4, block 21) / a falling bomb (block 21 two rows below, 250). Keep the caller's MMU6 |
| `x_item_clear_box` | HL = x, DE = y (box top-left) | time bomb explosion: up to 2 class-4 items in [x, x+32] x [y, y+24] removed. Keeps the caller's MMU6 |
| `x_mon_on_trigger` | | call before dispatching an armed trigger cell: ends rule-1 patrol waves |
| `x_fam_item` | A = 39 / 40 / 41 | the familiar (create, or energy + 1000 and damage + 1), magic wings, power claws |
| `x_fam_follow` | | a teleport: the familiar (if any) 40 px above the hero |
| `x_fam_pass` / `x_fam_draw` / `x_fam_init` / `x_fam_hit` / `x_fam_bankset` | | wpn_pass's familiar update; its draw (game.asm, after the effects); level start; a monster on its `$FF` cells (DE = the monster's hp: carry = it died, HL/DE its starburst); the bank it fires after a new weapon |

## Sprites

Frames are the game's global frame numbers: always1 0-38, always2 39-110, always3
111-127, obj1 170-330, obj2 331-447, the level's monsters 448+ (levelNa then levelNb), the guardian 600+ (guardN1 then
guardN2), the level's moving blocks 740-939, the walking shopkeeper 940-955 (shopspr 0-15, keeper.asm). The frame's
top-left goes at (x, y). Up to 48 adds a pass and 63 distinct 16x16 patterns (pattern 127 is the dot's); past that,
things aren't drawn.

Smooth movement (option SMOOTH, `opt_smooth`, gods.cfg byte 18; `smooth.asm`, `smmatch.asm`): display only. Each
frame draws a sprite at this pass's place plus part of the way back to last pass's (entry +12/+13), and the camera
the same (`sm_view` in `hero_view`); the game's positions and `c_x`/`c_y` are untouched. A draw list entry is 16
bytes (16-aligned): x, y, frame, first pattern, cells, then the call site (+8), the caller's IX (+10), the way back
(+12, +13), matched (+14). `spr_add` records who called it, so draw each object from the same code each pass,
and keep its record in IX if you can. Anything that should snap (a teleport, a respawn, a new map) already goes
through `game_screen`, which calls `sm_reset`; something else that jumps must jump more than 24 px or call
`sm_reset`.

Pattern cache (sprcache.asm): `spr_commit` uploads only the frames the hidden half lacks, and `spr_idle`
(every frame's end, viewer.asm `work_lines`) copies the shown set's frames into the other half while the frame has
time (`spr_room`). Its tables are valid for one value of `spr_gen`: **anything that changes sprite data (a sprite
bank, a frame table) must change `spr_gen` (`call spr_flush`)**. File loads through levels.asm `lv_open` and new
screens (`sm_reset`) already do. Nothing else may write the hardware pattern RAM (port $303B / $5B) in play; the
dot pattern 127 is outside both halves. Uploads, and the weapons' hit-grid clear, use the zxnDMA (port $6B) in
128-byte transfers, so the sample interrupt waits at most ~640 T: keep any new DMA to such short transfers.
The jars a pass redraws are drawn in the next frame (hud.asm `hud_late`, `hud_pend`); outside `hud_pass`,
`hud_parts` still draws them at once.

## Testing

`../scripts/bundle.sh IMG` builds everything and an SD image for JNEXT (`NOMUSIC=1` to skip the soundtracks); run
JNEXT headless with `--sdcard IMG` and `--delayed-keypress-frames N key` / `--delayed-screenshot`. The cheats page
sets the start level. Keep `next/test_hero.py`, `next/test.py` and `../scripts/attract_check.sh` passing. The hero test's code
(viewer.asm `run_test`) is only assembled with `-DHEROTEST`: test_hero.py runs make.sh with it, then the plain build
again. `-DLATETEST` (sky.asm `late_test`) makes the main loop late on chosen frames (`lt_mask`, `lt_line`, `lt_dirty`,
set from a JNEXT script) to check the copper list never shows half a frame.

## The copper list (sky.asm fixed, skyb.asm page 79)

The copper runs one list a frame (mode %11): the sky gradient on Layer 2 colour 1 and the message bar's lines (tilemap
colours 13/14, its X scroll). Its shape (sky on or off, the level's ramp, the bar's line) is built again only when it
changes (`sky_pass` sets `cop_dirty`; `sky_stop` forces it); the bar's fade and glint are written into the running
list (`x_sky_patch`, 32 colour bytes) and its scroll too (`sky_sx`), never stopping the copper. A build prepares the
whole list in `sb_buf` first and stops the copper only to copy it in (about 4.5 lines), and only when the raster is
past the running list's last change and that copy ends before the first change of the old list or the new; when the
main loop is late it waits (the old list, complete, shows another frame; after 8 tries in a row it waits for the
window). So: anything that writes a palette while in play calls `sky_stop` first, and `sky_pass` + `sky_apply` after
(game_screen and the pause do). Nothing else writes NR $60-$63, and NR $64 (the copper's line offset) is 0 but
while the pause's word snake runs.

## Screens around the game (page 62: front2.asm, shop.asm, frlib.asm)

`ending.asm` (page 62 too): `x_payoff_show` (the ending's picture and its two messages, fire to end; engine.asm
`payoff` then starts the quest again, harder). The ending itself is logic.asm `lg_guardian` (after the last guardian:
the GAME tally, the gift message, 10 extra lives, then `g_payoff`). hud.asm `x_hud_bar` / `x_hud_msg`: the message bar
alone over a full screen; `x_hud_frame` each display frame there (the main loop calls it before `sky_apply`): a long
message scrolls a pixel a frame by the tilemap's X scroll on the bar's lines only (the copper's, or written directly
on the payoff screen).

Called through `x_tally_show` (HL = title), `x_password_show`, `x_shop_run`, `x_gameover_show`, `x_hiscore_check`
(engine.asm `after_pass` runs them from `g_req`, then redraws the playfield), `x_password_entry` and `x_topten_draw`
(the menu), `x_password_start` (the game start when `g_password_start` is set: 80,000 gold, the shop first). front2.asm's
header has the details. Data in the bundle: `/gods/data/backscr.gsc` and `shop.gsc` (full screens: header, palette,
320 x 256 column-major; make_bundle.py `screen_file`), `sprshop.gsp` (the shop group from frame 448, loaded into the
monsters' bank for the shop; frames 448-463 are the walking shopkeeper), `smlfnt.gfn` (the TOP TEN font). The table
and the passwords live in `/gods/hiscore.dat` (the ST disk's hiscores.bin layout), written on the SD card.

The tally, password and game-over overlays first blit the sprites on screen (`spr_live`) into the shown Layer 2 buffer
(frlib `fl_freeze`, clipped to the view), so they stay in the frozen picture under the text, then turn
the hardware sprites off. `fl_blitx` draws any global frame (it looks frames up through `spr_frame`; while the shop runs, `spr_shop` makes
`spr_frame` read frames 600-739 from the level bank too: the shop group's font runs to frame 613). These screens draw
on the buffer on show, so what is drawn each frame must be done before the display reaches it: the shop's scroller
moves the columns between its caps and draws the two new ones (`sh_scroll`), never the whole text; it is the first
call of the shop's pass, straight after its wait for the frame, and waits itself if the display is within `SH_AHEAD`
lines of its rows. The letter grid
(password and name entry) takes typing (frlib `fl_typed`: letters, digits, space, symbol shift + M '.', DELETE,
ENTER) and the grid by Kempston joystick or cursor keys (`fl_joy`); Q A O P and SPACE type there. After a game over
`g_topten` makes the front end show the TOP TEN screen (`x_topten_show`) and go straight to the menu.

The shopkeeper (keeper.asm, page 80): `x_kpr_summon` when the shop potion starts logic.asm's countdown
(`g_hold` 1 / 2: hero.asm feeds RIGHT / LEFT until the hero faces him, then skips the hero's handler), `x_kpr_start`
when it runs out (frames loaded, walker at the level's spot, `g_hold` 3: hero frozen), `x_kpr_pass` each pass from
game.asm while `g_hold` = 3 (on touching the hero: `REQ_SHOP`), `x_kpr_init` at the level start.

## Guardian state the fixed code reads (engine.asm)

`g_guardian`, `g_grd_dead` (set at the death; logic acts on it), `g_grd_jar` (world 1-4 while the guardian's
sprites are in, for the HUD's guardian jar), `g_grd_hp` (its hit points), `g_shake_dx` (world 3's screen shake: added
to the view in hero_view only, never to `c_x`). The HUD calls `g2_hud` (guardian2.asm, same page) for the score panel,
which the original leaves out during a fight.

## Suspend and resume (suspend.asm)

SAVE AND QUIT (in-game options) saves the game to `/gods/suspend.dat`; the menu's CONTINUE QUEST loads it and plays
on (viewer.asm `resume`). It saves whole pages: fixed memory and the pages in `sus_pages` (0-2, 12-15, 26-27 and
the code pages 8, 79, 81-85, 95), each XORed with the page as loaded (`sus_src`: the .nex, kept open by the loader
at `nex_h`, or the level's files), packed. So: **a new page that holds state must go in `sus_pages` / `sus_src`**,
or it is lost on a resume (graphics and anything a level's files give back don't). A module's variables in its own
code page, or in fixed memory, are saved without anything to do. Fixed-memory variables that belong to the machine
rather than the game (state an interrupt changes, file handles, settings from gods.cfg) go in `sus_skip`, or a
resume would bring back the old ones. A save only loads in the build that wrote it (make.sh's build id).


## The frame round the picture (frame.asm, pzfx.asm)

NR `$4A` (the colour where no layer draws: on HDMI the band of the signal round the 320 x 256 picture) is black, and
everything that sets the display up says so (`game_screen`, the front end, frlib.asm's screens; global transparency is
`$E2`, which no picture uses). In play, `sfx` calls `fx_flash` first: the effects in `FX_TAB` light the frame (hurt red,
pickups gold, potions green, an extra life white, kills orange, a guardian's death, the tally fanfares) and
`fx_frame` (from `music_frame`) swells it a level a frame to the colour, then fades it a level every `fx_rate` frames.
The options' BORDER FLASH OFF (`opt_noflash`, gods.cfg byte 3) makes `fx_flash` start none.
Paused at 50 Hz, `snake.asm` (page 84, `x_snk_on` / `x_snk_frame` / `x_snk_off` from pause.asm) owns it: a text
ribbon round the screen (the world and the pause message), its outer rows in the HDMI frame's 8 lines above and
below the picture (copper: NR $64 makes copper line 0 screen line 248, so one list runs the bottom strip then the
next frame's top strip, written straight into the copper each frame while the picture is drawn), the rest on the
tilemap (tiles 150-171, the second palette's colours 6-10, the map's columns 0-2 and 37-39, rows 0-1 and 30-31,
its Y offset 0 meanwhile; its ring, text and tables in page 11 between the map and the tiles, `$C600-$C93F`). The
panel is columns 3-36. Paused at 60 Hz (no frame above or below the picture), `pzfx.asm`
(page 81, `x_pzfx_on` / `x_pzfx_frame` / `x_pzfx_off` from pause.asm) owns it: Layer 2 and the sprites hidden (only
the panel and the bars), and a copper list of its own, the pause's sky list (sb_buf) merged with a `$4A` MOVE every two lines,
whose values are rewritten each frame right after the frame interrupt (copper bars). `-DPZXTIME` records the raster
line at that update's start, after its drawing and at its end (`pzx_r0`, `pzx_r1`, `pzx_r2`): JNEXT 248 / 255 / 275
at 50 Hz, 224 / 231 / 248 at 60, ahead of the first line shown (264, 238).

## Feeding the music (music.asm)

The sample interrupt plays the music from a 4 KB ring (0.26 s) that `music_frame` refills each frame: the effects'
ring every frame, the music's from the card every frame but the one that finishes a pass `pass_early` began
(`pass_pre`: the busiest frame; the next frame reads for both, and `mus_fed` counts on meanwhile). Anything that
goes longer without frames must feed it: the three card-read helpers (`in_read`, `lv_read`, `fl_read`) call
`mus_feed` before each read (both rings topped up; registers and MMU7 kept), and so does the options screen's 80 KB
copy. If the ring still runs dry, the frame interrupt notices (`ring_watch`: 12 frames without feeding) and makes
both rings silent once, so the sample interrupt plays silence rather than the ring's old samples (a check in the
sample interrupt itself cost 4% of a frame). `-DRINGTEST` counts those silencings (`ring_under`): the front end's
transitions and the options none, a level start one (about 0.66 s before its music begins). After an effect,
`sfx_frame` puts the pan back to centred once its ring is silent (3 frames): a pan left at a side cost every sample
the interrupt's longer output path.

Timing note: `make_bundle.py` leaves the sound effects out when Amiga disk 1 is missing, and a bundle without them
runs about 2 raster lines a frame faster (the walk in level 1a: about 178 lines without the effects, 180 with them).
Compare frame timings only between builds made from the same originals.

## Pause and attract demo (pause.asm, attract.asm, pausefx.asm)

The pause keys are `pausefx.asm` `pause_key` (ENTER unless redefined as a control, BREAK); the main loop calls
`pause_check` before the H / START test. `x_pause` (page 8) draws only on the tilemap (its tiles and map, the second
tilemap palette; message lines 12 pixels apart, so a line 4 pixels into a row takes two tiles a character, top and
bottom halves: `pz_gt` makes each character's tiles as the messages need them, cached at `$C500`, `$C560`, `$C940` in
page 11, tiles 11-149) and puts the HUD back with `hud_init` + `hud_parts`, so Layer 2 and the sprites are never touched:
anything that draws the HUD must leave `hud_init` able to rebuild it from state. The pause stops the copper
(`sky_stop`) for its palette and builds the list again (`sky_pass`, `sky_apply`) for the panel and after it. The attract demo (`attract` set) plays the script in page 13 +
$1000 through `demo_keys`; `after_pass` ends it on any screen request, the main loop on any key. Its script depends
on the exact game (`scripts/attract_check.sh`); `ASMDEFS=-DDEMOLOG` logs x, y and energy per pass (page 1 + $0D70;
such a build runs each pass whole, no `pass_early`, so the log is each pass's start).
`rand16x` has its own seed, so sound effects never change the game's random sequence.
