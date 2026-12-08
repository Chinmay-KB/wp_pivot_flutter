import 'dart:math' as math;

import 'package:flutter/gestures.dart' show kTouchSlop;
import 'package:flutter/material.dart';

import 'live_tile/motion_constants.dart';
import 'live_tile/tile_size.dart';
import 'start_edit/edit_scope.dart';
import 'start_edit/reflow.dart';

/// A child and its explicit zero-based position in a [WpTileGrid].
@immutable
class WpTilePlacement {
  const WpTilePlacement({
    required this.child,
    required this.row,
    required this.column,
    this.rowSpan = 1,
    this.columnSpan = 1,
    this.key,
  })  : assert(row >= 0),
        assert(column >= 0),
        assert(rowSpan > 0),
        assert(columnSpan > 0);

  final Widget child;
  final int row;
  final int column;
  final int rowSpan;
  final int columnSpan;

  /// A placement spanning [size]'s cells.
  WpTilePlacement.sized({
    required Widget child,
    required int row,
    required int column,
    required WpTileSize size,
    LocalKey? key,
  }) : this(
          child: child,
          row: row,
          column: column,
          rowSpan: size.rowSpan,
          columnSpan: size.columnSpan,
          key: key,
        );

  /// Identifies this placement across rebuilds, so the tile keeps its state
  /// when placements are reordered, and the grid moves it rather than
  /// rebuilding it (#132). It is also the tile's name in a
  /// `WpStartEditController`. Keys must be unique within one grid:
  /// duplicates throw.
  final LocalKey? key;
}

/// Lays out explicitly placed children on the measured WVGA tile grid.
///
/// At a width of 480 logical pixels, the defaults produce four 99-pixel
/// columns, 12-pixel gutters, and 24-pixel horizontal outer margins. The whole
/// coordinate system scales proportionally to the bounded width. Placement is
/// deterministic: this widget does not discover apps, pin, or persist; a
/// caller applies `wpStartReflow` and passes the new placements.
///
/// **Animated placement (#132).** When a keyed placement ([WpTilePlacement.key])
/// changes row, column or span between builds, its tile moves there instead
/// of jumping, over `WpLiveTileMotion.editPlacementDuration` with
/// `editPlacementCurve` (fitted from one native row collapse,
/// `resize_people_medium_r03`). A span change tweens too, although natively
/// the resized tile changed size faster than its neighbours moved (83 % of
/// the way at the first frame after the tap; same trial). New keys appear
/// in place (S0 reports no tile-specific arrival after a pin; not verified),
/// removed keys
/// disappear, and unkeyed placements never move. With reduced motion, tiles
/// jump. At rest the layout is exactly the static one.
///
/// **Edit mode (#132).** Below a `WpStartEditScope`, while its controller is
/// editing:
/// - the lifted tile ([WpStartEditController.selected]) is drawn above the
///   others (only when every placement is keyed, since reordering would
///   lose unkeyed tiles' state) and stays at `editLiftedScale` (1.0); the
///   other keyed tiles recede to `editRecededScale` (0.833) and
///   `editRecededOpacity` (0.6), both fitted from WP8.1 emulator trials
///   `edit_entry_phone_r01`-`r03`. Not reproduced, though observed in those
///   trials: tile positions (the lifted tile's too) scale by about 0.9
///   around roughly (220, 415) of the 480x800 screen, so the lifted Phone
///   settles about 11 px right and 24 px down; receded tiles then float,
///   drifting 2-11 px over 1-1.5 s; and the lifted tile pops to about 1.04
///   during entry;
/// - tiles don't receive pointer events, so taps don't launch; the edit
///   affordances of `WpTile` (unpin and resize) still work;
/// - a hold on a tile lifts it, and moving while still holding drags it;
/// - outside edit mode, when a hold on a tile makes the caller call
///   `WpStartEditController.enter` for it (from `WpTile.onLongPress`),
///   moving while still holding drags it: hold-then-drag in one gesture (S5);
/// - a drag starts once the pointer moves beyond the touch slop; on release,
///   the tile's nearest cell, clamped into the grid (`wpStartReflow` throws
///   for a move outside it), goes to `WpStartEditScope.onChange` as a
///   `WpStartMove` unless it is the tile's own cell, and the tile settles
///   into its placement.
///
/// Keyed tiles keep their state through edit mode and moves, so live tiles keep
/// animating (S5). Natively, other tiles make room during a drag, before
/// release (`live_reorder_phone_to_people_r01`-`r03`); that is not
/// implemented, and neither are leaving edit mode by tap or the drag's
/// auto-scroll at the edges, which no capture shows yet (#127).
class WpTileGrid extends StatefulWidget {
  const WpTileGrid({
    super.key,
    required this.placements,
    this.columns = 4,
    this.referenceCellSize = 99,
    this.referenceGutter = 12,
    this.referenceHorizontalMargin = 24,
    this.scrollable = false,
    this.controller,
    this.physics,
    this.clipBehavior = Clip.none,
  })  : assert(columns > 0),
        assert(referenceCellSize > 0),
        assert(referenceGutter >= 0),
        assert(referenceHorizontalMargin >= 0),
        assert(scrollable || controller == null,
            'A controller requires scrollable to be true.');

