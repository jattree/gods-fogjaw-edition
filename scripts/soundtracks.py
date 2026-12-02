#!/usr/bin/env python3
"""The Roland, SNES and Mega Drive soundtracks from the player's own copies (patcher.py; the Amiga one is amiga.py's).

Each set is made by the same functions as the release's (music/dos/scripts/render_roland.py, music/console/scripts/
cut_snes.py and pack_md.py), so with the same tools the files come out the same. What each needs:

  lapc1 (Roland)   DOS Gods, the full release: PTITLE.RL and PGODSRLA.RL-PGODSRLG.RL, loose or on its floppy image
                   (FAT12, read here); the Roland CM-32L ROMs (ROMS below); Munt's
                   mt32emu-smf2wav; ffmpeg (its soxr resampler)
  snes             the Gods music as SPC files (16 files; any names: each is known by its ID666 title); libgme
  md               the Mega Drive music recorded to FLAC (13 files, known by their title tags); ffmpeg

find() sorts the files given into these; build() makes the sets it can and says what stopped the others.
"""
import hashlib
import shutil
import struct
import sys
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
for sub in ("dos", "console"):
    sys.path.insert(0, str(HERE.parent / "music" / sub / "scripts"))

# the DOS banks: file name -> bank (render_roland.ROLES' names)
DOS_BANKS = {f"P{b}.RL": b for b in ("TITLE", "GODSRLA", "GODSRLB", "GODSRLC", "GODSRLD", "GODSRLE", "GODSRLF",
                                     "GODSRLG")}
# the Roland CM-32L ROMs Munt's cm32l machine takes (SHA-1, as Munt identifies them): a control
# ROM (either: they render this music the same) and the PCM ROM's two halves
ROMS = {"a439fbb390da38cada95a7cbb1d6ca199cd66ef8": "control",      # cm32l_control.rom
        "73683d585cd6948cc19547942ca0e14a0319456d": "control",      # lapc-i.v1.0.0.ic3.bin
        "3ad889fde5db5b6437cbc2eb6e305312fec3df93": "pcm_l",        # r15179945.ic8.bin
        "f6b1eebc4b2d200ec6d3d21d51325d5b48c60252": "pcm_h"}        # r15449121.ic37.bin (or .ic9.bin)
# the SNES set: ID666 song title -> track number (cut_snes.ROLES' keys)
SPC_TITLES = {"Mindscape": "01", "Bitmap Brothers": "02", "Introduction": "03", "Main Theme": "04", "Start": "05",
              "The City": "06", "Game Over": "07", "High Score": "08", "Stage Clear": "09", "Shop": "10", "Boss": "11",
              "The Temple": "12", "The Labyrinth": "13", "The Underworld": "14", "Immortality": "15",
              "Unknown Jingle": "b01"}
# the Mega Drive set: FLAC title tag -> track number (cut_md.TRACKS' names)
MD_TITLES = {"Intro Tune": "01", "Title Tune": "02", "Level 1 Tune": "03", "Level 2 Tune": "04", "Level 3 Tune": "05",
             "Level 4 Tune": "06", "Shop Tune": "07", "Guardian Tune": "08", "End World Tune": "09",
             "End Level Tune": "10", "Game Over Tune": "11", "High Score Tune": "12", "Complete Tune": "13"}
NEED = {"lapc1": len(DOS_BANKS), "snes": len(SPC_TITLES), "md": len(MD_TITLES)}


