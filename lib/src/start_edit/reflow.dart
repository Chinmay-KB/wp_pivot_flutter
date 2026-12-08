import 'dart:math' as math;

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
/// in [slots] (or, for [WpStartPin], one that is). It also throws for a
/// [WpStartMove] outside the grid (a negative row or column, or a tile that
/// would cross the right edge) and for a [WpStartResize] whose new size
/// would cross the right edge (Freeze B, decided on #132). Callers clamp a
/// drop to a valid cell first; `WpTileGrid` does.
///
/// The rule must come from emulator evidence (LT-REFLOW); until then it is
/// provisional. Contract (Freeze B, #142); implemented in #132.
///
/// **The provisional rule** (asked for on #127). It changes as little as it
/// can: it resolves only the overlaps [change] creates and closes only the
/// space [change] vacates. Holes elsewhere stay, and a change that moves
/// nothing returns slots equal to [slots].
/// - **Order:** the result keeps the order of [slots]; a pin is appended.
/// - **Push down:** a tile that the changed tile now overlaps moves down its
///   own columns to the first free row; tiles it then overlaps follow.
/// - **Close up:** a tile below space that the change vacated, in the same
///   columns, slides up while it fits, but not above the top of that space.
///   The changed tile itself doesn't slide.
/// - [WpStartPin]: at the first place it fits at or after the last tile in
///   reading order (S0 saw it land at the end), or at the top left of an
///   empty Start.
/// - [WpStartUnpin]: removes the tile, then closes up.
/// - [WpStartResize]: keeps the top-left corner, then pushes down and closes
///   up.
/// - [WpStartMove]: rows are unbounded, so a row below the other tiles is
///   inside the grid; it is pulled up to the bottom of the other tiles
///   before the change (closing up afterwards can leave a gap above it).
///   If the tile lands
///   exactly on one other tile of the same size, the two swap: S5 saw one
///   swap in one attempt but recorded no sizes, so the same-size condition
///   is an assumption. Otherwise it pushes down and closes up.
/// - [WpStartSetColumns]: unchanged when [columns] already matches;
///   otherwise every tile, in reading order, goes to the first place it fits
///   at or after the previous tile, which keeps reading order.
List<WpStartSlot> wpStartReflow(
  List<WpStartSlot> slots,
  WpStartChange change, {
  int columns = 4,
}) {
  assert(columns >= WpTileSize.wide.columnSpan, 'Start has 4 or 6 columns.');
  _validate(slots, columns);
  final boxes = [for (final slot in slots) _Box.of(slot)];
  switch (change) {
    case WpStartPin(:final key, :final size):
      if (boxes.any((box) => box.key == key)) {
        throw ArgumentError.value(key, 'change', 'is already pinned');
      }
      final pinned = _Box(key, 0, 0, size);
      var start = (row: 0, column: 0);
      for (final box in boxes) {
        if (_before((row: start.row, column: start.column), box)) {
          start = (row: box.row, column: box.column);
        }
      }
      _placeFrom(pinned, boxes, start, columns);
      return [for (final box in boxes) box.slot, pinned.slot];
    case WpStartUnpin(:final key):
      final removed = _find(boxes, key);
      boxes.remove(removed);
      _closeUp(boxes, [removed.rect], anchor: null);
      return [for (final box in boxes) box.slot];
    case WpStartResize(:final key, :final size):
      final box = _find(boxes, key);
      if (box.column + size.columnSpan > columns) {
        throw ArgumentError.value(key, 'change',
            'resized to ${size.name} at column ${box.column} would cross the '
            'right edge of $columns columns');
      }
      final old = box.rect;
      box.size = size;
      _settle(boxes, box, old);
      return [for (final box in boxes) box.slot];
    case WpStartMove(:final key, :final row, :final column):
      final box = _find(boxes, key);
      if (row < 0 || column < 0 || column + box.size.columnSpan > columns) {
        throw ArgumentError.value(key, 'change',
            'moved to r$row c$column is outside the grid of $columns columns');
      }
      final old = box.rect;
      var bottom = 0;
      for (final other in boxes) {
        if (other != box) {
          bottom = math.max(bottom, other.row + other.size.rowSpan);
        }
      }
      box
        ..row = math.min(row, bottom)
        ..column = column;
      final target = box.rect;
      final occupants = [
        for (final other in boxes)
          if (other != box && other.rect.overlaps(target)) other,
      ];
      if (occupants.length == 1 &&
          occupants.single.size == box.size &&
          occupants.single.rect == target) {
        occupants.single
          ..row = old.top
          ..column = old.left;
        return [for (final box in boxes) box.slot];
      }
      _settle(boxes, box, old);
      return [for (final box in boxes) box.slot];
    case WpStartSetColumns(columns: final next):
      if (next == columns) return List.of(slots);
      final ordered = List.of(boxes)..sort(_readingOrder);
      final placed = <_Box>[];
      var start = (row: 0, column: 0);
      for (final box in ordered) {
        _placeFrom(box, placed, start, next);
        placed.add(box);
        start = (row: box.row, column: box.column);
      }
      return [for (final box in boxes) box.slot];
  }
}

