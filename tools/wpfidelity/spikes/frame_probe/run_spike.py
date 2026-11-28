"""Drive the #69/#70 frame-probe spike on the emulator and export guest files.

Usage (Glance venv python, emulator running, fixture already deployed):
  python run_spike.py --glance-app C:/path/to/wp-mirror/app --output OUT_DIR

Screenshots go to OUT_DIR/stills/ and are native frames: never commit them.
"""
import argparse
import shutil
import subprocess
import sys
import time
from pathlib import Path

PRODUCT_ID = '096827b3-7ed8-4370-8212-90cb1389f723'
WIFI, BLUETOOTH = (382, 167), (382, 277)
PLAY, SEEK, NOCACHE = (87, 573), (237, 573), (387, 573)


def main():
    p = argparse.ArgumentParser()
    p.add_argument('--glance-app', required=True, type=Path)
    p.add_argument('--output', required=True, type=Path)
    args = p.parse_args()
    if args.output.exists():
        p.error('output exists')
    sys.path.insert(0, str(args.glance_app))
    from wpmirror.emulator import XdeBridge, deployment_targets, launch_app, sdk_paths

    stills = args.output / 'stills'
    stills.mkdir(parents=True)
    bridge = XdeBridge()
    log = []

    def step(label, op=None, **kw):
        result = bridge.call(op, **kw) if op else None
        log.append(f'{time.perf_counter():.4f} {label} {result}')

    def still(name):
        shutil.copy(bridge.call('capture', file=True)['path'], stills / f'{name}.png')

    try:
        assert bridge.call('status')['ready']
        launch_app(PRODUCT_ID)
        time.sleep(4)
        still('rest')
        # #69: tap the switches on and off with plenty of settle time.
        for i in range(6):
            step(f'wifi_tap_{i}', 'tap', x=WIFI[0], y=WIFI[1])
            time.sleep(1.2)
        for i in range(2):
            step(f'bluetooth_tap_{i}', 'tap', x=BLUETOOTH[0], y=BLUETOOTH[1])
            time.sleep(1.2)
        # Fallback: the owned 1000 ms storyboard, run freely.
        for i in range(2):
            step(f'play_{i}', 'tap', x=PLAY[0], y=PLAY[1])
            time.sleep(1.8)
        # Fallback: clear bitmap caching, then tap again.
        step('nocache', 'tap', x=NOCACHE[0], y=NOCACHE[1])
        time.sleep(0.8)
        for i in range(4):
            step(f'wifi_nocache_tap_{i}', 'tap', x=WIFI[0], y=WIFI[1])
            time.sleep(1.2)
        # #70: 6 Seek + 6 SeekAlignedToLastTick + 1 state-storyboard attempt, still after each.
        for i in range(13):
            step(f'seek_{i}', 'tap', x=SEEK[0], y=SEEK[1])
            time.sleep(0.9)
            still(f'seek_{i:02d}')
        step('back', 'key', name='back')
        time.sleep(2.5)
    finally:
        bridge.close()
    target = next(t for t in deployment_targets() if t['name'] == 'Emulator 8.1 WVGA 4 inch 512MB')
    isetool = sdk_paths()['deploy'].parent.parent / 'IsolatedStorageExplorerTool/ISETool.exe'
    guest = args.output / 'guest'
    guest.mkdir()
    result = subprocess.run([str(isetool), 'ts', f"deviceindex:{target['index']}", PRODUCT_ID, str(guest.resolve())],
                            capture_output=True, text=True, timeout=60)
    (args.output / 'host-steps.log').write_text('\n'.join(log) + '\n' + result.stdout + result.stderr, encoding='utf-8')
    print(result.returncode, sorted(str(f.relative_to(guest)) for f in guest.rglob('*') if f.is_file()))


if __name__ == '__main__':
    main()
