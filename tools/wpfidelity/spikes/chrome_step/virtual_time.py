"""#86 candidate 2: Chrome virtual time instead of the stepped binding.

The harness clock is left to the engine (no wpfTakeover). Virtual time is
paused, the tap is dispatched as real input through DevTools, and each step
advances a virtual-time budget before reading the thumb and a screenshot.

  python tools/wpfidelity/spikes/chrome_step/virtual_time.py --build tools/wpfidelity/flutter/web_harness/build/web --runs 5
"""
import argparse
import hashlib
import io
import json
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
sys.path.insert(0, str(Path(__file__).resolve().parent))
from run_spike import STEPS_MS, TAP, serve  # noqa: E402
from wpfidelity import chrome  # noqa: E402


def advance(c, budget_ms):
    c.send('Emulation.setVirtualTimePolicy', policy='advance', budget=budget_ms)
    deadline = time.monotonic() + 30
    while time.monotonic() < deadline:
        msg = json.loads(c.ws.recv())
        if msg.get('method') == 'Emulation.virtualTimeBudgetExpired':
            return
        c.events.append(msg)
    raise RuntimeError('virtual time budget did not expire')


def one_run(exe, url):
    from PIL import Image
    c = chrome.Chrome(exe, url)
    try:
        c.send('Runtime.enable')
        for _ in range(600):
            if c.evaluate('window.wpfReady === true'):
                break
            time.sleep(0.1)
        c.send('Emulation.setVirtualTimePolicy', policy='pause')
        for kind in ('mousePressed', 'mouseReleased'):
            c.send('Input.dispatchMouseEvent', type=kind, x=TAP[0], y=TAP[1], button='left', clickCount=1)
        out, now = [], 0.0
        for t in STEPS_MS:
            if t > now:
                advance(c, t - now)
                now = t
            png = c.screenshot()
            with Image.open(io.BytesIO(png)) as im:
                digest = hashlib.sha256(im.convert('RGBA').tobytes()).hexdigest()
            out.append((round(c.evaluate('wpfValue()'), 4), digest[:12]))
        return out
    finally:
        c.close()


def main():
    p = argparse.ArgumentParser()
    p.add_argument('--build', required=True, type=Path)
    p.add_argument('--runs', type=int, default=5)
    args = p.parse_args()
    server, port = serve(args.build)
    try:
        runs = [one_run(chrome.install(), f'http://127.0.0.1:{port}/index.html') for _ in range(args.runs)]
    finally:
        server.shutdown()
    for r in runs:
        print([v for v, _ in r])
    print('distinct value sequences:', len({tuple(v for v, _ in r) for r in runs}),
          '| distinct frame hashes per step:', [len({r[k][1] for r in runs}) for k in range(len(STEPS_MS))])


if __name__ == '__main__':
    main()
