"""#86 spike: deterministic frame stepping of the Flutter web harness in headless Chrome.

  python tools/wpfidelity/spikes/chrome_step/run_spike.py --build tools/wpfidelity/flutter/web_harness/build/web \
      --runs 20 --out OUT_DIR [--label canvaskit]

Each run starts a fresh pinned headless Chrome (SwiftShader, 480x800, DPR 1),
taps the Wi-Fi switch at t=0 and steps frames at fixed timestamps with the
stepped binding, capturing every frame two ways: RepaintBoundary.toImage
inside the app and DevTools Page.captureScreenshot from outside.
"""
import argparse
import base64
import functools
import hashlib
import http.server
import io
import json
import sys
import threading
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from wpfidelity import chrome  # noqa: E402

STEPS_MS = [0.0, 1000 / 60, 2000 / 60, 50.0, 4000 / 60, 100.0]
BASE_MS = 1_000_000.0  # stepped frame clock starts far after the engine's warm-up frames
TAP = (382, 167)       # Wi-Fi switch track in the harness layout


def serve(directory: Path) -> tuple[http.server.ThreadingHTTPServer, int]:
    handler = functools.partial(http.server.SimpleHTTPRequestHandler, directory=str(directory))
    handler.log_message = lambda *a, **k: None
    server = http.server.ThreadingHTTPServer(('127.0.0.1', 0), handler)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    return server, server.server_address[1]


def one_run(exe, url):
    c = chrome.Chrome(exe, url)
    try:
        c.send('Runtime.enable')
        c.send('Page.enable')
        deadline = time.monotonic() + 60
        while not c.evaluate('window.wpfReady === true'):
            if time.monotonic() > deadline:
                raise RuntimeError('harness not ready: ' + '; '.join(c.console_tail()))
            time.sleep(0.1)
        frames = []
        c.evaluate(f'wpfTakeover({BASE_MS - 100})')
        c.evaluate(f'wpfPointer("down", {TAP[0]}, {TAP[1]}, {BASE_MS})')
        c.evaluate(f'wpfPointer("up", {TAP[0]}, {TAP[1]}, {BASE_MS})')
        for t in STEPS_MS:
            c.evaluate(f'wpfStep({BASE_MS + t})')
            inside = base64.b64decode(c.evaluate('wpfCapture()'))
            outside = c.screenshot()
            frames.append({'t_ms': round(t, 3), 'thumb': c.evaluate('wpfValue()'),
                           'inside_sha256': hashlib.sha256(_pixels(inside)).hexdigest(),
                           'outside_sha256': hashlib.sha256(_pixels(outside)).hexdigest(),
                           'inside_png': inside, 'outside_png': outside})
        return frames
    finally:
        c.close()


def _pixels(png: bytes) -> bytes:
    from PIL import Image
    with Image.open(io.BytesIO(png)) as im:
        return im.convert('RGBA').tobytes()


def main():
    p = argparse.ArgumentParser()
    p.add_argument('--build', required=True, type=Path)
    p.add_argument('--runs', type=int, default=20)
    p.add_argument('--out', required=True, type=Path)
    p.add_argument('--label', default='canvaskit')
    args = p.parse_args()
    exe = chrome.install()
    server, port = serve(args.build)
    url = f'http://127.0.0.1:{port}/index.html'
    args.out.mkdir(parents=True, exist_ok=True)
    runs = []
    try:
        for i in range(args.runs):
            frames = one_run(exe, url)
            if i == 0:
                for f in frames:
                    (args.out / f"{args.label}_t{f['t_ms']:07.3f}_inside.png").write_bytes(f['inside_png'])
                    (args.out / f"{args.label}_t{f['t_ms']:07.3f}_outside.png").write_bytes(f['outside_png'])
            runs.append([{k: v for k, v in f.items() if not k.endswith('_png')} for f in frames])
            print(f'run {i + 1}: thumbs {[f["thumb"] for f in runs[-1]]}', flush=True)
    finally:
        server.shutdown()
    summary = {'label': args.label, 'chrome': chrome.VERSION, 'runs': len(runs), 'steps_ms': [round(t, 3) for t in STEPS_MS],
               'thumb_values': runs[0] and [f['thumb'] for f in runs[0]],
               'identical_inside': all(r == runs[0] for r in runs) if runs else False,
               'distinct_inside_hashes_per_step': [len({r[k]['inside_sha256'] for r in runs}) for k in range(len(STEPS_MS))],
               'distinct_outside_hashes_per_step': [len({r[k]['outside_sha256'] for r in runs}) for k in range(len(STEPS_MS))],
               'inside_equals_outside_per_step': [runs[0][k]['inside_sha256'] == runs[0][k]['outside_sha256'] for k in range(len(STEPS_MS))],
               'per_run': runs}
    (args.out / f'{args.label}_summary.json').write_text(json.dumps(summary, indent=1), encoding='utf-8')
    print(json.dumps({k: v for k, v in summary.items() if k != 'per_run'}, indent=1))


if __name__ == '__main__':
    main()
