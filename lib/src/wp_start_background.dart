import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// The Windows Phone 8.1 Start background image (LT-BG).
///
/// In 8.1 the image shows through tiles only: the gutters keep the theme
/// background, and the image moves at its own rate as Start scrolls. A
/// `WpTile` with `showsStartBackground` paints the part of [image] behind
/// it; everything else ignores this widget.
///
/// Hypotheses for LT-BG to check on the emulator: which tiles show the
/// image (assumed: those that would show the accent colour), the rate
/// ([parallax]), and whether the image stays put while a live tile's face
/// turns over it.
///
/// Contract (Freeze B, #142); the painting is implemented in #130.
class WpStartBackground extends InheritedWidget {
  const WpStartBackground({
    super.key,
    required this.image,
    required this.scrollOffset,
    this.parallax = _parallax,
    required super.child,
  });

  static const double _parallax = 0.5;

  /// The picture, laid out to cover the screen width.
  final ImageProvider image;

  /// Start's scroll offset in logical pixels, normally the position of the
  /// `ScrollController` of the `WpTileGrid`.
  final ValueListenable<double> scrollOffset;

  /// How far the image moves per pixel Start scrolls. The default equals
  /// `WpLiveTileMotion.startBackgroundParallax` (a test checks it).
  final double parallax;

  /// The nearest background above [context], or null.
  static WpStartBackground? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<WpStartBackground>();

  @override
  bool updateShouldNotify(WpStartBackground oldWidget) =>
      image != oldWidget.image ||
      scrollOffset != oldWidget.scrollOffset ||
      parallax != oldWidget.parallax;
}
