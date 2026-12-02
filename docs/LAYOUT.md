# Repository layout

From the [README](../README.md).

| Path | What it holds |
|---|---|
| `README.md` | this guide |
| `CONTRIBUTING.md` | how to work on the code: the build, the checks, the engine's rules |
| `LICENSE` | GNU General Public License version 3 |
| `docs/DESIGN.md` | the decisions behind this edition |
| `docs/ORIGINALS.md`, `BUILD-AND-CHECKS.md`, `LAYOUT.md`, `HOW-IT-WORKS.md` | the tested originals, the build and the checks, this table, how it works |
| `docs/FORMATS.md` | every file the game reads from the SD card |
| `docs/SOUNDTRACKS.md` | how the sound effects and the four soundtracks are made |
| `release/README.md`, `CHANGELOG.md`, `BUILDING.md` | the player's guide, the releases, the build in detail |
| `next/viewer.asm` | boot, the main loop, the interrupts' setup, and the includes of every module |
| `next/engine.md` | the engine: memory map, pages, far calls, shared state, APIs, sprites, copper, sound feeding |
| `next/hero.asm`, `items.asm`, `weapons.asm`, `monsters.asm`, `waves*.asm`, `guardian*.asm`, `familiar.asm`, `logic.asm`, `walls.asm`, `keeper.asm` | the game's systems, one module each |
| `next/game.asm`, `engine.asm` | one game pass, the shared state and the requests a pass makes |
| `next/sprites.asm`, `sprcache.asm`, `smooth.asm`, `smmatch.asm`, `levels.asm`, `sky*.asm`, `hud.asm` | display: sprites and their pattern cache, smooth movement, levels, the copper, the HUD |
| `next/music.asm`, `sfx.asm`, `sdstream.asm` | sound: the streamed soundtracks and the effects |
| `next/intro.asm`, `front2.asm`, `frlib.asm`, `options.asm`, `shop.asm`, `ending.asm` | screens around the game |
| `next/pause.asm`, `pausefx.asm`, `pzfx.asm`, `snake.asm`, `frame.asm`, `suspend.asm`, `attract.asm`, `folder.asm` | pause, the frame effects, save and continue, the attract demo, finding the game's folder |
| `next/make.sh`, `check_far.py`, `build.py` | the assembly, the far-call check, the `.nex` builder |
| `next/test.py`, `test_hero.py`, `test_hero_trace.tsv`, `attract.txt` | the checks and their data (the attract demo's moves) |
| `scripts/originals.py`, `bundle.sh`, `make_bundle.py`, `make_release.sh`, `make_kit.sh` | the build |
| `scripts/patcher.py`, `patcher_check.sh` | the patcher and its check |
| `scripts/stx.py`, `godsfs.py`, `extract_levels.py`, `extract_all.py`, `unpack_boot.py` | reading the ST disks: images, file system, packer |
| `scripts/sprites.py`, `hud.py`, `frontend.py`, `frontend_recipe.json`, `intro_*.py`, `picker_make.py`, `ident.py` | sprites, the HUD, and the intro, menu and picker screens |
| `scripts/amiga.py`, `sfx_pack.py`, `sfx_table.tsv`, `soundtracks.py`, `gms.py` | the effects, the soundtracks, the stream format |
| `scripts/demo_run.sh`, `attract_check.sh`, `make_sd.py` | running test builds in JNEXT from an SD image |
| `music/amiga/scripts/sfx/` | a model of the Amiga game's sound driver, which replays each effect |
| `music/dos/scripts/`, `music/console/scripts/` | the Roland, SNES and Mega Drive soundtrack converters |
| `web/`, `scripts/make_web.sh`, `make_web_audio.sh`, `sources.py`, `check_web_zip.py`, `web_check.sh`, `web_check.js` | the browser builder and its checks (`release/BUILDING.md`) |
| `assets/readme/` | the README's pictures, and `source/make_readme_art.py`, which draws them |
| `brand/ident-sound.mp4` | the Fogjaw ident, the studio's own video |

Ignored by git, and made on your computer: `out/`, `music/*/target/`, `music/*/out/`, `next/build/`.
