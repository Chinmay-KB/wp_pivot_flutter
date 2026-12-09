import 'package:flutter/widgets.dart';

import 'reflow.dart';

/// Start's edit mode: whether it is on, which tile is lifted, and whether
/// it is being dragged.
///
/// Tiles are named by their `WpTilePlacement.key`. The controller is plain
/// state; the motion (the lifted tile, the others receding, the drag) belongs
/// to the grid below a [WpStartEditScope] and is implemented in #132.
///
/// Seen in spike S5 (#126), emulator: press-and-hold enters edit mode with
/// the held tile lifted; hold-then-drag moves it in one gesture and Start
/// stays in edit mode after the drop; receded cycle and People tiles kept
/// animating; a single fast down-move was taken as a tap that left edit mode
/// and scrolled Start. In edit mode a tap on another tile lifts it; a tap on
/// the lifted tile, on empty Start space or outside the grid, and Back, leave
/// it (start-screen-interactions-02 `edit_interactions_taps-*`, 3 trials
/// each); `WpTileGrid` implements these.
///
/// Contract (Freeze B, #142).
class WpStartEditController extends ChangeNotifier {
  LocalKey? _selected;
  LocalKey? _dragging;
  bool _editing = false;

  /// Whether Start is in edit mode.
  bool get isEditing => _editing;

  /// The lifted tile. Null outside edit mode, and in edit mode when no tile
  /// is lifted, for example after the lifted tile was unpinned.
  LocalKey? get selected => _selected;

  /// The tile being dragged, or null. Always [selected] when set.
  LocalKey? get dragging => _dragging;

  /// Enters edit mode with [tile] lifted, as after a hold on it. While
  /// editing already, the same as [select].
  void enter(LocalKey tile) {
    if (_editing && _selected == tile) return;
    _editing = true;
    _select(tile);
  }

  /// Lifts [tile] instead of the current one, or lifts none when null.
  /// Ends a drag. Asserts edit mode is on.
  void select(LocalKey? tile) {
    assert(_editing, 'select is only for edit mode; use enter.');
    if (_selected == tile && _dragging == null) return;
    _select(tile);
  }

  void _select(LocalKey? tile) {
    _selected = tile;
    _dragging = null;
    notifyListeners();
  }

  /// Starts dragging the lifted tile. Asserts a tile is lifted.
  void beginDrag() {
    assert(_editing && _selected != null, 'Only a lifted tile can be dragged.');
    if (_dragging == _selected) return;
    _dragging = _selected;
    notifyListeners();
  }

  /// Ends a drag; the tile stays lifted and Start stays in edit mode (S5).
  void endDrag() {
    if (_dragging == null) return;
    _dragging = null;
    notifyListeners();
  }

  /// Leaves edit mode.
  void exit() {
    if (!_editing) return;
    _editing = false;
    _selected = null;
    _dragging = null;
    notifyListeners();
  }
}

/// Puts a [WpStartEditController] above a Start grid.
///
/// Edit mode does not pause live tiles (see `WpLiveTilePauseReason`), so
/// this scope does not talk to the `WpLiveTileScheduler`.
class WpStartEditScope extends InheritedNotifier<WpStartEditController> {
  const WpStartEditScope({
    super.key,
    required WpStartEditController controller,
    this.onChange,
    required super.child,
  }) : super(notifier: controller);

  /// Called with the layout change a drop makes: a [WpStartMove] when the
  /// grid below lets go of a dragged tile. The caller applies it with
  /// `wpStartReflow` and stores the result. Unpin and resize arrive through
  /// `WpTile.onUnpin` and `WpTile.onResize` instead.
  final ValueChanged<WpStartChange>? onChange;

  /// The nearest controller above [context], or null. Depends on it, so the
  /// caller rebuilds when edit mode, the lifted tile or the drag changes.
  static WpStartEditController? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<WpStartEditScope>()
      ?.notifier;

  /// The nearest scope above [context], or null, without depending on it.
  /// For the grid, to reach [onChange].
  static WpStartEditScope? scopeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<WpStartEditScope>();
}
