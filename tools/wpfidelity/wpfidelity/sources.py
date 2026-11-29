"""Locate the source XAML that expected values are read from.

- Windows Phone Toolkit: `Generic.xaml` embedded in the hash-pinned
  WPtoolkit NuGet package (MS-PL). Reused from a fixture's `packages/`
  restore when present, otherwise downloaded once into the git-ignored
  `tools/wpfidelity/.cache/` and verified against the pinned SHA-256.
- Windows Phone SDK theme resources: `Design/ThemeResources.xaml` and
  `Design/AccentColors/*.xaml` from the local SDK install. Never committed.
"""
from __future__ import annotations

import hashlib
import io
import urllib.request
import zipfile
from dataclasses import dataclass
from pathlib import Path

from .config import REPO, TOOL_DIR
from .errors import ToolError

TOOLKIT_VERSION = '4.2013.8.16'
TOOLKIT_NUPKG_SHA256 = 'c54e3547a0c8943378deb8e919c22d69618361ad6bea6ad21c2d400f975cefd1'
TOOLKIT_URL = f'https://www.nuget.org/api/v2/package/WPtoolkit/{TOOLKIT_VERSION}'
TOOLKIT_DLL = 'lib/wp8/Microsoft.Phone.Controls.Toolkit.dll'
CACHE = TOOL_DIR / '.cache'


@dataclass
class Source:
    id: str
    file: str
    text: str
    sha256: str
    package: str | None = None
    license: str | None = None

    def describe(self) -> dict:
        out = {'id': self.id, 'file': self.file, 'sha256': self.sha256}
        if self.package:
            out['package'] = self.package
        if self.license:
            out['license'] = self.license
        return out


def _sha(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def toolkit_dll(download: bool = True) -> Path:
    """Path to the pinned Toolkit DLL, restoring it into the cache if needed."""
    for candidate in sorted(REPO.glob(f'tools/wpfidelity/fixtures/native_*/packages/WPtoolkit.{TOOLKIT_VERSION}/{TOOLKIT_DLL}')):
        return candidate
    cached = CACHE / f'WPtoolkit.{TOOLKIT_VERSION}' / TOOLKIT_DLL
    if cached.is_file():
        return cached
    if not download:
        raise ToolError('environment', 'WPtoolkit is not restored and download is disabled.')
    try:
        with urllib.request.urlopen(TOOLKIT_URL, timeout=60) as response:
            data = response.read()
    except OSError as exc:
        raise ToolError('environment', f'Cannot download WPtoolkit {TOOLKIT_VERSION}: {exc}', url=TOOLKIT_URL) from exc
    if _sha(data) != TOOLKIT_NUPKG_SHA256:
        raise ToolError('environment', 'WPtoolkit package SHA-256 mismatch; refusing to use it.', got=_sha(data))
    with zipfile.ZipFile(io.BytesIO(data)) as archive:
        cached.parent.mkdir(parents=True, exist_ok=True)
        cached.write_bytes(archive.read(TOOLKIT_DLL))
    return cached


def extract_resource_dictionary(binary: bytes, must_contain: str) -> str:
    """Pull an embedded XAML ResourceDictionary out of a Silverlight assembly.

    Silverlight assemblies embed XAML as UTF-8 text inside the .resources
    stream, so the dictionary can be cut out between its start and end tags.
    """
    start = 0
    while True:
        i = binary.find(b'<ResourceDictionary', start)
        if i < 0:
            raise ToolError('environment', f'No embedded ResourceDictionary contains {must_contain!r}.')
        j = binary.find(b'</ResourceDictionary>', i)
        text = binary[i:j + len('</ResourceDictionary>')].decode('utf-8')
        if must_contain in text:
            return text.replace('\r\n', '\n')
        start = j


def toolkit_generic(download: bool = True) -> Source:
    dll = toolkit_dll(download)
    text = extract_resource_dictionary(dll.read_bytes(), 'ToggleSwitchButton')
    return Source(id='toolkit', file='Generic.xaml', text=text, sha256=_sha(text.encode('utf-8')),
                  package=f'WPtoolkit {TOOLKIT_VERSION} ({TOOLKIT_DLL}, nupkg sha256 {TOOLKIT_NUPKG_SHA256[:16]}...)',
                  license='MS-PL')


def sdk_design_dir(sdk_root: str | Path) -> Path:
    return Path(sdk_root) / 'v8.0' / 'Design'


def sdk_theme(sdk_root: str | Path) -> Source | None:
    path = sdk_design_dir(sdk_root) / 'ThemeResources.xaml'
    if not path.is_file():
        return None
    data = path.read_bytes()
    return Source(id='sdk-theme', file='Design/ThemeResources.xaml', text=data.decode('utf-8-sig').replace('\r\n', '\n'),
                  sha256=_sha(data), package='Windows Phone SDK 8.0 (local install, not redistributed)')


def sdk_styles(sdk_root: str | Path) -> Source | None:
    """Default styles and templates of the SDK's own controls (Slider, ProgressBar, ...), dark theme."""
    path = sdk_design_dir(sdk_root) / 'System.Windows.xaml'
    if not path.is_file():
        return None
    data = path.read_bytes()
    return Source(id='sdk-styles', file='Design/System.Windows.xaml', text=data.decode('utf-8-sig').replace('\r\n', '\n'),
                  sha256=_sha(data), package='Windows Phone SDK 8.0 (local install, not redistributed)')


def sdk_accents(sdk_root: str | Path) -> dict[str, Source]:
    directory = sdk_design_dir(sdk_root) / 'AccentColors'
    out = {}
    for path in sorted(directory.glob('*.xaml')) if directory.is_dir() else []:
        data = path.read_bytes()
        out[path.stem.lower()] = Source(id=f'sdk-accent-{path.stem.lower()}', file=f'Design/AccentColors/{path.name}',
                                        text=data.decode('utf-8-sig'), sha256=_sha(data),
                                        package='Windows Phone SDK 8.0 (local install, not redistributed)')
    return out
