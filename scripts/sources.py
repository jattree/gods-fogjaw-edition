#!/usr/bin/env python3
"""The patcher page's checks (web/): one source a row, each file named, hashed and checked as soon as it is chosen,
then the game folder made from the rows that passed (patcher.make, the desktop patcher's own steps).

Rows: st1, st2 (Atari ST disks 1 and 2, required), am1 (Amiga disk 1), lapc1 (the DOS game's music and the CM-32L
ROMs), snes (the SPC set), md (the Mega Drive FLAC set). check(row, files) recognises each file by its contents
(patcher.identify, soundtracks.Found: the same tests as the desktop patcher) and says whether it is right for the
row, and whether it is one of the dumps this project has tested (KNOWN, by MD5). A file that is right for another row
is named ("this is ST disk 2") and never taken. Zips are opened.

  python3 -I scripts/sources.py ROW FILE...      (prints the verdict, as the page shows it)
  python3 -I scripts/sources.py --known-json OUT  (what each row looks for, for the page: scripts/make_web.sh)
"""
import hashlib
import io
import json
import sys
import zipfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "next"))
sys.path.insert(0, str(HERE))
import amiga  # noqa: E402
import patcher  # noqa: E402
import soundtracks  # noqa: E402

# every dump this project has tested (release/BUILDING.md's copies; the raw .st and the ADF converted from them):
# (MD5, row, item, size, SHA-256, file name as tested, what it is). am2: the Amiga's disk 2, known so it can be
# named.
KNOWN = [
    ("b32359ed10e1e1eea80e978185c5a671", "st1", "st1", 1878258, "9472acea4602a09d445215be00d00b86ceb066c74d6b35cbd35a492f00f04d19",
     "Gods (Disk 1 of 2).stx", "Pasti .stx, a 2008 dump, the copy the release was built from"),
    ("bd529788954c3b54ab4c63b69799a74e", "st1", "st1", 839680, "90db9e2c38e8bb3a2d1203304d890447a82507ec6ae79615ab2d0ac6521b1b26",
     "Gods (Disk 1 of 2).st", "raw .st, the same disk converted from that .stx"),
    ("6e552b0645685645c7bd4c5155eb1404", "st2", "st2", 1879660, "c626adc1b3d3c54ce622f77e8635396bd23fcff05dcb0a1c49e852db2096d657",
     "Gods (Disk 2 of 2).stx", "Pasti .stx, a 2008 dump, the copy the release was built from"),
    ("d2a025b19407528b85be669d3e1425d6", "st2", "st2", 839680, "f3d088d1c1b458a940fa9e00711a777fe60c94557be10437929f10af37e5d116",
     "Gods (Disk 2 of 2).st", "raw .st, the same disk converted from that .stx"),
    ("7b2a11eda49fc6841834e792dab53997", "am1", "am1", 1049304, "142ae787e7e21d3838091fdf9ed108f0354424d5500c7458308a53f32d8fdd37",
     "Gods (Europe) (Disk 1).ipf", "IPF (SPS), the copy the release was built from"),
    ("6a14f5facc9bc9883dab25a4f0e76953", "am1", "am1", 901120, "6b5aa565da37ebc3f68cc264f15b41c7a68a426c26cc5304fb4e609274d18194",
     "Gods (Europe) (Disk 1).adf", "ADF, the same disk converted from that IPF"),
    ("e7357157cfca8500c28193f7bd22730e", "am1", "am1", 772608, "6fd394ea64659e68ee289b05eb23968caa40236b5a58e3a019cd7b25df64307e",
     "Disk.1", "a WHDLoad install's Disk.1"),
    ("70911f8ca972b68a0150f5fc03e53b93", "lapc1", "disk01.img", 1474560, "cea8302a810eb88cd9140be0c6ba01df80675b72f044d5fb2869300a54630233",
     "disk01.img", "DOS Gods, January 1992, disk 1: a 1.44 MB FAT12 image holding the music banks"),
    ("6f9fa2bdb128452be4db0ce30c4351b6", "lapc1", "TITLE", 12302, "12b31abf4cf8a28d1ed8bee4a90a7e2541906207e0de9038f82142f22b58c0a2",
     "PTITLE.RL", "DOS Gods music bank, from that disk"),
    ("195f65f626286c961fe1c836aa263e87", "lapc1", "GODSRLA", 20575, "9459fcb744af2592c4e0018bc29f222ba07d92891aa8b2c67ed92fbd671364b6",
     "PGODSRLA.RL", "DOS Gods music bank, from that disk"),
    ("76921ff8fdf5851fce88c9c7eb2b657a", "lapc1", "GODSRLB", 13978, "5849f5d4ac3eee23cf5cac18799751c6fcd90e2e1d561b0fb643f5b3f2852204",
     "PGODSRLB.RL", "DOS Gods music bank, from that disk"),
    ("473edd1ec69555d4475ea0c688f9b90a", "lapc1", "GODSRLC", 8948, "625c1b37eab19f1248f5632440b3b676719cc7f125286a69d0c49bfa758cda04",
     "PGODSRLC.RL", "DOS Gods music bank, from that disk"),
    ("b40d9e52b79e9e49a5378700c647a558", "lapc1", "GODSRLD", 9694, "69ebe1c52208ad7ab31ca01db207e9ff99961cae1689fb5b2437353f0e63db9b",
     "PGODSRLD.RL", "DOS Gods music bank, from that disk"),
    ("01cd6b347d12cab582ea4da2993bc437", "lapc1", "GODSRLE", 9672, "98d5d11a5f3516b5f8bae334930ce75473c216eda57686f211a6ce2a93e9a326",
     "PGODSRLE.RL", "DOS Gods music bank, from that disk"),
    ("0b2272a9f37916f1e0c298c969f4cf6e", "lapc1", "GODSRLF", 7901, "168d52130858a098fa00ae41e039ae982ba6d15ccf6b9a3f1783b8747925c15a",
     "PGODSRLF.RL", "DOS Gods music bank, from that disk"),
    ("62cc942a9f7d093a556be5d60a97132a", "lapc1", "GODSRLG", 16920, "bbb9c7153a8202d3f5e535314bba46de4e766567c6600ab37c1e215e21d1fd1e",
     "PGODSRLG.RL", "DOS Gods music bank, from that disk"),
    ("bfff32b6144c1d706109accb6e6b1113", "lapc1", "rom:control", 65536, "08d68695e5bff6bbcbb751d6e4453db9f5ead0b5f41e86480798a04376dfe090",
     "cm32l_control.rom", "CM-32L ROM, MAME 0.289 cm32l set"),
    ("099552dcbc6a94bb0d2abf1281873fa1", "lapc1", "rom:control", 65536, "c8aea5fb1b28183523601bbc5fd7e2f48397c1cb26f8687d240333c2190e83e2",
     "lapc-i.v1.0.0.ic3.bin", "CM-32L ROM, MAME 0.289 cm32l set"),
    ("f7909bed95b04d8dc4cc47970e2bc3e6", "lapc1", "rom:pcm_l", 524288, "5ed28de779c05b35e456cc95bdd4f520ea1b8d3079c6809fd49ae061fee9f763",
     "r15179945.ic8.bin", "CM-32L ROM, MAME 0.289 cm32l set"),
    ("89e42e386e82e0cacb4a2704a03706ca", "lapc1", "rom:pcm_h", 524288, "d9164063f293410cf33f2f64cdcea6893b44723fe41938e07ec9aef58b406238",
     "r15449121.ic9.bin", "CM-32L ROM, MAME 0.289 cm32l set"),
    ("89e42e386e82e0cacb4a2704a03706ca", "lapc1", "rom:pcm_h", 524288, "d9164063f293410cf33f2f64cdcea6893b44723fe41938e07ec9aef58b406238",
     "r15449121.ic37.bin", "CM-32L ROM, the same as r15449121.ic9.bin under MAME's other name"),
    ("7c7a02d800dab53e72415333a7ac5af8", "snes", "01", 66088, "0de09bf2450bb9e13b92fdcfc299c9cea57af503c394268bd9a8b81bd39f0beb",
     "gods-01.spc", "snesmusic.org Gods set"),
    ("9bbcb1df88702e371827bedb8b32c3eb", "snes", "02", 66088, "0246b9d9d3891a0228bb6b1868cc0cad31f056adb0a629bdb28d5b03ed551ebd",
     "gods-02.spc", "snesmusic.org Gods set"),
    ("775e6f15e60a99ad47b146ab97096887", "snes", "03", 66096, "90424e280efb508bc65cd49c03b77ba22cd5d3b2f26fdf6f8a0a759054996342",
     "gods-03.spc", "snesmusic.org Gods set"),
    ("00a2ed4c7ddd0fe188e337285d5b247a", "snes", "04", 66096, "feee70767b81d140d1f078a7e01f9b4961cb4ad92e44746f1eb0a57b72e81bc2",
     "gods-04.spc", "snesmusic.org Gods set"),
    ("0dde80915c8cb4aa03b5b785ca5b275f", "snes", "05", 66088, "254856fecfec545968b82e15e7e4f56b3920bf655867b4d9d0189ff7bfbef28e",
     "gods-05.spc", "snesmusic.org Gods set"),
    ("0bd6c7f2f0fe957063721438d66f6fd2", "snes", "06", 66096, "06c49cbf998bb865945e1ffb9c90c0a582cc4aa9cf77cc3681ee06c7542b416a",
     "gods-06.spc", "snesmusic.org Gods set"),
    ("537786a082f0a1d700c1b6d46d6c449b", "snes", "07", 66088, "496652f3452dbfe3f62f5880215130484327a6b73ace0afa3634a9cf852c3fa7",
     "gods-07.spc", "snesmusic.org Gods set"),
    ("668b5e194bcbc45d7c2c038c4294c9c6", "snes", "08", 66096, "353704c3c26e7449c151cd544d9b313298460146ce93d200ac294a8501c442fd",
     "gods-08.spc", "snesmusic.org Gods set"),
    ("9d895ad762383b12bbd92e52ac70a939", "snes", "09", 66088, "47a5e286e43d69febbc5424561eca4ef9a1e1311066e33271c0b02c4b9d82732",
     "gods-09.spc", "snesmusic.org Gods set"),
    ("770a28fc7fd677831f63c87ff5c9c4e4", "snes", "10", 66096, "b3e34b30f396ae1d08d98a66cb3c705a91d1176358a92e4cdc5311916156a065",
     "gods-10.spc", "snesmusic.org Gods set"),
    ("1314f79de3e1060d7a4e6daeda0895f3", "snes", "11", 66096, "3db2dd2c749573ba411e973a62044e3f79572edcf2424b3715ab63f0039f17d9",
     "gods-11.spc", "snesmusic.org Gods set"),
    ("8b75cae07b0ba3ec5016a01d15b09127", "snes", "12", 66096, "6410150efcff7e22dd2b66a96a5488818bfe8d9e3e9482199b053593c3d2c4cb",
     "gods-12.spc", "snesmusic.org Gods set"),
    ("f421f464804277536c4301969ff50310", "snes", "13", 66096, "04a028f9f4303797365b860aa9e77b0e1b952538d4f700063642f346c94f7570",
     "gods-13.spc", "snesmusic.org Gods set"),
    ("ac76e57acb02b49ce4dcbda3ff328e6b", "snes", "14", 66096, "6e4b2897629f7126ea4d203c3fde8c2c8f57e180f81cff002d5f5c06533ce88d",
     "gods-14.spc", "snesmusic.org Gods set"),
    ("594d4c5c5d0e94030147e3680f9efa29", "snes", "15", 66096, "c2140c1cbfd95f008697ae1fb33cf455b309347cee781878184829878b5a9e2e",
     "gods-15.spc", "snesmusic.org Gods set"),
    ("d8a86accefcad5a8081380f658c4821b", "snes", "b01", 66088, "13b42971f09de9ed5a32a5035ecb1ad67a19871f2401fecbb909ad67fe318ff4",
     "gods-b01.spc", "snesmusic.org Gods set"),
    ("b7881f11711614416f29df0d21da4718", "md", "01", 12537255, "f25ca881b67c9f10820e6c59064e0f1b89f7102f4968741b957347382e50e39b",
     "01 - Intro Tune - Jason Page.flac", "Project 2612 v1.00, rendered to FLAC"),
    ("2a39226c948b836634904dee7853f4c6", "md", "02", 19761491, "7445fd6d5fc2ed4d978d2f746b7b5b18065bd2a555d1f297edc44a53adc2825c",
     "02 - Title Tune - John Foxx.flac", "Project 2612 v1.00, rendered to FLAC"),
    ("15f95b3d3770fe58c5d062bfd2e4b7f4", "md", "03", 20043393, "24de2a04ff63a140b48cf738099971d79c45ecd6248a5099e1de958f68e5c3b0",
     "03 - Level 1 Tune - Jason Page.flac", "Project 2612 v1.00, rendered to FLAC"),
    ("9838d2eea758f3123978618507ea2e69", "md", "04", 18565363, "deec9798c9bdfb46ffee4c687494f168316108c0e6a2ed01ba56c9a526001216",
     "04 - Level 2 Tune - Jason Page.flac", "Project 2612 v1.00, rendered to FLAC"),
    ("b8dde82cd61decd1ca282793c44612d8", "md", "05", 17352693, "a14d4a2f0a2aae2360ebe94fcfae46069bb18c505523e580968fccb1c90556e9",
     "05 - Level 3 Tune - Jason Page.flac", "Project 2612 v1.00, rendered to FLAC"),
    ("b9458daadb2a2b5fb5bd8388003fb539", "md", "06", 18259705, "246a9d9754afc7d826fcbdab8f0ee5b1d9ed144272d11446191f69734f3a3ed5",
     "06 - Level 4 Tune - Jason Page.flac", "Project 2612 v1.00, rendered to FLAC"),
    ("00f16b193dd225e9e1d2af5ee371df74", "md", "07", 9921896, "870b38fd8973145ede23fe4bbf45834f654c8c46f431d009d35ab04c36fc5a48",
     "07 - Shop Tune - Jason Page.flac", "Project 2612 v1.00, rendered to FLAC"),
    ("eb9c9b6ef37b296041c5456702d7d1dc", "md", "08", 8515748, "afdfef03f4722dbc9a589b5b698324f019b11c4ce49ad2210c369f90d6c2478e",
     "08 - Guardian Tune - Jason Page.flac", "Project 2612 v1.00, rendered to FLAC"),
    ("56b59cdf6e84c67acf37ca816c5d304c", "md", "09", 165275, "88d8eef79311dd7c7b2e6c1e5177c4e2a3c09deff82ac7710e6b853874aa3eca",
     "09 - End World Tune - Jason Page.flac", "Project 2612 v1.00, rendered to FLAC"),
    ("db30f305e2687779b3c8615d77de4629", "md", "10", 240657, "7b124c15e0870cd11731071ccc28676e8ef509ef9d96e79791f4aeda528ada31",
     "10 - End Level Tune - Jason Page.flac", "Project 2612 v1.00, rendered to FLAC"),
    ("3c45c06ad7a938f0c955fe9c1420f4c4", "md", "11", 289002, "ffcb713862a206d3909ec45c49766ed62de081382c7e08fb67c21ccb97aaf941",
     "11 - Game Over Tune - Jason Page.flac", "Project 2612 v1.00, rendered to FLAC"),
    ("4dca749529112c471925f3cab0b22db6", "md", "12", 11053681, "8ae492cc808180a18b566e6f0b1cc3b08d6b88291676279af048a097e02be39c",
     "12 - High Score Tune - Jason Page.flac", "Project 2612 v1.00, rendered to FLAC"),
    ("48a7214b9e5baa6652ccce420c9b0db6", "md", "13", 29323052, "a1a7b77ff34f7713bac8f60b5136d2dbcac9b369cb9738e91ccd8a773ff3c728",
     "13 - Complete Tune - Jason Page.flac", "Project 2612 v1.00, rendered to FLAC"),
    ("d28c7c7aef8a87075d93850879b592ef", "am2", "am2", 1049612, "30bb24fc3c094e98b6e9def4f87b0b1d00ce2e4b7e128c603a6fc103c94d8d68",
     "Gods (Europe) (Disk 2).ipf", "the Amiga's disk 2, IPF"),
    ("4ae3c8d2ebe8266266c9a67c427f3288", "am2", "am2", 743936, "8d56fd1444a41a22f3901ec1f64f220acb5658ed3f6f4bd6691724ca8238851b",
     "Disk.2", "the Amiga's disk 2, WHDLoad"),
]
BY_MD5 = {k[0]: k for k in KNOWN}

