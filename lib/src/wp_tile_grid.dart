import 'dart:math' as math;

import 'package:flutter/gestures.dart' show kTouchSlop;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart' show Ticker;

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
/// `editPlacementCurve` (fitted from a native row collapse and three drops).
/// A tile whose span changes in place (a resize) moves faster, over
/// `editResizeDuration` (fitted from four native resizes). New keys appear in
/// place (S0 reports no tile-specific arrival after a pin; not verified),
/// removed keys disappear, and unkeyed placements never move. With reduced
/// motion, tiles jump. At rest the layout is exactly the static one.
///
/// **Edit mode (#132).** Below a `WpStartEditScope`, while its controller is
/// editing (all values fitted from WP8.1 emulator trials, study
/// `start-screen-interactions-02`; see `WpLiveTileMotion`):
/// - every tile position, the lifted tile's included, scales by
///   `editPlaneScale` (0.9) about `editPlanePivot`, the centre of the nearest
///   scroll viewport (or of the grid when there is none), over
///   `editLiftDuration`. That the pivot follows the viewport when Start is
///   scrolled is an assumption: every trial is at scroll offset 0;
/// - the lifted tile ([WpStartEditController.selected]) is drawn above the
///   others (only when every placement is keyed, since reordering would
///   lose unkeyed tiles' state), stays at `editLiftedScale` (1.0) and plays
///   `editLiftPop` after entry. The other tiles, unkeyed ones included,
///   recede to `editRecededScale` (0.833) and `editRecededOpacity` (0.6);
/// - receded keyed tiles float: each oscillates along one line
///   (`editFloatAmplitude`, `editFloatPeriod`) at a phase derived from its
///   key. The float runs for as long as edit mode does, so
///   `WidgetTester.pumpAndSettle` doesn't settle in edit mode; it is off
///   with reduced motion;
/// - tiles don't receive pointer events, so taps don't launch; the edit
///   affordances of `WpTile` (unpin and resize) still work;
/// - a tap (released within the touch slop, before the hold) on another
///   tile lifts it: WP8.1 behaviour, but no capture shows it yet. A tap on
///   the lifted tile, or on empty grid space, leaves edit mode: provisional,
///   not captured either;
/// - a hold on a tile lifts it, and moving while still holding drags it;
/// - outside edit mode, when a hold on a tile makes the caller call
///   `WpStartEditController.enter` for it (from `WpTile.onLongPress`),
///   moving while still holding drags it: hold-then-drag in one gesture (S5);
/// - a tile is hit where it is drawn, not where its slot is; near the
///   grid's edges a lifted tile drawn past the grid is not hit there;
/// - the dragged tile follows the finger one to one (as natively); a drag
///   starts once the pointer moves beyond the touch slop; on release, the
///   tile's nearest cell, clamped into the grid (`wpStartReflow` throws for a
///   move outside it), goes to `WpStartEditScope.onChange` as a
///   `WpStartMove` unless it is the tile's own cell, and the tile settles
///   into its placement.
///
/// Keyed tiles keep their state through edit mode and moves, so live tiles
/// keep animating (S5). Other tiles move only when the caller applies the
/// drop, which matches `live_reorder_phone_to_people_r01`-`r03`: there the
/// displaced tile started moving within one frame after release. Those
/// trials held over the target for only about 75 ms, so whether a longer
/// hover makes room before release is unobserved, and it isn't implemented.
/// Neither is the drag's auto-scroll at the edges, which no capture shows
/// yet (#127).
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

  // Edit mode: [_lift] runs 0 -> 1 on entry and back on exit; [_select]
  // runs 0 -> 1 when the lifted tile changes from [_liftedBefore] to
  // [_lifted]; [_pop] plays editLiftPop after entry; [_floatTime] is the
  // time since entry, for the float.
  // Created in initState, not lazily: a lazy controller first touched in
  // dispose (when a build assert fired before any use) would create its
  // ticker in an unmounted state.
  late final AnimationController _lift;
  late final AnimationController _select;
  late final AnimationController _pop;
  final ValueNotifier<Duration> _floatTime = ValueNotifier(Duration.zero);
  late final Listenable _tileMotion;

  @override
  void initState() {
    super.initState();
    _lift = AnimationController(
      vsync: this,
      duration: WpLiveTileMotion.editLiftDuration.value,
    )..addStatusListener(_liftStatus);
    _select = AnimationController(
      vsync: this,
      duration: WpLiveTileMotion.editLiftDuration.value,
      value: 1,
    );
    _pop = AnimationController(
      vsync: this,
      duration:
          Duration(milliseconds: WpLiveTileMotion.editLiftPop.value.last.$1),
      value: 1,
    );
    _tileMotion = Listenable.merge([_lift, _select, _pop, _floatTime]);
  }
  Ticker? _floatTicker;
  bool _editing = false;
  LocalKey? _lifted;
  LocalKey? _liftedBefore;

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
    _syncEdit();
    if (_reduceMotion) _stopFloat();
  }

  /// Follows the controller's editing state and lifted tile.
  void _syncEdit() {
    final edit = _edit;
    final editing = edit?.isEditing ?? false;
    final lifted = editing ? edit!.selected : null;
    final jump = _reduceMotion;
    if (editing != _editing) {
      _editing = editing;
      if (editing) {
        _liftedBefore = null;
        _lifted = lifted;
        _select.value = 1;
        if (jump) {
          _lift.value = 1;
          _pop.value = 1;
        } else {
          _lift.forward();
          _pop.forward(from: 0);
          _startFloat();
        }
      } else {
        _pop.value = 1;
        jump ? _lift.value = 0 : _lift.reverse();
      }
    } else if (editing && lifted != _lifted) {
      _liftedBefore = _lifted;
      _lifted = lifted;
      jump ? _select.value = 1 : _select.forward(from: 0);
    }
  }

  void _liftStatus(AnimationStatus status) {
    if (status == AnimationStatus.dismissed) _stopFloat();
  }

  void _startFloat() {
    final ticker =
        _floatTicker ??= createTicker((elapsed) => _floatTime.value = elapsed);
    if (!ticker.isActive) ticker.start();
  }

  void _stopFloat() {
    _floatTicker?.stop();
    _floatTime.value = Duration.zero;
  }

  /// The edit-mode progress, eased: 0 at rest, 1 in edit mode.
  double get _editProgress =>
      WpLiveTileMotion.editLiftCurve.value.transform(_lift.value);

  /// How much the whole grid is scaled about the pivot.
  double get _planeScale =>
      1 - _editProgress * (1 - WpLiveTileMotion.editPlaneScale.value);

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
      final before = old[key];
      final from = motion?.current ?? before;
      if (from == null || (motion == null && from == target)) continue;
      if (motion != null && motion.to == target) continue;
      // A resize keeps the top-left cell and changes the span.
      final resize = before != null &&
          before.row == target.row &&
          before.column == target.column &&
          (before.rowSpan != target.rowSpan ||
              before.columnSpan != target.columnSpan);
      _moveTo(
        key,
        from,
        target,
        duration: resize
            ? WpLiveTileMotion.editResizeDuration.value
            : WpLiveTileMotion.editPlacementDuration.value,
      );
    }
    for (final key in _motions.keys.toList()) {
      if (!keys.contains(key)) _motions.remove(key)!.controller.dispose();
    }
  }

  /// Moves [key]'s tile from [from] to [to], or settles it when motion is
  /// reduced.
  void _moveTo(
    LocalKey key,
    _CellRect from,
    _CellRect to, {
    Duration? duration,
  }) {
    duration ??= WpLiveTileMotion.editPlacementDuration.value;
    if (_reduceMotion || from == to) {
      _motions.remove(key)?.controller.dispose();
      return;
    }
    final motion = _motions[key];
    if (motion != null) {
      motion
        ..from = from
        ..to = to;
      motion.controller
        ..duration = duration
        ..forward(from: 0);
      return;
    }
    final controller = AnimationController(vsync: this, duration: duration);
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
    _floatTicker?.dispose();
    _lift.dispose();
    _select.dispose();
    _pop.dispose();
    _floatTime.dispose();
    super.dispose();
  }

  // --- drag ---------------------------------------------------------------

  /// Arms a drag when the caller lifts the tile under a held pointer: the
  /// hold-then-drag path outside edit mode.
  void _editChanged() {
    _syncEdit();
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
    // The tile followed the finger on screen; in the scaled grid that is
    // the offset divided by the grid's scale.
    final pitch = _pitch * _planeScale;
    final dropped =
        rest.translate(_dragOffset.dy / pitch, _dragOffset.dx / pitch);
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
        final stack = Stack(
          clipBehavior: widget.clipBehavior,
          children: <Widget>[
            // Empty grid space, behind the tiles. Always present so that
            // unkeyed tiles keep their index.
            Positioned.fill(
              child: GestureDetector(
                behavior: editing
                    ? HitTestBehavior.opaque
                    : HitTestBehavior.deferToChild,
                onTap: editing ? _tapEmpty : null,
              ),
            ),
            for (final placement in ordered)
              _positioned(
                placement,
                scale: scale,
                editing: editing,
              ),
          ],
        );
        final grid = SizedBox(
          width: width,
          height: height,
          // Below any scroll view of the grid's own, so the plane can follow
          // its viewport.
          child: Builder(
            builder: (context) => AnimatedBuilder(
              animation: _lift,
              builder: (context, child) => _EditPlane(
                scale: _planeScale,
                pivot: WpLiveTileMotion.editPlanePivot.value,
                position: Scrollable.maybeOf(context)?.position,
                child: child!,
              ),
              child: stack,
            ),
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
  }) {
    final key = placement.key;
    final rect = (key == null ? null : _motions[key]?.current) ??
        _CellRect.of(placement);
    final cell = widget.referenceCellSize;
    final gutter = widget.referenceGutter;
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
      // The tile's own transform wraps the grid's pointer handling, so a
      // tile is hit where it is drawn, not where its slot is.
      child: AnimatedBuilder(
        animation: _tileMotion,
        builder: (context, child) =>
            _tileTransform(key, dragged: dragged, scale: scale, child: child!),
        child: Listener(
          // While editing, the tile ignores pointers, so the grid's wrappers
          // must be hit on their own.
          behavior:
              grabs ? HitTestBehavior.opaque : HitTestBehavior.deferToChild,
          onPointerDown:
              key == null ? null : (event) => _pointerDown(key, event),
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
            onTap: grabs ? () => _tapTile(key) : null,
            child: IgnorePointer(
              ignoring: grabs,
              child: placement.child,
            ),
          ),
        ),
      ),
    );
  }

  /// A tap in edit mode (released within the touch slop, before the hold):
  /// on another tile it lifts that tile; on the lifted tile it leaves edit
  /// mode (provisional: not captured).
  void _tapTile(LocalKey key) {
    final edit = _edit;
    if (edit == null || !edit.isEditing || edit.dragging != null) return;
    if (edit.selected == key) {
      edit.exit();
    } else {
      edit.select(key);
    }
  }

  /// A tap on empty grid space in edit mode leaves it (provisional: not
  /// captured).
  void _tapEmpty() {
    final edit = _edit;
    if (edit == null || !edit.isEditing || edit.dragging != null) return;
    edit.exit();
  }

  /// The tile's own scale, offset and opacity in edit mode. At rest it is
  /// the identity, which adds no layer.
  Widget _tileTransform(
    LocalKey? key, {
    required bool dragged,
    required double scale,
    required Widget child,
  }) {
    final progress = _editProgress;
    final plane = _planeScale;
    final select =
        WpLiveTileMotion.editLiftCurve.value.transform(_select.value);
    final lifted = key == null
        ? 0.0
        : key == _lifted
            ? select
            : key == _liftedBefore
                ? 1 - select
                : 0.0;
    final recede = progress * (1 - lifted);
    final size = 1 - recede * (1 - WpLiveTileMotion.editRecededScale.value);
    final opacity =
        1 - recede * (1 - WpLiveTileMotion.editRecededOpacity.value);
    final pop = key != null && key == _lifted ? _popScale(_pop.value) : 1.0;
    var offset = dragged ? _dragOffset : Offset.zero;
    if (key != null && recede > 0 && _floatTime.value > Duration.zero) {
      offset += _floatOffset(key, _floatTime.value) * (scale * recede);
    }
    // Inside the scaled grid: divide by its scale to get screen units.
    final tileScale = size * pop / plane;
    offset = offset / plane;
    final transform = Matrix4.diagonal3Values(tileScale, tileScale, 1)
      ..setTranslationRaw(offset.dx, offset.dy, 0);
    return _TileOpacity(
      opacity: opacity,
      child: Transform(
        transform: transform,
        alignment: Alignment.center,
        child: child,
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

/// The lifted tile's [WpLiveTileMotion.editLiftPop] scale at [progress]
/// (0 to 1) of its keyframes, interpolated linearly.
double _popScale(double progress) {
  final frames = WpLiveTileMotion.editLiftPop.value;
  final ms = progress * frames.last.$1;
  for (var i = 1; i < frames.length; i++) {
    final (t1, s1) = frames[i];
    if (ms <= t1) {
      final (t0, s0) = frames[i - 1];
      return s0 + (s1 - s0) * ((ms - t0) / (t1 - t0));
    }
  }
  return frames.last.$2;
}

/// A receded tile's float offset in reference pixels at [time] since edit
/// mode began: a sine along one line, at a phase derived from [key] (the
/// per-tile phase is not fitted). The phase is FNV-1a of the key's
/// description, so it is the same from run to run for value keys
/// (`ValueKey`), not for keys whose description includes an identity hash
/// (`ObjectKey`, `UniqueKey`).
Offset _floatOffset(LocalKey key, Duration time) {
  var hash = 0x811c9dc5;
  for (final unit in key.toString().codeUnits) {
    hash = ((hash ^ unit) * 0x01000193) & 0xffffffff;
  }
  final phase = hash / 0x100000000 * 2 * math.pi;
  final period = WpLiveTileMotion.editFloatPeriod.value.inMicroseconds;
  final wave = math.sin(2 * math.pi * time.inMicroseconds / period + phase);
  final (ax, ay) = WpLiveTileMotion.editFloatAmplitude.value;
  return Offset(ax * wave, ay * wave);
}

/// Scales the grid by [scale] about [pivot], a fraction of the nearest
/// scroll viewport (or of the grid when there is none). At 1 it paints its
/// child directly.
class _EditPlane extends SingleChildRenderObjectWidget {
  const _EditPlane({
    required this.scale,
    required this.pivot,
    required this.position,
    required super.child,
  });

  final double scale;
  final (double, double) pivot;
  final ScrollPosition? position;

  @override
  _RenderEditPlane createRenderObject(BuildContext context) =>
      _RenderEditPlane(scale, pivot, position);

  @override
  void updateRenderObject(BuildContext context, _RenderEditPlane renderObject) {
    renderObject
      ..scale = scale
      ..pivot = pivot
      ..position = position;
  }
}

class _RenderEditPlane extends RenderProxyBox {
  _RenderEditPlane(this._scale, this._pivot, this._position);

  double _scale;
  set scale(double value) {
    if (value == _scale) return;
    _scale = value;
    markNeedsPaint();
  }

  (double, double) _pivot;
  set pivot((double, double) value) {
    if (value == _pivot) return;
    _pivot = value;
    markNeedsPaint();
  }

  // Scrolling moves the viewport's centre over the grid.
  ScrollPosition? _position;
  set position(ScrollPosition? value) {
    if (value == _position) return;
    if (attached) {
      _position?.removeListener(_scrolled);
      value?.addListener(_scrolled);
    }
    _position = value;
    markNeedsPaint();
  }

  void _scrolled() {
    if (_scale != 1) markNeedsPaint();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _position?.addListener(_scrolled);
  }

  @override
  void detach() {
    _position?.removeListener(_scrolled);
    super.detach();
  }

  Offset get _pivotOffset {
    final Object? viewport = RenderAbstractViewport.maybeOf(this);
    if (viewport is RenderBox && viewport.hasSize) {
      final inverse = Matrix4.tryInvert(getTransformTo(viewport));
      if (inverse != null) {
        return MatrixUtils.transformPoint(
          inverse,
          Offset(viewport.size.width * _pivot.$1,
              viewport.size.height * _pivot.$2),
        );
      }
    }
    return Offset(size.width * _pivot.$1, size.height * _pivot.$2);
  }

  Matrix4? get _transform {
    if (_scale == 1) return null;
    final pivot = _pivotOffset;
    return Matrix4.diagonal3Values(_scale, _scale, 1)
      ..setTranslationRaw(pivot.dx * (1 - _scale), pivot.dy * (1 - _scale), 0);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final transform = _transform;
    if (transform == null || child == null) {
      layer = null;
      super.paint(context, offset);
      return;
    }
    layer = context.pushTransform(
      needsCompositing,
      offset,
      transform,
      super.paint,
      oldLayer: layer is TransformLayer ? layer as TransformLayer? : null,
    );
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    final transform = _transform;
    if (transform == null) {
      return super.hitTestChildren(result, position: position);
    }
    return result.addWithPaintTransform(
      transform: transform,
      position: position,
      hitTest: (result, position) =>
          super.hitTestChildren(result, position: position),
    );
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    final plane = _transform;
    if (plane != null) transform.multiply(plane);
  }
}

/// Like [Opacity], but at full opacity it paints its child directly, with no
/// layer; [RenderOpacity] always composites.
class _TileOpacity extends SingleChildRenderObjectWidget {
  const _TileOpacity({required this.opacity, required super.child});

  final double opacity;

  @override
  _RenderTileOpacity createRenderObject(BuildContext context) =>
      _RenderTileOpacity(opacity);

  @override
  void updateRenderObject(
      BuildContext context, _RenderTileOpacity renderObject) {
    renderObject.opacity = opacity;
  }
}

class _RenderTileOpacity extends RenderProxyBox {
  _RenderTileOpacity(this._opacity);

  double _opacity;
  double get opacity => _opacity;
  set opacity(double value) {
    if (value == _opacity) return;
    final composited = _opacity < 1;
    _opacity = value;
    if (composited != (value < 1)) markNeedsCompositingBitsUpdate();
    markNeedsPaint();
  }

  @override
  bool get alwaysNeedsCompositing => child != null && _opacity < 1;

  // No bounds check of its own: the transform below decides where the tile
  // is hit (it may be drawn larger than its slot).
  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) =>
      hitTestChildren(result, position: position);

  @override
  void paint(PaintingContext context, Offset offset) {
    if (child == null) return;
    if (_opacity >= 1) {
      layer = null;
      context.paintChild(child!, offset);
      return;
    }
    layer = context.pushOpacity(
      offset,
      Color.getAlphaFromOpacity(_opacity),
      super.paint,
      oldLayer: layer as OpacityLayer?,
    );
  }
}
