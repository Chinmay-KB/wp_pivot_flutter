import 'package:flutter/foundation.dart';

/// What a mounted `WpLiveTile` exposes to its controller.
///
/// Implemented by the tile's State, which owns the animation (its own
/// `AnimationController` and vsync). Not for callers.
abstract interface class WpLiveTileControllerBinding {
  int get faceIndex;
  int get faceCount;
  bool get isAnimating;
  Future<void> advance();
  void jumpTo(int index);
}

/// Steps one live tile directly: for callers, tests and the wpfidelity scenes.
///
/// One controller drives one tile at a time: attaching a second tile asserts.
/// The controller never animates by itself; it forwards to the tile it is
/// attached to.
///
/// Faces are numbered as described on `WpLiveTileContent`.
///
/// Behaviour summary (provisional where it concerns native motion, #134):
/// - detached: [faceCount] is 0, [advance] completes at once, and [jumpTo]
///   only records the index for when a tile attaches;
/// - [faceIndex] changes when a motion *starts*, to the face being moved to;
/// - [advance] while a motion runs returns the running motion's future
///   rather than queueing a second one (provisional);
/// - a tile disposed or muted (`TickerMode`) mid-motion completes the
///   future; it never hangs.
///
/// Contract (Freeze A, #123); implemented in #130.
class WpLiveTileController extends ChangeNotifier {
  WpLiveTileController({int initialFace = 0})
      : assert(initialFace >= 0),
        _pendingFace = initialFace;

  WpLiveTileControllerBinding? _binding;
  int _pendingFace;

  /// Whether a tile is attached.
  bool get isAttached => _binding != null;

  /// The face shown, or the face being moved to while [isAnimating].
  int get faceIndex => _binding?.faceIndex ?? _pendingFace;

  /// How many faces the attached tile can show at its size; 0 when detached.
  int get faceCount => _binding?.faceCount ?? 0;

  /// Whether a content motion is running.
  bool get isAnimating => _binding?.isAnimating ?? false;

  /// Moves to the next face (wrapping to 0) with the template's motion and
  /// completes when the motion ends. Completes at once when detached or when
  /// the tile has a single face at its size. Reduced motion is decided by
  /// the tile, not the controller.
  Future<void> advance() => _binding?.advance() ?? Future<void>.value();

  /// Shows face [index] at once, without motion.
  void jumpTo(int index) {
    assert(index >= 0);
    final binding = _binding;
    if (binding == null) {
      if (index == _pendingFace) return;
      _pendingFace = index;
      notifyListeners();
      return;
    }
    assert(index < binding.faceCount, 'Face $index of ${binding.faceCount}.');
    binding.jumpTo(index);
  }

  /// Called by `WpLiveTile` when it mounts. Not for callers.
  void attach(WpLiveTileControllerBinding binding) {
    assert(_binding == null,
        'A WpLiveTileController can drive only one WpLiveTile at a time.');
    _binding = binding;
  }

  /// Called by `WpLiveTile` when it unmounts or changes controller.
  /// Not for callers.
  void detach(WpLiveTileControllerBinding binding) {
    if (identical(_binding, binding)) {
      _pendingFace = binding.faceIndex;
      _binding = null;
    }
  }

  /// The face a newly attached tile starts on. Not for callers.
  int get initialFace => _pendingFace;

  /// Called by the attached tile whenever its face or animation state
  /// changes, so listeners hear about it. Not for callers.
  void notifyFromTile() => notifyListeners();
}
