import 'package:flutter/animation.dart';

import '../silverlight_easing.dart';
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

  // Spike S0 and S3 (#126) saw a flip rotate about the horizontal axis with
  // perspective, the new face not mirrored, then a brief settle. They ran at
  // 6-20 fps, so nothing below is timing-qualified. The settle is not
  // modelled; the rotation direction and depth are assumptions.

  /// The whole flip: the old face turns edge-on, then the new face turns in.
  static const flipDuration = WpMotionValue<Duration>(
    Duration(milliseconds: 400),
    name: 'flip.duration',
    provenance: WpMotionProvenance.provisional,
    source: 'assumption: spike S0 (#126, emulator, 8-10 fps) bounds the '
        'visible flip to about 400 ms; not timing-qualified',
  );

  /// Easing of the first half (front face, 0 to 90 degrees).
  static const flipOutCurve = WpMotionValue<Curve>(
    Curves.easeIn,
    name: 'flip.out_curve',
    provenance: WpMotionProvenance.provisional,
    source: 'assumption: simplest shape; not observed',
  );

  /// Easing of the second half (new face, -90 to 0 degrees). The settle
  /// that S0 and S3 saw after it is not modelled.
  static const flipInCurve = WpMotionValue<Curve>(
    Curves.easeOut,
    name: 'flip.in_curve',
    provenance: WpMotionProvenance.provisional,
    source: 'assumption: simplest shape; the observed settle is not modelled',
  );

  /// `Matrix4` perspective entry (3, 2) for the flip, as in `WpTiltEffect`.
  static const flipPerspective = WpMotionValue<double>(
    -0.001,
    name: 'flip.perspective',
    provenance: WpMotionProvenance.provisional,
    source: 'assumption: the WpTiltEffect default; S0 saw a trapezoid but '
        'did not measure its depth',
  );

  /// The next cycle image slides up from the bottom, pushing the old one out.
  static const cycleSlideDuration = WpMotionValue<Duration>(
    Duration(milliseconds: 300),
    name: 'cycle.slide_duration',
    provenance: WpMotionProvenance.provisional,
    source: 'assumption: spike S0 (#126, emulator) saw the slide finish in '
        'under about 300 ms; not timing-qualified',
  );

  static const cycleSlideCurve = WpMotionValue<Curve>(
    Curves.easeOut,
    name: 'cycle.slide_curve',
    provenance: WpMotionProvenance.provisional,
    source: 'assumption: simplest shape; not observed',
  );

  // Cycle pan (#130). Measured by tracking the 3x3 grid lines of the S0
  // fixture's 691x336 cycle images (C1, C2, C3) in the s0_pin_cycle frames
  // (#126; emulator, about 8 fps, frames kept locally, not timing-qualified).
  // Medium only. On a 210 px tile the image is drawn 315 px tall (scale
  // 0.9375) and horizontally centred, and moves up inside the tile (the view
  // travels down the image) from 15.5 px above the tile's top to 14.5 px
  // below its bottom, then holds until the next slide.

  /// The whole pan, from the start of the slide that brings the image in.
  static const cyclePanDuration = WpMotionValue<Duration>(
    Duration(milliseconds: 8600),
    name: 'cycle.pan_duration',
    provenance: WpMotionProvenance.provisional,
    source: 'spike S0 (#126) line tracking: C2 (complete) 8.62 s and C1 '
        '(start clipped) 8.61 s with easeInOutCubic; C3 (first 40 % only) '
        '8.24 s. The fitted start falls within the slide-start bracket. The '
        'S0 note\'s "about 4 s" is the visibly moving middle',
  );

  static const cyclePanCurve = WpMotionValue<Curve>(
    Curves.easeInOutCubic,
    name: 'cycle.pan_curve',
    provenance: WpMotionProvenance.provisional,
    source: 'spike S0 (#126) line tracking: RMS 0.47 px (C2) and 0.37 px (C1) '
        'against 0.5 px quantisation; easeInOutQuad 0.94 px, linear 3.1 px',
  );

  /// Frame height over tile height when `WpCycleTileContent.frameAspectRatio`
  /// is set: 315/210 at medium. Whether this is the native rule, or the
  /// scale comes from the image or the tile width, is unknown (one sample).
  static const cycleFrameOverscan = WpMotionValue<double>(
    1.5,
    name: 'cycle.frame_overscan',
    provenance: WpMotionProvenance.provisional,
    source: 'spike S0 (#126): grid lines 105 px apart for 112 source px, '
        '691x336 image on a 210 px medium tile; one size and one ratio',
  );

  /// Fraction of the overflow (frame height minus tile height) the pan
  /// leaves unshown at each end: it starts this far below the frame's top
  /// and ends this far above its bottom.
  static const cyclePanInset = WpMotionValue<double>(
    1 / 7,
    name: 'cycle.pan_inset',
    provenance: WpMotionProvenance.provisional,
    source: 'spike S0 (#126): 15.5 px at the start and 14.5 px at the end '
        'of a 105 px overflow (C1, C2); whether it is a fraction or a fixed '
        'distance is unknown (one size)',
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

  /// People: the time between cell turns. No spike measured it.
  static const peopleCellInterval = WpMotionValue<Duration>(
    Duration(seconds: 3),
    name: 'scheduler.interval.people_cell',
    provenance: WpMotionProvenance.provisional,
    source: 'assumption; no spike measured People cell timing',
  );

  /// Random spread of each interval, as a fraction of it. None by default:
  /// S0's medium flips were 6.9–7.1 s apart in most runs (two runs gave
  /// 8.8–8.9 s), which doesn't establish a random spread.
  static const schedulerJitter = WpMotionValue<double>(
    0,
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
  // Values marked "fitted from" come from WP8.1 emulator frames (480x800,
  // study start-screen-interactions-02, trial ids named in each source). They
  // stay `provisional` only because those frames are not a tracked reference
  // pack, which `measured` requires (test/live_tile/motion_constants_test.dart).
  // Everything else is an assumption.

  /// How long a `WpTileGrid` tile takes to move to a new placement. Fitted
  /// from one row collapse (`resize_people_medium_r03`): the tiles below
  /// moved 0.60, 0.88, 0.97, 0.99 of one row at frames sampled +72, +152,
  /// +223, +296 ms after tap-up, about 1 - e^(-t / 79 ms). Frames are about
  /// 75 ms apart and their exact instant within the capture interval is
  /// unknown. Used for every placement move (swap, push, drop settle), which
  /// is an assumption for all but the collapse.
  static const editPlacementDuration = WpMotionValue<Duration>(
    Duration(milliseconds: 470),
    name: 'edit.placement.duration',
    provenance: WpMotionProvenance.provisional,
    source: 'fitted from start-screen-interactions-02 resize_people_medium_r03 '
        '(one trial; not a tracked pack)',
  );

  /// The easing of that move: Silverlight ExponentialEase, EaseOut, exponent
  /// 6 (time constant 470 / 6 = 78 ms). Same fit as [editPlacementDuration].
  static const editPlacementCurve = WpMotionValue<Curve>(
    SilverlightEasing.exponential(exponent: 6),
    name: 'edit.placement.curve',
    provenance: WpMotionProvenance.provisional,
    source: 'fitted from start-screen-interactions-02 resize_people_medium_r03 '
        '(one trial; not a tracked pack)',
  );

  /// How long tiles take to lift or recede when edit mode or the lifted tile
  /// changes.
  static const editLiftDuration = WpMotionValue<Duration>(
    Duration(milliseconds: 200),
    name: 'edit.lift.duration',
    provenance: WpMotionProvenance.provisional,
    source: 'assumption; edit_entry_phone_r01-r03 sample entry too sparsely '
        'to fit (about 75 ms frames)',
  );

  /// Scale of the lifted tile in edit mode: it settles at 210 px wide, as at
  /// rest, in all three trials. Mid-entry it briefly reached about 218 px
  /// (1.04); that overshoot is not reproduced.
  static const editLiftedScale = WpMotionValue<double>(
    1.0,
    name: 'edit.lifted.scale',
    provenance: WpMotionProvenance.provisional,
    source: 'fitted from start-screen-interactions-02 edit_entry_phone_r01-r03 '
        '(not a tracked pack)',
  );

  /// Scale of every other tile in edit mode: medium 210 -> 175 px, small
  /// 99 -> 82 px, in all three trials.
  static const editRecededScale = WpMotionValue<double>(
    0.833,
    name: 'edit.receded.scale',
    provenance: WpMotionProvenance.provisional,
    source: 'fitted from start-screen-interactions-02 edit_entry_phone_r01-r03 '
        '(not a tracked pack)',
  );

  /// Opacity of every other tile in edit mode, over black: accent
  /// (62, 101, 255) renders (37, 61, 153) and green (16, 124, 16) renders
  /// (10, 74, 10), exactly 0.6, in all three trials.
  static const editRecededOpacity = WpMotionValue<double>(
    0.6,
    name: 'edit.receded.opacity',
    provenance: WpMotionProvenance.provisional,
    source: 'fitted from start-screen-interactions-02 edit_entry_phone_r01-r03 '
        '(not a tracked pack)',
  );

  /// Every constant above. Add new entries here too.
  static const all = <WpMotionValue<Object>>[
    reducedMotionCrossfade,
    cycleFrameBrightness,
    flipDuration,
    flipOutCurve,
    flipInCurve,
    flipPerspective,
    cycleSlideDuration,
    cycleSlideCurve,
    cyclePanDuration,
    cyclePanCurve,
    cycleFrameOverscan,
    cyclePanInset,
    flipIntervalMedium,
    flipIntervalWide,
    cycleInterval,
    queueInterval,
    peopleCellInterval,
    schedulerJitter,
    idleStopAfter,
    startBackgroundParallax,
    editPlacementDuration,
    editPlacementCurve,
    editLiftDuration,
    editLiftedScale,
    editRecededScale,
    editRecededOpacity,
  ];
}
