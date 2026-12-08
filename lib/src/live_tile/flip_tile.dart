import 'package:flutter/widgets.dart';

import 'content.dart';
import 'motion_constants.dart';
import 'plane.dart';
import 'tile_size.dart';

/// Renders [WpFlipTileContent]: face 0 is the front, face 1 the back.
///
/// The back is drawn as built, not mirrored: in spike S0 (#126) the back
/// face's fiducials kept their corners. A small tile has one face, so it
/// never flips (S0: a small flip tile did not flip in 50 s).
class FlipTileTemplate extends LiveTileTemplate {
  const FlipTileTemplate(this.content);

  final WpFlipTileContent content;

  @override
  LiveTileTransition get transition => LiveTileTransition.flip;

  @override
  Duration get duration => WpLiveTileMotion.flipDuration.value;

  @override
  Widget buildFace(BuildContext context, WpTileSize size, int index) {
    final back = content.back;
    return index == 1 && back != null
        ? back(context, size)
        : content.front(context, size);
  }
}
