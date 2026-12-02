"""Check both browser downloads against the independently built game folder."""
import argparse
import hashlib
import json
from pathlib import Path
import zipfile

import numpy as np


def check(reference, archive, full):
    expected = {p.relative_to(reference).as_posix(): p for p in reference.rglob("*") if p.is_file()}
    expected.pop("data/hero.gfr", None)  # used only by engine tests
    if not full:
        expected = {n: p for n, p in expected.items()
                    if not n.startswith("music/") and n not in ("data/sfx.gsx", "data/sfxfe.gsx")}
    rounded = {}
    with zipfile.ZipFile(archive) as z:
        names = ["gods/" + n for n in expected]
        if sorted(z.namelist()) != sorted(names):
            raise ValueError(f"{archive}: missing or extra files: {set(z.namelist()) ^ set(names)}")
        for name, path in expected.items():
            got, want = z.read("gods/" + name), path.read_bytes()
            if got == want or (not full and name == "picker.gin" and got):
                continue
            resampled = name.startswith(("music/lapc1/", "music/md/"))
            if resampled and len(got) == len(want) and got[:8] == want[:8]:
                # Different resampler implementations can round an 8-bit sample differently.
                delta = np.frombuffer(got, np.uint8, offset=8).astype(np.int16) - np.frombuffer(want, np.uint8, offset=8)
                if np.max(np.abs(delta)) <= 2 and np.count_nonzero(delta) <= len(delta) * 0.0001:
                    rounded[name] = hashlib.sha256(got).hexdigest()
                    continue
            raise ValueError(f"{archive}: {name} differs from the reference")
    print(f"{archive.name}: verified all {len(expected)} files ({len(rounded)} tracks with sample rounding)")
    return rounded


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("reference", type=Path)
    parser.add_argument("st_zip", type=Path)
    parser.add_argument("full_zip", type=Path)
    parser.add_argument("--save-rounding-hashes", type=Path)
    args = parser.parse_args()
    check(args.reference, args.st_zip, False)
    rounded = check(args.reference, args.full_zip, True)
    if args.save_rounding_hashes:
        args.save_rounding_hashes.write_text(json.dumps(rounded, indent=2, sort_keys=True) + "\n")
