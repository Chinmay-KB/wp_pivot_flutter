// wpfidelity scene for live-tile-flip: a medium flip tile on a Start-like grid,
// with the generated marker art on its front (F, red) and back (B, blue) faces,
// mirroring the faces tools/wpfidelity/fixtures/native_live_tiles pins.
//
// The Start screen is the OS shell, so the reference for this component is
// tracked from captured frames (component.toml kind = "shell"), not read by a
// probe. The tile is driven through its WpLiveTileController, so the scene is
// deterministic: a pointer down anywhere on the page advances the tile once,
// which is how an `injection` reference starts (its first down is at t = 0).
// A `pixel_onset` reference has no input to hook; see README.md in this folder.
//
// Test-only tooling: imports the live tile API from src/ because the package
// does not export it yet (the orchestrator owns lib/wp_components.dart).
import 'package:flutter/material.dart';
import 'package:wp_pivot_flutter/src/live_tile/content.dart';
import 'package:wp_pivot_flutter/src/live_tile/controller.dart';
import 'package:wp_pivot_flutter/src/live_tile/live_tile.dart';
import 'package:wp_pivot_flutter/wp_components.dart';

import '../../flutter/probe_core.dart';
import '../live-tile-art/marker_art.dart';

/// Top of the grid on the page, in logical px. UNKNOWN until the first capture
/// gives the tile's rest position on Start: the grid's own geometry (24 px
/// side margins, 99 px cells, 12 px gutters) is measured, its vertical offset
/// on the page is not.
const double _gridTop = 0;

class LiveTileFlipScene extends ProbeScene {
  @override
  Widget build(BuildContext context) => _Page(accent: accent);

  @override
  Map<String, PartAdapter> get adapters => {'live_tile.plane': _plane};
}

/// The moving plane as the screen shows it: the bounding box of its four
/// corners through every transform above it, perspective included. The plane's
/// layout size never changes while it turns, so `genericNode` (layout bounds)
/// would read a constant; a tracker sees the projected edges.
Map<String, Object?>? _plane(Element instance) {
  final element = findByKey(instance, WpLiveTile.planeKey.value);
  final box = element?.renderObject;
  if (box is! RenderBox || !box.hasSize) return null;
  final projected = MatrixUtils.transformRect(
    box.getTransformTo(null),
    Offset.zero & box.size,
  );
  return {
    'type': 'WpLiveTile.plane',
    'bounds': rectList(projected),
    'opacity': effectiveOpacity(box),
  };
}

class _Page extends StatefulWidget {
  const _Page({this.accent});

  final Color? accent;

  @override
  State<_Page> createState() => _PageState();
}

class _PageState extends State<_Page> {
  final _controller = WpLiveTileController();

  static final _content = WpFlipTileContent(
    front: _front,
    back: _back,
  );

  static Widget _front(BuildContext context, WpTileSize size) => MarkerFace(
        imageSize: MarkerSizes.medium,
        background: MarkerColors.front,
        label: 'F',
      );

  static Widget _back(BuildContext context, WpTileSize size) => MarkerFace(
        imageSize: MarkerSizes.medium,
        background: MarkerColors.back,
        label: 'B',
      );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _controller.advance(),
      child: ColoredBox(
        color: Colors.black,
        child: Align(
          alignment: Alignment.topLeft,
          child: Padding(
            padding: const EdgeInsets.only(top: _gridTop),
            child: WpTileGrid(
              placements: [
                WpTilePlacement.sized(
                  row: 0,
                  column: 0,
                  size: WpTileSize.medium,
                  child: WpTile(
                    key: const ValueKey('tile'),
                    size: WpTileSize.medium,
                    color: Colors.transparent,
                    child: WpLiveTile(
                      size: WpTileSize.medium,
                      content: _content,
                      controller: _controller,
                      scheduled: false,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
