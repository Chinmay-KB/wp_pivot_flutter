import 'motion_value.dart';

/// Every live tile motion constant, with its provenance.
///
/// One table, so the provenance test can enumerate it ([all]). Workstreams
/// add entries only inside their own section below; the orchestrator merges
/// conflicts. A value moves from provisional to measured in the Wave 3 PR
/// that fits it, together with the pack it names (#134).
///
/// Spike values (#126) come from the emulator at 6–20 fps under host load:
/// they are frame-interval bounds, so they stay provisional.
abstract final class WpLiveTileMotion {
  // --- tiles (#130) -------------------------------------------------------

  /// Crossfade used instead of motion when reduced motion is on.
  static const reducedMotionCrossfade = WpMotionValue<Duration>(
    Duration(milliseconds: 200),
    name: 'reduced_motion.crossfade',
    provenance: WpMotionProvenance.provisional,
    source: 'assumption: package reduced-motion convention, not a native value',
  );

  /// Brightness of Cycle frames: the shell draws them darker (255 white
  /// showed as 203, 248 as 197). Flip faces render exactly.
  static const cycleFrameBrightness = WpMotionValue<double>(
    0.8,
    name: 'cycle.frame_brightness',
    provenance: WpMotionProvenance.provisional,
    source: 'spike S0 (#126), emulator pixel values; not from a pack',
  );

  // --- scheduler (#131) ---------------------------------------------------
  // Spike S0 (#126) showed each tile on its own cadence, set by template and
  // size, rather than one shared interval. Concurrency is unknown.

  /// Medium flip: 6.9–7.1 s in most runs, 8.8–8.9 s in two. Peek (WNS),
  /// which moves like a flip, alternated about every 7.5 s (S3).
  static const flipIntervalMedium = WpMotionValue<Duration>(
    Duration(seconds: 7),
    name: 'scheduler.interval.flip.medium',
    provenance: WpMotionProvenance.provisional,
    source: 'spike S0 (#126), emulator, timing not qualified',
  );

  /// Wide flip: 11.2, 11.8 and 12.1 s (three intervals only).
  static const flipIntervalWide = WpMotionValue<Duration>(
    Duration(milliseconds: 11700),
    name: 'scheduler.interval.flip.wide',
    provenance: WpMotionProvenance.provisional,
    source: 'spike S0 (#126), emulator, 3 intervals, timing not qualified',
  );

  /// Cycle, per frame: about 12.5–13 s at medium. Wide is unmeasured and
  /// assumed equal.
  static const cycleInterval = WpMotionValue<Duration>(
    Duration(milliseconds: 12750),
    name: 'scheduler.interval.cycle',
    provenance: WpMotionProvenance.provisional,
    source: 'spike S0 (#126), emulator, medium only, timing not qualified',
  );

  /// Notification queue: about every 6 s (59.4, 65.0, 71.0, 77.2, 83.1 s).
  /// Wide is unmeasured and assumed equal.
  static const queueInterval = WpMotionValue<Duration>(
    Duration(seconds: 6),
    name: 'scheduler.interval.queue',
    provenance: WpMotionProvenance.provisional,
    source: 'spike S4 (#126), emulator, medium only, timing not qualified',
  );

  /// People: one cell changes at a time. S1 saw this but did not count the
  /// changes, so the interval is an assumption.
  static const peopleCellInterval = WpMotionValue<Duration>(
    Duration(seconds: 3),
    name: 'scheduler.interval.people_cell',
    provenance: WpMotionProvenance.provisional,
    source: 'assumption; spike S1 (#126) did not count cell changes',
  );

  /// Random spread added to each interval, as a fraction of it, so tiles
  /// on the same cadence drift apart. Unmeasured.
  static const schedulerJitter = WpMotionValue<double>(
    0.1,
    name: 'scheduler.jitter',
    provenance: WpMotionProvenance.provisional,
    source: 'assumption pending LT-SCHED capture (#131)',
  );

  /// All motion stopped 34.2–40.2 s after the last input, in four runs.
  /// Seen on the emulator only; whether the Lumia does this is unknown, so
  /// the scheduler leaves the idle stop off by default.
  static const idleStopAfter = WpMotionValue<Duration>(
    Duration(seconds: 35),
    name: 'scheduler.idle_stop_after',
    provenance: WpMotionProvenance.provisional,
    source: 'spike S0 (#126), emulator only, cause unknown',
  );

  // --- Start background (#130) -------------------------------------------

  /// How far the 8.1 Start background moves per pixel Start scrolls.
  static const startBackgroundParallax = WpMotionValue<double>(
    0.5,
    name: 'start_background.parallax',
    provenance: WpMotionProvenance.provisional,
    source: 'assumption pending LT-BG capture',
  );

  // --- edit (#132) --------------------------------------------------------

  /// Every constant above. Add new entries here too.
  static const all = <WpMotionValue<Object>>[
    reducedMotionCrossfade,
    cycleFrameBrightness,
    flipIntervalMedium,
    flipIntervalWide,
    cycleInterval,
    queueInterval,
    peopleCellInterval,
    schedulerJitter,
    idleStopAfter,
    startBackgroundParallax,
  ];
}
