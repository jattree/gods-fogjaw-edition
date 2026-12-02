#!/usr/bin/env python3
"""The Gods patcher: fills in a Gods – Fogjaw Edition folder from the player's own original copies.

  patcher.py SOURCE... [--gods DIR] [--no-music]

SOURCE: files or folders (searched, zip archives included) holding your originals. The patcher works out what each
file is from its contents, so names don't matter (except the DOS game's P*.RL files, when they aren't on its floppy
image). --gods: the game folder to fill in (it holds gods.nex), by default ./gods. --no-music: leave out the Roland,
SNES and Mega Drive soundtracks (the slow part).

What it uses (release/BUILDING.md has the details and the copies we tested with):

  Atari ST Gods, disks 1 and 2 (Pasti .stx or raw .st)   levels, sprites, HUD, screens, fonts, and the intro,
                                                        menu, picker and options screens (frontend.py): required
  Amiga Gods disk 1 (.ipf, .adf or WHDLoad's Disk.1)     the sound effects and soundtrack 1, the intro song
                                                        (amiga.py; no other programs needed)
  DOS Gods (full release) + Roland CM-32L ROMs            soundtrack 2, Roland (needs Munt and ffmpeg)
  the SNES Gods SPC set                                 soundtrack 3 (needs libgme)
  the Mega Drive Gods music as FLAC (13 files)         soundtrack 4 (needs ffmpeg)

(soundtracks.py says more about the last three.) The game's soundtrack picker lists the soundtracks in the folder.

Each file it writes is checked against the SHA-256 of the file the game was tested with (EXPECTED below), so a
different dump of the same originals is fine as long as it gives the same files; a data file that differs is
reported as an error. A soundtrack file may differ when another version of Munt, ffmpeg or libgme made it; that is
only noted. The game folder starts with only our own files: gods.nex, the Fogjaw ident (ident.gin, ident.gms) and the
attract demo's input (data/attract.gdm).
"""
import argparse
import hashlib
import io
import sys
import zipfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "next"))
sys.path.insert(0, str(HERE))
import amiga  # noqa: E402
import build  # noqa: E402
import frontend  # noqa: E402
import picker_make  # noqa: E402
import soundtracks  # noqa: E402
from extract_levels import godsfs  # noqa: E402
from make_bundle import st_data  # noqa: E402

# the copies release 1 was built from (release/BUILDING.md)
TESTED = {
    "9472acea4602a09d445215be00d00b86ceb066c74d6b35cbd35a492f00f04d19": "ST disk 1 (.stx)",
    "c626adc1b3d3c54ce622f77e8635396bd23fcff05dcb0a1c49e852db2096d657": "ST disk 2 (.stx)",
    "142ae787e7e21d3838091fdf9ed108f0354424d5500c7458308a53f32d8fdd37": "Amiga disk 1 (.ipf)",
    "6fd394ea64659e68ee289b05eb23968caa40236b5a58e3a019cd7b25df64307e": "Amiga disk 1 (WHDLoad Disk.1)",
    "cea8302a810eb88cd9140be0c6ba01df80675b72f044d5fb2869300a54630233": "DOS disk01.img",
}

