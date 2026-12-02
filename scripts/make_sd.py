#!/usr/bin/env python3
"""Make a test SD card image for JNEXT: a copy of JNEXT's NextZXOS image with the game in /gods and an autoexec that
starts it, so SD streaming runs as it will on a real Next.

  make_sd.py BASE.img OUT.img GAME.nex [SETDIR=NAME ...]
  make_sd.py BASE.img OUT.img --bundle DIR [--at /games/Next]   (DIR/gods from make_bundle.py, copied whole to
                                                /gods, or to AT/gods and started from there)

SETDIR=NAME copies SETDIR/*.gms to /gods/music/NAME/; FILE=/PATH copies one file to /PATH (e.g. the intro,
out/intro/intro.gin=/gods/intro.gin). Needs mtools. The FAT32 partition starts at sector 63.
"""
import shutil
import struct
import subprocess
import sys
from pathlib import Path

OFF = 63 * 512


def autoexec(*commands):
    """+3DOS BASIC program: 10, 20 ... <command> (a dot command is stored as plain text), autostart line 10."""
    prog = b""
    for i, command in enumerate(commands):
        text = command.encode() + b"\r"
        prog += struct.pack(">H", 10 * (i + 1)) + struct.pack("<H", len(text)) + text
    hdr = bytearray(128)
    hdr[0:8] = b"PLUS3DOS"
    hdr[8], hdr[9], hdr[10] = 0x1A, 1, 0
    hdr[11:15] = struct.pack("<I", 128 + len(prog))
    hdr[15] = 0                                     # BASIC program
    hdr[16:18] = struct.pack("<H", len(prog))
    hdr[18:20] = struct.pack("<H", 10)              # autostart line
    hdr[20:22] = struct.pack("<H", len(prog))       # start of variables
    hdr[127] = sum(hdr[:127]) & 0xFF
    return bytes(hdr) + prog


def m(*args, img):
    subprocess.run([args[0], "-i", f"{img}@@{OFF}"] + list(args[1:]), check=True, capture_output=True)


def main():
    base, out, nex = sys.argv[1:4]
    subprocess.run(["cp", "--sparse=always", base, out], check=True)   # (sparse: test images only take what they use)
    if nex == "--bundle":
        tmp = Path(out).with_suffix(".autoexec.bas")
        at = sys.argv[sys.argv.index("--at") + 1] if "--at" in sys.argv else None
        if at:                                      # the game in AT/gods, started there (as the Browser does)
            tmp.write_bytes(autoexec(f".cd {at}/gods", ".nexload gods.nex"))
            for i in range(2, len(at.split("/")) + 1):        # (the folders on the way; some may be there)
                subprocess.run(["mmd", "-i", f"{out}@@{OFF}", "::" + "/".join(at.split("/")[:i])], capture_output=True)
            m("mcopy", "-s", "-o", str(Path(sys.argv[4]) / "gods"), "::" + at, img=out)
        else:
            tmp.write_bytes(autoexec(".nexload /gods/gods.nex"))
            m("mcopy", "-s", "-o", str(Path(sys.argv[4]) / "gods"), "::/", img=out)
        m("mcopy", "-o", str(tmp), "::/nextzxos/autoexec.bas", img=out)
        m("mdel", "::/nextzxos/autoexec.1st", img=out)
        tmp.unlink()
        print(subprocess.run(["mdir", "-i", f"{out}@@{OFF}", f"::{at or ''}/gods"], capture_output=True,
                             text=True).stdout[-400:])
        return
    tmp = Path(out).with_suffix(".autoexec.bas")
    tmp.write_bytes(autoexec(".nexload /gods/gods.nex"))
    m("mmd", "-D", "o", "::/gods", img=out)
    m("mmd", "-D", "o", "::/gods/music", img=out)
    m("mcopy", "-o", nex, "::/gods/gods.nex", img=out)
    m("mcopy", "-o", str(tmp), "::/nextzxos/autoexec.bas", img=out)
    for arg in sys.argv[4:]:
        src, name = arg.split("=")
        if name.startswith("/"):
            m("mcopy", "-o", src, "::" + name, img=out)
            continue
        m("mmd", "-D", "o", f"::/gods/music/{name}", img=out)
        for f in sorted(Path(src).glob("*.gms")):
            m("mcopy", "-o", str(f), f"::/gods/music/{name}/{f.name}", img=out)
    tmp.unlink()
    print(subprocess.run(["mdir", "-i", f"{out}@@{OFF}", "-/", "::/gods"], capture_output=True, text=True).stdout[-800:])


if __name__ == "__main__":
    main()
