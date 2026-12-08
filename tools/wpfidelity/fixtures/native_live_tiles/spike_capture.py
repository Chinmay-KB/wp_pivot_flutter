"""Frame-sequence capture for the live-tile spikes (#126), through Glance.

Input goes through the `Glance` control bridge; frames come from a second
XDE bridge on its own thread, so capture continues while a gesture or swipe
blocks the control bridge. Every frame gets a host `perf_counter` timestamp
(taken before and after the capture call); only frames that differ from the
previous one are written. Input injections are logged with their host time
before and after the call.

Frames are Microsoft-rendered pixels: write them outside the repository
(the default root is D:\\wpwork\\spikes) and never commit them.

    from spike_capture import Session
    with Session(glance_app, 's0_update') as s:
        s.record(seconds=20)                       # passive
        s.act({'op': 'tap', 'x': 100, 'y': 200})   # logged injection
        ...
"""
from __future__ import annotations

import csv
import hashlib
import json
import os
import statistics
import sys
import threading
import time
from pathlib import Path

ROOT = Path(os.environ.get('WPFIDELITY_SPIKE_ROOT', r'D:\wpwork\spikes'))


def _glance(app: Path):
    here = Path(__file__).resolve().parents[2]  # tools/wpfidelity
    if str(here) not in sys.path:
        sys.path.insert(0, str(here))
    from wpfidelity.emulator import Glance, act  # noqa: PLC0415
    return Glance(app), act


class Session:
    """One control bridge plus one capture bridge; frames under ROOT/<name>/."""

    def __init__(self, glance_app: str | Path, name: str):
        self.glance, self._act = _glance(Path(glance_app))
        self.dir = ROOT / name
        self.dir.mkdir(parents=True, exist_ok=True)
        self.t0 = time.perf_counter()
        self.wall0 = time.time()
        self.frames: list[dict] = []
        self.events: list[dict] = []
        self._stop = threading.Event()
        self._thread = None
        self._capture = None
        self._last = None
        self._index = 0

    def __enter__(self):
        self.glance.open()
        try:
            # The first capture on a new bridge can take many seconds on a loaded host.
            self._capture = self.glance.mod.XdeBridge(timeout=60)
            self._capture.call('capture', file=True)
        except Exception:
            if self._capture is not None:
                self._capture.close()
            self.glance.close()
            raise
        return self

    def __exit__(self, *exc):
        try:
            self.stop()
        finally:
            if self._capture is not None:
                self._capture.close()
                self._capture = None
            self.glance.close()
            self.save()
        return False

    def now(self) -> float:
        return (time.perf_counter() - self.t0) * 1000.0

    # ---- capture -----------------------------------------------------------------
    def start(self):
        if self._thread is not None:
            return
        self._stop.clear()
        self._thread = threading.Thread(target=self._loop, daemon=True)
        self._thread.start()

    def stop(self):
        if self._thread is None:
            return
        self._stop.set()
        self._thread.join(timeout=30)
        self._thread = None

    def _loop(self):
        while not self._stop.is_set():
            before = self.now()
            path = Path(self._capture.call('capture', file=True)['path'])
            data = path.read_bytes()
            after = self.now()
            digest = hashlib.sha1(data).hexdigest()
            changed = digest != self._last
            name = ''
            if changed:
                name = f'f{self._index:05d}.png'
                (self.dir / name).write_bytes(data)
                self._last = digest
            self.frames.append({'i': self._index, 't_before_ms': round(before, 3), 't_after_ms': round(after, 3),
                                'changed': int(changed), 'file': name, 'sha1': digest})
            self._index += 1

    def record(self, seconds: float):
        """Capture passively for `seconds` (starts capture if needed)."""
        self.start()
        time.sleep(seconds)

    def shot(self, name: str) -> Path:
        """One still through the control bridge, saved as `name`.png."""
        path = self.dir / f'{name}.png'
        path.write_bytes(self.glance.screenshot())
        self.mark('shot', name)
        return path

    # ---- input -------------------------------------------------------------------
    def act(self, action: dict):
        before = self.now()
        error = None
        result = None
        try:
            result = self._act(self.glance, action)
        except Exception as exc:  # noqa: BLE001 - the spike log records every outcome
            error = f'{type(exc).__name__}: {exc}'
        after = self.now()
        self.events.append({'t_before_ms': round(before, 3), 't_after_ms': round(after, 3), 'kind': 'act',
                            'detail': json.dumps(action), 'result': json.dumps(result, default=str), 'error': error or ''})
        if error:
            print('ACTION FAILED', action, error, flush=True)
        return result

    def mark(self, kind: str, detail: str = ''):
        t = self.now()
        self.events.append({'t_before_ms': round(t, 3), 't_after_ms': round(t, 3), 'kind': kind, 'detail': detail,
                            'result': '', 'error': ''})

    # ---- output ------------------------------------------------------------------
    def stats(self) -> dict:
        starts = [f['t_before_ms'] for f in self.frames]
        if len(starts) < 2:
            return {'frames': len(starts)}
        intervals = [b - a for a, b in zip(starts, starts[1:])]
        q = statistics.quantiles(intervals, n=20)
        span = (starts[-1] - starts[0]) / 1000.0
        return {'frames': len(starts), 'changed': sum(f['changed'] for f in self.frames), 'span_s': round(span, 3),
                'fps': round((len(starts) - 1) / span, 2), 'interval_ms_median': round(statistics.median(intervals), 2),
                'interval_ms_p5': round(q[0], 2), 'interval_ms_p95': round(q[-1], 2),
                'interval_ms_min': round(min(intervals), 2), 'interval_ms_max': round(max(intervals), 2)}

    def save(self):
        with open(self.dir / 'frames.csv', 'w', newline='') as f:
            w = csv.DictWriter(f, fieldnames=['i', 't_before_ms', 't_after_ms', 'changed', 'file', 'sha1'])
            w.writeheader()
            w.writerows(self.frames)
        with open(self.dir / 'events.csv', 'w', newline='') as f:
            w = csv.DictWriter(f, fieldnames=['t_before_ms', 't_after_ms', 'kind', 'detail', 'result', 'error'])
            w.writeheader()
            w.writerows(self.events)
        (self.dir / 'session.json').write_text(json.dumps({'wall_t0': self.wall0, 'stats': self.stats()}, indent=2))