# the files as the game was tested with them: path in the game folder -> sha256 (picker.gin: with all four soundtracks)
EXPECTED = {
    "intro.gin": "3783bdc661554a05101bc4ca30f643d8ca73e945c9ad058adb316453ac5c6f4a",
    "menu.gin": "f96739e4ef0874595aa1ec281ac1e9c706f55150e3d30f7092034756e23feaf8",
    "options.gin": "a7b242c63adfdfcf72ba54e86fc5edeb47eb53d4f0ef021cf601db5aee8c86c5",
    "picker.gin": "149654dc187b3d12be1df6dff4bd95b16fb52214a06cbcbbbb238d50786f8869",
    "data/backscr.gsc": "c3ae63aadacd8f3639cbca789ecefa448099bef487d81640ff7bddf81bcdc37f",
    "data/font.gfn": "4dfa8fd042a1bdd51583d21468e78764bb98f527d26b93541642e8bdace4de95",
    "data/hud.gfx": "9130793923a33286d9abe5391324456e7abc436ee65b6857979de25558e97acb",
    "data/lev1a.gld": "2f9c39db35728821e8dd2227937cd183d44721a3fe3e06c22e435424e1478c9a",
    "data/lev1a.gtb": "6144b8969902c05353b728a8e817e06d59502ad80c9ebb7af7a3d497cf10ed3d",
    "data/lev1b.gld": "9ef8ca8fd7f0b21b833105240e008f95d1d3f78539eadded1b076d08671e7ad7",
    "data/lev1b.gtb": "51237d4eb7abf132d95d2f7b3092f25c4efb672846093238e4521396139f53a1",
    "data/lev2a.gld": "93bc1d8b993f3284ee172412384609d0b74ef479547ea9654cf790a09b99d730",
    "data/lev2a.gtb": "45935c0b78f8625956d950fb2b93bccef54035574c1d46d18665c27e1f9f6505",
    "data/lev2b.gld": "dde39345e75746f60a24dad10318a5193ec35600ad2b070690ed6e03d49089c9",
    "data/lev2b.gtb": "2ef65cbd992724831e635746a867a981e5e36681fc42c1a1b2fcba328712fb7d",
    "data/lev3a.gld": "fbc9b5d9ec8da2ede96924aa365c8aa14f6c9ebef1626616ea4a51f2b6ea592e",
    "data/lev3a.gtb": "00a0957f05659322b8b7d7f7c856d9a5ed17b0f475d0454e13547a72a3536c3d",
    "data/lev3b.gld": "c8994cbb8baee283b3620d0be5e985d2fdd2d6b35c7d587f57c966daa9726d18",
    "data/lev3b.gtb": "84c0ff57dc87de78d81e0481599d035a3b0f98c5796df356e741d46b2c36c89c",
    "data/lev4a.gld": "d9e3802d82cd04bfacef07c39816bf547ce55f1b534db03d3ec5d6887561ed72",
    "data/lev4a.gtb": "c29aa37bebb4146870c85839074beb6386fbff0805750513d4c4c7e8238aca75",
    "data/lev4b.gld": "71cebe7d994671f4f37d86566e7c01741419a8ca86efd6ca524bbfd271019b25",
    "data/lev4b.gtb": "c1f2c1f554284e5431ab6b5face7b2b5e97638fe8e157514fa67a27bd40c08e8",
    "data/payoff.gsc": "87297a064d031572fd9ecf27f81b165ed6384bbb305b52b867a6c4769a972d04",
    "data/shop.gsc": "980ca49178c1c8e1d90b9548fe4d783ac9578ce18ae25d27679947cae708203f",
    "data/smlfnt.gfn": "a5f59fa1579505bcbc3b1ab39b5ef711d7b16ec3129138c119e8badb881b860e",
    "data/sprfix.gsp": "35e649f9da7dd388c9370f5857b915645bcc74ce4d8659f21be3fc02c1ee6ddf",
    "data/sprgrd1.gsp": "b198f60633aaac1b429d5b36b8ed6d43cb0ea0e5a869bd3f730ae1671788eceb",
    "data/sprgrd2.gsp": "78b30b2824d3417ab466aae5773242058029deac26c4e960ada0dcaedcc07421",
    "data/sprgrd3.gsp": "a08499226412fc0f5808bdec72ae411c17a26d4d207e40efa92950e158e7ef8a",
    "data/sprgrd4.gsp": "230549e7bad9b56569f3b46ddc2446617955aa7cc5a254b63ec9200e701d532a",
    "data/sprkpr.pat": "c7c1f0606cec242d6e46e534f0667bd86abc9da27c6fb76cb8bb984b3046a2d6",
    "data/sprlev1.gsp": "50f4ed2249d03211ce848b676640b3ba60226d7cde574a41bcb01df549cdabdc",
    "data/sprlev2.gsp": "89fd61e4c62ba2ce4bc2f5ef1cce44ea54be47ad3a60d657421593203f4ab21d",
    "data/sprlev3.gsp": "ebb1d2c4be4e77840252d27d2cf17c2f9266c9b211b69ff545fe58992676a06b",
    "data/sprlev4.gsp": "21c372617e426de2bf925356af5483f3d149e8f774b513b8eccc4aec6063d0df",
    "data/sprshop.gsp": "393d061e5162ad0b9e5bb9fe2748b442719c9f69a01bfe5fa4f00819c1013580",
    "data/sfxfe.gsx": "b0e2be642e6c6f589b008c3b44d800402a370c167cea96f5693685a487d3fb0d",
    "data/sfx.gsx": "11f85e535e57bf083793c6a347de26951b241c3be5ce4272bd71ea47d85d2040",
    "music/amiga/title.gms": "ddcc50ff63ccf6615aa9f2340e50c51a0d7450f2d8678aef1ec775697ff41dfb",
    "music/lapc1/boss.gms": "abf51d0ab19c0a34efcd83a97a9f280672e8a6d6894993c8dc2eac3848731019",
    "music/lapc1/menu.gms": "3ae90ad5ef7cdef0dcef5b4e14bf7481b4da9634a66737e155ec6e6ed3443f4b",
    "music/lapc1/shop.gms": "af8dd82bac1087df98cc1df4c939e0a8f1f4795350e4c45e10e66e1032a87322",
    "music/lapc1/title.gms": "971bf61f8fab497c7621c89c1c8681467c74e701d262b7e4d79a5c3b6c4ae96a",
    "music/lapc1/world1.gms": "4a5d907036a559d80f29d5d6d995982f3e03ea55114ee12076dad0138d182b06",
    "music/lapc1/world2.gms": "62153054a9e9684c52923c925b5510cda6acffad9fbad3eab2cecc108c08236f",
    "music/lapc1/world3.gms": "bced8b3043d237a6a4b6f4cccef0cb4ca2e30249bab8f8a9f1c33b670257a2aa",
    "music/lapc1/world4.gms": "9b1477fd7bb2d19236d1ac61bbfcd50397f7ffb7d6c91e834420b38996201e31",
    "music/md/boss.gms": "f11848c445b625ccdbe33694038e34a894bddd423db1497cb6b1726ca92e6eff",
    "music/md/complete.gms": "49f4f5b7ef9a8f21d406a1d6a84d7d9bb7007e78c95d713ad4dbccdc7f542552",
    "music/md/gameover.gms": "7f92ffef3b7bc84024d99d555c56ad6e3bececbab25c91b11b8e66fe7e3b2648",
    "music/md/hiscore.gms": "e5ff4c715b52b3c3206da3f4055848044929408c739a58873295abd3c1a667ad",
    "music/md/levelend.gms": "db2612ae84340368701163a6066af52374c80553190935915e612e0b1da4b1da",
    "music/md/menu.gms": "347cbadfeb9f5d8d9f7a979a193a8c2d7dd148380b49e1d7fa68e34896922f23",
    "music/md/shop.gms": "f9114649f0bdf2fd01bf0502df60b61b84bac37f891080d69e6223bcd4a590f5",
    "music/md/title.gms": "f625c5caf77eb55b91feea593878e419029c1e18278e053dfc13ae631e1d0b9c",
    "music/md/world1.gms": "d0f6af4a0bd5940f6864b8512cf2b88f667cb8a3a79191612a099bdd0411d86d",
    "music/md/world2.gms": "780852ecda30bcc53d886d454d299f2aed36ba9f6827721b38cb801bdf1ed86a",
    "music/md/world3.gms": "13a3bc544a8295810edeb2c43a9ea59b37a6684a1f116fa43fab1f5e547223b5",
    "music/md/world4.gms": "161fa735d0809df6939e749d38494323228343a4612c5f88e65a118db82f372c",
    "music/md/worldend.gms": "2f39bed9601f7dd8beb82ed67a3c2301966c829d80073280671ccfa46b4b413e",
    "music/snes/boss.gms": "4e926898a5c969e331eebdd122016783134c8f7931cf3103393fcaf815716839",
    "music/snes/complete.gms": "bff9ffe4508e9990fc771d56d7af5d334c7761e48394ddca88fbfdae10f0c425",
    "music/snes/gameover.gms": "3d8bea1be7002fc0969dc567fbc67c9d6dfa92dabe0cdd2a8f8764f1ea9d32e5",
    "music/snes/hiscore.gms": "80235e4c1279dc83106b4a2d51a595dc1718dabda77e32c7166beba31ee4a7ff",
    "music/snes/jingle.gms": "6f86c0a1f9fcc72eb25afc1422dbaee3c4d2829fcddbbf6683dd616605f966d9",
    "music/snes/levelend.gms": "7d52dd748fc5f9f07dab1004398aa13d43e1afe484788f95495426899b2b1540",
    "music/snes/logo1.gms": "8b7a62e6c4ff7355cd5912af1b8bdb0bfa9fcd6c62ce40e3b9d13e9681b2a1d6",
    "music/snes/logo2.gms": "f20c8653113fafa93ed4a712b8fdb9873bcda94ef27520f8bb8599c26a836eeb",
    "music/snes/menu.gms": "4e5e044bdd28575fca32178895e4bc1f15a069b859896ac1da2a8a2c850713bc",
    "music/snes/shop.gms": "01062cc6638a81d73c466bdd0cb98226f66cfb269ca5bf8dee6c94af03d54b09",
    "music/snes/start.gms": "2a6c9d56dd30d3443982458ba798313b27f12f8c9dcd90c8af93536e8ac25637",
    "music/snes/title.gms": "84baa9d86522f1091723094526c21f0b25eaf7ef69d753d1670c6fd99bb297b5",
    "music/snes/world1.gms": "4932811fee2807ffa37d693ff7c53e863fa55227e7aad5ae0c76fc699bdea661",
    "music/snes/world2.gms": "126dbe81fcbb8fff3c2a7f5c8e8a98704d487486a64534905fc81ec9745f904b",
    "music/snes/world3.gms": "21209c0e0dc3b86080debd93801ee64f36c4005d752819b405623eece34c7e7a",
    "music/snes/world4.gms": "14b3a3c1903ab57438e021dec79004e7735180aa38de5b75b798386556a22176",
}

