# Windows Phone Toolkit ToggleSwitch source

The native fixture uses the actual `Microsoft.Phone.Controls.ToggleSwitch` from NuGet package `WPtoolkit` version `4.2013.8.16`, restored by `tools/wpfidelity/fixtures/native_toggle_switch/Restore-Toolkit.ps1`.

- Published package: https://www.nuget.org/packages/WPtoolkit/4.2013.8.16
- Package SHA-256: `C54E3547A0C8943378DEB8E919C22D69618361AD6BEA6AD21C2D400F975CEFD1`
- Source: https://github.com/microsoftarchive/WindowsPhoneToolkit
- Source license: Microsoft Public License (MS-PL), retained in the upstream repository.

The WP8 `Generic.xaml` defines the real control template: normal font/content setup, `PhoneAccentBrush` as `SwitchForeground`, a `12,5,12,42` grid margin, and `ToggleSwitchButton` in the second column. Its `SwitchTrack` is 89 px wide, `SwitchBottom` is 34 px high, `SwitchThumb` is 28 by 38 px (with a 20 px white center after its 4 px horizontal borders), and the checked transform is 69 px. The template's generated check transition is 50 ms and **linear**: the `VisualTransition` (`GeneratedDuration="0:0:0.05"`) has no `GeneratedEasingFunction`, and the `ExponentialEase Exponent="15"` in the file sits on the zero-duration `Checked` state animations, which generated transitions ignore. Earlier versions of this page said exponential ease-out; that was a misreading. Both the per-frame guest measurement (#69: 12 transitions fit linear 50 ms within 0.17-0.46 px) and `wpfidelity spec toggle-switch` (#75, `research/packs/toggle-switch/spec.json`) confirm linear. No template or visual-state override is present in the fixture.

Native pilot `native-pilot-01` supplies rest-state observations only: the Wi-Fi off thumb bounds were x=368..387 and y=175..212; its track right edge was x=456; and the initial Bluetooth on-state used OS cobalt approximately `#3B5FFF`. Its original slow-drag-cancel input started outside the thumb and is a no-op observation, not drag evidence. `scenarios.json` now starts both slow drags at (378,194), ending at (393,194) for cancel and (445,194) for commit.

Native pilot `native-pilot-02` found that both revised inputs, (378,194)->(393,194) and (378,194)->(445,194), emitted `Wifi,checked,True` in `state.csv`. The cancellation threshold remains unqualified: the short native input may be a tap. Flutter's 30 px regression is a different trajectory and does not establish a native threshold; richer native drag samples are required before changing implementation behavior.

Flutter currently uses source-template dimensions and a 50 ms exponential ease-out (`Curves.easeOutExpo`). The easing is wrong against both the source and the guest measurement; #84 corrects it through the wpfidelity testbench.

## wpfidelity probe (#74)

From #74 the fixture links `tools/wpfidelity/native/FidelityProbe.cs`, which dumps the named-element tree (bounds, brushes, borders, text and baselines) at the first touch-down and at exit, logs every transform and opacity change per rendering tick on the guest Stopwatch, and logs touches. Its existing `state.csv`, `inputs.csv` and `platform.txt` are unchanged.

This changes the fixture build: evidence captured before #74 (`native-pilot-01`, `native-pilot-02` and the micro-controls release) came from the earlier, probe-less build. XAP builds are not byte-reproducible (each rebuild embeds a new assembly identity and timestamps; two consecutive builds gave `634acb2a...` and `9dbe9aba...`), so reference packs identify the fixture by `producer.fixture_source_sha256`, a stable hash of the fixture sources plus the linked probe, and record the deployed XAP's SHA-256 in `producer.xap_sha256` for traceability.

First probe run (one Wi-Fi tap): rest-state `ThumbCenter` bounds x=368..387, y=175..212 and `SwitchBottom` right edge x=456 agree exactly with `native-pilot-01`. The guest accent is `#FF3E65FF`, read from `PhoneAccentColor` at runtime; the earlier pixel estimate was approximately `#3B5FFF`, and the WP 8.0 SDK Cobalt resource is `#FF0050EF`, so packs always carry the accent read on the guest.

## Focus presentation (batch-02)

Native WP8 ToggleSwitch shows no rectangular focus border during touch
interaction. Flutter suppresses the custom keyboard focus ring after pointer
activation; the ring appears only after a keyboard `KeyDown` on the focused
control (Tab traversal or Space/Enter activation). Track/thumb dimensions stay
at the template 89×38 logical pixels; row `minHeight` and label fonts grow with
`textScaler` while long labels ellipsize.

## Measured through wpfidelity (#84)

Reference packs: `research/packs/toggle-switch/` (wifi_tap, bluetooth_tap,
wifi_slow_drag_cancel, wifi_slow_drag_commit). Each pack's rest tree also
covers the off (Wi-Fi), on (Bluetooth) and disabled rest states. Stills:
release `fidelity-frames-toggle-switch-2026-11-28`.

What is now measured rather than provisional:

- **Control box**: 456 x 111 in a 480-wide page; template grid margin
  12,5,12,42. Header text box at (11, 5), 27 px line. Label at (11, 33), 43 px
  line (margin -1,1,0,-7). Track (SwitchBottom) at (356, 33), 89 x 34. Thumb
  (SwitchThumb) at (352, 31), 28 x 38. All relative to the control.
- **Text**: Segoe WP lines are 1.33 x the font size with the font's own
  baseline (26.6 px at 20, 42.56 px at 32). Header: Segoe WP 20, #99FFFFFF.
  Label: Segoe WP Light 32, white. No letter spacing.
- **Accent**: read from the guest (`#FF3E65FF` on the 8.1 emulator), not
  assumed.
- **Disabled**: header, label and switch at opacity 0.3, with the fill and
  thumb in white. Silverlight composites by truncation (white at 0.3 over
  black is #4C4C4C).
- **Motion**: the check transition is **linear over 50 ms**, starting on the
  first rendering tick after release (about 2 ms before the release is
  logged).
- **Drag and commit threshold** (the open question above): there is no
  threshold. Toolkit `ToggleSwitchButton.OnManipulationCompleted` toggles
  after any drag that leaves the thumb off its starting edge; a drag back to
  the edge does nothing, and a touch without a drag toggles like a tap.
  During a drag the thumb follows the finger 1:1. The emulator cannot show
  this: XDE mouse injection never raises `ManipulationDelta`, so in both
  captured drags the native thumb stays put and the release toggles through
  the tap path. The drag packs carry a written waiver; drag motion needs a
  hardware cross-check (#45).
- **Known difference, not yet changed**: natively only the switch area
  (`SwitchRoot`) takes touch input. Taps on the header or label do nothing,
  because the outer ToggleSwitch has no input handler. The Flutter row
  toggles from anywhere. No scenario measures this; it is left as a design
  decision.

With these, `wpfidelity check toggle-switch` exits 0 with Segoe WP, with zero
differing non-text pixels across 8 stills. Typography is verified. It also
exits 0 with the Selawik fallback, where text findings are unverified.