  final List<WpTilePlacement> placements;
  final int columns;
  final double referenceCellSize;
  final double referenceGutter;
  final double referenceHorizontalMargin;

  /// Wraps the grid in a vertical [SingleChildScrollView] when true.
  final bool scrollable;
  final ScrollController? controller;
  final ScrollPhysics? physics;
  final Clip clipBehavior;

  @override
  State<WpTileGrid> createState() => _WpTileGridState();
}

/// A placement's rectangle in cell units; fractional while moving.
@immutable
class _CellRect {
  const _CellRect(this.row, this.column, this.rowSpan, this.columnSpan);
  _CellRect.of(WpTilePlacement placement)
      : this(
          placement.row.toDouble(),
          placement.column.toDouble(),
          placement.rowSpan.toDouble(),
          placement.columnSpan.toDouble(),
        );

  final double row;
  final double column;
  final double rowSpan;
  final double columnSpan;

  _CellRect translate(double rows, double columns) =>
      _CellRect(row + rows, column + columns, rowSpan, columnSpan);

  static _CellRect lerp(_CellRect a, _CellRect b, double t) => _CellRect(
        a.row + (b.row - a.row) * t,
        a.column + (b.column - a.column) * t,
        a.rowSpan + (b.rowSpan - a.rowSpan) * t,
        a.columnSpan + (b.columnSpan - a.columnSpan) * t,
      );

  @override
  bool operator ==(Object other) =>
      other is _CellRect &&
      other.row == row &&
      other.column == column &&
      other.rowSpan == rowSpan &&
      other.columnSpan == columnSpan;

  @override
  int get hashCode => Object.hash(row, column, rowSpan, columnSpan);
}

/// One tile moving between placements.
class _Motion {
  _Motion(this.controller, this.from, this.to);
  final AnimationController controller;
  _CellRect from;
  _CellRect to;

  _CellRect get current => _CellRect.lerp(
        from,
        to,
        WpLiveTileMotion.editPlacementCurve.value.transform(controller.value),
      );
}

class _WpTileGridState extends State<WpTileGrid> with TickerProviderStateMixin {
  final Map<LocalKey, _Motion> _motions = {};
  WpStartEditController? _edit;

  // The pointer held on a tile, and the drag it may become.
  int? _pointer;
  LocalKey? _pointerTile;
  Offset _pointerPosition = Offset.zero;
  bool _armed = false;
  Offset _dragOrigin = Offset.zero;
  Offset _dragOffset = Offset.zero;
  double _pitch = 0; // One cell plus one gutter, in logical pixels.

