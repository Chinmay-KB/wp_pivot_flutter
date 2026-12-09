import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../wp_phone_theme.dart';
import 'content.dart';
import 'motion_constants.dart';
import 'plane.dart';
import 'start_background.dart';
import 'tile_size.dart';

/// Renders [WpPeopleTileContent]: a mosaic of photo cells, one cell turning
/// per face change.
///
/// What spike S1 (#126, emulator) saw, and what this does:
/// - 1×1 cells of a third of the tile's height (70 px at medium) mixed
///   with 2×2 cells: implemented, with one 2×2 cell;
/// - one cell changes at a time, by a rotation about its horizontal axis,
///   with black showing behind it mid-turn: implemented, with the turn
///   fitted to 118 turns of the wide tile (`WpLiveTileMotion.peopleTurnCurve`,
///   `peopleTurnDuration`; provisional, 60 fps emulator capture) and the flip's perspective;
/// - empty cells show placeholders in the accent and two lighter tints of it
///   (25 % and 50 % towards white), mixed (measured on the wide tile);
///   which cell gets which tint is assumed. On a tile that shows the Start
///   background they leave the image clear;
/// - the layout itself changes between turns: **not modelled**. The layout
///   is fixed by [WpPeopleTileContent.seed].
///
/// Assumptions, nothing measured: where the 2×2 cell sits, the wide mosaic
/// (measured six columns by three rows of 72×70 px cells, 1×1 and 2×2
/// mixed, but not where the 2×2 ones sit), the order cells turn in, which photo a cell
/// shows, and the small tile (one cell, still).
///
/// The face rule meets the contract: face `i` depends only on the content,
/// the size and `i`; faces `i` and `i + 1` differ in one cell
/// ([PeopleMosaic.turningCell]); and face `faceCount` equals face 0. A cell
/// turns to a photo not on the mosaic and then back, and no photo shows
/// twice on a face (assumptions, not native; see [PeopleMosaic.photoAt]).
class PeopleTileTemplate extends LiveTileTemplate {
  const PeopleTileTemplate(this.content);

  final WpPeopleTileContent content;

  @override
  LiveTileTransition get transition => LiveTileTransition.cellTurn;

