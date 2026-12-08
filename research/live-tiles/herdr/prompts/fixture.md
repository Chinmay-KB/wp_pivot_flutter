# Pane `fixture`: #136

Issue: #136. Owned paths: tools/wpfidelity/fixtures/native_live_tiles/.

Grow the spike fixture (#125) into the full E2 fixture, using the spike answers on #126:
- pin every template and size;
- marker art separable in RGB565;
- the calibration page: a `PlaneProjection` flip and a slide with FidelityProbe ground truth;
- `scenarios.json` for C1 and the calibration.

Hand captures to `capture` via #127.
