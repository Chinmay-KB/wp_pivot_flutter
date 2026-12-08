# live-tile-flip

Flutter scene for the medium flip tile (LT-FLIP, #129). The reference is a
**tracked** pack (`kind = "shell"`): rest geometry and motion are measured from
captured frames, so there is no fixture to build and `wpfidelity capture`
refuses this component.

## Status: what is and is not wired

- No reference pack exists yet (`research/packs/live-tile-flip/`), so
  `wpfidelity check live-tile-flip` exits 2 (`pack_missing`) today.
- `WpLiveTile` is still a skeleton (#130), so the scene cannot render yet.
- Two things outside this issue's paths are needed before a check can run:
  1. the scene registration in `tools/wpfidelity/flutter/scenes.dart`:
     `'live-tile-flip': LiveTileFlipScene.new`;
  2. the probe has to sample bounds-derived motion. `Probe.sample` reads motion
     properties from a node's `transform` or `opacity`, so `y` and `height`
     (what a tracker measures for a flip) would come out as 0, and the tree
     schema does not allow other transform keys. It needs to read `x`, `y`,
     `width` and `height` from the node's `bounds`. Then add
     `"motion": ["y", "height"]` to the `plane` part in `map.json`.
- A `pixel_onset` reference has no inputs, and the probe replays only pointer
  events, so nothing starts the flip at t = 0 in the candidate. It needs a start
  hook in the probe (called when the replay begins). An `injection` reference
  starts with a pointer down at t = 0, which this scene hooks.

## Unknown until captured

The grid's vertical offset on the page (`_gridTop` in `scene.dart`), and every
timing and perspective value.
