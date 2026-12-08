import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../wp_phone_theme.dart';
import 'content.dart';
import 'motion_constants.dart';
import 'plane.dart';
import 'tile_size.dart';

/// Renders [WpPeopleTileContent]: a mosaic of photo cells, one cell turning
/// per face change.
///
/// What spike S1 (#126, emulator) saw, and what this does:
/// - 1×1 cells of a third of the tile's height (70 px at medium) mixed
///   with 2×2 cells: implemented, with one 2×2 cell;
/// - one cell changes at a time, by a rotation about its horizontal axis,
///   with black showing behind it mid-turn: implemented, with the flip's
///   provisional duration, curves and perspective;
/// - empty cells show an accent-tinted placeholder: drawn in the accent
///   colour (the tint is unknown);
/// - the layout itself changes between turns: **not modelled**. The layout
///   is fixed by [WpPeopleTileContent.seed].
///
/// Assumptions, nothing measured: where the 2×2 cell sits, the wide mosaic
/// (six columns of 1×1 cells), the order cells turn in, which photo a cell
/// shows, and the small tile (one cell, still).
///
/// The face rule meets the contract: face `i` depends only on the content,
/// the size and `i`; faces `i` and `i + 1` differ in one cell
/// ([PeopleMosaic.turningCell]); and face `faceCount` equals face 0. A cell
/// turns to another photo and then back, so the mosaic visibly changes at
/// every step whatever the photo count (an assumption, not native).
class PeopleTileTemplate extends LiveTileTemplate {
  const PeopleTileTemplate(this.content);

  final WpPeopleTileContent content;

  @override
  LiveTileTransition get transition => LiveTileTransition.cellTurn;

  /// One cell's turn. Assumption: as long as a flip.
  @override
  Duration get duration => WpLiveTileMotion.flipDuration.value;

  @override
  Widget buildFace(BuildContext context, WpTileSize size, int index) =>
      _mosaic(context, size, index, null);

  @override
  Widget buildTurn(
      BuildContext context, WpTileSize size, int from, int to, double t) {
    final mosaic = PeopleMosaic.of(content, size);
    return _mosaic(context, size, to, (mosaic.turningCell(from), from, t));
  }

  Widget _mosaic(BuildContext context, WpTileSize size, int face,
      (int, int, double)? turn) {
    final accent = WpPhoneTheme.of(context).accentColor;
    final mosaic = PeopleMosaic.of(content, size);
    return LayoutBuilder(builder: (context, constraints) {
      final cw = constraints.maxWidth / mosaic.columns;
      final ch = constraints.maxHeight / mosaic.rows;
      Widget photo(int cell, int face) {
        final index = mosaic.photoAt(cell, face);
        return index == null
            ? ColoredBox(color: accent)
            : content.photos[index](context);
      }

      return Stack(children: <Widget>[
        for (var c = 0; c < mosaic.cells.length; c++)
          Positioned(
            key: ValueKey<String>('wp-live-tile-people-cell-$c'),
            left: mosaic.cells[c].left * cw,
            top: mosaic.cells[c].top * ch,
            width: mosaic.cells[c].width * cw,
            height: mosaic.cells[c].height * ch,
            child: turn != null && turn.$1 == c
                ? _turning(photo(c, turn.$2), photo(c, face), turn.$3)
                : photo(c, face),
          ),
      ]);
    });
  }

  static Widget _turning(Widget from, Widget to, double t) {
    final firstHalf = t < 0.5;
    final angle = firstHalf
        ? WpLiveTileMotion.flipOutCurve.value.transform(t * 2) * math.pi / 2
        : -(1 - WpLiveTileMotion.flipInCurve.value.transform(t * 2 - 1)) *
            math.pi /
            2;
    return ColoredBox(
      color: const Color(0xff000000),
      child: Transform(
        alignment: Alignment.center,
        transform: Matrix4.identity()
          ..setEntry(3, 2, WpLiveTileMotion.flipPerspective.value)
          ..rotateX(angle),
        child: firstHalf ? from : to,
      ),
    );
  }
}

/// The People mosaic for one content and size: the cells, in grid units,
/// and which photo each cell shows on each face.
@immutable
class PeopleMosaic {
  const PeopleMosaic._(this.columns, this.rows, this.cells, this.photoCount,
      this.seed, this.faceCount);

  factory PeopleMosaic.of(WpLiveTileContent content, WpTileSize size) {
    final people = content as WpPeopleTileContent;
    final seed = people.seed;
    final faces = people.faceCount(size);
    final photos = people.photos.length;
    if (size == WpTileSize.small) {
      return PeopleMosaic._(1, 1, const [Rect.fromLTWH(0, 0, 1, 1)], photos,
          seed, faces);
    }
    final columns = size == WpTileSize.wide ? 6 : 3;
    const rows = 3;
    // The 2×2 cell's top-left, chosen by the seed among every position.
    final positions = (columns - 1) * (rows - 1);
    final p = seed % positions;
    final big = Rect.fromLTWH(
        (p % (columns - 1)).toDouble(), (p ~/ (columns - 1)).toDouble(), 2, 2);
    final cells = <Rect>[big];
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < columns; c++) {
        final unit = Rect.fromLTWH(c.toDouble(), r.toDouble(), 1, 1);
        if (!big.overlaps(unit)) cells.add(unit);
      }
    }
    return PeopleMosaic._(
        columns, rows, List.unmodifiable(cells), photos, seed, faces);
  }

  final int columns;
  final int rows;

  /// Cells in grid units. The first may be 2×2.
  final List<Rect> cells;
  final int photoCount;
  final int seed;
  final int faceCount;

  /// The cell that turns going from [face] to the next face.
  int turningCell(int face) => _block(face % faceCount) % cells.length;

  /// Steps are grouped in blocks of two turns of one cell (three for the
  /// last block when [faceCount] is odd): the cell turns to other photos
  /// and back. Block `b` turns cell `b mod cells`. So every step changes one
  /// cell, and after [faceCount] steps the mosaic is the initial one.
  int _block(int step) => math.min(step ~/ 2, faceCount ~/ 2 - 1);

  /// The photo cell [cell] shows on [face], or null for a placeholder.
  int? photoAt(int cell, int face) {
    if (photoCount == 0) return null;
    // Values are the photos, plus one placeholder value when there are
    // fewer photos than cells.
    final values = photoCount >= cells.length ? photoCount : photoCount + 1;
    var value = (cell + seed) % values;
    final done = face % faceCount;
    if (done > 0) {
      final b = _block(done - 1);
      final length = b == faceCount ~/ 2 - 1 ? faceCount - 2 * b : 2;
      final inBlock = done - 2 * b;
      if (b % cells.length == cell && inBlock < length) {
        value = (value + inBlock) % values;
      }
    }
    return value < photoCount ? value : null;
  }
}
