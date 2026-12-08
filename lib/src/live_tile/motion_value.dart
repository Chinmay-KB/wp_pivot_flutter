import 'package:flutter/foundation.dart';

/// Where a live tile motion constant comes from.
///
/// Live tile motion happens inside the Windows Phone shell, where no probe can
/// run, so every timing value starts as [provisional] and becomes [measured]
/// only when a tracked reference pack supports it (plan section *Evidence
/// rules*, #134). `test/live_tile/motion_constants_test.dart` checks that
/// every [measured] value in `WpLiveTileMotion.all` names a pack that exists.
enum WpMotionProvenance {
  /// An assumption, or a value from a non-shell source such as the Windows
  /// Phone Toolkit. [WpMotionValue.source] says which.
  provisional,

  /// Fitted from the tracked native reference pack named in
  /// [WpMotionValue.source], a repository path such as
  /// `research/packs/live-tile-flip/medium_r01`.
  measured,
}

/// A motion constant with its provenance.
@immutable
class WpMotionValue<T> {
  const WpMotionValue(
    this.value, {
    required this.name,
    required this.provenance,
    required this.source,
  });

  final T value;

  /// A stable identifier, for example `flip.duration`.
  final String name;
  final WpMotionProvenance provenance;

  /// For [WpMotionProvenance.measured]: the reference pack path. For
  /// [WpMotionProvenance.provisional]: what the value rests on.
  final String source;

  @override
  bool operator ==(Object other) =>
      other is WpMotionValue<T> &&
      other.value == value &&
      other.name == name &&
      other.provenance == provenance &&
      other.source == source;

  @override
  int get hashCode => Object.hash(value, name, provenance, source);

  @override
  String toString() => 'WpMotionValue($name = $value, ${provenance.name}: $source)';
}
