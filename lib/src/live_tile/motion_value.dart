import 'package:flutter/foundation.dart';

/// Where a live tile motion constant comes from.
///
/// Live tile motion happens inside the Windows Phone shell, where no probe can
/// run, so every timing value starts as [provisional] and becomes [measured]
/// only when a tracked reference pack supports it (plan section *Evidence
/// rules*, #134). A test checks that every [measured] value names a pack that
/// exists, so a provisional number can't pass as a measured one.
enum WpMotionProvenance {
  /// An assumption or a value taken from a non-shell source (for example the
  /// Windows Phone Toolkit). Must say which in [WpMotionValue.source].
  provisional,

  /// Fitted from a tracked native reference pack named in
  /// [WpMotionValue.source] (for example `research/packs/live-tile-flip/...`).
  measured,
}

/// A motion constant with its provenance.
@immutable
class WpMotionValue<T> {
  const WpMotionValue(this.value, {required this.provenance, required this.source});

  final T value;
  final WpMotionProvenance provenance;

  /// For [WpMotionProvenance.measured]: the reference pack path. For
  /// [WpMotionProvenance.provisional]: what the value rests on.
  final String source;

  @override
  String toString() => 'WpMotionValue($value, ${provenance.name}: $source)';
}
