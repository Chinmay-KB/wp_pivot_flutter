"""Write the tiny hand-made example pack (toggle-switch/tiny_tap).

Values are hand-picked from the #69 spike measurements (Wi-Fi switch at rest,
one tap, linear 50 ms thumb travel) but trimmed to a few rows. Regenerate:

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

if __name__ == '__main__':
    pack.write(OUT, META, TREE, MOTION, INPUTS, FRAMES)
    print(OUT)