  /// One cell's turn, fitted to the wide tile on the emulator
  /// (`WpLiveTileMotion.peopleTurnDuration`).
  @override
  Duration get duration => WpLiveTileMotion.peopleTurnDuration.value;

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
    // Placeholders are accent-tinted; on a tile that shows the Start
    // background they leave the image clear (an assumption).
    final onBackground = WpStartBackgroundTileMarker.of(context);
    final accent = WpPhoneTheme.of(context).accentColor;
    final mosaic = PeopleMosaic.of(content, size);
    return LayoutBuilder(builder: (context, constraints) {
      final cw = constraints.maxWidth / mosaic.columns;
      final ch = constraints.maxHeight / mosaic.rows;
      Widget photo(int cell, int face) {
        final index = mosaic.photoAt(cell, face);
        if (index != null) return content.photos[index](context);
        return ColoredBox(
          color: onBackground
              ? const Color(0x00000000)
              : _tinted(accent, mosaic.placeholderTint(cell, face)),
        );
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

  /// [accent] lightened towards white by [level] quarters: WP8.1
  /// placeholders are the accent and two lighter tints of it (measured 0, 25
  /// and 50 % towards white). Integer arithmetic that truncates, which gives
  /// the measured `6e8bff` and `9eb2ff` from `3e65ff` on every Flutter
  /// version (`Color.lerp` rounds differently between them).
  static Color _tinted(Color accent, int level) {
    if (level == 0) return accent;
    // The channel getters are deprecated in new Flutter and the only ones
    // in 3.22.
    // ignore: deprecated_member_use
    final argb = accent.value;
    int lift(int shift) {
      final c = (argb >> shift) & 0xff;
      return c + (255 - c) * level ~/ 4;
    }

    return Color.fromARGB((argb >> 24) & 0xff, lift(16), lift(8), lift(0));
  }

  /// The turn at progress [t]: one curve turns the cell through 180
  /// degrees, showing [from] until it is edge-on and [to] after.
  static Widget _turning(Widget from, Widget to, double t) {
    final angle = WpLiveTileMotion.peopleTurnCurve.value.transform(t) * math.pi;
    final firstHalf = angle < math.pi / 2;
    return ColoredBox(
      color: const Color(0xff000000),
      child: Transform(
        alignment: Alignment.center,
        transform: Matrix4.identity()
          ..setEntry(3, 2, WpLiveTileMotion.flipPerspective.value)
          ..rotateX(firstHalf ? angle : angle - math.pi),
        child: firstHalf ? from : to,
      ),
    );
  }
}

/// The People mosaic for one content and size: the cells, in grid units,
/// and which photo each cell shows on each face.
@immutable
class PeopleMosaic {
  PeopleMosaic._(this.columns, this.rows, this.cells, this.photoCount,
      this.seed, this.faceCount)
      : _ranks = _shuffled(cells.length, seed);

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
  int turningCell(int face) => _turnOrder[_block(face % faceCount) % cells.length];

  /// Cells in the order blocks turn them: photo cells first, so a tile with
  /// any photo visibly changes at every step.
  List<int> get _turnOrder => [
        for (var c = 0; c < cells.length; c++)
          if (_initial(c) != null) c,
        for (var c = 0; c < cells.length; c++)
          if (_initial(c) == null) c,
      ];

  /// Steps are grouped in blocks of two turns of one cell (three for the
  /// last block when [faceCount] is odd): the cell turns to other photos
  /// and back. Block `b` turns the `b mod cells`-th cell of the turn order.
  /// So every step changes one
  /// cell, and after [faceCount] steps the mosaic is the initial one.
  int _block(int step) => math.min(step ~/ 2, faceCount ~/ 2 - 1);

  /// The photo cell [cell] shows on [face], or null for a placeholder.
  ///
  /// No photo shows twice on a face. The initial mosaic puts photos in
  /// cells from [seed]; with fewer photos than cells, the rest are
  /// placeholders. A turn shows a photo that isn't on the mosaic (a spare);
  /// without spares a photo cell turns to a placeholder, and a placeholder
  /// cell turns to a placeholder (S1 saw placeholders turn). When
  /// [faceCount] is odd and there are fewer than two spares, the middle of
  /// the last block's three turns shows the same picture again.
  int? photoAt(int cell, int face) {
    final initial = _initial(cell);
    final done = face % faceCount;
    if (done == 0) return initial;
    final b = _block(done - 1);
    final length = b == faceCount ~/ 2 - 1 ? faceCount - 2 * b : 2;
    final t = done - 2 * b;
    if (_turnOrder[b % cells.length] != cell || t >= length) return initial;
    final spares = photoCount - cells.length;
    if (spares <= 0) return null;
    return (seed + cells.length + (b + t - 1) % spares) % photoCount;
  }

  /// Which cell is the n-th to get a photo: a permutation of the cells,
  /// from the seed. WP8.1 scatters photos among placeholders (seen on the
  /// wide tile); handing them out in reading order left the whole bottom
  /// row empty.
  final List<int> _ranks;

  /// A permutation of `0..n-1` from [seed]: Fisher-Yates over a Park-Miller
  /// generator, whose products stay below 2^53 (the same on the web).
  static List<int> _shuffled(int n, int seed) {
    final order = List<int>.generate(n, (i) => i);
    var x = seed % 2147483646 + 1;
    for (var i = n - 1; i > 0; i--) {
      x = x * 48271 % 2147483647;
      final j = x % (i + 1);
      final swap = order[i];
      order[i] = order[j];
      order[j] = swap;
    }
    return order;
  }

  int? _initial(int cell) {
    if (photoCount >= cells.length) return (seed + cell) % photoCount;
    final p = _ranks[cell];
    return p < photoCount ? p : null;
  }

  /// The tint level of the placeholder in [cell] on [face]: 0 the accent,
  /// 1 and 2 lighter. WP8.1 draws placeholders in the accent and two tints
  /// of it, mixed (every wide tile frame has all three); a flat accent
  /// made a row of them one solid block.
  ///
  /// Which cell gets which tint is assumed: a hash of the seed, the cell
  /// and its state. A cell keeps its tint until it turns, and turns to a
  /// new one.
  int placeholderTint(int cell, int face) {
    final done = face % faceCount;
    var state = 0;
    if (done != 0) {
      final b = _block(done - 1);
      final length = b == faceCount ~/ 2 - 1 ? faceCount - 2 * b : 2;
      final t = done - 2 * b;
      if (_turnOrder[b % cells.length] == cell && t < length) state = b + t;
    }
    var x = seed % 2147483646 + 1;
    for (final v in <int>[cell, state, 0, 0, 0]) {
      x = (x + v + 1) % 2147483647 * 48271 % 2147483647;
    }
    return (x >> 6) % 3;
  }
}