ROWS = {"st1": "Atari ST disk 1", "st2": "Atari ST disk 2", "am1": "Amiga disk 1",
        "lapc1": "Roland soundtrack", "snes": "SNES soundtrack", "md": "Mega Drive soundtrack"}
KINDS = {"st1": "ST disk 1", "st2": "ST disk 2", "am1": "the Amiga's disk 1", "am2": "the Amiga's disk 2"}
SPC_NAMES = {v: k for k, v in soundtracks.SPC_TITLES.items()}
MD_NAMES = {v: k for k, v in soundtracks.MD_TITLES.items()}
# the files a many-file row needs: (item, what it is)
ITEMS = {
    "lapc1": [(b, f"DOS Gods music bank {n}") for n, b in soundtracks.DOS_BANKS.items()]
             + [("rom:control", "CM-32L control ROM"), ("rom:pcm_l", "CM-32L PCM ROM, first half"),
                ("rom:pcm_h", "CM-32L PCM ROM, second half")],
    "snes": [(n, f"SPC {n}: {SPC_NAMES[n]}") for n in sorted(SPC_NAMES, key=lambda n: (len(n), n))],
    "md": [(n, f"FLAC {n}: {MD_NAMES[n]}") for n in sorted(MD_NAMES)],
}
ROLE_OF = {"control": "rom:control", "pcm_l": "rom:pcm_l", "pcm_h": "rom:pcm_h"}

