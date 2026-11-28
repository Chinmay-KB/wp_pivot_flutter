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
