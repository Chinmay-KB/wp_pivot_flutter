# Frame-probe spike results (#69, #70)

Fixture: `tools/wpfidelity/spikes/frame_probe` (ProductID
`096827b3-7ed8-4370-8212-90cb1389f723`; `tools/wpfidelity/fixtures/native_toggle_switch` is
untouched). Emulator 8.1 WVGA 512MB, OS 8.10.12358.0, WPtoolkit 4.2013.8.16
(assembly 8.0.1.0). Raw guest output: `output/run1/`. Recompute every number
below with:

```sh
python tools/wpfidelity/spikes/frame_probe/analyze.py
```

Stills from the run are native frames and are not committed.

## #69: per-frame reads on the UI thread work

`CompositionTarget.Rendering` fires about 62 times a second (2331 ticks in
37.6 s; median gap 16.47 ms). 73 ticks arrive less than 5 ms after the
previous one, so a tick is not the same thing as a composited frame. Reading
`TranslateTransform.X` on each tick returns true intermediate values:

- **Known-curve check.** A fixture-owned 0 to 100 px, 1000 ms `CubicEase`
  ease-out storyboard, run freely, matches the analytic curve within
  **0.06 and 0.08 px** (two runs, 71 to 72 samples each) when sampled on the
  guest `Stopwatch`. The 1 ms integer `RenderingTime` fits slightly worse
  (0.14 px), so the probe should timestamp with the `Stopwatch`.
- **ToggleSwitch transitions.** Each tap gives **5 to 7 distinct intermediate
  thumb positions** (12 transitions, Wi-Fi and Bluetooth).
- **Bitmap caching** (`Root` has `CacheMode="BitmapCache"`) makes no
  difference: four taps after clearing `CacheMode` fit just as well.
- No fallback is needed.

### The native transition is linear over 50 ms, not exponential ease-out

Fitting each measured thumb transition against candidate easings, the best
fit for every one of the 12 transitions is **linear over 50 ms**, with a
maximum error of 0.17 to 0.46 px. The alternatives fit far worse:
exponential (exponent 15) ease-out is off by more than 29 px at any
duration, quadratic ease-out by 2.2 px or more, and cubic ease-out by 3 px
or more.

This contradicts `research/components/toggle-switch/native-source.md`
("50 ms with exponential ease-out"). The Toolkit `Generic.xaml` attaches
`ExponentialEase Exponent="15"` to the **zero-duration** `Checked` state
animations. The `VisualTransition` has `GeneratedDuration="0:0:0.05"` and
**no** `GeneratedEasingFunction`. Silverlight's generated transition
animations use only `GeneratedEasingFunction`, so the motion is linear. The
runtime dump (`vsm.json`) confirms `generated_easing: null`. The Flutter
widget needs to change; #84 will do that through the testbench.

The motion starts about 17 ms (one tick) after the last resting tick, and
about 50 to 65 ms after the guest touch-down, because the toggle commits on
release.

## #70: visual-state dump and seek

`vsm.json` holds, for every element with visual-state groups, each group's
states (storyboard children: type, target name and property, duration,
`From`, `To`, `By`, easing with all public parameters, and key frames) and
transitions (`From`, `To`, `GeneratedDuration`, `GeneratedEasingFunction`,
storyboard).

**Compared with Toolkit `Generic.xaml`** (extracted from the pinned DLL): the
same groups, states, transitions, targets and values. Differences are
resolution only: `{StaticResource PhoneForegroundColor}` appears as
`#FFFFFFFF` (dark theme), and `0.3` as `0.30000001192092896` (float32
storage). Nothing appears at runtime that the source lacks, and nothing in
the source is missing at runtime.

### Seek results

Fixture-owned storyboard, `DoubleAnimation` 0 to 100 px over 1000 ms with
`CubicEase` ease-out, after `Begin()` then `Pause()`:

| seek ms | expected | `Seek`: read right after | `Seek`: next tick | `SeekAlignedToLastTick`: read right after | on-screen left edge (px) |
|---:|---:|---:|---:|---:|---:|
| 0 | 0.0000 | 0.0000 | 0.0000 | 0.0000 | 12 (12 + 0) |
| 100 | 27.1000 | 0.0000 (stale) | 27.1001 | 27.1001 | 39 (12 + 27.1) |
| 250 | 57.8125 | 27.1001 (stale) | 57.8125 | 57.8125 | 70 (12 + 57.8) |
| 500 | 87.5000 | 57.8125 (stale) | 87.5000 | 87.5000 | 100 (12 + 87.5) |
| 750 | 98.4375 | 87.5000 (stale) | 98.4375 | 98.4375 | 111 (12 + 98.4) |
| 1000 | 100.0000 | 98.4375 (stale) | 100.0000 | 100.0000 | 112 (12 + 100) |

- `Seek` applies on the next tick. `SeekAlignedToLastTick` applies at once.
  Both give exact values (27.1 and 57.8125 are the analytic cubic values).
- **What a paused, seeked storyboard shows on screen** is exactly the seeked
  value: in each still, the box's left edge is at the expected position,
  rounded to the pixel.
- **Template state storyboards** can be started (`Begin`, `Pause` and `Seek`
  on the `Checked` storyboard do not throw), but they have `Duration="0"`,
  so seeking does nothing and `Begin` just jumps the thumb to 69.
- **Generated transitions** are created inside `VisualStateManager` and are
  not reachable, so they cannot be seeked.

### Recommendation

- **Per-frame logger** (Stopwatch-timestamped `CompositionTarget.Rendering`
  reads) for template, visual-state-manager and code-driven motion: every
  Toolkit and SDK control transition. It is accurate to well under the 1 px
  motion tolerance.
- **Seek** only for storyboards the fixture owns, to take deterministic
  stills at chosen times. It is useful for pixel-diff stills of an
  equivalent storyboard built from the spec, but not as the source of motion
  truth for template transitions.
- **Analytic reconstruction** from the source spec (duration plus easing)
  and the observed start time agrees with the measured motion for
  ToggleSwitch (linear 50 ms). The diff should report it as a three-way
  check: measured against spec. The schema must label every motion row as
  `measured`, `seeked` or `analytic`.
