"""The `chrome` render target (#87): build, serve and drive the web harness.

- Build: `flutter build web --release --no-web-resources-cdn -t entry/main.dart`
  in tools/wpfidelity/flutter/web_harness, cached in .cache/web/<source hash>/.
- Serve: a local HTTP server for the build. When Segoe WP is available locally
  it is served under /segoe/ (never copied into the build or the repo).
- Drive: one fresh pinned headless Chrome per scenario (#86 settings), one
  `wpfRun(request)` call over CDP, raw candidate files written like
  render_test.dart writes them for the tester target.
"""
from __future__ import annotations

import base64
import functools
import hashlib
import http.server
import json
import shutil
import subprocess
import threading
import time
from pathlib import Path

from . import chrome
from .components import Component
from .errors import ToolError

HARNESS = 'tools/wpfidelity/flutter/web_harness'
RENDERER = 'canvaskit'
BUILD_ARGS = ['build', 'web', '--release', '--no-web-resources-cdn', '-t', 'entry/main.dart']
SEGOE_FACES = ('SegoeWP-Light.ttf', 'SegoeWP-Semilight.ttf', 'SegoeWP.ttf', 'SegoeWP-Semibold.ttf',
               'SegoeWP-Bold.ttf', 'SegoeWP-Black.ttf')


def source_hash(repo: Path) -> str:
    """Hash of everything the web build compiles, so a cached build is reused only when valid."""
    digest = hashlib.sha256(' '.join(BUILD_ARGS).encode())
    roots = [repo / 'lib', repo / 'assets' / 'fonts', repo / HARNESS / 'entry', repo / HARNESS / 'web',
             repo / 'tools' / 'wpfidelity' / 'components']
    files = [repo / 'pubspec.yaml', repo / HARNESS / 'pubspec.yaml', repo / HARNESS / 'pubspec.lock',
             repo / 'tools' / 'wpfidelity' / 'flutter' / 'probe_core.dart', repo / 'tools' / 'wpfidelity' / 'flutter' / 'scenes.dart']
    for root in roots:
        files += sorted(p for p in root.rglob('*') if p.is_file() and p.suffix in ('.dart', '.ttf', '.html', '.json', '.yaml', '.png'))
    for f in files:
        if f.is_file():
            digest.update(f.relative_to(repo).as_posix().encode() + b'\0' + f.read_bytes() + b'\0')
    return digest.hexdigest()[:24]


def build(repo: Path, flutter: str, cache: Path) -> Path:
    key = source_hash(repo)
    out = cache / 'web' / key
    if (out / 'main.dart.js').is_file():
        return out
    harness = repo / HARNESS
    for args in (['pub', 'get'],
                 [*BUILD_ARGS, '-o', str(out)]):
        result = subprocess.run([flutter, *args], cwd=harness, capture_output=True, text=True, encoding='utf-8',
                                errors='replace', timeout=1800)
        if result.returncode:
            shutil.rmtree(out, ignore_errors=True)
            tail = [line for line in (result.stdout + result.stderr).splitlines() if line.strip()][-40:]
            raise ToolError('render_failed', f'flutter {args[0]} for the web harness failed', stderr_tail=tail)
    return out


class _Handler(http.server.SimpleHTTPRequestHandler):
    segoe: Path | None = None

    def translate_path(self, path):
        if self.segoe and path.startswith('/segoe/'):
            name = path.split('/')[-1].split('?')[0]
            if name in SEGOE_FACES:
                return str(self.segoe / name)
        return super().translate_path(path)

    def log_message(self, *args):
        pass


def serve(directory: Path, segoe: Path | None):
    handler = type('Handler', (_Handler,), {'segoe': segoe})
    server = http.server.ThreadingHTTPServer(('127.0.0.1', 0), functools.partial(handler, directory=str(directory)))
    threading.Thread(target=server.serve_forever, daemon=True).start()
    return server, server.server_address[1]


def segoe_dir(configured: str | None) -> Path | None:
    if not configured:
        return None
    d = Path(configured)
    return d if all((d / f).is_file() for f in SEGOE_FACES) else None


def run_probe(component: Component, scenarios: list[tuple[str, Path]], raw_root: Path, *, flutter: str,
              segoe: str | None, grid_ms: float = 1.0, timeout_s: float = 300,
              extra_still_times: dict | None = None) -> dict:
    cfg = component.cfg
    site = build(cfg.repo, flutter, cfg.repo / 'tools' / 'wpfidelity' / '.cache')
    exe = chrome.install()
    fonts = segoe_dir(segoe)
    server, port = serve(site, fonts)
    try:
        for name, ref in scenarios:
            meta = json.loads((ref / 'pack.json').read_text(encoding='utf-8'))
            frames_file = ref / 'frames.json'
            stills = json.loads(frames_file.read_text(encoding='utf-8'))['frames'] if frames_file.is_file() else []
            request = {
                'component': component.id,
                'map': component.mapping,
                'accent': meta.get('accent'),
                'segoe_faces': list(SEGOE_FACES) if fonts else [],
                'inputs': _jsonl(ref / 'inputs.jsonl'),
                'reference_motion': _jsonl(ref / 'motion.jsonl'),
                'sample_grid_ms': grid_ms,
                'rest_still': bool(stills) or bool((extra_still_times or {}).get(name)),
                'still_times': sorted({f['t_ms'] for f in stills if f['t_ms'] >= 0}
                                      | {t for t in (extra_still_times or {}).get(name, []) if t >= 0}),
            }
            browser = chrome.Chrome(exe, f'http://127.0.0.1:{port}/index.html')
            try:
                browser.send('Runtime.enable')
                deadline = time.monotonic() + timeout_s
                while not browser.evaluate('window.wpfReady === true'):
                    if time.monotonic() > deadline:
                        raise ToolError('timeout', 'web harness did not start', console_tail=browser.console_tail())
                    time.sleep(0.1)
                raw = browser.evaluate(f'wpfRun({json.dumps(json.dumps(request))})', timeout=timeout_s)
            except ToolError as exc:
                exc.details.setdefault('console_tail', browser.console_tail())
                raise
            finally:
                browser.close()
            result = json.loads(raw)
            if 'error' in result:
                raise ToolError('render_failed', f'web harness failed on {name}: {result["error"]}',
                                stack_tail=result.get('stack', '').splitlines()[:15])
            _write_raw(raw_root / name, result, request)
    finally:
        server.shutdown()
        server.server_close()
    return {s: raw_root / s for s, _ in scenarios}


def _jsonl(path: Path) -> list:
    return [json.loads(line) for line in path.read_text(encoding='utf-8').splitlines() if line.strip()]


def _write_raw(out: Path, result: dict, request: dict):
    out.mkdir(parents=True, exist_ok=True)
    (out / 'tree.json').write_text(json.dumps(result['tree'], indent=2), encoding='utf-8')
    (out / 'motion.jsonl').write_text(''.join(json.dumps(r) + '\n' for r in result['motion']), encoding='utf-8')
    (out / 'inputs.jsonl').write_text(''.join(json.dumps(r) + '\n' for r in request['inputs']), encoding='utf-8')
    frames = []
    for frame in result['frames']:
        path = out / frame['file']
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(base64.b64decode(frame['png']))
        frames.append({k: frame[k] for k in ('file', 't_ms', 'kind')})
    (out / 'render.json').write_text(json.dumps({'font': result['font'], 'accent': request['accent'], 'frames': frames,
                                                 'samples': result.get('samples'), 'renderer': RENDERER,
                                                 'chrome': chrome.VERSION}), encoding='utf-8')
