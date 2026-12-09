import 'package:flutter/widgets.dart';

/// Logical pixels per reference pixel of the enclosing [WpTileGrid]
/// (internal; not exported).
///
/// A tile mid-resize is laid out between its old and new sizes, so its own
/// width says nothing about the grid's scale. `WpTile` reads this to keep
/// its edit buttons the same size throughout a resize.
class WpTileGridScale extends InheritedWidget {
  const WpTileGridScale({super.key, required this.scale, required super.child});

  final double scale;

  static double? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<WpTileGridScale>()?.scale;

  @override
  bool updateShouldNotify(WpTileGridScale oldWidget) =>
      scale != oldWidget.scale;
}