  bool get _reduceMotion =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final edit = WpStartEditScope.maybeOf(context);
    if (edit != _edit) {
      _edit?.removeListener(_editChanged);
      _edit = edit?..addListener(_editChanged);
      _resetPointer(rebuild: false);
    }
  }

  @override
  void didUpdateWidget(covariant WpTileGrid oldWidget) {
    super.didUpdateWidget(oldWidget);
    final old = <LocalKey, _CellRect>{
      for (final placement in oldWidget.placements)
        if (placement.key != null) placement.key!: _CellRect.of(placement),
    };
    final keys = <LocalKey>{};
    for (final placement in widget.placements) {
      final key = placement.key;
      if (key == null) continue;
      keys.add(key);
      final target = _CellRect.of(placement);
      final motion = _motions[key];
      final from = motion?.current ?? old[key];
      if (from == null || (motion == null && from == target)) continue;
      if (motion != null && motion.to == target) continue;
      _moveTo(key, from, target);
    }
    for (final key in _motions.keys.toList()) {
      if (!keys.contains(key)) _motions.remove(key)!.controller.dispose();
    }
  }

  /// Moves [key]'s tile from [from] to [to], or settles it when motion is
  /// reduced.
  void _moveTo(LocalKey key, _CellRect from, _CellRect to) {
    if (_reduceMotion || from == to) {
      _motions.remove(key)?.controller.dispose();
      return;
    }
    final motion = _motions[key];
    if (motion != null) {
      motion
        ..from = from
        ..to = to;
      motion.controller.forward(from: 0);
      return;
    }
    final controller = AnimationController(
      vsync: this,
      duration: WpLiveTileMotion.editPlacementDuration.value,
    );
    controller
      ..addListener(() => setState(() {}))
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed &&
            identical(_motions[key]?.controller, controller)) {
          setState(() => _motions.remove(key)!.controller.dispose());
        }
      });
    _motions[key] = _Motion(controller, from, to);
    controller.forward();
  }

  @override
  void dispose() {
    _edit?.removeListener(_editChanged);
    for (final motion in _motions.values) {
      motion.controller.dispose();
    }
    super.dispose();
  }

  // --- drag ---------------------------------------------------------------

  /// Arms a drag when the caller lifts the tile under a held pointer: the
  /// hold-then-drag path outside edit mode.
  void _editChanged() {
    final edit = _edit!;
    if (_pointer != null &&
        !_armed &&
        edit.isEditing &&
        edit.selected != null &&
        edit.selected == _pointerTile) {
      _arm(_pointerPosition);
    }
    if (_armed && edit.selected != _pointerTile) _resetPointer();
  }

  void _arm(Offset position) {
    _armed = true;
    _dragOrigin = position;
    _dragOffset = Offset.zero;
  }

  void _pointerDown(LocalKey key, PointerDownEvent event) {
    if (_pointer != null) return;
    _pointer = event.pointer;
    _pointerTile = key;
    _pointerPosition = event.position;
  }

  void _pointerMove(PointerMoveEvent event) {
    if (event.pointer != _pointer) return;
    _pointerPosition = event.position;
    final edit = _edit;
    if (!_armed || edit == null || !edit.isEditing) return;
    if (edit.dragging == null) {
      if ((event.position - _dragOrigin).distance <= kTouchSlop) return;
      edit.beginDrag();
    }
    setState(() => _dragOffset = event.position - _dragOrigin);
  }

  void _pointerUp(PointerUpEvent event) {
    if (event.pointer != _pointer) return;
    final edit = _edit;
    final key = _pointerTile!;
    if (_armed && edit != null && edit.dragging == key) _drop(key, edit);
    _resetPointer();
  }

  void _pointerCancel(PointerCancelEvent event) {
    if (event.pointer != _pointer) return;
    final edit = _edit;
    final key = _pointerTile!;
    if (_armed && edit != null && edit.dragging == key) {
      _settleFromDrag(key);
      edit.endDrag();
    }
    _resetPointer();
  }

  void _resetPointer({bool rebuild = true}) {
    _pointer = null;
    _pointerTile = null;
    _armed = false;
    if (_dragOffset == Offset.zero) return;
    if (rebuild && mounted) {
      setState(() => _dragOffset = Offset.zero);
    } else {
      _dragOffset = Offset.zero;
    }
  }

  WpTilePlacement? _placementOf(LocalKey key) {
    for (final placement in widget.placements) {
      if (placement.key == key) return placement;
    }
    return null;
  }

  /// Starts the tile's settle from where the drag left it; returns that
  /// position in cells.
  _CellRect? _settleFromDrag(LocalKey key) {
    final placement = _placementOf(key);
    if (placement == null || _pitch == 0) return null;
    final rest = _motions[key]?.current ?? _CellRect.of(placement);
    final dropped =
        rest.translate(_dragOffset.dy / _pitch, _dragOffset.dx / _pitch);
    _dragOffset = Offset.zero;
    _moveTo(key, dropped, _CellRect.of(placement));
    setState(() {});
    return dropped;
  }

  void _drop(LocalKey key, WpStartEditController edit) {
    final placement = _placementOf(key);
    final dropped = _settleFromDrag(key);
    if (placement != null && dropped != null) {
      final row = dropped.row.round();
      final column = math.min(
        math.max(0, dropped.column.round()),
        math.max(0, widget.columns - placement.columnSpan),
      );
      final moved =
          math.max(0, row) != placement.row || column != placement.column;
      if (moved) {
        WpStartEditScope.scopeOf(context)
            ?.onChange
            ?.call(WpStartMove(key, row: math.max(0, row), column: column));
      }
    }
    edit.endDrag();
  }

  // --- build --------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    assert(_debugValidatePlacements());
    final edit = _edit;
    final editing = edit?.isEditing ?? false;
    final lifted = editing ? edit!.selected : null;
    final reduceMotion = _reduceMotion;
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = widget.columns;
        final cell = widget.referenceCellSize;
        final gutter = widget.referenceGutter;
        final margin = widget.referenceHorizontalMargin;
        final referenceGridWidth =
            margin * 2 + columns * cell + (columns - 1) * gutter;
        final requestedWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : referenceGridWidth;
        final width = constraints.constrainWidth(requestedWidth);
        final scale = width / referenceGridWidth;
        _pitch = (cell + gutter) * scale;
        final occupiedRows = widget.placements.fold<int>(
          0,
          (current, placement) => (placement.row + placement.rowSpan) > current
              ? placement.row + placement.rowSpan
              : current,
        );
        final referenceHeight = occupiedRows == 0
            ? 0.0
            : occupiedRows * cell + (occupiedRows - 1) * gutter;
        final height = referenceHeight * scale;

        // The lifted tile is drawn last, above the others. Only when every
        // placement is keyed: moving a keyed child past unkeyed ones would
        // rebuild the unkeyed ones' state.
        final raised = lifted != null &&
                widget.placements.every((placement) => placement.key != null)
            ? lifted
            : null;
        final ordered = raised == null
            ? widget.placements
            : <WpTilePlacement>[
                for (final placement in widget.placements)
                  if (placement.key != raised) placement,
                for (final placement in widget.placements)
                  if (placement.key == raised) placement,
              ];
        final grid = SizedBox(
          width: width,
          height: height,
          child: Stack(
            clipBehavior: widget.clipBehavior,
            children: <Widget>[
              for (final placement in ordered)
                _positioned(
                  placement,
                  scale: scale,
                  editing: editing,
                  lifted: lifted,
                  reduceMotion: reduceMotion,
                ),
            ],
          ),
        );
        if (!widget.scrollable) return grid;
        return SingleChildScrollView(
          controller: widget.controller,
          physics: widget.physics,
          child: grid,
        );
      },
    );
  }

  Widget _positioned(
    WpTilePlacement placement, {
    required double scale,
    required bool editing,
    required LocalKey? lifted,
    required bool reduceMotion,
  }) {
    final key = placement.key;
    final rect = (key == null ? null : _motions[key]?.current) ??
        _CellRect.of(placement);
    final cell = widget.referenceCellSize;
    final gutter = widget.referenceGutter;
    final tileScale = !editing || key == null
        ? 1.0
        : key == lifted
            ? WpLiveTileMotion.editLiftedScale.value
            : WpLiveTileMotion.editRecededScale.value;
    final tileOpacity = editing && key != null && key != lifted
        ? WpLiveTileMotion.editRecededOpacity.value
        : 1.0;
    final liftDuration =
        reduceMotion ? Duration.zero : WpLiveTileMotion.editLiftDuration.value;
    final dragged = key != null && key == _pointerTile && _armed;
    final grabs = editing && key != null;
    // Every placement gets the same wrappers in and out of edit mode, so
    // tiles keep their state.
    return Positioned(
      key: key,
      left: (widget.referenceHorizontalMargin + rect.column * (cell + gutter)) *
          scale,
      top: rect.row * (cell + gutter) * scale,
      width: (rect.columnSpan * cell + (rect.columnSpan - 1) * gutter) * scale,
      height: (rect.rowSpan * cell + (rect.rowSpan - 1) * gutter) * scale,
      child: Listener(
        // While editing, the tile ignores pointers, so the grid's wrappers
        // must be hit on their own.
        behavior: grabs ? HitTestBehavior.opaque : HitTestBehavior.deferToChild,
        onPointerDown: key == null ? null : (event) => _pointerDown(key, event),
        onPointerMove: key == null ? null : _pointerMove,
        onPointerUp: key == null ? null : _pointerUp,
        onPointerCancel: key == null ? null : _pointerCancel,
        child: GestureDetector(
          behavior:
              grabs ? HitTestBehavior.opaque : HitTestBehavior.deferToChild,
          // In edit mode the grid owns the hold; it also wins the gesture
          // arena against Start's scrolling, so the tile can be dragged.
          onLongPressStart: grabs
              ? (details) {
                  _edit!.enter(key);
                  if (_pointerTile == key) _arm(details.globalPosition);
                }
              : null,
          child: IgnorePointer(
            ignoring: grabs,
            child: Transform.translate(
              offset: dragged ? _dragOffset : Offset.zero,
              child: AnimatedScale(
                scale: tileScale,
                duration: liftDuration,
                // At 1.0 (always, outside edit mode) this adds no layer.
                child: AnimatedOpacity(
                  opacity: tileOpacity,
                  duration: liftDuration,
                  child: placement.child,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  bool _debugValidatePlacements() {
    final occupied = <int>{};
    final columns = widget.columns;
    for (final placement in widget.placements) {
      assert(
        placement.column + placement.columnSpan <= columns,
        'Tile at row ${placement.row}, column ${placement.column} extends '
        'beyond the $columns-column grid.',
      );
      for (var row = placement.row;
          row < placement.row + placement.rowSpan;
          row++) {
        for (var column = placement.column;
            column < placement.column + placement.columnSpan;
            column++) {
          final cell = row * columns + column;
          assert(
            occupied.add(cell),
            'Tile placements overlap at row $row, column $column.',
          );
        }
      }
    }
    return true;
  }
}
