# Pane `bench`: #129

Issue: #129. Owned paths: tools/wpfidelity/wpfidelity/{diff,native,pack,schema}*, tools/wpfidelity/components/live-tile-*.

Make `check` and convert understand the W0c shell kind and tracked rows:
- reference uncertainty is consumed, and tolerances are never widened;
- add `components/live-tile-*` with Flutter scenes rendering the marker art and driving tiles via `WpLiveTileController`, so they are deterministic.

Existing toggle-switch and slider checks must stay exactly as they are.
