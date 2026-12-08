import 'package:flutter/widgets.dart';

import '../wp_phone_theme.dart';
import 'content.dart';
import 'motion_constants.dart';
import 'plane.dart';
import 'start_background.dart';
import 'tile_size.dart';

/// Renders [WpIconicTileContent]: one face at every size.
///
/// Evidence (spike S0, #126, medium only): the background is the accent
/// colour and the count sits to the right of the icon. Everything else
/// here is an **assumption** with no evidence yet, to be fitted in Wave 3:
/// the icon box, the count's size and position, the small and wide
/// layouts, and the wide message lines. See [IconicTileGeometry].
///
/// A count change is applied at once. The native count motion (LT-ICON) is
/// unknown, so none is invented.
class IconicTileTemplate extends LiveTileTemplate {
  const IconicTileTemplate(this.content);

  final WpIconicTileContent content;

  @override
  LiveTileTransition get transition => LiveTileTransition.flip;

  /// Unused: an iconic tile has one face.
  @override
  Duration get duration => WpLiveTileMotion.flipDuration.value;

  @override
  Widget buildFace(BuildContext context, WpTileSize size, int index) {
    final theme = WpPhoneTheme.of(context);
    final count = content.displayedCount;
    final style = TextStyle(
      color: theme.foregroundColor,
      fontFamily: theme.fontFamily,
      height: 1,
    );
    // On a tile that shows the Start background, the image replaces the
    // accent colour.
    return ColoredBox(
      color: WpStartBackgroundTileMarker.of(context)
          ? const Color(0x00000000)
          : theme.accentColor,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final g = IconicTileGeometry.forSize(size);
          final unit = constraints.maxHeight;
          final iconRect = Rect.fromLTWH(g.iconLeft * unit, g.iconTop * unit,
              g.iconExtent * unit, g.iconExtent * unit);
          return Stack(
            children: <Widget>[
              Positioned.fromRect(
                rect: iconRect,
                child: content.icon(context, size),
              ),
              if (count > 0)
                Positioned(
                  key: const ValueKey<String>('wp-live-tile-count'),
                  left: iconRect.right + g.countGap * unit,
                  top: iconRect.top,
                  child: Text('$count',
                      style: style.copyWith(fontSize: g.countSize * unit)),
                ),
              if (size == WpTileSize.wide && content.wideLines.isNotEmpty)
                Positioned(
                  left: g.linesLeft * unit,
                  right: g.linesRight * unit,
                  top: g.linesTop * unit,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      for (final line in content.wideLines)
                        Text(line,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: style.copyWith(
                                fontSize: g.lineSize * unit, height: 1.2)),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// Iconic layout as fractions of the tile height. **All assumptions**:
/// nothing here is measured (Wave 3, iconic and queue).
@immutable
class IconicTileGeometry {
  const IconicTileGeometry({
    required this.iconLeft,
    required this.iconTop,
    required this.iconExtent,
    required this.countGap,
    required this.countSize,
    this.linesLeft = 0,
    this.linesRight = 0,
    this.linesTop = 0,
    this.lineSize = 0,
  });

  final double iconLeft;
  final double iconTop;
  final double iconExtent;
  final double countGap;
  final double countSize;
  final double linesLeft;
  final double linesRight;
  final double linesTop;
  final double lineSize;

  static const small = IconicTileGeometry(
      iconLeft: 0.2, iconTop: 0.2, iconExtent: 0.5, countGap: 0, countSize: 0.25);
  static const medium = IconicTileGeometry(
      iconLeft: 0.2, iconTop: 0.25, iconExtent: 0.4, countGap: 0.04, countSize: 0.25);
  static const wide = IconicTileGeometry(
      iconLeft: 0.1, iconTop: 0.25, iconExtent: 0.4, countGap: 0.04, countSize: 0.25,
      linesLeft: 0.9, linesRight: 0.06, linesTop: 0.2, lineSize: 0.11);

  static IconicTileGeometry forSize(WpTileSize size) => switch (size) {
        WpTileSize.small => small,
        WpTileSize.medium => medium,
        WpTileSize.wide => wide,
      };
}
