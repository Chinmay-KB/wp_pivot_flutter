# Slider, ProgressBar, and TiltEffect

This study adds opt-in Flutter implementations of three previously absent
Windows Phone controls. The reference is the exact WP8.1 WVGA 480×800 emulator,
using native `Slider` and `ProgressBar` controls plus the archived Windows Phone
Toolkit `TiltEffect`. It is not a Lumia hardware study.

## Sources and fixture

- WP8.1 dark `System.Windows.xaml`: Slider and ProgressBar template geometry.
- WP8.1 dark `ThemeResources.xaml`: progress background and runtime accent.
- Microsoft Windows Phone Toolkit 4.2013.8.16: TiltEffect formula and its
  200 ms return delay plus 100 ms linear return.
- `tools/wpfidelity/fixtures/native_micro_controls/`: the source-complete native reference fixture.
- `tools/wpfidelity/studies/components/analyze_micro_controls.py`: immutable native measurement.
- `tools/wpfidelity/studies/components/compare_micro_controls.py`: held-out Flutter comparison.
- `tools/wpfidelity/studies/components/confirm_micro_tilt.py`: post-freeze Tilt confirmation.

The restored Toolkit package is hash-pinned and not committed. The native XAP
used for capture has SHA-256
`6B3D698068C0A34F483406E2D7597BF51FFB9CA0AAAFDEC19AB075ACFF60B5FC`.
The original 15-trial collection digest is
`1945D53F1AB03F66E3368B35DBF4C073809E5CD3768648053075DB4F482E3157`.

## Protocol

Repetitions 1–2 were used for fitting. Repetition 3 was held out. The first
held-out Tilt replay exposed a Matrix4/PlaneProjection camera convention error;
the correction was justified against repetitions 1–2, then the emulator was
recaptured after candidate freeze. That fresh two-trial collection contains 116
original PNGs and digest
`AAA63FA5DD517C4A34F56D7169C4B5FECE37858F75F67D958FA5F4F1BE03F6CE`.

Across the initial collection, all 15 trials and 769 original PNGs passed
membership, SHA-256, byte-length, dimension, manifest-error, and initial-state
checks. The final Flutter held-out set contains 635 indexed 480×800 frames; the
fresh Tilt replay adds 254.

## Measurements

| Control | Held-out result |
| --- | --- |
| Slider | Tap and drag value error below 0.000034 units; track and thumb edges match all four native edges exactly. |
| Determinate ProgressBar | 408×4 track and 42% fill match all four native edges exactly. |
| Indeterminate ProgressBar | Five 4×4 marks; phase-aligned center MAE 2.175 px across 166 matched observations. Native repeat period remains unknown, with the held-out lower bound greater than 3452.231 ms. |
| TiltEffect | Formula regression error below 0.0001°/0.0001 px. In the fresh confirmation, corner projected edges match exactly and center edges differ by at most 2 px. Native guest samples bracket the 200 ms delay and 100 ms return contract. |

## Slider through wpfidelity (#113)

The Slider is now captured and checked by the testbench (`wpfidelity check
slider`), which compares the whole interaction frame by frame rather than
only the final values above.

- **Fixture.** `tools/wpfidelity/fixtures/native_slider/` hosts the same
  `Slider` (0–100 at 35) plus a disabled one (at 60). It is separate from
  `native_micro_controls` for two reasons:
  - the indeterminate ProgressBar on that page never stops animating, so a
    capture can never see a still screen;
  - its labels' ink reached into the sliders, and page text is not under
    test.
- **Spec.** `wpfidelity spec slider` reads the template from the SDK's
  `Design/System.Windows.xaml` (`research/packs/slider/spec.json`). Every
  documented value agrees, and the Disabled state resolves to track opacity
  0.1 and fill `PhoneDisabledBrush` (`#66FFFFFF`). The thumb stays white.
- **Press.** The value changes on the promoted `MouseLeftButtonDown`, 1.3 to
  2.2 ms before `Touch.FrameReported` reports the touch. Probe version 2
  (#114) keeps the rest state from before that press, and the converter
  makes the press itself t = 0.
- **Drag start.** The thumb stays at the press position until a move
  reaches 22 px from it. A move to 21 px never starts a drag; one to 22 px
  always does, in three captures at different speeds. That crossing move
  does not move the thumb. From the next move on, the thumb follows the
  finger's absolute position.
- **Drag steps.** While dragging, a move less than 2 px from the last
  followed position is ignored, so a finger moving 1 px at a time drags
  the thumb in 2 px steps.

The held-out study above compared only end values, and those already
agreed. The testbench showed how Flutter reached them differently:
- the tap jump waited for the release, or Flutter's 100 ms tap timeout;
- drags began after Flutter's 18 px touch slop and moved in 1 px steps.

`WpSlider` now claims the pointer on press and applies the rules above. On
the five scenarios `check slider` exits 0 on the tester and in Chrome:
score 100.0, all 266 checks within tolerance, and no differing pixels in
the ten native stills.

Only horizontal drags were measured, and the input came from emulator
mouse injection. Re-check the 22 px threshold and the 2 px step on
hardware (#45).

The ProgressBar's configured 4500 ms loop is conservative. It must not be
described as the measured native period: no native trajectory recurred in any
immutable capture window. Progress phase was aligned only to report trajectory
shape, without interpolating native frames.

## Limits

- Host image acquisition and the guest `Stopwatch` are separate clock domains.
- Native video holds the last acquired frame at 30 fps; it does not invent
  observations or improve the roughly 15–16 fps capture rate.
- Flutter uses the OFL-licensed Selawik fallback and a different rasterizer from
  native Segoe WP.
- Emulator evidence does not establish physical display latency or Lumia
  hardware fidelity.
- This study reports each metric in its own units, against its own acceptance
  boundary. The aggregate wpfidelity **fidelity score**
  ([scoreboard](../../fidelity/SCOREBOARD.md), #89) covers controls captured
  through the testbench. The Slider joined it in #113 (100.0 on the tester
  and in Chrome). ProgressBar and TiltEffect join it in #85; until then they
  have no score.
- That score measures agreement with the Windows Phone 8.1 emulator reference
  for the captured scenarios: geometry, motion, colour, typography (only with
  Segoe WP) and pixels, each against its tolerance. It is not hardware latency,
  feel, or behaviour no scenario exercises.

The public study page links compact, fully decoded native and Flutter videos.
Raw source evidence remains outside the package archive and is published as a
separate evidence bundle when the release is created.
