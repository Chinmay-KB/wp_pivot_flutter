"""Pinned headless Chrome and a minimal DevTools-protocol client (#86, #87).

Standard library only: downloads Chrome for Testing's chrome-headless-shell
into tools/wpfidelity/.cache/chrome/<version>/, launches it with software GL
(SwiftShader), a fixed 480x800 window and device scale factor 1, and talks
CDP over a small RFC 6455 websocket client.
"""
from __future__ import annotations

import base64
import io
import json
import os
import platform
import shutil
import socket
import struct
import subprocess
import sys
import tempfile
import time
import urllib.request
import zipfile
from pathlib import Path

from .config import TOOL_DIR
from .errors import ToolError

VERSION = '158.0.8127.88'  # Chrome for Testing, pinned for byte-stable frames (#86)
CACHE = TOOL_DIR / '.cache' / 'chrome'
FLAGS = [
    '--headless', '--no-first-run', '--no-default-browser-check', '--disable-extensions',
    '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--disable-gpu-driver-bug-workarounds',
    '--force-device-scale-factor=1', '--window-size=480,800', '--hide-scrollbars', '--mute-audio',
    '--disable-background-timer-throttling', '--disable-renderer-backgrounding', '--disable-backgrounding-occluded-windows',
    '--font-render-hinting=none', '--disable-lcd-text', '--disable-font-subpixel-positioning',
]


def _platform() -> str:
    if sys.platform.startswith('win'):
        return 'win64'
    if sys.platform == 'darwin':
        return 'mac-arm64' if platform.machine() == 'arm64' else 'mac-x64'
    return 'linux64'


def executable(version: str = VERSION) -> Path | None:
    root = CACHE / version
    name = 'chrome-headless-shell.exe' if os.name == 'nt' else 'chrome-headless-shell'
    found = sorted(root.glob(f'*/{name}'))
    return found[0] if found else None


def install(version: str = VERSION) -> Path:
    existing = executable(version)
    if existing:
        return existing
    plat = _platform()
    url = f'https://storage.googleapis.com/chrome-for-testing-public/{version}/{plat}/chrome-headless-shell-{plat}.zip'
    try:
        with urllib.request.urlopen(url, timeout=600) as response:
            data = response.read()
    except OSError as exc:
        raise ToolError('environment', f'Cannot download Chrome for Testing {version}: {exc}', url=url) from exc
    root = CACHE / version
    root.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(io.BytesIO(data)) as z:
        z.extractall(root)
    exe = executable(version)
    if exe is None:
        raise ToolError('environment', f'Chrome for Testing archive did not contain a headless shell: {url}')
    if os.name != 'nt':
        exe.chmod(0o755)
    return exe


class WebSocket:
    """Just enough RFC 6455 for CDP: text frames, masking, fragmentation, ping/pong."""

    def __init__(self, url: str, timeout: float = 60):
        assert url.startswith('ws://')
        host_port, _, path = url[5:].partition('/')
        host, _, port = host_port.partition(':')
        self.sock = socket.create_connection((host, int(port or 80)), timeout=timeout)
        key = base64.b64encode(os.urandom(16)).decode()
        self.sock.sendall((f'GET /{path} HTTP/1.1\r\nHost: {host_port}\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n'
                           f'Sec-WebSocket-Key: {key}\r\nSec-WebSocket-Version: 13\r\n\r\n').encode())
        response = b''
        while b'\r\n\r\n' not in response:
            chunk = self.sock.recv(4096)
            if not chunk:
                raise ToolError('environment', 'DevTools websocket handshake failed')
            response += chunk
        if b' 101 ' not in response.split(b'\r\n', 1)[0]:
            raise ToolError('environment', f'DevTools websocket refused: {response[:200]!r}')
        self.buffer = response.split(b'\r\n\r\n', 1)[1]

    def _read(self, n: int) -> bytes:
        while len(self.buffer) < n:
            chunk = self.sock.recv(1 << 20)
            if not chunk:
                raise ToolError('environment', 'DevTools websocket closed')
            self.buffer += chunk
        out, self.buffer = self.buffer[:n], self.buffer[n:]
        return out

    def send(self, text: str):
        payload = text.encode()
        header = bytearray([0x81])
        n = len(payload)
        if n < 126:
            header.append(0x80 | n)
        elif n < 65536:
            header.append(0x80 | 126)
            header += struct.pack('>H', n)
        else:
            header.append(0x80 | 127)
            header += struct.pack('>Q', n)
        mask = os.urandom(4)
        header += mask
        self.sock.sendall(bytes(header) + bytes(b ^ mask[i % 4] for i, b in enumerate(payload)))

    def recv(self) -> str:
        message = b''
        while True:
            b0, b1 = self._read(2)
            opcode, fin = b0 & 0x0F, b0 & 0x80
            n = b1 & 0x7F
            if n == 126:
                n = struct.unpack('>H', self._read(2))[0]
            elif n == 127:
                n = struct.unpack('>Q', self._read(8))[0]
            mask = self._read(4) if b1 & 0x80 else None
            data = self._read(n)
            if mask:
                data = bytes(b ^ mask[i % 4] for i, b in enumerate(data))
            if opcode == 0x9:  # ping
                continue
            if opcode == 0x8:
                raise ToolError('environment', 'DevTools websocket closed by Chrome')
            message += data
            if fin:
                return message.decode('utf-8')

    def close(self):
        try:
            self.sock.close()
        except OSError:
            pass


