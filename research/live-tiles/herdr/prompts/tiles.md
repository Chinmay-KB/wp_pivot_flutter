# Pane `tiles`: #130

Issue: #130. Owned paths: lib/src/live_tile/* except scheduler.dart, lib/src/wp_tile.dart.

Implement the Freeze A templates (one file per template) and `WpLiveTileController`, plus press and transparent mode in `WpTile`:
- every timing constant is a `WpMotionValue` marked provisional with its source, until a measured pack exists;
- rest goldens only;
- hold-to-edit for #132 lands through you: coordinate on #132.

Spike answers that bear on you (#126, emulator; timings not qualified):
- small flip tiles never flip, so the `faceCount` rule in `content.dart` holds;
- a flip rotates about the horizontal axis;
- a Cycle change slides the next image up, then pans slowly, and Cycle images are drawn about 20% darker;
- peek (S3) renders as a flip-like rotation, so it is a flip: no peek class.

Order: templates, controller and press first. Transparent mode (LT-BG) waits for Freeze B.
