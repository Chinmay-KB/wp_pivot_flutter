"""Emulator access through Glance's XDE bridge (Windows + WP SDK only).

Everything that touches the emulator goes through this module so it can be
mocked in tests. One owner at a time: `bridge_processes()` refuses to start
while another bridge is attached.
"""
from __future__ import annotations

import hashlib
import json
import os
import subprocess
import sys
import time
from dataclasses import dataclass
from pathlib import Path

from .errors import ToolError

TARGET_NAME = 'Emulator 8.1 WVGA 4 inch 512MB'


def bridge_processes() -> list[int]:
    """PIDs of running Glance XDE bridge processes (excluding this query)."""
    if os.name != 'nt':
        return []
    # Build the needle at runtime so this query's own command line never matches it.
    script = ("$n = 'xde_' + 'bridge.ps1'; Get-CimInstance Win32_Process | "
              "Where-Object { $_.CommandLine -and $_.CommandLine.Contains($n) } | "
              "ForEach-Object { $_.ProcessId }")
    try:
        out = subprocess.run(['powershell', '-NoProfile', '-NonInteractive', '-Command', script],
                             capture_output=True, text=True, timeout=60).stdout
    except (OSError, subprocess.TimeoutExpired) as exc:
        raise ToolError('environment', f'Cannot list processes: {exc}') from exc
    return [int(line) for line in out.split() if line.strip().isdigit()]


@dataclass
class Glance:
    """Thin wrapper over wpmirror.emulator from the Glance checkout."""
    app: Path

    def __post_init__(self):
        if not (self.app / 'wpmirror' / 'emulator.py').is_file():
            raise ToolError('environment', f'Glance checkout not found at {self.app} (expected wpmirror/emulator.py). '
                            'Set machine.glance_app in wpfidelity.local.toml or pass --glance-app.', path=str(self.app))
        if str(self.app) not in sys.path:
            sys.path.insert(0, str(self.app))
        from wpmirror import emulator  # noqa: PLC0415 - only importable once the checkout is on sys.path
        self.mod = emulator
        self.bridge = None

    def open(self):
        others = bridge_processes()
        if others:
            raise ToolError('environment', f'Another emulator bridge is attached (PIDs {others}); one owner at a time.',
                            pids=others)
        self.bridge = self.mod.XdeBridge()
        status = self.bridge.call('status')
        if not status.get('ready'):
            self.close()
            raise ToolError('environment', f'Emulator not ready: {status}', status=status)
        return status

    def close(self):
        if self.bridge is not None:
            self.bridge.close()
            self.bridge = None

    def call(self, op: str, **args):
        return self.bridge.call(op, **args)

    def screenshot(self) -> bytes:
        return Path(self.call('capture', file=True)['path']).read_bytes()

    def deploy(self, xap: Path) -> dict:
        return self.mod.deploy_app(str(xap), launch=False)

    def launch(self, product_id: str) -> dict:
        return self.mod.launch_app(product_id)

    def target_index(self) -> int:
        return next(t['index'] for t in self.mod.deployment_targets() if t['name'] == TARGET_NAME)

    def export_storage(self, product_id: str, out: Path) -> Path:
        isetool = self.mod.sdk_paths()['deploy'].parent.parent / 'IsolatedStorageExplorerTool' / 'ISETool.exe'
        out.mkdir(parents=True, exist_ok=True)
        result = subprocess.run([str(isetool), 'ts', f'deviceindex:{self.target_index()}', product_id, str(out.resolve())],
                                capture_output=True, text=True, timeout=120)
        if result.returncode:
            raise ToolError('environment', 'ISETool export failed', stderr_tail=(result.stdout + result.stderr).splitlines()[-10:])
        return out


def act(glance: Glance, action: dict):
    """Perform one scenarios.json action through the bridge."""
    op = action['op']
    if op == 'tap':
        return glance.call('tap', x=action['x'], y=action['y'])
    if op == 'swipe':
        return glance.call('swipe', x=action['x'], y=action['y'], x1=action['x1'], y1=action['y1'], ms=action['ms'])
    if op == 'hold':
        points = [{'x': action['x'], 'y': action['y'], 't_ms': 0}, {'x': action['x'], 'y': action['y'], 't_ms': action['ms']}]
        return glance.call('gesture', points=points)
    if op == 'gesture':
        return glance.call('gesture', points=action['points'])
    if op == 'wait':
        time.sleep(action['seconds'])
        return {'waited': action['seconds']}
    if op == 'key':
        return glance.call('key', name=action['name'])
    raise ToolError('config_invalid', f'Unsupported scenario action {op!r}')


def wait_for_rest(glance: Glance, minimum_s: float = 0.5, interval_s: float = 0.25, timeout_s: float = 15.0) -> bytes:
    """Wait until two consecutive screenshots are identical; return the last one."""
    start = time.monotonic()
    time.sleep(minimum_s)
    previous = None
    while True:
        frame = glance.screenshot()
        digest = hashlib.sha256(frame).hexdigest()
        if digest == previous:
            return frame
        previous = digest
        if time.monotonic() - start > timeout_s:
            raise ToolError('timeout', f'Screen did not settle within {timeout_s}s')
        time.sleep(interval_s)


def load_scenarios(path: Path) -> dict:
    try:
        return json.loads(path.read_text(encoding='utf-8-sig'))
    except (OSError, json.JSONDecodeError) as exc:
        raise ToolError('config_invalid', f'Cannot read scenarios {path}: {exc}', path=str(path)) from exc
