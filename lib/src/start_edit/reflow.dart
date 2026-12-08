import 'package:flutter/foundation.dart';

import '../live_tile/tile_size.dart';

/// Where one tile sits on Start: pure data for [wpStartReflow].
///
/// [key] is the tile's `WpTilePlacement.key`. Rows and columns are
/// `WpTileGrid` cells.
@immutable
class WpStartSlot {
  const WpStartSlot({
    required this.key,
    required this.row,
    required this.column,
    required this.size,
  })  : assert(row >= 0),
        assert(column >= 0);

  final LocalKey key;
  final int row;
  final int column;
  final WpTileSize size;

  @override
  bool operator ==(Object other) =>
      other is WpStartSlot &&
      other.key == key &&
      other.row == row &&
      other.column == column &&
      other.size == size;

  @override
  int get hashCode => Object.hash(key, row, column, size);

  @override
  String toString() => 'WpStartSlot($key, r$row c$column, ${size.name})';
}

/// One change to Start's layout.
@immutable
sealed class WpStartChange {
  const WpStartChange();
}

/// Pins a new tile. In spike S0 (#126) a pinned tile arrived at the end of
/// Start, at medium, and Start scrolled to it.
final class WpStartPin extends WpStartChange {
  const WpStartPin(this.key, {this.size = WpTileSize.medium});
  final LocalKey key;
  final WpTileSize size;
}

/// Unpins a tile; the hole closes.
final class WpStartUnpin extends WpStartChange {
  const WpStartUnpin(this.key);
  final LocalKey key;
}

/// Resizes a tile in place; the tiles after it reflow.
final class WpStartResize extends WpStartChange {
  const WpStartResize(this.key, this.size);
  final LocalKey key;
  final WpTileSize size;
}

/// Drops a dragged tile with its top-left at [row], [column]. In spike S5
/// (#126) a tile held over another one for about 1.6 s swapped with it.
final class WpStartMove extends WpStartChange {
  const WpStartMove(this.key, {required this.row, required this.column});
  final LocalKey key;
  final int row;
  final int column;
}

/// Start's layout after [change], following the native compaction rule.
///
/// Pure: [slots] is not modified, and the same input gives the same output.
/// [columns] is 4, or 6 with Show more tiles (present on the emulator image,
/// off by default; spike S5). Folders are out of scope: that image has none.
///
/// The rule must come from emulator evidence (LT-REFLOW); until then it is
/// provisional. Contract (Freeze B, #142); implemented in #132.
List<WpStartSlot> wpStartReflow(
  List<WpStartSlot> slots,
  WpStartChange change, {
  int columns = 4,
}) =>
    throw UnimplementedError('#132');

/// The size after one tap on the resize glyph: medium, small, wide, then
/// medium again (spike S5, #126, emulator, a tile supporting all three).
///
/// Sizes not in [supported] are skipped, as for an app without a wide tile;
/// that skipping is assumed, not observed. [supported] must contain [size].
WpTileSize wpStartNextSize(
  WpTileSize size, {
  Set<WpTileSize> supported = const {
    WpTileSize.small,
    WpTileSize.medium,
    WpTileSize.wide,
  },
}) {
  assert(supported.contains(size), '$size is not in $supported.');
  const order = [WpTileSize.medium, WpTileSize.small, WpTileSize.wide];
  var index = order.indexOf(size);
  for (var step = 0; step < order.length; step++) {
    index = (index + 1) % order.length;
    if (supported.contains(order[index])) return order[index];
  }
  return size;
}