taken = {}          # row -> what the build uses: bytes (st1, st2, am1) or a soundtracks.Found (lapc1, snes, md)


def expand(files):
    """[(name, bytes)] with zips opened (one level): -> [(label, bytes)]"""
    out = []
    for name, data in files:
        if data[:4] == b"PK\x03\x04":
            try:
                with zipfile.ZipFile(io.BytesIO(data)) as z:
                    for m in z.infolist():
                        if not m.is_dir() and m.file_size <= patcher.MAX_FILE:
                            out.append((f"{name}: {m.filename}", z.read(m)))
                continue
            except zipfile.BadZipFile:
                pass
        out.append((name, data))
    return out


def disk_kind(data):
    """'st1', 'st2', 'am1', 'am2' or None."""
    kind = patcher.identify(data)
    if kind:
        return kind
    try:
        if "amdragn.dat" in amiga.disk_files(data):
            return "am2"
    except Exception:
        pass
    return None


def music_kind(label, data):
    """-> (row, [items], description) if a soundtrack row would take it, else None."""
    f = soundtracks.Found()
    what = f.add(label, data)
    if not what:
        return None
    if f.rl or f.roms:
        return "lapc1", list(f.rl) + [ROLE_OF[r] for r in f.roms], what
    if f.spc:
        return "snes", list(f.spc), what
    return "md", list(f.flac), what


