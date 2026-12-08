"""Consistency check for the live tile fixture (#136): scenarios against the page layout.

Reads MainPage.xaml, computes each button's centre from the row heights and the two 240 px
columns, and checks that every `tap` in scenarios.json and wns_scenarios.json lands on the
centre of a button (within 2 px: the spike taps use y = 41 for a centre of 40) and that the tag it hits is the one the scenario id implies. Also checks
unique ids, that each calibration button tag parses as calib_<flip|slide>_<ms>_<lin|cubic>
(the format Calibration.cs accepts) and that its scenario waits long enough for the stage
(750 ms rest + animation + 750 ms rest). Static: it does not run the app.

    python check_fixture.py        # exit 0 = consistent
"""
from __future__ import annotations

import json
import re
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

HERE = Path(__file__).resolve().parent
NS = {'p': 'http://schemas.microsoft.com/winfx/2006/xaml/presentation'}
GRID = '{http://schemas.microsoft.com/winfx/2006/xaml/presentation}Grid'
HOLD_MS = 750   # Calibration.cs CalibHoldMs


def buttons():
    root = ET.parse(HERE / 'MainPage.xaml').getroot()
    grid = next(g for g in root.iter(GRID) if g.get('{http://schemas.microsoft.com/winfx/2006/xaml}Name') == 'Root')
    rows = [float(r.get('Height')) for r in grid.find('p:Grid.RowDefinitions', NS)]
    cols = [float(c.get('Width')) for c in grid.find('p:Grid.ColumnDefinitions', NS)]
    out = {}
    for b in grid.findall('p:Button', NS):
        r, c = int(b.get('Grid.Row', 0)), int(b.get('Grid.Column', 0))
        y = sum(rows[:r]) + rows[r] / 2
        x = sum(cols[:c]) + cols[c] / 2
        out[b.get('Tag')] = (x, y)
    return out, sum(rows)


def main() -> int:
    errors: list[str] = []
    by_tag, height = buttons()
    if height > 800:
        errors.append(f'rows add up to {height} px, over the 800 px page')
    for tag in by_tag:
        if tag.startswith('calib_') and not re.fullmatch(r'calib_(flip|slide)_\d+_(lin|cubic)', tag):
            errors.append(f'calibration tag {tag} does not match calib_<flip|slide>_<ms>_<lin|cubic>')
    seen = set()
    for name in ('scenarios.json', 'wns_scenarios.json'):
        plan = json.loads((HERE / name).read_text(encoding='utf-8'))
        for sc in plan['scenarios']:
            if sc['id'] in seen and name == 'scenarios.json':
                errors.append(f'{name}: duplicate scenario id {sc["id"]}')
            seen.add(sc['id'])
            taps = [a for a in sc['actions'] if a['op'] == 'tap']
            tags = []
            for a in taps:
                tag = next((t for t, (x, y) in by_tag.items() if abs(x - a['x']) <= 2 and abs(y - a['y']) <= 2), None)
                if tag is None:
                    errors.append(f'{name}: {sc["id"]}: tap ({a["x"]}, {a["y"]}) is not a button centre')
                tags.append(tag)
            if sc['id'].startswith('cal_'):
                want = 'calib_' + sc['id'][len('cal_'):]
                if tags != [want]:
                    errors.append(f'{name}: {sc["id"]}: taps {tags}, expected [{want!r}]')
                else:
                    ms = int(want.split('_')[2])
                    waits = sum(a['seconds'] for a in sc['actions'] if a['op'] == 'wait')
                    need = (HOLD_MS + ms + HOLD_MS) / 1000
                    if waits < need:
                        errors.append(f'{name}: {sc["id"]}: waits {waits}s, the stage runs {need}s')
            if sc['id'].startswith('c1_'):
                want = {'c1_wns_peek_m': ['peek'], 'c1_wns_queue_m': ['queue'], 'c1_wns_badge_m': ['badge'], 'c1_wns_clear': ['clear_winrt']}.get(
                    sc['id'], ['unpin_all', 'pin_' + sc['id'].split('_')[1]])
                if tags != want:
                    errors.append(f'{name}: {sc["id"]}: taps {tags}, expected {want}')
                if bool(sc.get('start_steps')) == bool(sc.get('runnable')):
                    errors.append(f'{name}: {sc["id"]}: runnable must be false exactly when start_steps is non-empty')
            if sc['id'].startswith('c1_') and sc.get('observe_seconds', 0) >= 30:
                errors.append(f'{name}: {sc["id"]}: observe_seconds {sc["observe_seconds"]} is not under 30 s (Start idle stop)')
    if errors:
        print('FAIL')
        for e in errors:
            print(' -', e)
        return 1
    print(f'OK: {len(by_tag)} buttons, {len(seen)} scenarios, every tap on a button centre, page height {height:.0f} px')
    return 0


if __name__ == '__main__':
    sys.exit(main())
