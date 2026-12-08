"""Write the tiny hand-made example packs.

toggle-switch/tiny_tap: a probe reference. Values are hand-picked from the #69
spike measurements (Wi-Fi switch at rest, one tap, linear 50 ms thumb travel)
but trimmed to a few rows.

live-tile/tiny_flip: a tracked reference for a shell component (#124). The
values are invented to show the format; nothing here was measured.

Regenerate:

  python tools/wpfidelity/schema/examples/make_tiny.py
"""
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parents[1]))
from wpfidelity import pack  # noqa: E402

OUT = HERE / 'toggle-switch' / 'tiny_tap'

META = {
    'schema_version': 1,
    'kind': 'reference',
    'component': 'toggle-switch',
    'scenario': 'tiny_tap',
    'viewport': {'width': 480, 'height': 800, 'device_pixel_ratio': 1},
    'theme': 'dark',
    'accent': '#FF3B5FFF',
    'clock': {'origin': 'first_touch_down'},
    'producer': {'tool': 'hand-written example', 'tool_version': '1', 'platform': 'wp8-emulator',
                 'os': '8.10.12358.0', 'toolkit': 'WPtoolkit 4.2013.8.16', 'fixture': 'tools/native_toggle_switch',
                 'probe_version': 1},
    'truncated': False,
    'spec_sha256': None,
}

TREE = {
    'schema_version': 1,
    'nodes': [
        {'id': 'wifi.header', 'native': 'Wifi/Header', 'type': 'ContentControl', 'bounds': [23, 149, 47, 27], 'opacity': 1.0,
         'text': {'content': 'Wi-Fi', 'font_family': 'Segoe WP', 'font_size': 20.0, 'font_weight': 400,
                  'foreground': '#FFA6A6A6', 'baseline': 170.0}},
        {'id': 'wifi.track', 'native': 'Wifi/SwitchBottom', 'type': 'Grid', 'bounds': [368, 177, 89, 34], 'opacity': 1.0,
         'background': '#FF3B5FFF'},
        {'id': 'wifi.thumb', 'native': 'Wifi/SwitchThumb', 'type': 'Border', 'bounds': [364, 175, 28, 38], 'opacity': 1.0,
         'transform': {'translate_x': 0.0}, 'border': {'color': '#FF000000', 'widths': [4, 0, 4, 0]}},
    ],
}

# Linear 50 ms from t=82 ms (commit on release), sampled at the spike's tick times.
MOTION = [{'t_ms': t, 'node': 'wifi.thumb', 'property': 'translate_x', 'value': v, 'source': 'measured'}
          for t, v in [(65.4, 0.0), (82.3, 0.53), (88.1, 9.0), (106.1, 33.79), (120.9, 54.11), (150.1, 69.0)]]

INPUTS = [
    {'t_ms': 0.0, 'event': 'down', 'pointer': 1, 'x': 382.0, 'y': 167.0},
    {'t_ms': 64.2, 'event': 'up', 'pointer': 1, 'x': 382.0, 'y': 167.0},
]

FRAMES = {'schema_version': 1, 'bundle': None, 'frames': [
    {'file': 'frames/rest.png', 't_ms': -500.0, 'sha256': '0' * 64, 'width': 480, 'height': 800, 'kind': 'rest'},
]}

# ---- tracked (shell component) example ----------------------------------------

TRACKED_OUT = HERE / 'live-tile' / 'tiny_flip'

TRACKED_META = {
    'schema_version': 1,
    'kind': 'reference',
    'component': 'live-tile',
    'scenario': 'tiny_flip',
    'viewport': {'width': 480, 'height': 800, 'device_pixel_ratio': 1},
    'theme': 'dark',
    'accent': '#FF1BA1E2',
    'clock': {'origin': 'pixel_onset', 'note': 'passive flip: t=0 is the first frame that differs from rest'},
    'producer': {'tool': 'hand-written example', 'tool_version': '1', 'method': 'tracked', 'platform': 'wp8-emulator',
                 'os': '8.10.12358.0'},
    'truncated': False,
    'spec_sha256': None,
}

# Rest geometry read from the rest frame, not from a probe.
TRACKED_TREE = {
    'schema_version': 1,
    'nodes': [
        {'id': 'tile.front', 'type': 'Tile', 'bounds': [24, 200, 210, 210], 'opacity': 1.0, 'background': '#FF1BA1E2'},
    ],
}

# Projected height and top edge of the front face, one row per captured frame
# (30 fps: 33.3 ms apart), each with its reference uncertainty.
TRACKED_MOTION = [
    {'t_ms': t, 'node': 'tile.front', 'property': prop, 'value': v, 'source': 'tracked',
     'uncertainty_ms': 33.3, 'uncertainty': 1.0}
    for t, h in [(0.0, 196.0), (33.3, 150.2), (66.7, 80.5), (100.0, 12.0)]
    for prop, v in [('height', h), ('y', 200 + (210 - h) / 2)]
]

TRACKED_INPUTS = []

TRACKED_FRAMES = {'schema_version': 1, 'bundle': None, 'frames': [
    {'file': 'frames/rest.png', 't_ms': -500.0, 'sha256': '0' * 64, 'width': 480, 'height': 800, 'kind': 'rest'},
    {'file': 'frames/onset.png', 't_ms': 0.0, 'sha256': '1' * 64, 'width': 480, 'height': 800, 'kind': 'screenshot'},
]}

if __name__ == '__main__':
    pack.write(OUT, META, TREE, MOTION, INPUTS, FRAMES)
    pack.write(TRACKED_OUT, TRACKED_META, TRACKED_TREE, TRACKED_MOTION, TRACKED_INPUTS, TRACKED_FRAMES)
    print(OUT)
    print(TRACKED_OUT)
