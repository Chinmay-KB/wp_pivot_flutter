import 'package:flutter/widgets.dart';

import 'content.dart';
import 'motion_constants.dart';
import 'plane.dart';
import 'tile_size.dart';

/// Renders [WpCycleTileContent]: face `i` is frame `i`.
///
/// What spike S0 (#126) saw on a medium tile, and what this does:
/// - the next image slides up from the bottom, pushing the old one out:
///   implemented;
/// - frames are drawn about 20 % darker: implemented as
///   `WpLiveTileMotion.cycleFrameBrightness` on every frame;
/// - each image then pans slowly downward for about 4 s: **not
///   implemented yet**. Freeze B's [WpCycleTileContent.frameAspectRatio]
///   makes it possible, but the scale and crop rule and the pan's timing
///   are unknown beyond one medium sample (S0); this tile ignores the ratio
///   and fills the tile.
///
/// Unknown: whether the small face ([WpCycleTileContent.small]) is dimmed.
/// S0 didn't measure it, so it is drawn as built. Frames are dimmed at
/// every size, though S0 measured medium only.
class CycleTileTemplate extends LiveTileTemplate {
  const CycleTileTemplate(this.content);

  final WpCycleTileContent content;

  @override
  LiveTileTransition get transition => LiveTileTransition.slideUp;

  @override
  Duration get duration => WpLiveTileMotion.cycleSlideDuration.value;

  @override
  Widget buildFace(BuildContext context, WpTileSize size, int index) {
    final small = content.small;
    if (size == WpTileSize.small && small != null) return small(context, size);
    return dimmed(content.frames[index](context, size));
  }

  /// [child] with each colour channel scaled by the cycle brightness.
  static Widget dimmed(Widget child) {
    final k = WpLiveTileMotion.cycleFrameBrightness.value;
    return ColorFiltered(
      colorFilter: ColorFilter.matrix(<double>[
        k, 0, 0, 0, 0, //
        0, k, 0, 0, 0, //
        0, 0, k, 0, 0, //
        0, 0, 0, 1, 0, //
      ]),
      child: child,
    );
  }
}