ST_SIZES = range(360 * 1024, 1024 * 1024 + 1, 512)     # raw .st images: single/double sided, 9-11 sectors, 80-84 tracks
MAX_FILE = 64 << 20                                     # (bigger files aren't any of the originals)


def candidates(sources):
    """(label, bytes) for every file under the sources, zip members included (one level)."""
    for src in sources:
        src = Path(src)
        paths = sorted(p for p in src.rglob("*") if p.is_file()) if src.is_dir() else [src]
        for p in paths:
            try:
                if p.stat().st_size > MAX_FILE:
                    continue
                data = p.read_bytes()
            except OSError:
                continue
            if data[:4] == b"PK\x03\x04":
                try:
                    with zipfile.ZipFile(io.BytesIO(data)) as z:
                        for m in z.infolist():
                            if not m.is_dir() and m.file_size <= MAX_FILE:
                                yield f"{p.name}:{m.filename}", z.read(m)
                except zipfile.BadZipFile:
                    pass
            else:
                yield p.name, data


def identify(data):
    """-> 'st1', 'st2', 'am1' or None. Gods on the ST and the Amiga keep the same file system: ST disk 2 holds the
    level maps (the Amiga's disk 2 too, with its own redrawn levels and its dragon, amdragn.dat: not taken), ST disk 1
    the front end's files and the packed game program outside the file system, Amiga disk 1 its programs bm.1, bm.2
    and the effects' samples."""
    if data[:4] == b"CAPS" or (len(data) in ST_SIZES and data[:4] != b"RSY\0"):
        try:
            if amiga.is_disk1(amiga.disk_files(data)):
                return "am1"
        except Exception:
            pass
    if data[:4] != b"RSY\0" and len(data) not in ST_SIZES:
        return None
    try:
        files = godsfs(build.disk_image(data))
    except Exception:
        return None
    if any(n in files for n in ("bm.1", "bm.2", "amdragn.dat")):
        return None
    if "clev1a.map" in files and "calfils.0a1" in files:
        return "st2"
    if "tocache.bin" in files and "cgodfont.pi1" in files:
        try:
            import hud
            hud.game_font(data)                 # (the game program, outside the file system)
        except Exception:
            return None
        return "st1"
    return None


