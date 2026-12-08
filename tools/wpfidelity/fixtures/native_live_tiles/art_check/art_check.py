"""Check the generated marker art for the live tile fixture (#136).

Builds art_check/ArtDump.cs with MarkerArt.cs (C# compiler from MSBuild 14), writes
every PNG to a scratch directory, and checks what the capture paths can lose:

1. Palette. Every colour used is pushed through RGB565 (truncate and round) at x1.0
   and at x0.8 (the cycle template draws images about 20 % darker, spike S0). Any
   two distinct colours must stay at least MIN_DISTANCE apart (Euclidean, 8-bit RGB).
2. Required colours. A face must contain its background, white ink, and the white,
   yellow, cyan and black fiducials, each separable from the background. (The art
   once had a yellow fiducial on a yellow face: it was simply absent.)
3. Stroke width. Scaled by the display scale no ink stroke may be thinner than
   MIN_STROKE_PX: a stroke of 2 px or more always covers a whole pixel after a
   box downscale.
4. Downscale. After a box downscale by the display scale and RGB565 each required
   colour is still present as an exact pixel.

DISPLAY_SCALE is 0.625: a 336 px medium image is drawn 210 px wide on the 480x800
emulator (spike S0 on #126, measured for medium and wide). For small flip and cycle
faces it is ASSUMED to be the same (159 px -> 99 px); it has not been measured.
Iconic icons are drawn smaller: one frame (spike s0_resize, edit mode) shows the
202 px icon about 105 px wide, so ICON_SCALE is 0.5, rounded down. That is an
eyeball estimate from one frame, not a measurement.
People photos are drawn in 70 px and 140 px cells (spike S1), so PEOPLE_SCALE is 0.2.
The Lumia captures at 480x800 from a 768x1280 panel, which is also 0.625.

    python art_check/art_check.py            # exit 0 = all checks pass
"""
from __future__ import annotations

import itertools
import math
import os
import subprocess
import sys
import tempfile
from pathlib import Path

from PIL import Image

HERE = Path(__file__).resolve().parent
FIXTURE = HERE.parent
CSC = Path(os.environ.get('CSC', r'C:/Program Files (x86)/MSBuild/14.0/Bin/csc.exe'))
DISPLAY_SCALE = 0.625
ICON_SCALE = 0.5
PEOPLE_SCALE = 0.2   # 70 px cells (S1): 70 / 336 = 0.208, rounded down
CYCLE_DARKEN = 0.8
MIN_DISTANCE = 64.0
MIN_STROKE_PX = 2.0
WHITE, YELLOW, CYAN, BLACK = (255, 255, 255), (248, 248, 0), (0, 248, 248), (0, 0, 0)


def q565(c, k=1.0, rounding=False):
    out = []
    for v, bits in zip(c, (5, 6, 5)):
        v = v * k
        top = (1 << bits) - 1
        n = min(top, int(v * top / 255 + 0.5)) if rounding else int(v) >> (8 - bits)
        out.append((n << (8 - bits)) | (n >> (2 * bits - 8)))
    return tuple(out)


def dist(a, b):
    return math.dist(a, b)


def build(out: Path) -> None:
    exe = out / 'ArtDump.exe'
    subprocess.run([str(CSC), '/nologo', '/target:exe', f'/out:{exe}', str(HERE / 'ArtDump.cs'), str(FIXTURE / 'MarkerArt.cs')],
                   check=True)
    subprocess.run([str(exe), str(out / 'png')], check=True)


def opaque_colours(img: Image.Image):
    """{rgb: pixel count} of fully opaque pixels."""
    counts: dict = {}
    for n, (r, g, b, a) in img.getcolors(maxcolors=1 << 20):
        if a == 255:
            counts[(r, g, b)] = counts.get((r, g, b), 0) + n
    return counts


def min_run(img: Image.Image, colour) -> int:
    """Shortest run of `colour` along rows or columns (opaque pixels)."""
    px = img.load()
    w, h = img.size
    best = 1 << 30
    for outer, inner, get in ((h, w, lambda i, j: px[j, i]), (w, h, lambda i, j: px[i, j])):
        for i in range(outer):
            run = 0
            for j in range(inner + 1):
                hit = j < inner and get(i, j)[:3] == colour and get(i, j)[3] == 255
                if hit:
                    run += 1
                elif run:
                    best = min(best, run)
                    run = 0
    return best


