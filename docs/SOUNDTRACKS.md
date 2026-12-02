# How the sound effects and the soundtracks are made

The game plays its music from the SD card as 8-bit mono at 15,625 Hz (`docs/FORMATS.md`, `.gms`) and mixes the sound
effects over it. Every file is made from your own originals by the scripts below; `scripts/soundtracks.py` and
`scripts/amiga.py` run them for the patcher and for `scripts/originals.py`, and recognise each source by its contents.

## One format, one loudness: scripts/gms.py

Every track of every soundtrack goes through `gms.py`. It scales the track to one loudness, -13 LUFS (ITU-R BS.1770
integrated loudness, full scale being the Next DAC's range), so switching soundtracks doesn't change the volume
(equal RMS was not enough: tracks then differed by about 4 LU). Peaks above a knee are soft-limited sample by sample,
so a loop seam stays continuous, and the gain is corrected once for what the limiter takes off. It writes the "GM"
header with the loop start and the samples.

## The sound effects (Amiga disk 1)

`scripts/amiga.py` reads Amiga disk 1 (an `.ipf`, decoding its standard AmigaDOS tracks; or an `.adf`; or a WHDLoad
`Disk.1`, which is already that image). The Amiga game keeps the ST's own file system on those tracks. From its files:

- the game program `bm.2`, unpacked with the ST's own unpacker, and the samples `sound1.bin` to `sound3.bin`;
- `music/amiga/scripts/sfx/` is a model, in Python, of `bm.2`'s sound driver: it replays each effect's instructions
  over the samples on the Amiga's channels, mixed to mono at 62.5 kHz, then filtered down to 15,625 Hz with a
  Kaiser-windowed sinc at 97% of the new Nyquist frequency;
- `scripts/sfx_pack.py` packs them by `scripts/sfx_table.tsv` (which effect number uses which
  Amiga samples, and their level): each scaled to its level plus 8 dB (the Amiga played them over silence, the Next over
  the music), stored signed, the gameplay effects first (the long fanfares, the game-over jingle and the guardians'
  effects are left out for space). The game calls effects by the ST's numbers.

It uses numpy alone, so every run gives the same bytes.

## Soundtrack 1: the Amiga title song (Amiga disk 1)

The intro program `bm.1` (unpacked) holds a ProTracker module, the title song. `amiga.py`'s own player renders it (the
module needs only speed, set volume and portamento), mixed to mono, filtered to 15,625 Hz, cut at the silence after
its end, and written by `gms.py` to play once: `music/amiga/title.gms`. The Amiga set has only this track; in the game
the other tracks play from the Roland set.

## Soundtrack 2: Roland LAPC-I (the DOS game and the CM-32L ROMs)

The PC version's Roland score, as the LAPC-I (CM-32L) plays it. An MT-32 leaves most of its drums silent.

1. The DOS game's music banks `PTITLE.RL` and `PGODSRLA.RL` to `PGODSRLG.RL`, read from its disk 1 image (a FAT12
   reader in `soundtracks.py`) or given as files, are packed with the PKWARE Data Compression Library's implode:
   `music/dos/scripts/blast.py` undoes it.
2. `rl_bank.py` finds the standard MIDI files inside each bank; the first one is the track.
3. `midi_double.py` joins the MIDI to itself at its end-of-track, as the game's player loops it, so the second pass
   starts with the first pass's notes still ringing.
4. `render_roland.py` plays it through Munt's `mt32emu-smf2wav` (the CM-32L machine, with your ROMs: the control ROM
   and the two halves of the PCM ROM), resamples with ffmpeg's soxr, takes the second pass as one loop, blends the
   last 30 ms with the audio just before the loop start so the jump back is seamless, and writes the 8 tracks
   (`title`, `menu`, `world1` to `world4`, `shop`, `boss`) through `gms.py`.

## Soundtrack 3: SNES (16 SPC files)

An SPC file holds the SNES sound chip's state, playing one track. `music/console/scripts/spc_render.py` plays them with
libgme (Game Music Emu). Each file's ID666 tag gives its title (which says which track it is) and the length of one
loop. `cut_snes.py` renders each, puts the loop start one full loop in (past any intro), refines the loop length there
by correlation, keeps the intro and one loop, blends the last 20 ms into the audio before the loop start, resamples
to 15,625 Hz and writes it through `gms.py`. Tracks tagged under 15 seconds are jingles and play once.

## Soundtrack 4: Mega Drive (13 FLAC files)

Recordings of the Mega Drive game's music, two loops and a fade each, recognised by their title tags.
`music/console/scripts/cut_md.py` holds each track's intro and loop lengths; `loopcut.py` decodes the FLAC with ffmpeg
(mono, 15,625 Hz), refines the loop length to the sample by matching the second pass against the first, and keeps the
intro and exactly one loop (jingles play once); `pack_md.py` writes them through `gms.py`.

## Byte for byte

With the same tool versions, every file comes out the same as the release's: `scripts/patcher.py` checks each against
the SHA-256 of the file the game was tested with. The effects and the Amiga title song use numpy alone and always
match. The Roland, SNES and Mega Drive tracks go through Munt, libgme and ffmpeg; another version of those can change
a few samples, which the patcher notes but accepts.

## In the game

`next/music.asm` streams the chosen soundtrack's tracks from the card into a 4 KB ring that the sample interrupt plays
(`next/engine.md`, "Feeding the music"); `next/sfx.asm` plays the effects from a second ring, panned left or right in
five steps by where they happen on screen. At start the game probes which soundtracks are on the card (each set's
`title.gms`); the picker and the options list only those.
