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

/// Resizes a tile in place. How the other tiles reflow is documented on
/// [wpStartReflow], from WP8.1 emulator trials.
final class WpStartResize extends WpStartChange {
  const WpStartResize(this.key, this.size);
  final LocalKey key;
  final WpTileSize size;
}

/// Drops a dragged tile with its top-left at [row], [column]. Where the
/// layout ends up, from WP8.1 emulator trials, is documented on
/// [wpStartReflow]; the dropped tile can land below [row] (below a tile the
/// target cell straddles, or when the rows are numbered from 0 again).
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
/// **The rule.** Parts marked *evidence* reproduce WP8.1 emulator trials
/// (480x800, study `start-screen-interactions-02`); the trial ids are named.
/// Everything else is provisional (asked on #127). It changes as little as
/// it can, and a change that moves nothing returns slots equal to [slots].
/// The result keeps the order of [slots]; a pin is appended.
/// - [WpStartResize] keeps the top-left corner. A size equal to the current
///   one changes nothing.
///   - *Evidence, shrink:* no other tile moves, so holes within a row stay
///     (`edit_interactions_reflow-01/resize_phone_r01` medium to small,
///     `resize_people_wide_r02` wide to medium).
///   - *Evidence, empty rows collapse:* a row that the change leaves
///     completely empty is removed, and every tile below moves up one row
///     per removed row (`resize_people_medium_r03`: medium to small emptied
///     row 1; one trial). Rows that were empty before the change stay. Only
///     a shrink collapses rows; a grow never does.
///   - *Evidence, grow:* if the grown tile overlaps others, those tiles and
///     every tile after it in reading order move down together by the rows
///     that clear the overlap, leaving holes (`resize_people_r01`: People
///     small to wide at row 0 moved the smalls in columns 2-3 of rows 0-3
///     to rows 2-5, and Phone, Calendar and Kid's Corner down two rows; one
///     trial, and `resize_people_wide_r02` starts from the same layout).
///     Which tiles move when the grown tile is not at the top left, and the
///     check that nothing still overlaps afterwards, are assumptions.
/// - [WpStartMove]: rows are unbounded, so a row below the other tiles is
///   inside the grid; it is pulled up to the bottom of the other tiles
///   before the change (provisional), and rows close up after it (below).
///   The cases below are tried in order. The upward and two-tile cases are
///   from `edit_interactions_up-visit-*` (3 trials each, held 2.5 s, read
///   before release from hold frames, released at home with Start
///   unchanged; except `up_visit_calendar_to_row0_r01`, held 219 ms, after
///   which an empty row below Calendar was removed) and from single drops
///   read at rest, where named.
///   - *Evidence, next to its home:* landing directly above its home, in
///     its columns, on one tile of its size with free cells beside it,
///     slides that tile aside as further up (below): medium Phone onto
///     Calendar, with both rows free to Calendar's right, moved Calendar
///     right, during the hold and at rest (`edge-srest-phone-up-r01`, one
///     trial). Otherwise it moves the tiles there (all within those columns)
///     down into the home, closing up within it; directly below, they move
///     up into it. For one tile of its size this is a swap
///     (`edge-s2-phone-up` r02-r03: Phone onto Calendar with smalls beside
///     it; `up_visit_phone_to_row0`, `up_visit_music_to_row1`,
///     `live_reorder_phone_to_people_r01`-`r03`, and before release
///     `dwell_reorder_phone_to_people_r01`-`r04`). Medium Kid's Corner over
///     the four smalls above it moved them into its place
///     (`up_visit_kids_to_row1`), dropped there Start kept that layout, and
///     dropped back below them they moved up again, Start as before
///     (`up_drop_kids_to_row1_r01`, `down_drop_kids_to_row3_r01`, at rest);
///     `restore2_onenote_r01` agrees at rest.
///   - *Evidence, down onto a tile of its size:* landing exactly on one
///     other tile of the same size, further down the same columns, moves
///     the tiles between (all within those columns) up by the moved tile's
///     height, and the moved tile takes the target
///     (`drop_phone_on_calendar_r01`: medium Phone at row 0 dropped on medium
///     Calendar at row 4; People went from row 2 to row 0, Calendar to row
///     2, Kid's Corner and the smalls stayed; one trial, the same layout
///     before release and at rest).
///   - *Evidence, up its own columns:* landing further up the same columns,
///     not directly above, on tiles that all lie within the target, moves
///     them up by the moved tile's height, out of the grid's top if need
///     be, and nothing else; then rows are numbered from 0 again, so the
///     moved tile ends below the target and every other tile lower by as
///     much. Held, Calendar from row 4 over People at row 0 put People two
///     rows above the grid's top, Phone between them unmoved
///     (`up_visit_calendar_to_row0`, `dwell_calendar_over_phone_r01`-`r03`);
///     small Music from row 2 over Messaging did the same a row up
///     (`up_visit_music_to_row0`), and medium Kid's Corner from row 3 over
///     the four smalls of rows 0-1 moved all four up two rows, its own place
///     left empty (`up_visit_kids_to_row0`). Dropped, Phone from row 4 on
///     People ended at row 2 with People at 0 and the tiles on screen two
///     rows lower (`drop_phone_on_people_up_r01`, one trial, at rest), and
///     Kid's Corner dropped over the four smalls left them two rows above it
///     at rest (`rest_drop_kids_to_row0_r01`, Photos read from scrolled
///     shots).
///     One tile of its size, though, slides aside into free cells of its
///     rows instead, during the hold and at rest. A small onto a small,
///     when the cells left of the target in that row hold only smalls up to
///     a free cell, slides the occupant and those smalls one cell left into
///     it (`rest_drop_music_to_row1_r01`: Mail into the free cell beside it,
///     not up into the free cell above; `visit_messaging_onto_music` and
///     `visit_xbox_onto_store`, 3 trials each: the smalls between slid
///     too); in a row of four smalls nothing slides and the occupant goes
///     up as above (`edit_interactions_edge-edge-nofree-messaging-onto-music`
///     r01-r03). A medium onto a medium slides it two columns left when
///     both rows are free there (`edge-med-people-onto-kids` r01-r03: People
///     from (5,2) onto Kid's Corner at (1,2), which went to (1,0); nothing
///     else moved), else two columns right (directly above its home, below).
///     A small sliding right, a chain of mediums, and which side wins when
///     both are free are unobserved.
///   - Otherwise, landing exactly on one tile of the same size swaps the
///     two (provisional): onto other columns, or down with a tile
///     straddling the columns between.
///   - *Evidence, over the lower part of a tile:* a target that starts
///     inside a tile above it lands just below that tile, then follows the
///     cases below. Calendar from row 4 held at row 1, over People's lower
///     half and Phone's upper half, and People from row 0 held at row 3,
///     over Kid's Corner's lower half and Calendar, both landed a row lower
///     and pushed (`up_visit_calendar_to_row1`, `down_visit_people_to_row3`,
///     the row-3 dwell without scrolling). Dropped, small Messaging held
///     inside Kid's Corner's lower half landed below it, at rest
///     (`rest_drop_messaging_to_row3_r01`). The preview
///     draws such a layout shifted up by those rows, so the gap stays under
///     the finger.
///   - *Evidence, onto empty cells:* when the moved tile overlaps no other
///     tile, nothing else moves, holes included, and rows the move leaves
///     completely empty are removed as for a shrink
///     (`drop_row1_phone_inverse_r01`-`r03`, `restore_mail_up_r01`-`r03`,
///     `restore_store_up_r01`-`r03`, `restore2_messaging_r01` to
///     `restore2_xbox_r01`, read at rest; the removal followed release, not
///     the drag's preview); then rows close up after release, below.
///   - *Evidence, push:* otherwise, the tiles the moved tile overlaps, and
///     every tile that starts at or below its top row, move down together
///     by the rows that clear the overlap, leaving holes (a grow, still
///     unverified, pushes in reading order instead)
///     (`dwell_visit_row1_r01` and `slow_drag_across_tiles_r01` frame 30:
///     medium Phone at row 0 held at row 1 moved People, Calendar and Kid's
///     Corner, and the smalls of rows 1-3, down one row; Messaging and IE in
///     row 0 stayed, and Phone's place stayed empty). Dropped there, Start
///     keeps that layout (`drop_row1_phone_r01`-`r03`, the frame before
///     release and at rest). By row, not reading order: Messaging landing
///     at (4,2) pushed Phone at (4,0) down too
///     (`rest_drop_messaging_to_row3_r01`, at rest), and IE landing at (2,3)
///     pushed People at (2,0), during the hold and at rest
///     (`rest_drop_ie_to_row2_r01`). Rows the move leaves
///     completely empty stay during the hold and are removed after release,
///     as onto empty cells (`rest_drop_ie_to_row2_r01`: IE, alone in row
///     0, pushed the tiles from row 2; row 0 went within 150 ms of release;
///     before release, `up_visit_calendar_to_row1` too).
///   - *Evidence, after release, rows close up:* once the drop is applied,
///     wherever every tile starting below a row boundary can move up a row
///     without overlapping the tiles above it, they all do, together; the
///     lowest such boundary closes first, and this repeats until none
///     qualifies (top first would have raised the number grid in
///     `n4_calendar_to_50_r01`, which stayed). Two boundaries never close: the
///     one under a row the dropped tile covers, and one whose closing would
///     move the dropped tile back over its old cells. The preview (the
///     hold) shows none of this. Reproduced
///     (`edit_interactions_edge-edge-block-up-*` r01-r04: Messaging or Music
///     from row 5 up onto (0,2), its row still covered by Phone and Xbox;
///     every tile from row 5 rose a row after release, in 4 of 4), with the
///     dropped tile itself in the block (`nofree_restore_messaging_down`
///     r01-r03: Messaging from (1,2) down onto (4,2); every tile from row 1,
///     Messaging included, rose a row), and over several boundaries
///     (`srest_xbox_up_r01`: a straddle's push of 2 closed back to 1 and 0
///     below the dropped tile; `n4_calendar_to_50_r01`: Office and OneNote
///     rose 2 rows after a push). It explains `restore2_office_r01` and the
///     move after `rest_drop_music_to_row1_r01`. The two exceptions are
///     what `restore_mail_up_r01`-`r03` and `drop_row1_phone_inverse_r01`-
///     `r03` (a tile moved up one row: nothing else moved, though the tiles
///     below fitted a row higher) and `drop_row1_phone_r01`-`r03` (Phone
///     pushed down a row stayed there) need; they are fitted to those
///     trials. The six `restore2_*` drops of a small onto empty cells left
///     a tile blocked at every boundary, as this predicts.
///   - Otherwise, when removing those rows would put the moved tile back
///     where it was (a tile alone in its rows moved onto a wider tile
///     below), which no trial shows (provisional, the 2.5.0 rule): tiles the
///     moved tile overlaps move down their own columns to the first free
///     row, and tiles they then overlap follow; tiles below space the move
///     vacated, in the same columns, slide up while they fit, but not above
///     the top of that space.
/// - [WpStartPin] (provisional): at the first place it fits at or after the
///   last tile in reading order (S0 saw it land at the end), or at the top
///   left of an empty Start.
/// - [WpStartUnpin] (provisional): removes the tile, then tiles below the
///   hole, in its columns, slide up while they fit. The shrink evidence
///   suggests unpin may instead leave the hole and only collapse empty
///   rows; unobserved.
/// - [WpStartSetColumns] (provisional): unchanged when [columns] already
///   matches; otherwise every tile, in reading order, goes to the first
///   place it fits at or after the previous tile, which keeps reading order.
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
        throw ArgumentError.value(
            key,
            'change',
            'resized to ${size.name} at column ${box.column} would cross the '
                'right edge of $columns columns');
      }
      if (size == box.size) return List.of(slots);
      final old = box.rect;
      final occupied = _occupiedRows(boxes);
      box.size = size;
      if (old.contains(box.rect)) {
        // A shrink: nothing moves, except rows it emptied collapse.
        _collapseRows(boxes, occupied);
      } else {
        _growPush(boxes, box);
      }
      return [for (final box in boxes) box.slot];
    case WpStartMove(:final key):
      final from = _find(boxes, key).rect;
      _move(boxes, change, columns, removeRows: true);
      _closeRowGaps(boxes, _find(boxes, key), from);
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