def main() -> int:
    failures: list[str] = []
    with tempfile.TemporaryDirectory(dir=os.environ.get('TMP')) as tmp:
        out = Path(tmp)
        build(out)
        files = sorted((out / 'png').glob('*.png'))
        images = {f.name: Image.open(f).convert('RGBA') for f in files}

    palette: set = set()
    for name, img in images.items():
        palette.update(opaque_colours(img))
    palette_list = sorted(palette)
    worst = {}
    for k, rounding in itertools.product((1.0, CYCLE_DARKEN), (False, True)):
        mapped = {c: q565(c, k, rounding) for c in palette_list}
        pair_min = min((dist(mapped[a], mapped[b]), a, b) for a, b in itertools.combinations(palette_list, 2))
        worst[(k, rounding)] = pair_min[0]
        if pair_min[0] < MIN_DISTANCE:
            failures.append(f'palette: x{k} {"round" if rounding else "truncate"}: {pair_min[1]} and {pair_min[2]} are '
                            f'{pair_min[0]:.0f} apart after RGB565 (< {MIN_DISTANCE:.0f})')

    for name, img in sorted(images.items()):
        counts = opaque_colours(img)
        if name.startswith('icon_'):
            # white on transparent: one ink colour, no background.
            required = {'ink': WHITE}
            background = None
        else:
            background = max(counts, key=counts.get)
            required = {'ink': WHITE, 'fiducial TL': WHITE, 'fiducial TR': YELLOW, 'fiducial BL': CYAN, 'fiducial BR': BLACK}
        k = CYCLE_DARKEN if name.startswith('cycle_') else 1.0
        for what, colour in required.items():
            if colour not in counts:
                failures.append(f'{name}: {what} colour {colour} is absent (same as the background {background}?)')
                continue
            if background is not None and what != 'ink' and dist(q565(colour, k), q565(background, k)) < MIN_DISTANCE:
                failures.append(f'{name}: {what} {colour} is too close to background {background} after RGB565')
        if background is not None and dist(q565(WHITE, k), q565(background, k)) < MIN_DISTANCE:
            failures.append(f'{name}: white ink is too close to background {background}')
        scale = ICON_SCALE if name.startswith('icon_') else PEOPLE_SCALE if name.startswith('people_') else DISPLAY_SCALE
        stroke = min_run(img, WHITE) * scale
        if stroke < MIN_STROKE_PX:
            failures.append(f'{name}: thinnest white stroke is {stroke:.2f} px at the display scale (< {MIN_STROKE_PX})')
        # downscale survival: composite over black like the shell does, box filter, RGB565.
        bg = Image.new('RGBA', img.size, (0, 0, 0, 255))
        flat = Image.alpha_composite(bg, img).convert('RGB')
        small = flat.resize((round(img.width * scale), round(img.height * scale)), Image.BOX)
        have = {q565(c, k) for _, c in small.getcolors(maxcolors=1 << 20)}
        for what, colour in required.items():
            if colour in counts and q565(colour, k) not in have:
                failures.append(f'{name}: {what} {colour} has no exact pixel after downscale')
        print(f'{name:22} {img.width}x{img.height}  thinnest stroke {stroke:5.2f} px  colours {len(counts)}')

    print(f'palette: {len(palette_list)} colours; worst pair after RGB565: ' +
          ', '.join(f'x{k} {"round" if r else "trunc"} {v:.0f}' for (k, r), v in sorted(worst.items())))
    if failures:
        print('\nFAIL')
        for f in failures:
            print(' -', f)
        return 1
    print('\nOK: palette separable in RGB565 (x1.0 and x0.8), required colours present, strokes >= '
          f'{MIN_STROKE_PX} px at {DISPLAY_SCALE} (icons {ICON_SCALE}, people {PEOPLE_SCALE}), features survive the downscale.')
    return 0


if __name__ == '__main__':
    sys.exit(main())
