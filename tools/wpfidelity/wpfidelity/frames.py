"""Reference frame bundles (#73): fetch on demand, verify against pack.json.

frames.json names its bundle as `<release tag>/<asset>`. The asset is a zip of
`<scenario>/frames/*.png` for one component. It is downloaded once into
`tools/wpfidelity/.cache/`, then each pack's frames are extracted and every
file is checked against the SHA-256 recorded in pack.json.
"""
from __future__ import annotations

import hashlib
import os
import re
import shutil
import subprocess
import urllib.request
import zipfile
from pathlib import Path

from .config import REPO, TOOL_DIR
from .errors import ToolError
from .pack import Pack

CACHE = TOOL_DIR / '.cache' / 'frames'


def repository_slug() -> str | None:
    try:
        url = subprocess.run(['git', 'remote', 'get-url', 'origin'], cwd=REPO, capture_output=True, text=True,
                             timeout=10).stdout.strip()
    except (OSError, subprocess.TimeoutExpired):
        return None
    m = re.search(r'github\.com[:/]([^/]+/[^/]+?)(?:\.git)?$', url)
    return m.group(1) if m else None


def _download(tag: str, asset: str, dest: Path) -> None:
    dest.parent.mkdir(parents=True, exist_ok=True)
    slug = os.environ.get('WPFIDELITY_REPO') or repository_slug()
    if shutil.which('gh'):
        got = subprocess.run(['gh', 'release', 'download', tag, '--pattern', asset, '--dir', str(dest.parent), '--clobber']
                             + (['--repo', slug] if slug else []), capture_output=True, text=True, timeout=300)
        if got.returncode == 0 and dest.is_file():
            return
    if not slug:
        raise ToolError('environment', 'Cannot tell which GitHub repository holds the frame bundles.')
    url = f'https://github.com/{slug}/releases/download/{tag}/{asset}'
    with urllib.request.urlopen(url, timeout=120) as response:
        dest.write_bytes(response.read())


def ensure(p: Pack, download: bool = True) -> tuple[bool, str | None]:
    """Make the pack's frames available on disk. Returns (available, reason if not).

    A hash mismatch is a tool error: a corrupted reference must never be compared.
    """
    if not p.frames or not p.frames['frames']:
        return False, 'the pack lists no frames'
    if p.frames_available():
        _verify(p)
        return True, None
    bundle = p.frames.get('bundle')
    if not bundle:
        return False, 'frames are not on disk and frames.json names no bundle'
    if not download:
        return False, 'frames are not on disk (download disabled)'
    tag, _, asset = bundle.partition('/')
    archive = CACHE / tag / asset
    if not archive.is_file():
        try:
            _download(tag, asset, archive)
        except (OSError, ToolError) as exc:
            return False, f'bundle {bundle} could not be downloaded: {exc}'
    with zipfile.ZipFile(archive) as z:
        names = set(z.namelist())
        for frame in p.frames['frames']:
            member = f'{p.path.name}/{frame["file"]}'
            if member not in names:
                return False, f'bundle {bundle} has no {member}'
            target = p.path / frame['file']
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(z.read(member))
    _verify(p)
    return True, None


def _verify(p: Pack):
    for frame in p.frames['frames']:
        data = (p.path / frame['file']).read_bytes()
        if hashlib.sha256(data).hexdigest() != p.meta['files'].get(frame['file']):
            raise ToolError('pack_invalid', f'{p.path / frame["file"]} does not match the SHA-256 in pack.json',
                            path=str(p.path / frame['file']))