/// The layout WP8.1 shows while [change]'s tile is held over its target,
/// before release: [wpStartReflow]'s, but rows the move empties are not
/// removed yet (they go after release: `restore_store_up_r01`-`r03`; held,
/// Photos kept its row in `up_visit_calendar_to_row0` and moved down with
/// the push in `up_visit_calendar_to_row1`). Rows are still numbered from 0
/// again when a tile went above the grid. Not exported: [WpTileGrid]'s
/// preview.
List<WpStartSlot> wpStartMovePreview(
  List<WpStartSlot> slots,
  WpStartMove change, {
  int columns = 4,
}) {
  assert(columns >= WpTileSize.wide.columnSpan, 'Start has 4 or 6 columns.');
  _validate(slots, columns);
  final boxes = [for (final slot in slots) _Box.of(slot)];
  return _move(boxes, change, columns, removeRows: false);
}

/// [WpStartMove] for [wpStartReflow], or, with [removeRows] false, for
/// [wpStartMovePreview].
List<WpStartSlot> _move(
  List<_Box> boxes,
  WpStartMove change,
  int columns, {
  required bool removeRows,
}) {
  final WpStartMove(:key, :row, :column) = change;
  final box = _find(boxes, key);
  if (row < 0 || column < 0 || column + box.size.columnSpan > columns) {
    throw ArgumentError.value(key, 'change',
        'moved to r$row c$column is outside the grid of $columns columns');
  }
  final old = box.rect;
  final occupied = _occupiedRows(boxes);
  var bottom = 0;
  for (final other in boxes) {
    if (other != box) {
      bottom = math.max(bottom, other.row + other.size.rowSpan);
    }
  }
  box
    ..row = math.min(row, bottom)
    ..column = column;
  var target = box.rect;
  // Directly above its home, in its columns: the tiles there move down
  // into the home, then close up within it. Directly below: they move
  // up into it.
  if (target.left == old.left && target.width == old.width) {
    if (target.bottom == old.top &&
        _slideAside(boxes, box, _occupants(boxes, box), columns)) {
      return _settled(boxes, occupied, removeRows: removeRows);
    }
    if (target.bottom == old.top &&
        _shiftBand(boxes, box, target, old.height)) {
      _closeUp(boxes, [old], anchor: box);
      return _settled(boxes, occupied, removeRows: removeRows);
    }
    if (target.top == old.bottom &&
        _shiftBand(boxes, box, target, -old.height)) {
      return _settled(boxes, occupied, removeRows: removeRows);
    }
  }
  var occupants = _occupants(boxes, box);
  if (target.top < old.top &&
      target.left == old.left &&
      target.width == old.width &&
      occupants.isNotEmpty &&
      occupants.every((other) => target.contains(other.rect))) {
    // Up its own columns, not directly above, onto tiles that lie within
    // the target: one tile of its size slides aside into free cells of its
    // rows (a small with the smalls between it and a free cell to the left;
    // a medium two columns left, else right); otherwise they move up by the
    // moved tile's height, out of the grid if need be.
    if (_slideAside(boxes, box, occupants, columns)) {
      return _settled(boxes, occupied, removeRows: removeRows);
    }
    _liftAway(boxes, box, occupants);
    return _settled(boxes, occupied, removeRows: removeRows);
  }
  if (occupants.length == 1 &&
      occupants.single.size == box.size &&
      occupants.single.rect == target) {
    final occupant = occupants.single;
    if (target.top > old.top && _shiftUp(boxes, box, old)) {
      return [for (final box in boxes) box.slot];
    }
    occupant
      ..row = old.top
      ..column = old.left;
    return [for (final box in boxes) box.slot];
  }
  // Over the lower part of a tile that starts above it: the drop lands
  // below that tile.
  var landing = box.row;
  for (final other in occupants) {
    if (other.row < box.row) {
      landing = math.max(landing, other.row + other.size.rowSpan);
    }
  }
  if (landing != box.row) {
    box.row = math.min(landing, bottom);
    target = box.rect;
    occupants = _occupants(boxes, box);
  }
  if (occupants.isEmpty) {
    // Onto empty cells: nothing else moves; rows the move emptied go.
    if (removeRows) _collapseRows(boxes, occupied);
    return [for (final box in boxes) box.slot];
  }
  final before = [
    for (final other in boxes) (other, other.row, other.column),
  ];
  _growPush(boxes, box, byRow: true);
  final pushed = [for (final other in boxes) (other, other.row)];
  _collapseRows(boxes, occupied);
  if (box.rect != old) {
    if (!removeRows) {
      for (final (other, row) in pushed) {
        other.row = row;
      }
    }
    return [for (final box in boxes) box.slot];
  }
  // Removing the rows the push emptied would undo the move (a wide tile,
  // alone in its rows, moved onto the tile below), which no trial
  // shows: the 2.5.0 rule instead.
  for (final (other, row, column) in before) {
    other
      ..row = row
      ..column = column;
  }
  box
    ..row = target.top
    ..column = target.left;
  _settle(boxes, box, old);
  return [for (final box in boxes) box.slot];
}

