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
///
/// Sealed so [wpStartReflow] can switch exhaustively; a new kind of change
/// would be a contract change.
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

/// Unpins a tile. How the hole closes is a hypothesis until LT-REFLOW is
/// captured.
final class WpStartUnpin extends WpStartChange {
  const WpStartUnpin(this.key);
  final LocalKey key;
}

/// Resizes a tile in place. How the other tiles reflow is a hypothesis
/// until LT-REFLOW is captured.
final class WpStartResize extends WpStartChange {
  const WpStartResize(this.key, this.size);
  final LocalKey key;
  final WpTileSize size;
}

/// Drops a dragged tile with its top-left at [row], [column]. In spike S5
/// (#126), in one attempt, a tile held over another one for about 1.6 s
/// swapped with it.
final class WpStartMove extends WpStartChange {
  const WpStartMove(this.key, {required this.row, required this.column});
  final LocalKey key;
  final int row;
  final int column;
}

/// Switches between 4 columns and 6 (Show more tiles). Hypothesis: every tile
/// keeps its size and the layout reflows into the new width.
final class WpStartSetColumns extends WpStartChange {
  const WpStartSetColumns(this.columns) : assert(columns == 4 || columns == 6);
  final int columns;
}

/// Start's layout after [change], following the native compaction rule.
///
/// Pure: [slots] is not modified, and the same input gives the same output.
/// [columns] is the current width: 4, or 6 with Show more tiles. S5 found the
/// switch on the emulator image, set to off; the 6-column layout itself is
/// unobserved. Folders are out of scope: S5 found none on that image (one
/// attempt, medium confidence).
///
/// Throws an [ArgumentError] when [slots] has duplicate keys, overlapping
/// tiles or a tile beyond [columns], or when [change] names a key that isn't
/// in [slots] (or, for [WpStartPin], one that is).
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