def fat_files(img):
    """A FAT12/16 floppy image -> {PATH: bytes} (subdirectories joined with /), or None if it isn't one."""
    if len(img) < 4096 or img[510:512] != b"\x55\xaa":
        return None
    bps, spc, res, nf, nroot, tot, _, spf = struct.unpack("<HBHBHHBH", img[11:24])
    if bps != 512 or not spc or not nf or not spf or not nroot:
        return None
    fat = img[res * bps:(res + spf) * bps]
    root = (res + nf * spf) * bps
    data0 = root + nroot * 32
    fat16 = (tot or struct.unpack("<I", img[32:36])[0]) // spc > 4085
    end = 0xFFF8 if fat16 else 0xFF8

    def nxt(c):
        if fat16:
            return struct.unpack("<H", fat[2 * c:2 * c + 2])[0]
        v = struct.unpack("<H", fat[c * 3 // 2:c * 3 // 2 + 2])[0]
        return v >> 4 if c & 1 else v & 0xFFF

    def chain(c, size=None):
        out, seen = bytearray(), set()
        while 2 <= c < end and c not in seen and data0 + (c - 2) * spc * bps < len(img):
            seen.add(c)
            o = data0 + (c - 2) * spc * bps
            out += img[o:o + spc * bps]
            c = nxt(c)
        return bytes(out[:size]) if size is not None else bytes(out)

    files = {}

    def walk(d, pre, depth):
        for i in range(0, len(d) - 31, 32):
            e = d[i:i + 32]
            if e[0] == 0:
                break
            if e[0] == 0xE5 or e[11] & 0x08 or e[11] == 0x0F:
                continue
            name, ext = e[:8].decode("latin1").strip(), e[8:11].decode("latin1").strip()
            if name in (".", ".."):
                continue
            path = pre + name + ("." + ext if ext else "")
            c, size = struct.unpack("<HI", e[26:32])
            if e[11] & 0x10:
                if depth < 8:
                    walk(chain(c), path + "/", depth + 1)
            else:
                files[path] = chain(c, size)

    walk(img[root:data0], "", 0)
    return files


def _flac_tags(d):
    """A FLAC file's Vorbis comments -> {FIELD: value} (upper-case fields)."""
    tags, p = {}, 4
    while p + 4 <= len(d):
        last, typ, ln = d[p] & 0x80, d[p] & 0x7F, int.from_bytes(d[p + 1:p + 4], "big")
        if typ == 4:
            b = d[p + 4:p + 4 + ln]
            q = 4 + struct.unpack("<I", b[:4])[0]
            for _ in range(struct.unpack("<I", b[q:q + 4])[0]):
                n = struct.unpack("<I", b[q + 4:q + 8])[0]
                k, _, v = b[q + 8:q + 8 + n].decode("utf-8", "replace").partition("=")
                tags[k.upper()] = v
                q += 4 + n
        p += 4 + ln
        if last:
            break
    return tags


class Found:
    """The soundtrack sources found so far."""

    def __init__(self):
        self.rl, self.roms, self.spc, self.flac = {}, {}, {}, {}

    def add(self, label, data):
        """Take the file if it is one of the sources; -> a description, or None."""
        name = label.replace("\\", "/").split("/")[-1].split(":")[-1].upper()
        if name in DOS_BANKS and DOS_BANKS[name] not in self.rl:
            import blast
            try:
                if b"MThd" in blast.explode(data):
                    self.rl[DOS_BANKS[name]] = data
                    return f"DOS Gods {name}"
            except (ValueError, IndexError):
                return None
        sha1 = hashlib.sha1(data).hexdigest()
        if sha1 in ROMS and ROMS[sha1] not in self.roms:
            self.roms[ROMS[sha1]] = data
            return f"Roland CM-32L ROM ({ROMS[sha1]})"
        if data[:27] == b"SNES-SPC700 Sound File Data" and data[0x4E:0x6E].split(b"\0")[0].strip() == b"Gods":
            num = SPC_TITLES.get(data[0x2E:0x4E].split(b"\0")[0].decode("latin1").strip())
            if num and num not in self.spc:
                self.spc[num] = data
                return f"SNES Gods SPC {num}"
        if data[:4] == b"fLaC":
            t = _flac_tags(data)
            if t.get("ALBUM") == "Gods" and "Mega Drive" in t.get("SYSTEM", "Mega Drive"):
                num = MD_TITLES.get(t.get("TITLE", ""))
                if num and num not in self.flac:
                    self.flac[num] = data
                    return f"Mega Drive Gods FLAC {num} ({t['TITLE']})"
        files = fat_files(data) if len(data) in (368640, 737280, 1228800, 1474560, 2949120) else None
        if files:
            got = [self.add(n, b) for n, b in files.items() if n.split("/")[-1] in DOS_BANKS]
            if any(got):
                return f"DOS Gods floppy image ({sum(1 for g in got if g)} music banks)"
        return None


def tools():
    """-> {'smf2wav': path or None, 'ffmpeg': path or None, 'libgme': bool}."""
    import spc_render
    munt = shutil.which("mt32emu-smf2wav")
    local = HERE.parent / "music" / "dos" / "out" / "munt" / "build" / "mt32emu_smf2wav" / "mt32emu-smf2wav"
    return {"smf2wav": munt or (str(local) if local.exists() else None), "ffmpeg": shutil.which("ffmpeg"),
            "libgme": spc_render.lib() is not None}


def build(found, log=print, only=None):
    """-> ({set: {role: .gms bytes}}, {set: why it wasn't made}) for the sets whose sources and tools are there."""
    made, why = {}, {}
    if not (found.rl or found.spc or found.flac) or only == ():
        return made, why
    t = tools()
    plan = {
        "lapc1": (found.rl, [("the DOS banks", len(found.rl) == NEED["lapc1"]),
                             ("the CM-32L ROMs", len(found.roms) == 3),
                             ("Munt's mt32emu-smf2wav", t["smf2wav"]), ("ffmpeg", t["ffmpeg"])]),
        "snes": (found.spc, [("the SPC set", len(found.spc) == NEED["snes"]), ("libgme", t["libgme"])]),
        "md": (found.flac, [("the FLAC set", len(found.flac) == NEED["md"]), ("ffmpeg", t["ffmpeg"])]),
    }
    for name, (have, needs) in plan.items():
        if only is not None and name not in only:
            continue
        if not have:
            continue
        missing = [what for what, ok in needs if not ok]
        if missing:
            why[name] = "missing " + ", ".join(missing)
            continue
        log(f"making the {name} soundtrack...")
        if name == "lapc1":
            import blast
            import render_roland
            import rl_bank
            mids = {b: rl_bank.first_midi(blast.explode(d)) for b, d in found.rl.items()}
            with tempfile.TemporaryDirectory() as tmp:
                for n, d in found.roms.items():
                    (Path(tmp) / f"{n}.rom").write_bytes(d)
                made[name] = render_roland.tracks(mids, t["smf2wav"], tmp, log=lambda *a: None)
        elif name == "snes":
            import cut_snes
            made[name] = cut_snes.tracks(found.spc, log=lambda *a: None)
        else:
            import pack_md
            with tempfile.TemporaryDirectory() as tmp:
                paths = {}
                for n, d in found.flac.items():
                    paths[n] = Path(tmp) / f"{n}.flac"
                    paths[n].write_bytes(d)
                made[name] = pack_md.tracks(paths, log=lambda *a: None)
    return made, why