/// After release: closes the lowest row boundary below which all tiles fit a
/// row higher, moving them up together, and again until none does; except
/// the boundary under a row [dropped] covers, and one whose closing would
/// put [dropped] back over [from], where it was before the move.
void _closeRowGaps(List<_Box> boxes, _Box dropped, _Cells from) {
  var closed = true;
  while (closed) {
    closed = false;
    final bottom = boxes.map((box) => box.rect.bottom).reduce(math.max);
    for (var boundary = bottom - 1; boundary >= 1; boundary--) {
      final above = boundary - 1;
      if (dropped.row <= above && above < dropped.rect.bottom) continue;
      final below = [
        for (final box in boxes)
          if (box.row >= boundary) box,
      ];
      if (below.isEmpty) continue;
      if (below.contains(dropped) &&
          dropped.rect.shifted(dropped.row - 1).overlaps(from)) {
        continue;
      }
      final fits = below.every((box) => !boxes.any((other) =>
          other.row < boundary &&
          other.rect.overlaps(box.rect.shifted(box.row - 1))));
      if (!fits) continue;
      for (final box in below) {
        box.row--;
      }
      closed = true;
      break;
    }
  }
}

/// The tiles [box] overlaps.
List<_Box> _occupants(List<_Box> boxes, _Box box) => [
      for (final other in boxes)
        if (other != box && other.rect.overlaps(box.rect)) other,
    ];