class Chrome:
    """A headless Chrome process with one page target, driven over CDP."""

    def __init__(self, exe: Path, url: str = 'about:blank', extra_flags: list[str] | None = None):
        self.profile = tempfile.mkdtemp(prefix='wpfidelity-chrome-')
        with socket.socket() as s:
            s.bind(('127.0.0.1', 0))
            self.port = s.getsockname()[1]
        self.proc = subprocess.Popen([str(exe), *FLAGS, *(extra_flags or []), f'--remote-debugging-port={self.port}',
                                      f'--user-data-dir={self.profile}', url],
                                     stdout=subprocess.DEVNULL, stderr=subprocess.PIPE)
        self.ws = None
        self.next_id = 0
        self.events = []
        deadline = time.monotonic() + 30
        while True:
            try:
                with urllib.request.urlopen(f'http://127.0.0.1:{self.port}/json/list', timeout=2) as r:
                    targets = [t for t in json.load(r) if t.get('type') == 'page']
                if targets:
                    self.ws = WebSocket(targets[0]['webSocketDebuggerUrl'])
                    break
            except OSError:
                pass
            if time.monotonic() > deadline or self.proc.poll() is not None:
                self.close()
                raise ToolError('environment', 'Headless Chrome did not start')
            time.sleep(0.1)

    def send(self, method: str, timeout: float = 120, **params):
        self.next_id += 1
        mid = self.next_id
        self.ws.send(json.dumps({'id': mid, 'method': method, 'params': params}))
        deadline = time.monotonic() + timeout
        while time.monotonic() < deadline:
            msg = json.loads(self.ws.recv())
            if msg.get('id') == mid:
                if 'error' in msg:
                    raise ToolError('render_failed', f'CDP {method} failed: {msg["error"]}')
                return msg.get('result', {})
            self.events.append(msg)
        raise ToolError('timeout', f'CDP {method} timed out')

    def evaluate(self, expression: str, timeout: float = 120):
        result = self.send('Runtime.evaluate', timeout=timeout, expression=expression, awaitPromise=True,
                           returnByValue=True)
        if 'exceptionDetails' in result:
            raise ToolError('render_failed', f'page error: {result["exceptionDetails"].get("exception", {}).get("description") or result["exceptionDetails"]}',
                            console_tail=self.console_tail())
        return result['result'].get('value')

    def console_tail(self, n: int = 20) -> list[str]:
        lines = []
        for e in self.events:
            if e.get('method') == 'Runtime.consoleAPICalled':
                lines.append(' '.join(str(a.get('value', a.get('description', ''))) for a in e['params']['args']))
            elif e.get('method') == 'Runtime.exceptionThrown':
                lines.append(str(e['params']['exceptionDetails'].get('exception', {}).get('description')))
        return lines[-n:]

    def screenshot(self) -> bytes:
        data = self.send('Page.captureScreenshot', format='png', captureBeyondViewport=False,
                         clip={'x': 0, 'y': 0, 'width': 480, 'height': 800, 'scale': 1})['data']
        return base64.b64decode(data)

    def close(self):
        if self.ws:
            self.ws.close()
        if self.proc.poll() is None:
            self.proc.kill()
            try:
                self.proc.wait(timeout=10)
            except subprocess.TimeoutExpired:
                pass
        shutil.rmtree(self.profile, ignore_errors=True)
