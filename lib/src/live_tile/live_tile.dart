import 'package:flutter/widgets.dart';

import 'content.dart';
import 'controller.dart';
import 'tile_size.dart';

/// The animated content of a Windows Phone 8.1 live tile.
///
/// Place it as the `child` of a `WpTile` with no `label`, a transparent
/// `color`, and the same `size`. The tile keeps press feedback, semantics
/// and edit affordances; the faces paint everything else (see
/// `WpTileFaceBuilder`). The bounds come from the parent, normally a
/// `WpTileGrid` placement made with `WpTilePlacement.sized`.
///
/// Who moves it:
/// - when [scheduled] is true (the default without a [controller]), the
///   nearest `WpLiveTileScheduler`;
/// - a [controller] can step it too. A scheduled tile with a controller is
///   moved by both, which lets a launcher observe scheduled tiles.
///
/// Spike S0 (#126, emulator): content updated while the app was in front
/// was already showing when Start came back, with no extra flip. Whether an
/// update made while Start is visible triggers motion is unknown.
///
/// Updates (provisional until capture says otherwise):
/// - a new [content] during a motion: the motion finishes, and the new
///   content applies from the next face;
/// - an iconic count change: animated by the tile, not as a face change;
/// - a [size] change during a motion: snaps to rest, and a small tile goes to
///   face 0.
///
/// Reduced motion ([reducedMotion] or `MediaQuery.disableAnimationsOf`):
/// faces change with a crossfade (`WpLiveTileMotion.reducedMotionCrossfade`).
///
/// For the wpfidelity scenes, the tile puts [planeKey] on the moving plane
/// and [faceKey] on each face.
///
/// Contract (Freeze A, #123); implemented in #130.
class WpLiveTile extends StatefulWidget {
  const WpLiveTile({
    super.key,
    required this.size,
    required this.content,
    this.controller,
    bool? scheduled,
    this.reducedMotion = false,
  }) : scheduled = scheduled ?? controller == null;

  final WpTileSize size;
  final WpLiveTileContent content;
  final WpLiveTileController? controller;

  /// Whether the nearest `WpLiveTileScheduler` moves this tile.
  final bool scheduled;

  /// Forces reduced motion, ORed with `MediaQuery.disableAnimationsOf`.
  final bool reducedMotion;

  /// Key of the plane that moves during a face change.
  static const planeKey = ValueKey<String>('wp-live-tile-plane');

  /// Key of face [index].
  static ValueKey<String> faceKey(int index) =>
      ValueKey<String>('wp-live-tile-face-$index');

  @override
  State<WpLiveTile> createState() => _WpLiveTileState();
}

class _WpLiveTileState extends State<WpLiveTile> {
  @override
  Widget build(BuildContext context) => throw UnimplementedError('#130');
}