def describe(label, data):
    """What a file is, in plain words, and the row it belongs in."""
    k = disk_kind(data)
    if k:
        where = {"st1": " (row 1)", "st2": " (row 2)", "am1": " (row 3)", "am2": ": not used (only disk 1 is)"}[k]
        return f"this is {KINDS[k]}{where}"
    m = music_kind(label, data)
    if m:
        return f"this is {m[2]} (the {ROWS[m[0]]} row)"
    if data[:27] == b"SNES-SPC700 Sound File Data":
        return "an SNES music file (SPC), but not from Gods"
    if data[:4] == b"fLaC":
        return "a FLAC file, but not one of the Gods Mega Drive set"
    if data[:4] == b"CAPS":
        return "an Amiga disk image (IPF), but not Gods"
    if data[:4] == b"RSY\0":
        return "an Atari ST disk image (.stx), but not Gods disk 1 or 2"
    if len(data) in patcher.ST_SIZES:
        return "a disk image, but not a Gods disk"
    return "not a Gods file"


def hashes(data):
    return hashlib.md5(data).hexdigest(), hashlib.sha256(data).hexdigest()


def known(row, md5):
    """The tested dump for this row with this MD5 -> 'NAME on the list (what it is)', or None."""
    k = BY_MD5.get(md5)
    return f"{k[5]} on the list ({k[6]})" if k and k[1] == row else None