/// Places [anchor] (already at its new place, which was [old]) among
/// [boxes]: pushes the tiles it overlaps down, then closes the space that
/// was vacated.
void _settle(List<_Box> boxes, _Box anchor, _Cells old) {
  final placed = <_Box>[anchor];
  final vacated = <_Cells>[old];
  final others = [
    for (final box in boxes)
      if (box != anchor) box,
  ]..sort(_readingOrder);
  for (final box in others) {
    final from = box.rect;
    while (placed.any((other) => other.rect.overlaps(box.rect))) {
      box.row++;
    }
    if (box.row != from.top) vacated.add(from);
    placed.add(box);
  }
  _closeUp(boxes, vacated, anchor: anchor);
}

/// Slides tiles under [vacated] space up while they fit, never above the top
/// of the space they are under. Space a sliding tile leaves is vacated too.
void _closeUp(List<_Box> boxes, List<_Cells> vacated, {required _Box? anchor}) {
  var moved = true;
  while (moved) {
    moved = false;
    final ordered = List.of(boxes)..sort(_readingOrder);
    for (final box in ordered) {
      if (box == anchor) continue;
      int? floor;
      for (final space in vacated) {
        if (space.top < box.row && space.sharesColumns(box.rect)) {
          floor = floor == null ? space.top : math.min(floor, space.top);
        }
      }
      if (floor == null) continue;
      final from = box.rect;
      while (box.row > floor &&
          !boxes.any((other) =>
              other != box && other.rect.overlaps(from.shifted(box.row - 1)))) {
        box.row--;
      }
      if (box.row != from.top) {
        vacated.add(from);
        moved = true;
      }
    }
  }
}

/// Puts [box] at the first place in reading order, at or after [start],
/// where it fits beside [others] within [columns].
void _placeFrom(
  _Box box,
  List<_Box> others,
  ({int row, int column}) start,
  int columns,
) {
  for (var row = start.row;; row++) {
    for (var column = row == start.row ? start.column : 0;
        column + box.size.columnSpan <= columns;
        column++) {
      box
        ..row = row
        ..column = column;
      if (!others.any((other) => other.rect.overlaps(box.rect))) return;
    }
  }
}

void _validate(List<WpStartSlot> slots, int columns) {
  final keys = <LocalKey>{};
  for (final slot in slots) {
    if (!keys.add(slot.key)) {
      throw ArgumentError.value(slot.key, 'slots', 'has a duplicate key');
    }
    if (slot.column + slot.size.columnSpan > columns) {
      throw ArgumentError.value(
          slot, 'slots', 'extends beyond $columns columns');
    }
  }
  for (var i = 0; i < slots.length; i++) {
    for (var j = i + 1; j < slots.length; j++) {
      if (_Box.of(slots[i]).rect.overlaps(_Box.of(slots[j]).rect)) {
        throw ArgumentError.value(slots[j], 'slots', 'overlaps ${slots[i]}');
      }
    }
  }
}

_Box _find(List<_Box> boxes, LocalKey key) {
  for (final box in boxes) {
    if (box.key == key) return box;
  }
  throw ArgumentError.value(key, 'change', 'is not in slots');
}

bool _before(({int row, int column}) a, _Box b) =>
    a.row < b.row || (a.row == b.row && a.column < b.column);

int _readingOrder(_Box a, _Box b) =>
    a.row != b.row ? a.row.compareTo(b.row) : a.column.compareTo(b.column);

/// A tile being reflowed: [WpStartSlot] made mutable.
class _Box {
  _Box(this.key, this.row, this.column, this.size);
  _Box.of(WpStartSlot slot) : this(slot.key, slot.row, slot.column, slot.size);

  final LocalKey key;
  int row;
  int column;
  WpTileSize size;

  _Cells get rect => _Cells(row, column, size.rowSpan, size.columnSpan);
  WpStartSlot get slot =>
      WpStartSlot(key: key, row: row, column: column, size: size);
}

/// A rectangle of grid cells.
@immutable
class _Cells {
  const _Cells(this.top, this.left, this.height, this.width);
  final int top;
  final int left;
  final int height;
  final int width;

  int get bottom => top + height;
  int get right => left + width;

  bool sharesColumns(_Cells other) => left < other.right && other.left < right;
  bool overlaps(_Cells other) =>
      sharesColumns(other) && top < other.bottom && other.top < bottom;
  _Cells shifted(int row) => _Cells(row, left, height, width);

  @override
  bool operator ==(Object other) =>
      other is _Cells &&
      other.top == top &&
      other.left == left &&
      other.height == height &&
      other.width == width;

  @override
  int get hashCode => Object.hash(top, left, height, width);
}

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
