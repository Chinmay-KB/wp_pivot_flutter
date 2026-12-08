import 'package:flutter/foundation.dart';

/// Drives one live tile's content changes.
///
/// A tile created without a controller is driven by the nearest
/// `WpLiveTileScheduler`. A controller lets the caller (or a test, or the
/// wpfidelity scene) step the tile deterministically instead.
///
/// Faces are numbered per template:
/// - flip: 0 front, 1 back;
/// - cycle: the image index;
/// - iconic: always 0 (a count change is a content update, not a face);
/// - notification queue: 0 base, then notifications in order.
///
/// Contract only (Freeze A, #123); implemented in #130.
class WpLiveTileController extends ChangeNotifier {
  WpLiveTileController({int initialFace = 0})
      : assert(initialFace >= 0),
        _faceIndex = initialFace;

  int _faceIndex;

  /// The face currently shown, or the face being moved to while
  /// [isAnimating].
  int get faceIndex => _faceIndex;

  /// Whether a content motion is running.
  bool get isAnimating => throw UnimplementedError('#130');

  /// Moves to the next face with the template's measured motion, and
  /// completes when the motion ends.
  ///
  /// Completes immediately without moving when the tile has no next face
  /// (a flip tile without a back, one image, an empty queue) or is small.
  /// With reduced motion (`MediaQuery.disableAnimationsOf`), changes face
  /// with a crossfade instead.
  Future<void> advance() => throw UnimplementedError('#130');

  /// Shows face [index] at once, without motion. For restoring state and
  /// for tests.
  void jumpTo(int index) {
    assert(index >= 0);
    if (index == _faceIndex) return;
    _faceIndex = index;
    notifyListeners();
  }
}
