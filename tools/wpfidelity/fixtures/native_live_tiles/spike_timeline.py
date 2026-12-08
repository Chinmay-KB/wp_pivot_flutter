"""Classify marker-tile faces over a spike capture (#126).

For each saved frame, sample named tile regions and name the marker face by
its nearest background colour (MarkerArt.cs palette). Prints face changes
with host timestamps and the frame interval that brackets each change, so a
change time is only claimed to within that interval.

    python spike_timeline.py D:/wpwork/spikes/s0_passive_medium flip=24,274,233,483 cycle=246,274,455,483

Needs numpy and Pillow (the Glance venv has both).
"""
from __future__ import annotations

import csv
import sys
from pathlib import Path

import numpy as np
from PIL import Image

PALETTE = {
    'F': (0xF8, 0, 0), 'B': (0, 0, 0xF8), 'F2': (0xF8, 0, 0xF8), 'B2': (0, 0x80, 0),
    'C1': (0x80, 0, 0), 'C2': (0, 0xF8, 0), 'C3': (0x80, 0, 0xF8), 'C4': (0xF8, 0x80, 0), 'C5': (0, 0x80, 0x80),
    'C6': (0, 0x80, 0xF8), 'C7': (0x80, 0x80, 0), 'C8': (0x80, 0, 0x80), 'C9': (0xF8, 0, 0x80),
}
CYCLE_DIM = 0.796


def face(img: np.ndarray, box: tuple[int, int, int, int]) -> tuple[str, float]:
    """Dominant palette face in the box: the label covering the most pixels, and that share."""
    x0, y0, x1, y1 = box
    px = img[y0:y1 + 1:3, x0:x1 + 1:3].reshape(-1, 3).astype(int)  # every third pixel is plenty
    # Cycle tiles render their images darkened (x0.796 observed in S0), so match both levels.
    names = list(PALETTE) * 2
    cols = np.array([PALETTE[n] for n in PALETTE] + [tuple(round(c * CYCLE_DIM) for c in PALETTE[n]) for n in PALETTE])
    d = ((px[:, None, :] - cols[None, :, :]) ** 2).sum(-1)
    best = d.argmin(1)
    close = d.min(1) < 40 ** 2
    counts = np.bincount(best[close], minlength=len(names))
    half = len(PALETTE)
    merged = counts[:half] + counts[half:]
    k = int(merged.argmax())
    share = merged[k] / len(px)
    return (names[k] if share > 0.15 else '-'), float(share)


def timeline(run: Path, boxes: dict[str, tuple[int, int, int, int]]):
    rows = list(csv.DictReader(open(run / 'frames.csv')))
    last = {}
    prev_t = None
    out = []
    current_file = None
    for r in rows:
        t = float(r['t_before_ms'])
        if r['file']:
            current_file = r['file']
            img = np.array(Image.open(run / current_file).convert('RGB'))
            for name, box in boxes.items():
                label, share = face(img, box)
                key = (label, round(share, 1))
                if last.get(name, (None,))[0] != label:
                    out.append({'tile': name, 'face': label, 'share': round(share, 2), 'frame': r['i'],
                                't_ms': round(t, 1), 'prev_frame_t_ms': None if prev_t is None else round(prev_t, 1)})
                last[name] = key
        prev_t = t
    return out


def main(argv):
    run = Path(argv[1])
    boxes = {}
    for spec in argv[2:]:
        name, coords = spec.split('=')
        boxes[name] = tuple(int(v) for v in coords.split(','))
    for e in timeline(run, boxes):
        print(f"{e['tile']:8s} {e['face']:3s} share={e['share']:.2f} frame={e['frame']:>5s} t={e['t_ms']:9.1f} ms "
              f"(after frame at {e['prev_frame_t_ms']})")


if __name__ == '__main__':
    main(sys.argv)