/// Removes the rows in [occupied] that no tile covers any more (unless
/// [removeRows] is false), then numbers rows from 0 again when a tile went
/// above the grid.
List<WpStartSlot> _settled(
  List<_Box> boxes,
  Set<int> occupied, {
  required bool removeRows,
}) {
  if (removeRows) _collapseRows(boxes, occupied);
  final top = boxes.map((box) => box.row).reduce(math.min);
  if (top < 0) {
    for (final box in boxes) {
      box.row -= top;
    }
  }
  return [for (final box in boxes) box.slot];
}

/// Moves the tiles in [band] down by [rows] (up when negative), when there
/// are some and every one lies within it; returns false, moving nothing,
/// otherwise.
bool _shiftBand(List<_Box> boxes, _Box anchor, _Cells band, int rows) {
  final inside = <_Box>[];
  for (final box in boxes) {
    if (box == anchor || !box.rect.overlaps(band)) continue;
    if (!band.contains(box.rect)) return false;
    inside.add(box);
  }
  if (inside.isEmpty) return false;
  for (final box in inside) {
    box.row += rows;
  }
  return true;
}

/// For [anchor] on exactly one occupant of its size: slides the occupant
/// aside into free cells of its rows and returns true; returns false, moving
/// nothing, when it can't. A small occupant moves one cell left, with the
/// smalls between it and the nearest free cell of the row, when the cells
/// left of it hold only smalls up to that free cell. A medium occupant moves
/// two columns left when both are free in both its rows, else two columns
/// right when those are free.
bool _slideAside(
    List<_Box> boxes, _Box anchor, List<_Box> occupants, int columns) {
  if (occupants.length != 1) return false;
  final occupant = occupants.single;
  if (occupant.size != anchor.size || occupant.rect != anchor.rect) {
    return false;
  }
  if (occupant.size == WpTileSize.medium) {
    bool free(_Cells cells) =>
        cells.left >= 0 &&
        cells.right <= columns &&
        !boxes.any((box) =>
            box != anchor && box != occupant && box.rect.overlaps(cells));
    final rect = occupant.rect;
    for (final shift in const [-2, 2]) {
      final beside =
          _Cells(rect.top, rect.left + shift, rect.height, rect.width);
      if (free(beside)) {
        occupant.column += shift;
        return true;
      }
    }
    return false;
  }
  if (occupant.size != WpTileSize.small) return false;
  final row = anchor.row;
  final moving = <_Box>[occupant];
  for (var column = anchor.column - 1; column >= 0; column--) {
    final cell = _Cells(row, column, 1, 1);
    final here = [
      for (final box in boxes)
        if (box != anchor && box.rect.overlaps(cell)) box,
    ];
    if (here.isEmpty) {
      for (final box in moving) {
        box.column--;
      }
      return true;
    }
    if (here.single.size != WpTileSize.small) return false;
    moving.add(here.single);
  }
  return false;
}

