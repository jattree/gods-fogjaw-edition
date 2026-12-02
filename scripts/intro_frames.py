#!/usr/bin/env python3
"""Encode ST frames into keyframes + per-frame palettes for the Next (next/intro.asm): frontend.py's frames, or a
recording of the ST running in Hatari.

  intro_frames.py AVI FIRST LAST [FIRST LAST ...] OUTDIR
                                          (frames at 50 Hz, ranges played one after another; the intro: FIRST =
                                          the frame the music starts on; a loop: the same range twice, so the
                                          second pass is encoded from where the first leaves the screens)

The recording is made with hat.py and HATARI_EXTRA="--avirecord --avi-vcodec png --avi-fps 50": low-res
pixels doubled, the 320x200 picture at (96, 58) in the 832x552 frame. The ST shows at most 16 colours a frame and the
intro has no raster effects, so every frame is a pixel layout plus a 16-colour palette. Each frame is cropped to
320x256 (the picture with 28 lines of ST border above and below; the border is colour 0 on the ST) and reduced to
9-bit ST colours (Hatari writes level v as v * 34), which the Next shows exactly (RGB333).

A keyframe is a layout: pixels grouped by colour. A frame whose colours are a merging of the keyframe's groups (a
fade, a flash) needs only a palette; a frame that splits a group again (fading back in) refines the keyframe; any
other frame starts a new keyframe. Output:

  OUTDIR/keyNNN.png    a look at each keyframe
  OUTDIR/intro.gmi     "GI", version 1, keyframe count, frame count (u16 LE each), then
                       per frame 34 bytes: u16 keyframe number, 16 Next palette entries (RRRGGGBB, 0000000B)
                       then the keyframes: 81920 bytes each, Layer 2 320x256 column-major, values 0-15
"""
import struct
import subprocess
import sys
from pathlib import Path

import numpy as np

W, H = 320, 256
CROP = (96, 58 - 2 * 28)          # top-left of the 320x256 area in the doubled 832x552 frame


def frames(avi, first, last):
    """Yield (n, 9-bit colour image) for frames first..last."""
    cmd = ["ffmpeg", "-v", "error", "-i", str(avi), "-vf",
           f"select=between(n\\,{first}\\,{last}),crop={2 * W}:{2 * H}:{CROP[0]}:{CROP[1]}",
           "-fps_mode", "passthrough", "-f", "rawvideo", "-pix_fmt", "rgb24", "-"]
    p = subprocess.Popen(cmd, stdout=subprocess.PIPE)
    size = 2 * W * 2 * H * 3
    n = first
    while True:
        buf = p.stdout.read(size)
        if len(buf) < size:
            break
        rgb = np.frombuffer(buf, np.uint8).reshape(2 * H, 2 * W, 3)[::2, ::2].astype(np.int32)
        st = (rgb + 17) // 34                                   # Hatari writes each 3-bit level as v * 34
        assert np.all(st * 34 == rgb), f"frame {n}: not ST colours"
        yield n, (st[..., 0] << 6) | (st[..., 1] << 3) | st[..., 2]
        n += 1
    p.wait()


def groups(img):
    """Labels 0.. for each distinct colour, ordered by colour (stable)."""
    cols, lab = np.unique(img, return_inverse=True)
    return lab.reshape(img.shape), cols


def merges(lab, nlab, img):
    """Is img a merging of the groups in lab (each group one colour)? -> per-group colour or None."""
    pairs = np.unique(lab.astype(np.int64) * 512 + img)
    if len(pairs) != nlab:
        return None
    return (pairs % 512)[np.argsort(pairs // 512)]


def next_pal(c):
    r, g, b = c >> 6, (c >> 3) & 7, c & 7
    return bytes([(r << 5) | (g << 2) | (b >> 1), b & 1])


def encode(images):
    """Frames (9-bit colour images, 256 x 320) -> (keys: [(label image, labels)], seq: [(key, colours)])."""
    keys = []            # label images
    seq = []             # per frame: (key index, colours per label)
    pending = []         # frames of the current key, as images (to re-derive colours if the key is refined)
    for n, img in enumerate(images):
        if keys:
            cols = merges(keys[-1][0], keys[-1][1], img)
            if cols is not None:
                seq.append((len(keys) - 1, cols))
                pending.append(img)
                continue
            lab, c = groups(img)
            if merges(lab, len(c), keys[-1][0]) is not None and len(c) <= 16:
                keys[-1] = (lab, len(c))                        # finer: refine, re-derive the key's frames
                k = len(keys) - 1
                del seq[len(seq) - len(pending):]
                pending.append(img)
                seq.extend((k, merges(lab, len(c), p)) for p in pending)
                continue
        lab, c = groups(img)
        assert len(c) <= 16, f"frame {n}: {len(c)} colours"
        keys.append((lab, len(c)))
        pending = [img]
        seq.append((len(keys) - 1, c))
    return keys, seq


def write_gmi(path, keys, seq):
    with open(path, "wb") as f:
        f.write(b"GI" + struct.pack("<HHH", 1, len(keys), len(seq)))
        for k, cols in seq:
            f.write(struct.pack("<H", k) + b"".join(next_pal(int(c)) for c in cols)
                    + bytes(2 * (16 - len(cols))))
        for lab, _ in keys:
            f.write(lab.astype(np.uint8).T.tobytes())          # column-major


def main():
    avi, out = sys.argv[1], Path(sys.argv[-1])
    nums = [int(v) for v in sys.argv[2:-1]]
    ranges = list(zip(nums[::2], nums[1::2]))
    first = ranges[0][0]
    out.mkdir(parents=True, exist_ok=True)
    keys, seq = encode(img for a, b in ranges for _, img in frames(avi, a, b))
    # report
    starts = [i for i in range(len(seq)) if i == 0 or seq[i][0] != seq[i - 1][0]]
    gaps = np.diff(starts + [len(seq)])
    print(f"{len(seq)} frames, {len(keys)} keyframes; shortest keyframe {gaps.min()} frames "
          f"(at frame {first + starts[int(np.argmin(gaps))]})")
    write_gmi(out / "intro.gmi", keys, seq)
    for i, (lab, nl) in enumerate(keys):
        k0 = starts[i] if i < len(starts) else 0
        cols = seq[k0][1]
        rgb = np.array([[(c >> 6) * 36, ((c >> 3) & 7) * 36, (c & 7) * 36] for c in cols], np.uint8)[lab]
        (out / f"key{i:03d}.ppm").write_bytes(b"P6 %d %d 255\n" % (W, H) + rgb.tobytes())


if __name__ == "__main__":
    main()