def looking_for():
    """What each row looks for, as the page lists it: {row: [{name, size, md5, sha256, what, item}]}."""
    out = {r: [] for r in ROWS}
    for md5, row, item, size, sha, name, what in KNOWN:
        if row in out:
            out[row].append({"name": name, "size": size, "md5": md5, "sha256": sha, "what": what, "item": item})
    return out


def check(row, files):
    """files: [(name, bytes)] chosen for ROW -> the verdict (a dict the page shows). Sets taken[row] when it passes."""
    taken.pop(row, None)
    cands = expand(files)
    if not cands:
        return {"row": row, "status": "bad", "verdict": "no files"}
    if row in ("st1", "st2", "am1"):
        return check_disk(row, cands)
    return check_set(row, cands)


def check_disk(row, cands):
    rows = []
    use = None
    for label, data in cands:
        md5, sha = hashes(data)
        k = disk_kind(data)
        e = {"name": label, "size": len(data), "md5": md5, "sha256": sha}
        if k == row and use is None:
            use = e
            dump = known(row, md5)
            if dump:
                e["cls"], e["verdict"] = "ok", f"Recognised: {KINDS[row]}. It matches {dump}."
            else:
                e["cls"], e["verdict"] = "warn", (
                    f"Recognised by its contents as {KINDS[row]}, but not a dump on the tested list. It will be "
                    "used: every file made from it is checked against the release's SHA-256 instead, and any "
                    "difference is shown.")
            taken[row] = data
        elif k == row:
            e["cls"], e["verdict"] = "muted", f"also {KINDS[row]}: not used (the first one is)"
        else:
            e["cls"], e["verdict"] = "bad", "Wrong for this row: " + describe(label, data) + "."
        rows.append(e)
    if use:
        return {"row": row, "status": use["cls"], "files": rows}
    return {"row": row, "status": "bad", "files": rows,
            "verdict": f"No {ROWS[row].replace('Atari ', '')} here. Nothing from this row will be used."}