/// Moves [occupants] up by [anchor]'s height, and every tile one then
/// overlaps up until clear of it, and so on; rows may go negative.
void _liftAway(List<_Box> boxes, _Box anchor, List<_Box> occupants) {
  for (final occupant in occupants) {
    occupant.row -= anchor.size.rowSpan;
  }
  final moved = List.of(occupants);
  while (moved.isNotEmpty) {
    final mover = moved.removeLast();
    for (final box in boxes) {
      if (box == anchor || box == mover || !box.rect.overlaps(mover.rect)) {
        continue;
      }
      box.row = mover.row - box.size.rowSpan;
      moved.add(box);
    }
  }
}

/// For [anchor] moved down its own columns from [old] onto a tile of its
/// size: moves the tiles between, which must lie within those columns, up
/// by its height, and returns true. Returns false, moving nothing, when the
/// move isn't down its own columns or a tile there straddles them.
bool _shiftUp(List<_Box> boxes, _Box anchor, _Cells old) {
  final target = anchor.rect;
  if (target.left != old.left || target.top <= old.top) return false;
  final band = _Cells(old.top, old.left, target.bottom - old.top, old.width);
  final between = <_Box>[];
  for (final box in boxes) {
    if (box == anchor || !box.rect.overlaps(band)) continue;
    if (!band.contains(box.rect)) return false;
    between.add(box);
  }
  for (final box in between) {
    box.row -= old.height;
  }
  return true;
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

/// Moves the tiles [anchor] now overlaps, and every tile after it in reading
/// order (with [byRow], every tile that starts at or below [anchor]'s top
/// row), down together by the rows that clear the overlap. Then, as a
/// safeguard the evidence doesn't cover, pushes any tile that still overlaps
/// down its own columns.
void _growPush(List<_Box> boxes, _Box anchor, {bool byRow = false}) {
  final hit = [
    for (final box in boxes)
      if (box != anchor && box.rect.overlaps(anchor.rect)) box,
  ];
  if (hit.isEmpty) return;
  var rows = 0;
  for (final box in hit) {
    rows = math.max(rows, anchor.rect.bottom - box.row);
  }
  for (final box in boxes) {
    if (box != anchor &&
        (hit.contains(box) ||
            (byRow ? box.row >= anchor.row : _readingOrder(box, anchor) > 0))) {
      box.row += rows;
    }
  }
  final placed = <_Box>[anchor];
  final others = [
    for (final box in boxes)
      if (box != anchor) box,
  ]..sort(_readingOrder);
  for (final box in others) {
    while (placed.any((other) => other.rect.overlaps(box.rect))) {
      box.row++;
    }
    placed.add(box);
  }
}

/// The rows any tile in [boxes] covers.
Set<int> _occupiedRows(List<_Box> boxes) => {
      for (final box in boxes)
        for (var row = box.row; row < box.rect.bottom; row++) row,
    };

/// Removes rows that were in [before] but no tile covers now: every tile
/// below moves up one row per removed row above it.
void _collapseRows(List<_Box> boxes, Set<int> before) {
  final now = _occupiedRows(boxes);
  final emptied = [
    for (final row in before)
      if (!now.contains(row)) row,
  ];
  if (emptied.isEmpty) return;
  for (final box in boxes) {
    box.row -= emptied.where((row) => row < box.row).length;
  }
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
  bool contains(_Cells other) =>
      left <= other.left &&
      top <= other.top &&
      other.right <= right &&
      other.bottom <= bottom;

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
