"""Reproduce the #69/#70 spike numbers from the raw guest CSVs.

  python tools/wpfidelity/spikes/frame_probe/analyze.py tools/wpfidelity/spikes/frame_probe/output/run1
"""
import csv
import json
import math
import sys
from collections import defaultdict
from pathlib import Path

EASINGS = {
    'linear': lambda p: p,
    'exponential15_out': lambda p: (1 - math.exp(-15 * p)) / (1 - math.exp(-15)),
    'cubic_out': lambda p: 1 - (1 - p) ** 3,
    'quadratic_out': lambda p: 1 - (1 - p) ** 2,
}


def read(path, name):
    with open(path / name, newline='', encoding='utf-8') as f:
        return list(csv.DictReader(f))


def transitions(samples):
    """Runs of consecutive changing values, with one resting sample either side."""
    out, i = [], 1
    while i < len(samples):
        if samples[i][1] != samples[i - 1][1]:
            start, j = i - 1, i
            while j < len(samples) and samples[j][1] != samples[j - 1][1]:
                j += 1
            out.append(samples[start:j + 1])
            i = j
        else:
            i += 1
    return out


def fit(run, easing, durations, amplitude):
    """Best (max_error_px, duration_ms, start_offset_ms) over a grid."""
    a, b = run[0][1], run[-1][1]
    t_first = run[0][0]
    best = None
    for duration in durations:
        for k in range(-40, 80):
            t0 = t_first + k * 0.25
            err = max(abs(a + (b - a) * easing(min(max((t - t0) / duration, 0.0), 1.0)) - x) for t, x in run)
            if best is None or err < best[0]:
                best = (err, duration, t0 - t_first)
    return best


def main(root):
    root = Path(root)
    frames = [float(r['t_ms']) for r in read(root, 'frames.csv')]
    gaps = [b - a for a, b in zip(frames, frames[1:])]
    span = (frames[-1] - frames[0]) / 1000
    print(f'rendering ticks: {len(frames)} over {span:.1f}s = {len(frames) / span:.2f}/s; '
          f'median gap {sorted(gaps)[len(gaps) // 2]:.2f} ms; gaps <5 ms: {sum(g < 5 for g in gaps)}')

    values = defaultdict(list)
    for r in read(root, 'values.csv'):
        values[r['key']].append((float(r['t_ms']), float(r['x'])))

    print('\n#69 ToggleSwitch thumb transitions (TranslateTransform.X, guest stopwatch):')
    print('key | dir | distinct intermediate values | best fit per easing (max error px @ duration ms)')
    for key in ('Wifi/SwitchThumb', 'Bluetooth/SwitchThumb'):
        for run in transitions(values[key]):
            if len(run) < 4:
                continue  # instantaneous jump from the state-storyboard test
            inter = len({x for _, x in run[1:-1]} - {run[0][1], run[-1][1]})
            fits = {name: fit(run, f, [d * 1.0 for d in range(30, 121)], 69) for name, f in EASINGS.items()}
            text = ', '.join(f'{n} {e:.2f}@{d:.0f}' for n, (e, d, _) in fits.items())
            print(f'{key} | {run[0][1]:.0f}->{run[-1][1]:.0f} | {inter} | {text}')

    print('\nKnown curve check: page/SeekBox free run, 0->100 over 1000 ms cubic ease-out')
    for run in transitions(values['page/SeekBox']):
        if len(run) > 20:
            if run[1][1] < run[0][1]:
                run = run[1:]  # Stop() reset 100 -> 0 before Begin(); the run starts at the reset
            run = [s for s in run if s[0] - run[0][0] < 1100]
            err, duration, offset = fit(run, EASINGS['cubic_out'], [1000.0], 100)
            print(f'  {len(run)} samples, max error {err:.3f} px with duration fixed at 1000 ms')

    print('\n#70 seek results (seeks.csv):')
    for r in read(root, 'seeks.csv'):
        ms = float(r['seek_ms'])
        expected = 100 * (1 - (1 - ms / 1000) ** 3)
        print(f"  {r['method']:<22} {ms:>6.0f} ms expected {expected:8.4f} sync {float(r['sync_x']):8.4f} "
              f"next tick {float(r['tick1_x']):8.4f}")

    vsm = json.loads((root / 'vsm.json').read_text(encoding='utf-8'))
    owners = [o for o in vsm if o['owner'] == 'Wifi/Root']
    for group in owners[0]['groups'] if owners else []:
        for t in group['transitions']:
            print(f"\nVSM {group['name']}: -> {t['to']} generated {t['generated_duration_ms']} ms, "
                  f"generated easing {t['generated_easing']}")


if __name__ == '__main__':
    main(sys.argv[1] if len(sys.argv) > 1 else Path(__file__).parent / 'output' / 'run1')
