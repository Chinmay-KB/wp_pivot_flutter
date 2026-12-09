"""Is there a gap between the outgoing and incoming image of a Cycle slide?

A gap would show as a run of flat-coloured rows (the tile background) across
the tile's width. For every saved frame within a window around each slide
burst, count the longest run of rows whose standard deviation across the tile
is under a threshold, and report the worst frames.

    python cycle_gap_check.py <capture folder> [--top 600] [--bottom 800]
        [--starts 5.5,17.8,...] [--before 0.15] [--after 0.9]

<capture folder> holds frames.csv and frames/ (for example
live_tiles_photos_wide-01). Rows are screen rows; bottom is exclusive, and
rows past the screen edge (800) are not looked at. Needs Pillow. Writes
nothing.
"""
import argparse
import csv
import os

from PIL import Image, ImageStat

DEFAULT_STARTS = [5.5, 17.8, 30.1, 42.4, 54.7, 67.0, 79.3, 91.6, 103.9,
                  116.3, 128.5, 140.8, 153.1, 165.4]


def longest_flat_run(image, top, bottom, left=8, right=472, threshold=3.0):
    run = best = 0
    colour = None
    for y in range(top, bottom):
        stat = ImageStat.Stat(image.crop((left, y, right, y + 1)))
        if max(stat.stddev) < threshold:
            run += 1
            if run > best:
                best, colour = run, tuple(int(c) for c in stat.mean)
        else:
            run = 0
    return best, colour


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("capture")
    ap.add_argument("--top", type=int, default=600)
    ap.add_argument("--bottom", type=int, default=800)
    ap.add_argument("--starts", default=",".join(str(s) for s in DEFAULT_STARTS))
    ap.add_argument("--before", type=float, default=0.15)
    ap.add_argument("--after", type=float, default=0.9)
    args = ap.parse_args()
    starts = [float(s) for s in args.starts.split(",")]
    with open(os.path.join(args.capture, "frames.csv"), newline="") as f:
        rows = list(csv.DictReader(f))
    results = []
    for start in starts:
        for row in rows:
            t = float(row["capture_start_ms"]) / 1000
            if row["saved_png"] and start - args.before <= t <= start + args.after:
                image = Image.open(
                    os.path.join(args.capture, "frames", row["saved_png"])
                ).convert("RGB")
                run, colour = longest_flat_run(image, args.top, args.bottom)
                results.append((run, start, row["saved_png"], colour))
    results.sort(reverse=True)
    print(f"{len(results)} frames in {len(starts)} bursts; worst:")
    for run, start, png, colour in results[:8]:
        print(f"  longest flat run {run:3d} rows, burst {start} s, {png}, colour {colour}")


if __name__ == "__main__":
    main()
