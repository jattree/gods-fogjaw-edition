# Building Gods – Fogjaw Edition from your own originals

This repository holds no part of the original game. Everything the game folder needs besides the program is made
from your own copies of Gods, on your own computer. You can use the browser builder, the desktop patcher, or the full build.

- **The browser builder** checks your disk images and optional audio sources locally, then downloads the completed game folder as `gods.zip`. See [Run the browser builder](#run-the-browser-builder).
- **The desktop patcher** (section 4): the kit (the program, the Fogjaw ident, the attract demo's moves) plus
  `scripts/patcher.py`, which fills the kit in from your originals. This is what a player uses.
- **The full build** (sections 2 and 3): the same files made step by step by the build scripts, with the checks the
  game is developed against.

Every command runs from the repository's top folder. Each script explains its inputs, outputs and formats at its top.

## 1. What you need

### Your originals

The Atari ST disks are required. The rest are optional, and each adds something:

| Original | Gives | Needs |
|---|---|---|
| Atari ST Gods, disks 1 and 2 (Pasti `.stx` or raw `.st`) | levels, sprites, HUD, screens, fonts, the intro, menu, picker and options screens | required |
| Amiga Gods, disk 1 (`.ipf`, `.adf` or a WHDLoad install's `Disk.1`) | the sound effects and soundtrack 1, the Amiga title song | |
| DOS Gods, the full release (its disk 1 image, or the `PTITLE.RL` and `PGODSRLA.RL` to `PGODSRLG.RL` files), and the Roland CM-32L ROMs | soundtrack 2, Roland LAPC-I | Munt, ffmpeg |
| The SNES game's music as SPC files (16 files) | soundtrack 3 | libgme |
| The Mega Drive game's music recorded to FLAC (13 files, with their title tags) | soundtrack 4 | ffmpeg |

File names don't matter: every file is recognised by its contents, and zips are opened. The copies the game was
built and tested with are listed at the end of this document by size, MD5 and SHA-256. A different copy of the same
disk or music is accepted when its contents are recognised; every file made from it is then checked against the
SHA-256 of the file the game was tested with, and a data file that differs is reported as an error (a soundtrack file
that differs is only noted: another version of Munt, ffmpeg or libgme can change a few samples).

### Tools

- Python 3 with numpy (tested with Python 3.14 and numpy 2.5). Every script runs as `python3 -I`.
- sjasmplus with Z80N support (`--zxnext`, tested with 1.23.1), for `next/make.sh`.
- ffmpeg with the soxr resampler: the Fogjaw ident, the Roland and Mega Drive soundtracks.
- Munt's `mt32emu-smf2wav` (2.8.3) on your `PATH`: the Roland soundtrack.
- libgme (Game Music Emu), loadable as `libgme.so.0`: the SNES soundtrack.
- mtools: the SD card images for JNEXT.
- JNEXT 1.1.104 or later (or set `JNEXT` to its path), for the checks. Earlier versions draw the screen's top line
  partly from the previous frame. JNEXT's NextZXOS card image is expected at
  `~/.jnext/sdcard/cspect-next-1gb-fixed.img`.

## 2. Put your originals in place

```
python3 -I scripts/originals.py /path/to/your/originals
```

It recognises each file, copies the originals to where the build scripts read them (`out/zip`, `music/*/target`,
`music/dos/out/munt/roms`), and makes what the build reads besides: the intro, menu, picker and options screens from
ST disk 1 (`out/intro`, by `scripts/frontend.py`), the Fogjaw ident from `brand/ident-sound.mp4`, and the
soundtracks you have the originals for (`music/dos/out/sets/lapc1`, `music/console/out/sets/snes` and `md`).
`--no-music` leaves the Roland, SNES and Mega Drive soundtracks out (the Roland one takes a couple of minutes).
`out/`, `music/*/target` and `music/*/out` are ignored by git: they hold your files.

## 3. The full build and its checks

```
scripts/bundle.sh                        # next/make.sh, then make_bundle.py: out/bundle/gods
scripts/make_release.sh 2                # out/release/gods-fogjaw-edition-2 (and .zip): gods/, README, CHANGELOG, BUILDING
```

`out/bundle/gods` (and the release's `gods` folder) is the game: copy it anywhere on the Next's SD card and start
`gods.nex` from the Browser. A Next with 1 MB of RAM. With every original in place it is 81 files, about 117 MB.

The checks (all four must pass before a change to the engine is kept):

```
cd next && ./make.sh && cd ..                                                    # assembles; fails on errors and far calls
python3 -I next/test.py "out/zip/Gods (Disk 2 of 2).stx"                        # screens against the ST level data; also --hz60
python3 -I next/test_hero.py "out/zip/Gods (Disk 2 of 2).stx" next/test_hero_trace.tsv   # the hero against the original
scripts/attract_check.sh                                                         # the attract demo plays as recorded
```

`test.py` and `test_hero.py` run JNEXT headless (delete `out/next/test.img` afterwards). `next/test_hero_trace.tsv`
is the original game's hero, recorded pass by pass in the Hatari emulator under a fixed input script: positions, states
and counters only. `scripts/demo_run.sh OUTDIR DEMO.txt FRAME...` runs a test build with an input script and takes
screenshots and RAM snapshots; `next/engine.md` describes the engine and its test defines.

## 4. The desktop patcher

```
scripts/make_kit.sh                                    # out/kit/gods from this repository alone: gods.nex, the ident, data/attract.gdm
python3 -I scripts/patcher.py /path/to/your/originals --gods out/kit/gods
```

The patcher recognises each file, makes the game's files with the same functions as the full build, checks every
file it writes against the SHA-256 of the one the game was tested with, and says which soundtracks the game will
have. The soundtrack picker lists only those. `--no-music` leaves out the Roland, SNES and Mega Drive soundtracks.

`scripts/patcher_check.sh` checks the patcher against the full build (about 5 minutes): from every original the
patched kit is the full build's folder exactly; from the ST disks alone, and from raw `.st` and an ADF renamed in a
zip, it is that folder less what those originals can't give; ST disk 2 alone stops with a message.

### Run the browser builder

From the repository root, package the site and serve it locally.

```sh
scripts/make_web.sh
python3 -m http.server 8010 --bind 127.0.0.1 --directory out/web
```

Open `http://localhost:8010/`, choose both Atari ST disks, add any optional audio sources, and select **Build gods.zip**.
The first visit downloads the Python runtime from jsDelivr. The disks and audio stay in the browser.

For static hosting, deploy the contents of `out/web/` together. The site works in a subdirectory such as `/gods/`.
The package contains the builder scripts, the Fogjaw kit, and the audio renderer. Players supply their own game data.

The page says which version it builds. `next/version.asm` holds the number (the menu's FOGJAW EDITION 2.1, and the
whole of it, v2.1-20261205); `make_web.sh` puts it in `index.html` where `@VERSION@` stands and stops if the kit's
`gods.nex` does not carry the same.

## 5. How each part is made

- **The ST disks** (`stx.py`, `godsfs.py`, `extract_levels.py`, `unpack_boot.py`): the Pasti image is read sector by
  sector, the game's own file system and packer are undone, and `make_bundle.py`'s `st_data` converts the levels,
  blocks, sprites, HUD, fonts and full screens to the Next's formats (`data/`).
- **The intro, menu, picker and options screens** (`frontend.py`): every frame is drawn from disk 1's own data (the
  intro program's pictures, fonts, strings and palette tables, and the game's menu pictures), as a scene through its
  palette with the ST's fade steps. Which scene and which steps, frame by frame, is `scripts/frontend_recipe.json`:
  scene names and small numbers, no pictures or colours. The frames are encoded by `intro_frames.py`, the credit
  slides redrawn for this edition by `intro_credits.py`, and packed for SD streaming by `intro_pack.py`.
- **The Fogjaw ident** (`ident.py`): from `brand/ident-sound.mp4`, the studio's own video.
- **The sound effects and the Amiga title song** (`amiga.py`): Amiga disk 1's sound driver is modelled in Python
  (`music/amiga/scripts/sfx`) and replays each effect over the disk's samples; the title song is the disk's
  ProTracker module, played by `amiga.py`'s own player. Both are filtered down to 15,625 Hz with numpy alone, so every
  run gives the same bytes. `scripts/sfx_pack.py` packs the effects by `scripts/sfx_table.tsv`.
- **The Roland soundtrack** (`music/dos/scripts`): the DOS game's music banks are unpacked (PKWARE DCL implode,
  `blast.py`), the first MIDI of each bank is played twice through Munt's CM-32L and the second pass cut as a seamless
  loop (`render_roland.py`).
- **The SNES soundtrack** (`music/console/scripts/cut_snes.py`): each SPC is played by libgme; its ID666 tag gives
  one loop's length.
- **The Mega Drive soundtrack** (`cut_md.py`, `pack_md.py`, `loopcut.py`): each FLAC is decoded by ffmpeg and cut at
  its loop.
- Every soundtrack goes through `scripts/gms.py`: 15,625 Hz 8-bit mono with a loop point, all at one loudness
  (-13 LUFS), so the volume doesn't jump when the soundtrack is changed.

## 6. Things that can go wrong

- **`next/make.sh` fails.** sjasmplus can write a binary even after an error, so `make.sh` also checks the listing,
  and `check_far.py` refuses fixed code that calls banked code directly. Fix the reported line.
- **A soundtrack is missing from the picker.** Its originals weren't all found, or a tool is missing: the patcher and
  `originals.py` say which (`not made: ...`).
- **Sprites over the inventory, a frozen message bar.** The emulator doesn't latch layer order and tilemap scroll
  per line (JNEXT before 1.1.x). The real Next does.

## The originals the game was tested with

**Atari ST disk 1 (required)**

| What | Size | MD5 | SHA-256 |
|---|---|---|---|
| Atari ST disk 1, Pasti .stx | 1878258 | `b32359ed10e1e1eea80e978185c5a671` | `9472acea4602a09d445215be00d00b86ceb066c74d6b35cbd35a492f00f04d19` |
| Atari ST disk 1, raw .st image | 839680 | `bd529788954c3b54ab4c63b69799a74e` | `90db9e2c38e8bb3a2d1203304d890447a82507ec6ae79615ab2d0ac6521b1b26` |

**Atari ST disk 2 (required)**

| What | Size | MD5 | SHA-256 |
|---|---|---|---|
| Atari ST disk 2, Pasti .stx | 1879660 | `6e552b0645685645c7bd4c5155eb1404` | `c626adc1b3d3c54ce622f77e8635396bd23fcff05dcb0a1c49e852db2096d657` |
| Atari ST disk 2, raw .st image | 839680 | `d2a025b19407528b85be669d3e1425d6` | `f3d088d1c1b458a940fa9e00711a777fe60c94557be10437929f10af37e5d116` |

**Amiga disk 1**

| What | Size | MD5 | SHA-256 |
|---|---|---|---|
| Amiga disk 1, IPF image | 1049304 | `7b2a11eda49fc6841834e792dab53997` | `142ae787e7e21d3838091fdf9ed108f0354424d5500c7458308a53f32d8fdd37` |
| Amiga disk 1, ADF image | 901120 | `6a14f5facc9bc9883dab25a4f0e76953` | `6b5aa565da37ebc3f68cc264f15b41c7a68a426c26cc5304fb4e609274d18194` |
| Amiga disk 1, a WHDLoad install's Disk.1 | 772608 | `e7357157cfca8500c28193f7bd22730e` | `6fd394ea64659e68ee289b05eb23968caa40236b5a58e3a019cd7b25df64307e` |

**Roland soundtrack: the DOS game's music and the CM-32L ROMs**

| What | Size | MD5 | SHA-256 |
|---|---|---|---|
| DOS game, disk 1 (1.44 MB FAT12 image holding the music banks) | 1474560 | `70911f8ca972b68a0150f5fc03e53b93` | `cea8302a810eb88cd9140be0c6ba01df80675b72f044d5fb2869300a54630233` |
| DOS game music bank PTITLE.RL | 12302 | `6f9fa2bdb128452be4db0ce30c4351b6` | `12b31abf4cf8a28d1ed8bee4a90a7e2541906207e0de9038f82142f22b58c0a2` |
| DOS game music bank PGODSRLA.RL | 20575 | `195f65f626286c961fe1c836aa263e87` | `9459fcb744af2592c4e0018bc29f222ba07d92891aa8b2c67ed92fbd671364b6` |
| DOS game music bank PGODSRLB.RL | 13978 | `76921ff8fdf5851fce88c9c7eb2b657a` | `5849f5d4ac3eee23cf5cac18799751c6fcd90e2e1d561b0fb643f5b3f2852204` |
| DOS game music bank PGODSRLC.RL | 8948 | `473edd1ec69555d4475ea0c688f9b90a` | `625c1b37eab19f1248f5632440b3b676719cc7f125286a69d0c49bfa758cda04` |
| DOS game music bank PGODSRLD.RL | 9694 | `b40d9e52b79e9e49a5378700c647a558` | `69ebe1c52208ad7ab31ca01db207e9ff99961cae1689fb5b2437353f0e63db9b` |
| DOS game music bank PGODSRLE.RL | 9672 | `01cd6b347d12cab582ea4da2993bc437` | `98d5d11a5f3516b5f8bae334930ce75473c216eda57686f211a6ce2a93e9a326` |
| DOS game music bank PGODSRLF.RL | 7901 | `0b2272a9f37916f1e0c298c969f4cf6e` | `168d52130858a098fa00ae41e039ae982ba6d15ccf6b9a3f1783b8747925c15a` |
| DOS game music bank PGODSRLG.RL | 16920 | `62cc942a9f7d093a556be5d60a97132a` | `bbb9c7153a8202d3f5e535314bba46de4e766567c6600ab37c1e215e21d1fd1e` |
| CM-32L control ROM | 65536 | `bfff32b6144c1d706109accb6e6b1113` | `08d68695e5bff6bbcbb751d6e4453db9f5ead0b5f41e86480798a04376dfe090` |
| CM-32L control ROM | 65536 | `099552dcbc6a94bb0d2abf1281873fa1` | `c8aea5fb1b28183523601bbc5fd7e2f48397c1cb26f8687d240333c2190e83e2` |
| CM-32L PCM ROM, first half | 524288 | `f7909bed95b04d8dc4cc47970e2bc3e6` | `5ed28de779c05b35e456cc95bdd4f520ea1b8d3079c6809fd49ae061fee9f763` |
| CM-32L PCM ROM, second half | 524288 | `89e42e386e82e0cacb4a2704a03706ca` | `d9164063f293410cf33f2f64cdcea6893b44723fe41938e07ec9aef58b406238` |

**SNES soundtrack: the game's music as SPC files**

| What | Size | MD5 | SHA-256 |
|---|---|---|---|
| SNES music file (SPC): Mindscape | 66088 | `7c7a02d800dab53e72415333a7ac5af8` | `0de09bf2450bb9e13b92fdcfc299c9cea57af503c394268bd9a8b81bd39f0beb` |
| SNES music file (SPC): Bitmap Brothers | 66088 | `9bbcb1df88702e371827bedb8b32c3eb` | `0246b9d9d3891a0228bb6b1868cc0cad31f056adb0a629bdb28d5b03ed551ebd` |
| SNES music file (SPC): Introduction | 66096 | `775e6f15e60a99ad47b146ab97096887` | `90424e280efb508bc65cd49c03b77ba22cd5d3b2f26fdf6f8a0a759054996342` |
| SNES music file (SPC): Main Theme | 66096 | `00a2ed4c7ddd0fe188e337285d5b247a` | `feee70767b81d140d1f078a7e01f9b4961cb4ad92e44746f1eb0a57b72e81bc2` |
| SNES music file (SPC): Start | 66088 | `0dde80915c8cb4aa03b5b785ca5b275f` | `254856fecfec545968b82e15e7e4f56b3920bf655867b4d9d0189ff7bfbef28e` |
| SNES music file (SPC): The City | 66096 | `0bd6c7f2f0fe957063721438d66f6fd2` | `06c49cbf998bb865945e1ffb9c90c0a582cc4aa9cf77cc3681ee06c7542b416a` |
| SNES music file (SPC): Game Over | 66088 | `537786a082f0a1d700c1b6d46d6c449b` | `496652f3452dbfe3f62f5880215130484327a6b73ace0afa3634a9cf852c3fa7` |
| SNES music file (SPC): High Score | 66096 | `668b5e194bcbc45d7c2c038c4294c9c6` | `353704c3c26e7449c151cd544d9b313298460146ce93d200ac294a8501c442fd` |
| SNES music file (SPC): Stage Clear | 66088 | `9d895ad762383b12bbd92e52ac70a939` | `47a5e286e43d69febbc5424561eca4ef9a1e1311066e33271c0b02c4b9d82732` |
| SNES music file (SPC): Shop | 66096 | `770a28fc7fd677831f63c87ff5c9c4e4` | `b3e34b30f396ae1d08d98a66cb3c705a91d1176358a92e4cdc5311916156a065` |
| SNES music file (SPC): Boss | 66096 | `1314f79de3e1060d7a4e6daeda0895f3` | `3db2dd2c749573ba411e973a62044e3f79572edcf2424b3715ab63f0039f17d9` |
| SNES music file (SPC): The Temple | 66096 | `8b75cae07b0ba3ec5016a01d15b09127` | `6410150efcff7e22dd2b66a96a5488818bfe8d9e3e9482199b053593c3d2c4cb` |
| SNES music file (SPC): The Labyrinth | 66096 | `f421f464804277536c4301969ff50310` | `04a028f9f4303797365b860aa9e77b0e1b952538d4f700063642f346c94f7570` |
| SNES music file (SPC): The Underworld | 66096 | `ac76e57acb02b49ce4dcbda3ff328e6b` | `6e4b2897629f7126ea4d203c3fde8c2c8f57e180f81cff002d5f5c06533ce88d` |
| SNES music file (SPC): Immortality | 66096 | `594d4c5c5d0e94030147e3680f9efa29` | `c2140c1cbfd95f008697ae1fb33cf455b309347cee781878184829878b5a9e2e` |
| SNES music file (SPC): Unknown Jingle | 66088 | `d8a86accefcad5a8081380f658c4821b` | `13b42971f09de9ed5a32a5035ecb1ad67a19871f2401fecbb909ad67fe318ff4` |

**Mega Drive soundtrack: the game's music recorded to FLAC**

| What | Size | MD5 | SHA-256 |
|---|---|---|---|
| Mega Drive music file (FLAC): Intro Tune | 12537255 | `b7881f11711614416f29df0d21da4718` | `f25ca881b67c9f10820e6c59064e0f1b89f7102f4968741b957347382e50e39b` |
| Mega Drive music file (FLAC): Title Tune | 19761491 | `2a39226c948b836634904dee7853f4c6` | `7445fd6d5fc2ed4d978d2f746b7b5b18065bd2a555d1f297edc44a53adc2825c` |
| Mega Drive music file (FLAC): Level 1 Tune | 20043393 | `15f95b3d3770fe58c5d062bfd2e4b7f4` | `24de2a04ff63a140b48cf738099971d79c45ecd6248a5099e1de958f68e5c3b0` |
| Mega Drive music file (FLAC): Level 2 Tune | 18565363 | `9838d2eea758f3123978618507ea2e69` | `deec9798c9bdfb46ffee4c687494f168316108c0e6a2ed01ba56c9a526001216` |
| Mega Drive music file (FLAC): Level 3 Tune | 17352693 | `b8dde82cd61decd1ca282793c44612d8` | `a14d4a2f0a2aae2360ebe94fcfae46069bb18c505523e580968fccb1c90556e9` |
| Mega Drive music file (FLAC): Level 4 Tune | 18259705 | `b9458daadb2a2b5fb5bd8388003fb539` | `246a9d9754afc7d826fcbdab8f0ee5b1d9ed144272d11446191f69734f3a3ed5` |
| Mega Drive music file (FLAC): Shop Tune | 9921896 | `00f16b193dd225e9e1d2af5ee371df74` | `870b38fd8973145ede23fe4bbf45834f654c8c46f431d009d35ab04c36fc5a48` |
| Mega Drive music file (FLAC): Guardian Tune | 8515748 | `eb9c9b6ef37b296041c5456702d7d1dc` | `afdfef03f4722dbc9a589b5b698324f019b11c4ce49ad2210c369f90d6c2478e` |
| Mega Drive music file (FLAC): End World Tune | 165275 | `56b59cdf6e84c67acf37ca816c5d304c` | `88d8eef79311dd7c7b2e6c1e5177c4e2a3c09deff82ac7710e6b853874aa3eca` |
| Mega Drive music file (FLAC): End Level Tune | 240657 | `db30f305e2687779b3c8615d77de4629` | `7b124c15e0870cd11731071ccc28676e8ef509ef9d96e79791f4aeda528ada31` |
| Mega Drive music file (FLAC): Game Over Tune | 289002 | `3c45c06ad7a938f0c955fe9c1420f4c4` | `ffcb713862a206d3909ec45c49766ed62de081382c7e08fb67c21ccb97aaf941` |
| Mega Drive music file (FLAC): High Score Tune | 11053681 | `4dca749529112c471925f3cab0b22db6` | `8ae492cc808180a18b566e6f0b1cc3b08d6b88291676279af048a097e02be39c` |
| Mega Drive music file (FLAC): Complete Tune | 29323052 | `48a7214b9e5baa6652ccce420c9b0db6` | `a1a7b77ff34f7713bac8f60b5136d2dbcac9b369cb9738e91ccd8a773ff3c728` |
