#!/usr/bin/env python3
"""Cut the Mega Drive set (target/md, the FLAC files) into out/md/NN.u8 with loop points (out/md/loops.txt)."""
import subprocess
from pathlib import Path

HERE = Path(__file__).resolve().parent
# Gods.txt: total and loop length (m:ss); None = jingle, played once
TRACKS = [("01 - Intro Tune - Jason Page", "1:31", "1:30"), ("02 - Title Tune - John Foxx", "2:24", "2:22"),
          ("03 - Level 1 Tune - Jason Page", "3:10", "3:08"), ("04 - Level 2 Tune - Jason Page", "2:30", "2:29"),
          ("05 - Level 3 Tune - Jason Page", "2:33", "2:29"), ("06 - Level 4 Tune - Jason Page", "2:30", "2:29"),
          ("07 - Shop Tune - Jason Page", "1:16", "1:15"), ("08 - Guardian Tune - Jason Page", "1:04", "1:04"),
          ("09 - End World Tune - Jason Page", None, None), ("10 - End Level Tune - Jason Page", None, None),
          ("11 - Game Over Tune - Jason Page", None, None), ("12 - High Score Tune - Jason Page", "1:26", "1:17"),
          ("13 - Complete Tune - Jason Page", "3:22", "3:22")]


def sec(s):
    return int(s.split(":")[0]) * 60 + int(s.split(":")[1])


def main():
    case = HERE.parent
    log = []
    for name, tot, loop in TRACKS:
        out = case / "out" / "md" / (name.split(" - ")[0] + ".u8")
        args = ["--once"] if tot is None else ["--intro", str(max(0, sec(tot) - sec(loop))), "--loop", str(sec(loop))]
        r = subprocess.run(["python3", "-I", str(HERE / "loopcut.py"), str(case / "target" / "md" / f"{name}.flac"),
                            str(out)] + args, capture_output=True, text=True, check=True)
        log.append(f"{name}\t{r.stdout.strip()}")
        print(log[-1])
    (case / "out" / "md" / "loops.txt").write_text("\n".join(log) + "\n")


if __name__ == "__main__":
    main()
