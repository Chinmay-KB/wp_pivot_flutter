import 'package:flutter/widgets.dart';

/// Start's edit mode: whether it is on, and which tile is lifted.
///
/// Tiles are named by their `WpTilePlacement.key`. The controller is plain
/// state; the motion (the lifted tile, the others receding) belongs to the
/// grid below a [WpStartEditScope] and is implemented in #132.
///
/// Seen in spike S5 (#126), emulator: press-and-hold enters edit mode with
/// the held tile lifted; hold-then-drag moves it in one gesture and Start
/// stays in edit mode after the drop; tiles that recede keep animating; a
/// single fast down-move was taken as a tap that left edit mode and scrolled
/// Start. Which taps leave edit mode is for LT-EDIT to classify.
///
/// Contract (Freeze B, #142).
class WpStartEditController extends ChangeNotifier {
  LocalKey? _selected;
  bool _editing = false;

  /// Whether Start is in edit mode.
  bool get isEditing => _editing;

  /// The lifted tile, or null outside edit mode.
  LocalKey? get selected => _selected;

  /// Enters edit mode with [tile] lifted, as after a hold on it. While
  /// editing already, the same as [select].
  void enter(LocalKey tile) {
    if (_editing && _selected == tile) return;
    _editing = true;
    _selected = tile;
    notifyListeners();
  }

  /// Lifts [tile] instead of the current one. Asserts edit mode is on.
  void select(LocalKey tile) {
    assert(_editing, 'select is only for edit mode; use enter.');
    if (_selected == tile) return;
    _selected = tile;
    notifyListeners();
  }

  /// Leaves edit mode.
  void exit() {
    if (!_editing) return;
    _editing = false;
    _selected = null;
    notifyListeners();
  }
}

/// Puts a [WpStartEditController] above a Start grid.
///
/// Edit mode does not pause live tiles (spike S5), so this scope does not
/// talk to the `WpLiveTileScheduler`.
class WpStartEditScope extends InheritedNotifier<WpStartEditController> {
  const WpStartEditScope({
    super.key,
    required WpStartEditController controller,
    required super.child,
  }) : super(notifier: controller);

  /// The nearest controller above [context], or null. Depends on it, so the
  /// caller rebuilds when edit mode or the lifted tile changes.
  static WpStartEditController? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<WpStartEditScope>()
      ?.notifier;
}