def check_set(row, cands):
    found = soundtracks.Found()
    have, rows = {}, []
    for label, data in cands:
        md5, sha = hashes(data)
        e = {"name": label, "size": len(data), "md5": md5, "sha256": sha}
        m = music_kind(label, data)
        if m and m[0] == row:
            new = [i for i in m[1] if i not in have]
            if new:
                found.add(label, data)
                dump = known(row, md5)
                for i in new:
                    have[i] = (label, bool(dump))
                e["cls"] = "ok" if dump else "warn"
                e["verdict"] = m[2] + (f": matches {dump}" if dump else
                                       ": recognised by its contents, not a dump on the tested list (used)")
            else:
                e["cls"], e["verdict"] = "muted", m[2] + ": a second copy, not used"
        else:
            what = describe(label, data)                # (another row's file is named; the rest aren't needed)
            e["cls"] = "bad" if what.startswith(("this is", "an SNES", "a FLAC")) else "muted"
            e["verdict"] = "not used: " + (what if e["cls"] == "bad" else "not needed for this soundtrack")
        rows.append(e)
    used = {**found.rl, **{ROLE_OF[r]: d for r, d in found.roms.items()}, **found.spc, **found.flac}
    items = [{"item": i, "what": w, "ok": i in have, "from": have.get(i, ("",))[0],
              "known": have.get(i, ("", False))[1], "md5": hashlib.md5(used[i]).hexdigest() if i in used else ""}
             for i, w in ITEMS[row]]
    missing = [it["what"] for it in items if not it["ok"]]
    if not missing:
        taken[row] = found
        status = "ok" if all(it["known"] for it in items) else "warn"
        verdict = (f"All {len(items)} files found" + ("" if status == "ok" else
                   "; some are not dumps on the tested list (used: the soundtrack is checked when it is made)") + ".")
    else:
        status = "bad" if len(missing) == len(items) else "partial"
        verdict = f"{len(items) - len(missing)} of {len(items)} files found; missing: " + ", ".join(missing) + "."
    return {"row": row, "status": status, "files": rows, "items": items, "verdict": verdict}


def make(gods, say=print, sets=None):
    """The game folder from the rows taken (st1 and st2 required), into gods (holding the kit). sets: soundtracks
    already made, {set: {role: .gms}}. -> a summary dict."""
    found = {k: taken[k] for k in ("st1", "st2", "am1") if k in taken}
    made, installed, bad, notes = patcher.make(found, sets or {}, Path(gods), say=say)
    checked = [n for n in made if n in patcher.EXPECTED and not (n == "picker.gin" and len(installed) < 4)]
    return {"made": len(made), "checked": len(checked), "same": len(checked) - len(bad) - len(notes),
            "bad": bad, "notes": notes, "installed": installed}


def main():
    if sys.argv[1] == "--known-json":
        Path(sys.argv[2]).write_text(json.dumps(looking_for()))
        return
    row, paths = sys.argv[1], sys.argv[2:]
    files = []
    for p in map(Path, paths):
        files += [(str(q.relative_to(p.parent)), q.read_bytes()) for q in sorted(p.rglob("*")) if q.is_file()] \
            if p.is_dir() else [(p.name, p.read_bytes())]
    print(json.dumps(check(row, files), indent=1))


if __name__ == "__main__":
    main()