NAMES = {"st1": "ST disk 1", "st2": "ST disk 2", "am1": "Amiga disk 1"}


def make(found, sets, gods, say=print):
    """The game folder from the originals found ({'st1', 'st2'[, 'am1']: bytes}) and the soundtracks made ({set:
    {role: .gms bytes}}), written into gods (which holds the kit). Every file made is checked against EXPECTED.
    -> (made {path: bytes}, installed [soundtrack dirs], bad [data files that differ], notes [soundtrack files that
    differ])."""
    say("making the levels, sprites, HUD and screens from the ST disks...")
    made = {f"data/{n}": b for n, b in st_data(found["st1"], found["st2"]).items()}
    if "am1" in found:
        say("making the sound effects and the Amiga intro song from Amiga disk 1...")
        files = amiga.disk_files(found["am1"])
        made.update({f"data/{n}": b for n, b in amiga.sfx_data(files).items()})
        made["music/amiga/title.gms"] = amiga.title_gms(files)
    for name, tracks in sets.items():
        made.update({f"music/{name}/{role}.gms": b for role, b in tracks.items()})
    for name, b in made.items():
        (gods / name).parent.mkdir(parents=True, exist_ok=True)
        (gods / name).write_bytes(b)

    installed = [d for d in picker_make.SET_DIRS if (gods / "music" / d / "title.gms").exists()]
    say("making the intro, menu, picker and options screens from disk 1...")
    for f in frontend.make(found["st1"], gods, installed):  # (written straight into the game folder)
        made[f.name] = f.read_bytes()
    say("checking every file against the release...")
    bad, notes = [], []
    for name, b in sorted(made.items()):
        want = EXPECTED.get(name)
        if name == "picker.gin" and len(installed) < 4:
            continue                                        # (tested with all four)
        if want and hashlib.sha256(b).hexdigest() != want:
            (notes if name.startswith("music/") else bad).append(name)
    return made, installed, bad, notes


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    ap.add_argument("sources", nargs="+")
    ap.add_argument("--gods", default="gods", help="the game folder to fill in (default ./gods)")
    ap.add_argument("--no-music", action="store_true", help="leave out the Roland, SNES and Mega Drive soundtracks")
    a = ap.parse_args()
    gods = Path(a.gods)
    if not (gods / "gods.nex").exists():
        sys.exit(f"{gods}: no gods.nex here; give the game folder with --gods")

    found, music = {}, soundtracks.Found()
    for label, data in candidates(a.sources):
        kind = identify(data)
        if kind and kind not in found:
            found[kind] = data
            print(f"found {label}: {NAMES[kind]}" + (" (the tested copy)" if hashlib.sha256(data).hexdigest()
                                                     in TESTED else ""))
        elif not kind:
            what = music.add(label, data)
            if what:
                print(f"found {label}: {what}")
    missing = [NAMES[k] for k in ("st1", "st2") if k not in found]
    if missing:
        sys.exit("not found: " + ", ".join(missing) + ". The ST disks are needed for everything else.")

    sets, why = soundtracks.build(music, only=() if a.no_music else None)
    for name, w in why.items():
        print(f"not made: the {name} soundtrack ({w})")
    made, installed, bad, notes = make(found, sets, gods)
    print(f"made {len(made)} files in {gods}")
    labels = dict(zip(picker_make.SET_DIRS, picker_make.OPTIONS))
    print("soundtracks in the game: " + (", ".join(labels[d] for d in installed) or "none (the game plays silently)"))
    if "am1" not in found and not (gods / "data" / "sfx.gsx").exists():
        print("no sound effects: they come from Amiga disk 1")
    if notes:
        print("these soundtrack files differ from the tested ones (other tool versions?); they play the same way:",
              ", ".join(notes))
    if bad:
        print("these differ from the files the game was tested with (another version of the originals?):",
              ", ".join(bad))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
