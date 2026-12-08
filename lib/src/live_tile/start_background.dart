import 'package:flutter/widgets.dart';

/// The Windows Phone 8.1 Start background image (LT-BG).
///
/// Hypothesis (LT-BG, uncaptured): in 8.1 the image shows through tiles
/// only, the gutters keep the theme background, and the image moves at its
/// own rate as Start scrolls. Also unknown: which tiles show the image
/// (assumed: those that would show the accent colour), the rate
/// ([parallax]), and whether the image stays put while a live tile's face
/// turns over it.
///
/// Geometry (a package assumption), so tiles can paint the right part: the
/// image covers this
/// widget's own box, scaled to the box's width and top-aligned
/// (`BoxFit.fitWidth`, `Alignment.topCenter`; height beyond the box is
/// cropped; what shows below a shorter image is unknown). It is
/// shifted up by [parallax] × [controller]'s offset. A `WpTile` with
/// `showsStartBackground` paints the part of that image under its own
/// rectangle, found through [WpStartBackgroundScope.box].
///
/// Contract (Freeze B, #142); the painting is implemented in #130.
class WpStartBackground extends StatefulWidget {
  const WpStartBackground({
    super.key,
    required this.image,
    required this.controller,
    this.parallax = 0.5,
    required this.child,
  });

  final ImageProvider image;

  /// Start's scroll controller, normally the one given to the `WpTileGrid`.
  final ScrollController controller;

  /// How far the image moves per pixel Start scrolls. The default equals
  /// `WpLiveTileMotion.startBackgroundParallax` (a test checks it).
  final double parallax;

  final Widget child;

  /// What a tile below finds, or null when there is no background.
  static WpStartBackgroundScope? maybeOf(BuildContext context) =>
      throw UnimplementedError('#130');

  @override
  State<WpStartBackground> createState() => _WpStartBackgroundState();
}

/// The background as seen by a tile below it.
abstract interface class WpStartBackgroundScope {
  ImageProvider get image;
  ScrollController get controller;
  double get parallax;

  /// The background's own box, which the image covers; null before layout.
  RenderBox? get box;
}

class _WpStartBackgroundState extends State<WpStartBackground> {
  @override
  Widget build(BuildContext context) => throw UnimplementedError('#130');
}
