import 'dart:async' show Timer;
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart' show Ticker;

import 'live_tile/motion_constants.dart';
import 'live_tile/tile_size.dart';
import 'start_edit/edit_scope.dart';
import 'start_edit/reflow.dart';
import 'wp_tile_grid_scale.dart';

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
///   `editLiftDuration` on entry and `editExitDuration` (360 ms, eased out
///   too) on exit, the receded tiles' opacity and the lifted tile's own
///   scale faster (`editExitFadeDuration`, 220 ms); the float stops as the
///   exit starts; a change of lifted tile takes `editSelectDuration`
///   (190 ms). That the pivot follows the viewport when Start is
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
///   tile lifts it, and never launches it. A tap on the lifted tile, on
///   empty grid space, or anywhere the grid isn't hit (the page's margins
///   outside the scaled plane, below the last row), and Back, leave edit
///   mode (`tap_other_tile`, `tap_lifted_tile`, `tap_empty_start`,
///   `tap_outside_grid`, `back_in_edit`, 3 trials each). Back doesn't pop
///   the route while editing. A tap outside the grid that lands on another
///   control also leaves edit mode (an assumption: Start's page has no
///   other control);
/// - a hold on a tile lifts it, and moving while still holding drags it;
/// - a new touch on the lifted tile drags it at once, without a hold
///   (`dwell_reorder_phone_to_people_r01` frame 8, the first move, already
///   shows it following the finger; every drag trial starts this way). Past
///   the touch slop the drag wins over Start's scrolling; a tap on it still
///   leaves edit mode. On other tiles a drag without a hold scrolls Start;
/// - the dragged tile is drawn at `editDraggedOpacity` (0.85) from the
///   drag's start to release, a step each way (r01 frames 8 and 57);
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
/// keep animating (S5).
///
/// **Making room during a drag.** While a dragged tile hovers, the other
/// tiles move, before release, to the layout `wpStartReflow` gives for
/// moving it to the cell a drop would choose (WP8.1 emulator trials,
/// `start-screen-interactions-02`):
/// - a tile hovers once the finger stays within `editMakeRoomHoverSlop` (10
///   reference px) of one point for `editMakeRoomHoverDelay` (150 ms); while
///   it stays there, each move shows its new target at once. Held still over
///   a tile (`dwell_reorder_phone_to_people_r01`-`r04`), the other tile
///   started 122-174 ms after the finger stopped; dragged at about 150 px/s
///   nothing moved, and at about 55 px/s (`slow_drag_across_tiles_r01`)
///   tiles moved as the target changed, the finger still moving. The speed
///   threshold between those two (about 67 px/s here) is chosen, not
///   fitted;
/// - the tiles move over `editMakeRoomDuration` (360 ms, fitted from the four
///   dwell trials) and move back when the target returns to the tile's own
///   cell, or when the drag ends without the caller applying the drop. A
///   caller that applies the drop finds them already in place. A quick drop
///   (`live_reorder_phone_to_people_r01`-`r03`, about 75 ms over the target)
///   makes no room first: the others move after release, as natively;
/// - over empty cells nothing makes room: rows such a move empties are
///   removed only after release, when the caller applies the drop
///   (`restore_store_up_r01`-`r03`: nothing moved while Store hovered; the
///   row went from release on, fitting `editPlacementCurve`);
/// - only when every placement is keyed and has a Start tile size.
///
/// Where the drop lands lower than the target (below a tile the target
/// straddles, or when a tile moves up out of the grid's top; see
/// `wpStartReflow` on moving up), the others are drawn that many rows
/// higher, so the gap stays under the finger: Start looked scrolled by a row
/// or two in `dwell_visit_row3_r01`, `drop_phone_on_people_up_r01` and
/// `dwell_calendar_over_phone_r01`-`r03`, and the upward trials
/// (`edit_interactions_up-visit-*`) fit this with no separate scroll; the
/// frames can't tell the two apart. Not reproduced: the drag's auto-scroll
/// at the edges, which no capture shows yet (#127).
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
  // [_lifted]; [_pop] plays [_popFrames]: editLiftPop after entry,
  // editSelectPop after a change of lifted tile; [_floatTime] is the
  // time since entry, for the float.
  // Created in initState, not lazily: a lazy controller first touched in
  // dispose (when a build assert fired before any use) would create its
  // ticker in an unmounted state.
  late final AnimationController _lift;
  // _lift eased out both ways: leaving edit mode starts fast too.
  late final CurvedAnimation _liftEased;
  // Like _lift, but leaving edit mode takes editExitFadeDuration: the
  // receded tiles' opacity and the lifted tile's own scale.
  late final AnimationController _fade;
  late final CurvedAnimation _fadeEased;
  late final AnimationController _select;
  late final AnimationController _pop;
  List<(int, double)> _popFrames = WpLiveTileMotion.editLiftPop.value;
  final ValueNotifier<Duration> _floatTime = ValueNotifier(Duration.zero);
  late final Listenable _tileMotion;

  @override
  void initState() {
    super.initState();
    _lift = AnimationController(
      vsync: this,
      duration: WpLiveTileMotion.editLiftDuration.value,
      reverseDuration: WpLiveTileMotion.editExitDuration.value,
    )..addStatusListener(_liftStatus);
    final curve = WpLiveTileMotion.editLiftCurve.value;
    _liftEased = CurvedAnimation(
      parent: _lift,
      curve: curve,
      reverseCurve: curve.flipped,
    );
    _fade = AnimationController(
      vsync: this,
      duration: WpLiveTileMotion.editLiftDuration.value,
      reverseDuration: WpLiveTileMotion.editExitFadeDuration.value,
    );
    _fadeEased = CurvedAnimation(
      parent: _fade,
      curve: curve,
      reverseCurve: curve.flipped,
    );
    _select = AnimationController(
      vsync: this,
      duration: WpLiveTileMotion.editSelectDuration.value,
      value: 1,
    );
    _pop = AnimationController(
      vsync: this,
      duration:
          Duration(milliseconds: WpLiveTileMotion.editLiftPop.value.last.$1),
      value: 1,
    );
    _tileMotion = Listenable.merge([_lift, _fade, _select, _pop, _floatTime]);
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
  double _scale = 1; // Logical pixels per reference pixel.

  // Make room: while a dragged tile hovers, the other keyed tiles show the
  // layout its target cell would give ([_preview], by key, for tiles away
  // from their placement), computed from widget.placements.
  final Map<LocalKey, _CellRect> _preview = {};
  ({int row, int column})? _previewTarget;
  Timer? _hoverTimer;
  Offset _hoverAnchor = Offset.zero;
  bool _hovering = false;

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
    _routeOutside(editing);
    if (editing != _editing) {
      _editing = editing;
      if (editing) {
        _liftedBefore = null;
        _lifted = lifted;
        _select.value = 1;
        if (jump) {
          _lift.value = 1;
          _fade.value = 1;
          _pop.value = 1;
        } else {
          _lift.forward();
          _fade.forward();
          _playPop(WpLiveTileMotion.editLiftPop.value);
          _startFloat();
        }
      } else {
        _pop.value = 1;
        // The float stops at once (exit_* r01-r03: the receded tiles are
        // back on their places a frame or two before the scale moves).
        _stopFloat();
        if (jump) {
          _lift.value = 0;
          _fade.value = 0;
        } else {
          _lift.reverse();
          _fade.reverse();
        }
      }
    } else if (editing && lifted != _lifted) {
      _liftedBefore = _lifted;
      _lifted = lifted;
      if (jump) {
        _select.value = 1;
      } else {
        _select.forward(from: 0);
        if (lifted != null) _playPop(WpLiveTileMotion.editSelectPop.value);
      }
    }
  }

  void _playPop(List<(int, double)> frames) {
    _popFrames = frames;
    _pop.duration = Duration(milliseconds: frames.last.$1);
    _pop.forward(from: 0);
  }

  // A tap outside the grid in edit mode, seen through a global pointer
  // route: a down the plane didn't see ([_planeDowns], recorded by a
  // Listener on it, which runs before global routes).
  bool _routed = false;
  final Set<int> _planeDowns = {};
  int? _outsidePointer;
  Offset _outsideDown = Offset.zero;

  void _routeOutside(bool on) {
    if (on == _routed) return;
    _routed = on;
    _outsidePointer = null;
    _planeDowns.clear();
    final router = GestureBinding.instance.pointerRouter;
    on
        ? router.addGlobalRoute(_outsideEvent)
        : router.removeGlobalRoute(_outsideEvent);
  }

  /// A tap (released within the touch slop) that went down outside the
  /// grid's scaled plane, the page's margins and a scroll view's space below
  /// the last row included, leaves edit mode (`tap_outside_grid_r01`-`r03`).
  /// Inside the plane, tiles and empty grid space handle their own taps.
  void _outsideEvent(PointerEvent event) {
    if (event is PointerDownEvent) {
      if (_planeDowns.remove(event.pointer)) return;
      if (_outsidePointer != null) return;
      _outsidePointer = event.pointer;
      _outsideDown = event.position;
    } else if (event.pointer == _outsidePointer) {
      if (event is PointerMoveEvent) {
        if ((event.position - _outsideDown).distance > kTouchSlop) {
          _outsidePointer = null;
        }
      } else if (event is PointerUpEvent) {
        _outsidePointer = null;
        final edit = _edit;
        if (edit != null && edit.isEditing && edit.dragging == null) {
          edit.exit();
        }
      } else if (event is PointerCancelEvent) {
        _outsidePointer = null;
      }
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
  double get _editProgress => _liftEased.value;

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
    final dragging = _armed && _edit?.dragging != null;
    for (final placement in widget.placements) {
      final key = placement.key;
      if (key == null) continue;
      keys.add(key);
      final target = _CellRect.of(placement);
      final motion = _motions[key];
      final before = old[key];
      // While a drag is still previewing, an unchanged tile keeps its
      // preview; it is recomputed below.
      if (dragging && before == target && _preview.containsKey(key)) {
        continue;
      }
      final from = motion?.current ?? _preview[key] ?? before;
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
    if (dragging) {
      _previewTarget = null;
      if (_hovering) _updatePreview(rebuild: false);
    } else {
      _preview.clear();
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
    _routeOutside(false);
    _edit?.removeListener(_editChanged);
    for (final motion in _motions.values) {
      motion.controller.dispose();
    }
    _hoverTimer?.cancel();
    _floatTicker?.dispose();
    _fadeEased.dispose();
    _fade.dispose();
    _liftEased.dispose();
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
    // The lifted tile drags without a new hold, as natively.
    final edit = _edit;
    if (edit != null &&
        edit.isEditing &&
        edit.selected == key &&
        edit.dragging == null) {
      _arm(event.position);
    }
  }

  void _pointerMove(PointerMoveEvent event) {
    if (event.pointer != _pointer) return;
    _pointerPosition = event.position;
    final edit = _edit;
    if (!_armed || edit == null || !edit.isEditing) return;
    if (edit.dragging == null) {
      if ((event.position - _dragOrigin).distance <= kTouchSlop) return;
      edit.beginDrag();
      _restartHover(event.position);
    }
    setState(() => _dragOffset = event.position - _dragOrigin);
    _hover(event.position);
  }

  // --- make room ----------------------------------------------------------

  /// Tracks the hover: a move further than editMakeRoomHoverSlop from the
  /// anchor restarts the wait; while hovering, every move shows its target.
  void _hover(Offset position) {
    final slop = WpLiveTileMotion.editMakeRoomHoverSlop.value * _scale;
    if ((position - _hoverAnchor).distance > slop) {
      _restartHover(position);
    } else if (_hovering) {
      _updatePreview();
    }
  }

  void _restartHover(Offset position) {
    _hoverAnchor = position;
    _hovering = false;
    _hoverTimer?.cancel();
    _hoverTimer = Timer(WpLiveTileMotion.editMakeRoomHoverDelay.value, () {
      _hoverTimer = null;
      _hovering = true;
      _updatePreview();
    });
  }

  /// The cell a drop now would move the dragged tile to, clamped into the
  /// grid (wpStartReflow throws for a move outside it). The same for the
  /// preview and the drop.
  ({int row, int column})? _dragTarget(LocalKey key) {
    final placement = _placementOf(key);
    if (placement == null || _pitch == 0) return null;
    final rest = _motions[key]?.current ?? _CellRect.of(placement);
    // The tile followed the finger on screen; in the scaled grid that is
    // the offset divided by the grid's scale.
    final pitch = _pitch * _planeScale;
    final dropped =
        rest.translate(_dragOffset.dy / pitch, _dragOffset.dx / pitch);
    return (
      row: math.max(0, dropped.row.round()),
      column: math.min(
        math.max(0, dropped.column.round()),
        math.max(0, widget.columns - placement.columnSpan),
      ),
    );
  }

  /// The placements as Start slots, or null when one is unkeyed or not a
  /// Start tile size: then nothing makes room.
  List<WpStartSlot>? _slots() {
    final slots = <WpStartSlot>[];
    for (final placement in widget.placements) {
      final key = placement.key;
      if (key == null) return null;
      WpTileSize? size;
      for (final candidate in WpTileSize.values) {
        if (candidate.rowSpan == placement.rowSpan &&
            candidate.columnSpan == placement.columnSpan) {
          size = candidate;
        }
      }
      if (size == null) return null;
      slots.add(WpStartSlot(
        key: key,
        row: placement.row,
        column: placement.column,
        size: size,
      ));
    }
    return slots;
  }

  /// Moves the other tiles to the layout of the current target (from
  /// widget.placements), or back when the target is the tile's own cell.
  void _updatePreview({bool rebuild = true}) {
    final edit = _edit;
    final key = _pointerTile;
    if (edit == null || key == null || !_armed || edit.dragging != key) {
      return;
    }
    final target = _dragTarget(key);
    if (target == null || target == _previewTarget) return;
    _previewTarget = target;
    final placement = _placementOf(key)!;
    final next = <LocalKey, _CellRect>{};
    final slots = _slots();
    if (slots != null &&
        (target.row != placement.row || target.column != placement.column) &&
        _overlapsAnother(slots, key, target)) {
      try {
        final change = WpStartMove(key, row: target.row, column: target.column);
        final result =
            wpStartMovePreview(slots, change, columns: widget.columns);
        // Where the drop lands lower than the target (below a tile it
        // straddles, or under a tile moved up out of the grid's top), the
        // others are drawn that many rows higher: the gap stays under the
        // finger (edit_interactions_up-visit-*).
        final landed = result.firstWhere((slot) => slot.key == key).row;
        final offset = target.row - landed;
        for (final slot in result) {
          final rect = _CellRect(
            (slot.row + offset).toDouble(),
            slot.column.toDouble(),
            slot.size.rowSpan.toDouble(),
            slot.size.columnSpan.toDouble(),
          );
          final other = _placementOf(slot.key);
          if (slot.key != key && other != null && rect != _CellRect.of(other)) {
            next[slot.key] = rect;
          }
        }
      } on ArgumentError {
        // Placements that aren't a valid Start: no preview.
      }
    }
    _showPreview(next, except: key, rebuild: rebuild);
  }

  /// Whether [key], moved to [target], would cover another tile. Onto empty
  /// cells nothing makes room: the rows such a move empties are removed only
  /// after release (`restore_store_up_r01`-`r03`), so the preview shows none
  /// of wpStartReflow's result.
  static bool _overlapsAnother(
    List<WpStartSlot> slots,
    LocalKey key,
    ({int row, int column}) target,
  ) {
    final moving = slots.firstWhere((slot) => slot.key == key);
    final bottom = target.row + moving.size.rowSpan;
    final right = target.column + moving.size.columnSpan;
    return slots.any((slot) =>
        slot.key != key &&
        slot.row < bottom &&
        target.row < slot.row + slot.size.rowSpan &&
        slot.column < right &&
        target.column < slot.column + slot.size.columnSpan);
  }

  /// Moves every keyed tile but [except] to its rect in [next], or to its
  /// placement, over editMakeRoomDuration.
  void _showPreview(
    Map<LocalKey, _CellRect> next, {
    LocalKey? except,
    bool rebuild = true,
  }) {
    var changed = false;
    for (final placement in widget.placements) {
      final key = placement.key;
      if (key == null || key == except) continue;
      final to = next[key] ?? _CellRect.of(placement);
      final motion = _motions[key];
      final shown = motion?.current ?? _preview[key] ?? _CellRect.of(placement);
      if ((motion?.to ?? shown) == to) continue;
      _moveTo(key, shown, to,
          duration: WpLiveTileMotion.editMakeRoomDuration.value);
      changed = true;
    }
    _preview
      ..clear()
      ..addAll(next);
    if (changed && rebuild && mounted) setState(() {});
  }

  /// Ends the hover; tiles that made room go back to their placements (a
  /// caller that applies the drop retargets them from there).
  void _endPreview({bool rebuild = true}) {
    _hoverTimer?.cancel();
    _hoverTimer = null;
    _hovering = false;
    _previewTarget = null;
    if (_preview.isNotEmpty) _showPreview(const {}, rebuild: rebuild);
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
    _endPreview(rebuild: rebuild);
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
  void _settleFromDrag(LocalKey key) {
    final placement = _placementOf(key);
    if (placement == null || _pitch == 0) return;
    final rest = _motions[key]?.current ?? _CellRect.of(placement);
    // The tile followed the finger on screen; in the scaled grid that is
    // the offset divided by the grid's scale.
    final pitch = _pitch * _planeScale;
    final dropped =
        rest.translate(_dragOffset.dy / pitch, _dragOffset.dx / pitch);
    _dragOffset = Offset.zero;
    _moveTo(key, dropped, _CellRect.of(placement));
    setState(() {});
  }

  void _drop(LocalKey key, WpStartEditController edit) {
    final placement = _placementOf(key);
    final target = _dragTarget(key);
    _settleFromDrag(key);
    if (placement != null &&
        target != null &&
        (target.row != placement.row || target.column != placement.column)) {
      WpStartEditScope.scopeOf(context)
          ?.onChange
          ?.call(WpStartMove(key, row: target.row, column: target.column));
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
    // Back in edit mode leaves it instead of popping (back_in_edit_r01-r03).
    return PopScope(
      canPop: !editing,
      // onPopInvokedWithResult needs Flutter 3.24; the package supports 3.22.
      // ignore: deprecated_member_use
      onPopInvoked: (didPop) {
        final edit = _edit;
        if (!didPop && edit != null && edit.isEditing) edit.exit();
      },
      child: _build(context, editing: editing, lifted: lifted),
    );
  }

  Widget _build(
    BuildContext context, {
    required bool editing,
    required LocalKey? lifted,
  }) {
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
        _scale = scale;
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
              child: Listener(
                onPointerDown: (event) {
                  if (_routed) _planeDowns.add(event.pointer);
                },
                child: WpTileGridScale(scale: scale, child: stack),
              ),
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
    final rect =
        (key == null ? null : _motions[key]?.current ?? _preview[key]) ??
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
          // The lifted tile drags without a new hold: past the touch slop it
          // wins the gesture arena, so Start doesn't scroll instead.
          child: RawGestureDetector(
            behavior: HitTestBehavior.deferToChild,
            gestures: {
              if (grabs && _edit!.selected == key)
                _LiftedDragRecognizer:
                    GestureRecognizerFactoryWithHandlers<_LiftedDragRecognizer>(
                  _LiftedDragRecognizer.new,
                  (_) {},
                ),
            },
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
      ),
    );
  }

  /// A tap in edit mode (released within the touch slop, before the hold):
  /// on another tile it lifts that tile; on the lifted tile it leaves edit
  /// mode (`tap_other_tile_r01`-`r03`, `tap_lifted_tile_r01`-`r03`).
  void _tapTile(LocalKey key) {
    final edit = _edit;
    if (edit == null || !edit.isEditing || edit.dragging != null) return;
    if (edit.selected == key) {
      edit.exit();
    } else {
      edit.select(key);
    }
  }

  /// A tap on empty grid space in edit mode leaves it
  /// (`tap_empty_start_r01`-`r03`).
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
    // Equal to progress except while leaving edit mode, when it runs ahead.
    final fade = _fadeEased.value;
    var opacity = 1 -
        fade * (1 - lifted) * (1 - WpLiveTileMotion.editRecededOpacity.value);
    // The lifted tile's own scale within the plane, 1 / plane while editing,
    // returns to 1 with fade rather than with the plane: it dips midway out.
    final own = 1 +
        lifted *
            (_planeScale /
                    (1 - fade * (1 - WpLiveTileMotion.editPlaneScale.value)) -
                1);
    if (dragged && key != null && _edit?.dragging == key) {
      opacity *= WpLiveTileMotion.editDraggedOpacity.value;
    }
    final pop =
        key != null && key == _lifted ? _popScale(_popFrames, _pop.value) : 1.0;
    var offset = dragged ? _dragOffset : Offset.zero;
    if (key != null && recede > 0 && _floatTime.value > Duration.zero) {
      offset += _floatOffset(key, _floatTime.value) * (scale * recede);
    }
    // Inside the scaled grid: divide by its scale to get screen units.
    final tileScale = size * pop * own / plane;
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
double _popScale(List<(int, double)> frames, double progress) {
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

/// Claims a pointer on the lifted tile once it moves beyond the touch slop,
/// so the grid's drag wins over Start's scrolling; rejects it on release so
/// a tap still reaches the tile's tap handler.
class _LiftedDragRecognizer extends OneSequenceGestureRecognizer {
  Offset? _origin;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    _origin = event.position;
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event is PointerMoveEvent &&
        (event.position - _origin!).distance > kTouchSlop) {
      resolve(GestureDisposition.accepted);
      stopTrackingPointer(event.pointer);
    } else if (event is PointerUpEvent || event is PointerCancelEvent) {
      resolve(GestureDisposition.rejected);
      stopTrackingPointer(event.pointer);
    }
  }

  @override
  void didStopTrackingLastPointer(int pointer) {}

  @override
  String get debugDescription => 'lifted tile drag';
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
