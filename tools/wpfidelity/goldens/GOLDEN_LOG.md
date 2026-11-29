# Regression golden log

Every `wpfidelity golden update`, newest last. Regression goldens are Flutter output, not the native reference.

## 2026-11-28 toggle-switch (tester)

- Reason: Initial regression goldens for the toggle switch after #84 (Selawik, both targets).
- Commit: widget code as of #84 (748a647), recorded on branch fidelity/88-goldens
- Scenarios: bluetooth_tap, wifi_slow_drag_cancel, wifi_slow_drag_commit, wifi_tap
- Versions: flutter 3.47.1, font selawik-fallback, wpfidelity 0.1.0

## 2026-11-28 toggle-switch (chrome)

- Reason: Initial regression goldens for the toggle switch after #84 (Selawik, both targets).
- Commit: widget code as of #84 (748a647), recorded on branch fidelity/88-goldens
- Scenarios: bluetooth_tap, wifi_slow_drag_cancel, wifi_slow_drag_commit, wifi_tap
- Versions: flutter 3.47.1, chrome 158.0.8127.88, renderer canvaskit, font selawik-fallback, wpfidelity 0.1.0

## 2026-11-28 toggle-switch (tester, chrome): key change only

- Reason: the golden key now records the host platform (`windows` for these goldens). Desktop Skia reads Selawik's Windows vertical metrics on Windows only, so goldens from another OS are stale rather than failing. No frames or numeric data changed.

## 2026-11-29 slider (tester)

- Reason: First goldens for the Slider (#113): WpSlider matches the native reference (check slider exits 0).
- Commit: 7e9336a
- Scenarios: drag_full, drag_past_ends, drag_threshold_slow, tap_high, tap_low
- Versions: flutter 3.47.1, font selawik-fallback, platform windows, wpfidelity 0.1.0

## 2026-11-29 slider (chrome)

- Reason: First goldens for the Slider (#113): WpSlider matches the native reference (check slider exits 0).
- Commit: 7e9336a
- Scenarios: drag_full, drag_past_ends, drag_threshold_slow, tap_high, tap_low
- Versions: flutter 3.47.1, chrome 158.0.8127.88, renderer canvaskit, font selawik-fallback, platform windows, wpfidelity 0.1.0

## 2026-11-29 toggle-switch (tester)

- Reason: Reference packs recaptured (#114, #113): the goldens sample at the reference tick times, which moved. Flutter rendering unchanged.
- Commit: 22019cc
- Scenarios: bluetooth_tap, wifi_slow_drag_cancel, wifi_slow_drag_commit, wifi_tap
- Versions: flutter 3.47.1, font selawik-fallback, platform windows, wpfidelity 0.1.0

## 2026-11-29 toggle-switch (chrome)

- Reason: Reference packs recaptured (#114, #113): the goldens sample at the reference tick times, which moved. Flutter rendering unchanged.
- Commit: 22019cc
- Scenarios: bluetooth_tap, wifi_slow_drag_cancel, wifi_slow_drag_commit, wifi_tap
- Versions: flutter 3.47.1, chrome 158.0.8127.88, renderer canvaskit, font selawik-fallback, platform windows, wpfidelity 0.1.0
