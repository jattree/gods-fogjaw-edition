"""Build the selected soundtracks using the worker's WebAssembly audio module and the release's cutters."""
import hashlib
import json
import struct
from pathlib import Path

import numpy as np

import blast
import cut_snes
import midi_double
import pack_md
import render_roland
import rl_bank
from gods_audio import flac, roland, spc, use_roms


def midi_events(doubled):
    """Type-0 SMF -> the sample positions smf2wav uses (libsmf's tempo calculation at 32 kHz)."""
    div = int.from_bytes(doubled[12:14], "big")
    start = 8 + int.from_bytes(doubled[4:8], "big") + 8
    events, end_delta, _, _ = midi_double.split_events(doubled[start:])
    ticks = tempo_tick = 0
    tempo = 500000
    base = 0.
    result = bytearray()
    sysex = bytearray()
    for dt, msg in [*events, (end_delta, b"\xff\x2f\x00")]:
        ticks += dt
        secs = base + (ticks - tempo_tick) * (tempo / (div * 1000000.))
        if msg.startswith(b"\xff\x51\x03"):
            base, tempo_tick = secs, ticks
            tempo = int.from_bytes(msg[3:6], "big")
        if msg[0] == 0xff:
            msg = b""
        elif msg[0] in (0xf0, 0xf7):
            _, body = rl_bank.vlq(msg, 1)
            if msg[0] == 0xf0:
                sysex = bytearray(b"\xf0")
            sysex.extend(msg[body:])
            msg = bytes(sysex) if sysex.endswith(b"\xf7") else b""
            if msg:
                sysex.clear()
        result.extend(struct.pack("<II", int(secs * 32000), len(msg)))
        result.extend(msg)
    return result


def render_spc(data, seconds):
    return np.frombuffer(spc(data, seconds).to_py(), np.int16).reshape(-1, 2)


def load_flac(data, rate):
    return np.frombuffer(flac(data, rate).to_py(), np.float32).astype(np.float64)


def build(taken, say):
    sets = {}
    if "lapc1" in taken:
        found = taken["lapc1"]
        use_roms(found.roms["control"], found.roms["pcm_l"], found.roms["pcm_h"])
        tracks = {}
        for role, bank in render_roland.ROLES.items():
            say(f"Roland soundtrack · {role}")
            midi = rl_bank.first_midi(blast.explode(found.rl[bank]))
            doubled, seconds = midi_double.double(midi)
            raw = roland(midi_events(doubled)).to_py()
            tracks[role] = render_roland.cut_loop(np.frombuffer(raw, np.float32).astype(np.float64), seconds)
        sets["lapc1"] = tracks
    if "snes" in taken:
        tracks = {}
        for num, data in sorted(taken["snes"].spc.items()):
            say(f"SNES soundtrack · {cut_snes.ROLES[num]}")
            tracks.update(cut_snes.tracks({num: data}, render_spc=render_spc, log=lambda _: None))
        sets["snes"] = tracks
    if "md" in taken:
        tracks = {}
        for num, data in sorted(taken["md"].flac.items()):
            say(f"Mega Drive soundtrack · {pack_md.ROLES[num]}")
            tracks.update(pack_md.tracks({num: data}, load_audio=load_flac, log=lambda _: None))
        sets["md"] = tracks
    return sets


def check_rounding(summary, folder):
    """Recognise renders already compared sample-by-sample with the release by check_web_zip.py."""
    tested = json.loads(Path(__file__).with_name("audio_checksums.json").read_text())
    matches = [name for name in summary["notes"] if name in tested and
               hashlib.sha256((Path(folder) / name).read_bytes()).hexdigest() == tested[name]]
    summary["browser_matches"] = len(matches)
    summary["notes"] = [name for name in summary["notes"] if name not in matches]
