# Evidence studies

The capture and analysis pipelines behind the published research, written
before the testbench. They moved here from `tools/<name>/` so every fidelity
tool lives under `tools/wpfidelity`.

| study | what it produced | published at |
|---|---|---|
| [`capture/`](capture) | Pivot native recording (`record_native.py`, the frame and input recorder the other studies reuse), analysis, header fits, Flutter comparison and evidence bundles | [`research/pivot`](../../../research/pivot) |
| [`flutter_capture/`](flutter_capture) | Flutter Pivot scenes replayed by `capture/record_flutter.py` | [`research/pivot`](../../../research/pivot) |
| [`runtime_probe/`](runtime_probe) | release-web Pivot runtime timing probe | [`research/pivot/runtime-01`](../../../research/pivot/runtime-01) |
| [`components/`](components) | component pilots (application bar, panorama, toggle switch, slider, progress bar, tilt) | [`research/components`](../../../research/components) |
| [`launcher/`](launcher) | Windows Phone 8.1 Start-screen capture, analysis, Flutter comparison and publication | [`research/start-screen`](../../../research/start-screen) |

Their native reference apps are in [`../fixtures`](../fixtures).

## Running them

Each study keeps its own command line, described in its README and in the
research page it backs. From the repository root, run them directly or
through the CLI:

```sh
python tools/wpfidelity/studies/launcher/analyze.py --help
python -m wpfidelity study list                                  # studies, scripts, tests, fixtures
python -m wpfidelity study --python <venv python> run launcher analyze.py -- --help
python -m wpfidelity study --python <venv python> test components
```

Dependencies:
- numpy, Pillow, matplotlib and imageio-ffmpeg
  ([`components/requirements.txt`](components/requirements.txt));
- scipy, for `capture`.

Emulator capture scripts run under the Glance venv and an emulator lease, as
before. CI runs the `components` tests. The `launcher` tests read git-ignored
capture artifacts (`artifacts/launcher-primitives-01`), so they pass only on
a machine that holds them.

## Studies and the testbench

New fidelity work uses the testbench instead: `wpfidelity capture`, `check`,
`explain`, `golden` and `score` (see [`../README.md`](../README.md) and
[`AGENTS.md`](../../../AGENTS.md)). The studies stay to reproduce and verify
the published evidence. Controls they cover join the testbench one by one in
#85.

## Paths in published evidence

Published snapshots and evidence manifests name these files by the paths
they had when published, such as `tools/launcher/capture.py` and
`tools/capture/record_native.py`. Those names are identifiers, not
locations, and `launcher/publication.py` keeps them as snapshot keys.

The move changed path constants inside some scripts, so their bytes no
longer equal the hashes in the native manifests. Two files are pinned by
those manifests: the Start-screen adapter and the shared recorder.
`publication.py` reads both from git at the last commit before the move
(`CAPTURED_REV`), in the line endings the manifest recorded. The audit and
the snapshot therefore still use the exact bytes the trials ran with, on any
OS.
