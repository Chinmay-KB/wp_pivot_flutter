import 'package:flutter/widgets.dart';

import 'content.dart';
import 'controller.dart';
import 'tile_size.dart';

/// The animated content of a Windows Phone 8.1 live tile.
///
/// Place it as the `child` of a `WpTile`, which keeps press feedback, label,
/// semantics and edit affordances. The tile's bounds come from its parent,
/// normally a `WpTileGrid` placement spanning [size].
///
/// Without a [controller], the nearest `WpLiveTileScheduler` decides when the
/// content moves; with none above it, the tile stays on its first face.
///
/// Contract only (Freeze A, #123); implemented in #130.
class WpLiveTile extends StatefulWidget {
  const WpLiveTile({
    super.key,
    required this.size,
    required this.content,
    this.controller,
  });

  final WpTileSize size;
  final WpLiveTileContent content;

  /// Steps the tile directly. When set, the scheduler leaves this tile alone.
  final WpLiveTileController? controller;

  @override
  State<WpLiveTile> createState() => _WpLiveTileState();
}

class _WpLiveTileState extends State<WpLiveTile> {
  @override
  Widget build(BuildContext context) => throw UnimplementedError('#130');
}
