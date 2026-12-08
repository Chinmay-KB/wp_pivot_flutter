# Pane `tiles`: #130

Issue: #130. Owned paths: lib/src/live_tile/* except scheduler.dart, lib/src/wp_tile.dart.

Implement the Freeze A templates (one file per template) and `WpLiveTileController`, plus press and transparent mode in `WpTile`:
- every timing constant is a `WpMotionValue` marked provisional with its source, until a measured pack exists;
- rest goldens only;
- hold-to-edit for #132 lands through you: coordinate on #132.
