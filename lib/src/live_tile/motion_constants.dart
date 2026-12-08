import 'motion_value.dart';

/// Every live tile motion constant, with its provenance.
///
/// One table, so the provenance test can enumerate it ([all]). Workstreams
/// add entries only inside their own section below; the orchestrator merges
/// conflicts. A value moves from provisional to measured in the Wave 3 PR
/// that fits it, together with the pack it names (#134).
abstract final class WpLiveTileMotion {
  // --- tiles (#130) -------------------------------------------------------

  /// Crossfade used instead of motion when reduced motion is on.
  static const reducedMotionCrossfade = WpMotionValue<Duration>(
    Duration(milliseconds: 200),
    name: 'reduced_motion.crossfade',
    provenance: WpMotionProvenance.provisional,
    source: 'assumption: package reduced-motion convention, not a native value',
  );

  // --- scheduler (#131) ---------------------------------------------------
  // The policy's shape (an interval range and a concurrency cap) is itself
  // a hypothesis until the LT-SCHED capture is analysed.

  static const schedulerMaxConcurrent = WpMotionValue<int>(
    1,
    name: 'scheduler.max_concurrent',
    provenance: WpMotionProvenance.provisional,
    source: 'assumption pending LT-SCHED capture (#131)',
  );

  static const schedulerMinInterval = WpMotionValue<Duration>(
    Duration(seconds: 3),
    name: 'scheduler.min_interval',
    provenance: WpMotionProvenance.provisional,
    source: 'assumption pending LT-SCHED capture (#131)',
  );

  static const schedulerMaxInterval = WpMotionValue<Duration>(
    Duration(seconds: 9),
    name: 'scheduler.max_interval',
    provenance: WpMotionProvenance.provisional,
    source: 'assumption pending LT-SCHED capture (#131)',
  );

  // --- edit (#132) --------------------------------------------------------

  /// Every constant above. Add new entries here too.
  static const all = <WpMotionValue<Object>>[
    reducedMotionCrossfade,
    schedulerMaxConcurrent,
    schedulerMinInterval,
    schedulerMaxInterval,
  ];
}
