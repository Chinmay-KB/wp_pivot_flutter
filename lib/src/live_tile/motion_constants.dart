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
  ///
  /// Fitted to 8 slides of the wide Photos tile on the WP8.1 emulator at
  /// 60 fps (`live_tiles_photos_wide_60fps-01`, 17 ms between frames) from
  /// the seam between the old and new image, with `wpfidelity track`'s
  /// vsync clock and one phase per slide: [cycleSlideCurve] over this
  /// duration leaves 1.5 px rms on a 210 px tile over the 8 slides (0.8-2.1
  /// px on slides held out of the fit), against 9.9 px for the 650 ms
  /// exponential ease-out fitted at 16 fps. The seam is half way after about
  /// 65 ms, 90 % of the way after about 171 ms and within 4 px of its rest
  /// at 235 ms. Duration and power trade off along a ridge (power 3.0 with
  /// 317 ms to power 3.4 with 349 ms leave the same 1.0 px); cubic is the
  /// integer power on it. Medium and small are unmeasured.
  static const cycleSlideDuration = WpMotionValue<Duration>(
    Duration(milliseconds: 320),
    name: 'cycle.slide_duration',
    provenance: WpMotionProvenance.provisional,
    source: 'WP8.1 emulator, wide Photos tile, 8 slides at 60 fps '
        '(live_tiles_photos_wide_60fps-01): a ridge with the power of the curve; '
        'the Lumia is the timing authority '
        '(research/live-tiles/people-wide-and-transitions.md)',
  );

  /// Easing of the slide: Silverlight CubicEase, EaseOut: very fast at first
  /// (a tenth of the way in 11 ms, half in 66 ms), then settling. No
  /// overshoot: the seam never moved back, and a BackEase fit to the slides
  /// chooses amplitude 0.
  static const cycleSlideCurve = WpMotionValue<Curve>(
    SilverlightEasing.cubic(),
    name: 'cycle.slide_curve',
    provenance: WpMotionProvenance.provisional,
    source: 'WP8.1 emulator, wide Photos tile, 8 slides at 60 fps '
        '(live_tiles_photos_wide_60fps-01): CubicEase out, on a ridge with '
        'the duration (research/live-tiles/people-wide-and-transitions.md)',
  );

  // People cell turn. One curve turns the cell through 180 degrees; the face
  // changes when the turn passes edge-on (half way in angle, about a sixth
  // of the way in time).

  /// One People cell's whole turn.
  ///
  /// Refitted to the wide People tile on the WP8.1 emulator at 60 fps
  /// (`live_tiles_people_wide_60fps-01`, 17 ms between frames): the cell's
  /// upper and lower edges in 118 single-cell turns, with `wpfidelity
  /// track`'s vsync clock and one phase per turn. Out of the fit, on 30
  /// turns, [peopleTurnCurve] over this duration leaves 0.42 px rms on a
  /// 70 px cell against 0.61 px for the 800 ms it replaces (1.16 px against
  /// 1.36 px on the cell's visible height, all 118 turns). The cell is
  /// edge-on 147 ms in, 90 % open 245 ms later and within 1 px of open 417 ms
  /// after edge-on; the 60 fps frames give 249 and 415 ms. Duration and
  /// exponent trade off along a ridge (exponent 3.5 with 745 ms, 5 with
  /// 1030 ms leave the same 0.42-0.46 px); the tail the longer durations add
  /// is under a pixel. Whole-tile flips are not covered: they keep
  /// [flipDuration].
  static const peopleTurnDuration = WpMotionValue<Duration>(
    Duration(milliseconds: 845),
    name: 'people.turn_duration',
    provenance: WpMotionProvenance.provisional,
    source: 'WP8.1 emulator, wide People tile, 118 cell turns at 60 fps '
        '(live_tiles_people_wide_60fps-01): a ridge with the exponent; the '
        'Lumia is the timing authority '
        '(research/live-tiles/people-wide-and-transitions.md)',
  );

  /// The turn's angle over [peopleTurnDuration], as a fraction of 180
  /// degrees: Silverlight ExponentialEase, EaseOut, exponent 4. No
  /// overshoot: a BackEase fit to the same turns chooses amplitude 0 (0.69
  /// px rms against 0.54 px for the exponential), and the opening height
  /// never falls back.
  static const peopleTurnCurve = WpMotionValue<Curve>(
    SilverlightEasing.exponential(exponent: 4),
    name: 'people.turn_curve',
    provenance: WpMotionProvenance.provisional,
    source: 'WP8.1 emulator, wide People tile, 118 cell turns at 60 fps '
        '(live_tiles_people_wide_60fps-01): exponent 4, a ridge with the '
        'duration (research/live-tiles/people-wide-and-transitions.md)',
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
  /// unknown. A drop fits the same curve: in
  /// `live_reorder_phone_to_people_r01`-`r03` the displaced tile moved 0.61,
  /// 0.88, 0.97 of the way at +84, +153, +235 ms after release. Used for
  /// every placement move except a tile's own resize
  /// ([editResizeDuration]); pin, unpin and push are unobserved.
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

  /// How long a tile takes to change size when it is resized. Fitted from
  /// the four resizes (`edit_interactions_reflow-01/resize_phone_r01`,
  /// `resize_people_r01`, `resize_people_wide_r02`,
  /// `resize_people_medium_r03`): the size, or the centre where the size
  /// jumped, was 0.78-0.90 of the way at the first frame after tap-up
  /// (+65-78 ms), 0.94-0.97 at about +150 ms and about 0.99 at +220 ms;
  /// about 1 - e^(-t / 43 ms), so [editPlacementCurve] over 6 x 43 ms. Which
  /// edge leads differed between the four (not reproduced: the box tweens
  /// as a whole).
  static const editResizeDuration = WpMotionValue<Duration>(
    Duration(milliseconds: 260),
    name: 'edit.resize.duration',
    provenance: WpMotionProvenance.provisional,
    source: 'fitted from start-screen-interactions-02 resize_people_r01, '
        'resize_people_wide_r02, resize_people_medium_r03, '
        'edit_interactions_reflow-01/resize_phone_r01 (not a tracked pack)',
  );

  /// How long the other tiles take to make room for a dragged tile, before
  /// release, with [editPlacementCurve]. Fitted from the displaced tile in
  /// `dwell_reorder_phone_to_people_r01`-`r04` (a medium tile held still
  /// over another for about 1.7 s): one time constant for the four trials,
  /// 60 ms with frames timed at their mid-point and 59 ms at their start,
  /// so ExponentialEase out (exponent 6) over 6 x 60 ms. Faster than a drop
  /// or a collapse (470 ms).
  static const editMakeRoomDuration = WpMotionValue<Duration>(
    Duration(milliseconds: 360),
    name: 'edit.makeRoom.duration',
    provenance: WpMotionProvenance.provisional,
    source: 'fitted from start-screen-interactions-02 '
        'dwell_reorder_phone_to_people_r01-r04 (not a tracked pack)',
  );

  /// How long a dragged tile must hover before the other tiles make room:
  /// they move once the finger has stayed within [editMakeRoomHoverSlop] of
  /// one point for this long, and while it stays there, each move shows the
  /// new target at once. In `dwell_reorder_phone_to_people_r01`-`r04` the
  /// displaced tile started 122-174 ms after the finger stopped (fitted
  /// onsets, host clock; the finger had moved about 11 px every 75 ms
  /// until then, and nothing moved). In `slow_drag_across_tiles_r01` (about
  /// 4 px every 75 ms) the tiles moved while the finger kept moving: this
  /// rule with 150 ms and 10 px predicts those three onsets within one
  /// frame (about 50 ms).
  static const editMakeRoomHoverDelay = WpMotionValue<Duration>(
    Duration(milliseconds: 150),
    name: 'edit.makeRoom.hoverDelay',
    provenance: WpMotionProvenance.provisional,
    source: 'fitted from start-screen-interactions-02 '
        'dwell_reorder_phone_to_people_r01-r04 and slow_drag_across_tiles_r01 '
        '(not a tracked pack)',
  );

  /// How far, in reference pixels (480-wide screen), the finger may move
  /// and still count as hovering ([editMakeRoomHoverDelay]). Chosen, not
  /// fitted: the trials only bracket the speed below which tiles make room
  /// between about 55 px/s (they did) and 150 px/s (they didn't); 10 px in
  /// 150 ms is about 67 px/s.
  static const editMakeRoomHoverSlop = WpMotionValue<double>(
    10,
    name: 'edit.makeRoom.hoverSlop',
    provenance: WpMotionProvenance.provisional,
    source: 'chosen within the bracket of start-screen-interactions-02 '
        'dwell_reorder_phone_to_people_r01-r04 and slow_drag_across_tiles_r01 '
        '(not a tracked pack)',
  );

  /// How long entering edit mode takes: the recede, the opacity and the
  /// plane scale ([editPlaneScale]). Fitted from entry
  /// (`edit_entry_phone_r01`-`r03`): Calendar's edge was 0.39-0.61 of the
  /// way at the first changed frame, then about 0.8, 0.9, 1.0 at frames
  /// about 90 ms apart: 1 - e^(-t / 80-120 ms), taken as 100 ms. Leaving is
  /// [editExitDuration]; a change of lifted tile, [editSelectDuration].
  static const editLiftDuration = WpMotionValue<Duration>(
    Duration(milliseconds: 600),
    name: 'edit.lift.duration',
    provenance: WpMotionProvenance.provisional,
    source: 'fitted from start-screen-interactions-02 edit_entry_phone_r01-r03 '
        '(not a tracked pack)',
  );

  /// How long leaving edit mode takes for the plane's scale and the
  /// receded tiles' scale, the same motion as entry run back, also eased
  /// out ([editLiftCurve], starting fast); the receded tiles' opacity and
  /// the lifted tile's own scale take [editExitFadeDuration]. Fitted from
  /// 12 exits (start-screen-interactions-02 `tap_lifted_tile`,
  /// `tap_empty_start`, `tap_outside_grid` and `back_in_edit`, r01-r03
  /// each): Calendar's left edge, from its receded place to rest, was about
  /// 0.44, 0.8, 0.96, 1.0 of the way at frames 60 ms apart from the tap's
  /// release; exponent 6 over 360 ms starting 20 ms after it, rms 0.034
  /// (600 ms: 0.066). Every way of leaving fitted the same (350-360 ms).
  /// Confirmed part by part in 9 more exits (`exit_tap_empty`,
  /// `exit_tap_lifted`, `exit_back`, r01-r03 each): the plane's scale, from
  /// the lifted tile's centre, rms 0.046; the receded tiles' width, 0.047.
  /// The exit starts with the input as a change of lifted tile does (both
  /// fitted 40 ms after the host's event, frame midpoints); the float stops
  /// at once, a frame or two before the scale moves.
  static const editExitDuration = WpMotionValue<Duration>(
    Duration(milliseconds: 360),
    name: 'edit.exit.duration',
    provenance: WpMotionProvenance.provisional,
    source: 'fitted from start-screen-interactions-02 edit_interactions_taps-* '
        'r01-r03 (not a tracked pack)',
  );

  /// How long leaving edit mode takes for the receded tiles' opacity and
  /// the lifted tile's own scale (its scale within the plane), eased out
  /// ([editLiftCurve]): faster than the plane ([editExitDuration]), so the
  /// lifted tile dips to about 0.98 of its size midway. Fitted from 9 exits
  /// (start-screen-interactions-02 `exit_tap_empty`, `exit_tap_lifted`,
  /// `exit_back`, r01-r03 each): Kid's Corner's blue level and Phone's width
  /// over its centre's scale, exponent 6 over 220 ms, rms 0.047 (360 ms:
  /// 0.06; frames carry about +-30 ms of timing jitter).
  static const editExitFadeDuration = WpMotionValue<Duration>(
    Duration(milliseconds: 220),
    name: 'edit.exit.fade.duration',
    provenance: WpMotionProvenance.provisional,
    source: 'fitted from start-screen-interactions-02 '
        'edit_interactions_exit_* r01-r03 (not a tracked pack)',
  );

  /// How long a change of lifted tile takes (a tap on another tile in edit
  /// mode; [editLiftCurve]). Fitted from `tap_other_tile_r01`-`r03`: the
  /// lifted tile's edge, to its receded place, was 0.67-0.78 of the way at
  /// the first changed frame (about 58 ms after release) and 0.94 at the
  /// next: exponent 6 over 190 ms starting 20 ms after release, rms 0.036
  /// (360 ms: 0.048). Few points in the transition; the newly lifted tile
  /// overshoots with the pop, so it wasn't fitted.
  static const editSelectDuration = WpMotionValue<Duration>(
    Duration(milliseconds: 190),
    name: 'edit.select.duration',
    provenance: WpMotionProvenance.provisional,
    source: 'fitted from start-screen-interactions-02 '
        'edit_interactions_taps-tap_other_tile r01-r03 (not a tracked pack)',
  );

  /// The easing of [editLiftDuration], [editExitDuration] and
  /// [editSelectDuration]: ExponentialEase, EaseOut, exponent 6.
  static const editLiftCurve = WpMotionValue<Curve>(
    SilverlightEasing.exponential(exponent: 6),
    name: 'edit.lift.curve',
    provenance: WpMotionProvenance.provisional,
    source: 'fitted from start-screen-interactions-02 edit_entry_phone_r01-r03 '
        '(not a tracked pack)',
  );

  /// In edit mode every tile position, the lifted tile's included, scales by
  /// this about [editPlanePivot]. Fitted per frame from 7-8 tiles in each of
  /// `edit_entry_phone_r01`-`r03`: 0.900 +- 0.004, residuals at most 2 px.
  /// Tile sizes are separate: [editLiftedScale], [editRecededScale].
  static const editPlaneScale = WpMotionValue<double>(
    0.9,
    name: 'edit.plane.scale',
    provenance: WpMotionProvenance.provisional,
    source: 'fitted from start-screen-interactions-02 edit_entry_phone_r01-r03 '
        '(not a tracked pack)',
  );

  /// The point [editPlaneScale] scales about, as fractions (x, y) of the
  /// scroll viewport: the centre of the 480x800 screen, (240, 400). With it
  /// and 0.9, the lifted Phone's centre is predicted at (139.6, 184.5) and
  /// measured at (139.5, 184.5). Every trial is at scroll offset 0, so that
  /// the pivot follows the viewport when Start is scrolled is an assumption.
  static const editPlanePivot = WpMotionValue<(double, double)>(
    (0.5, 0.5),
    name: 'edit.plane.pivot',
    provenance: WpMotionProvenance.provisional,
    source: 'fitted from start-screen-interactions-02 edit_entry_phone_r01-r03 '
        '(not a tracked pack)',
  );

  /// The lifted tile's own scale after entering edit mode, as
  /// (milliseconds after entry, scale) keyframes. Natively the tile grows to
  /// about 1.04 (218 px) during the hold, about 450-1050 ms after touch-down,
  /// before entry; this grid only sees entry, so the rise from 1.0 in the
  /// first 100 ms is a bridge, not a measurement. Measured after entry in
  /// `edit_entry_phone_r01`-`r03`: about 1.05 (220 px) to about +260 ms,
  /// 0.98 (206-207 px) from about +350 to +600 ms, 1.0 from about +700 ms;
  /// frames are about 85 ms apart. In those trials the finger lifted about
  /// 190 ms after entry, so the drop from 1.05 may follow the release rather
  /// than entry: the two are confounded. With the finger down later in a
  /// drag (`live_reorder_phone_to_people_r03` frame 14) the lifted tile is
  /// 210 px.
  static const editLiftPop = WpMotionValue<List<(int, double)>>(
    [(0, 1.0), (100, 1.05), (260, 1.05), (350, 0.98), (600, 0.98), (700, 1.0)],
    name: 'edit.lift.pop',
    provenance: WpMotionProvenance.provisional,
    source:
        'fitted from start-screen-interactions-02 edit_entry_phone_r01-r03, '
        'except the first 100 ms (bridge; not a tracked pack)',
  );

  /// The newly lifted tile's own scale after a change of lifted tile (a tap
  /// on another tile), as (milliseconds after the change, scale)
  /// keyframes, on top of [editSelectDuration]. Measured from Kid's
  /// Corner's width in `tap_other_tile_r01`-`r02` (r03 unreadable): 204-214
  /// px at about +40 ms of motion, 216-218 at about +100, 211-212 at about
  /// +160, 210 (lifted) from about +220; net of the recede, about 1.04 at
  /// 100 ms and 1.0 by 200 ms, with no dip below 1.0 as after entry.
  static const editSelectPop = WpMotionValue<List<(int, double)>>(
    [(0, 1.0), (100, 1.04), (200, 1.0)],
    name: 'edit.select.pop',
    provenance: WpMotionProvenance.provisional,
    source: 'fitted from start-screen-interactions-02 '
        'edit_interactions_taps-tap_other_tile r01-r02 (not a tracked pack)',
  );

  /// The float: in edit mode each receded tile oscillates along one line.
  /// Fitted from 29 tile traces (residuals from the scaled rest position) in
  /// `resize_people_r01`, `resize_people_wide_r02`,
  /// `resize_people_medium_r03`: a shared period minimises the residual at
  /// 2.4-2.8 s. The windows are 2-2.5 s, about one period, so this is weakly
  /// determined.
  static const editFloatPeriod = WpMotionValue<Duration>(
    Duration(milliseconds: 2600),
    name: 'edit.float.period',
    provenance: WpMotionProvenance.provisional,
    source: 'fitted from start-screen-interactions-02 resize_people_r01, '
        'resize_people_wide_r02, resize_people_medium_r03 (not a tracked pack)',
  );

  /// The float's half-amplitude (x, y) in reference pixels (480-wide screen),
  /// x and y in phase: the best-sampled tiles fitted (3.4-4.5, 4.2-4.9),
  /// so the line runs about 50 degrees below horizontal and a tile travels
  /// about 12 px end to end. Tiles at the same moment are at different
  /// phases of it; which phase each tile gets is not fitted (the grid derives
  /// it from the tile's key). A common offset of about (-4, -2) px in the
  /// fits is not reproduced.
  static const editFloatAmplitude = WpMotionValue<(double, double)>(
    (3.9, 4.6),
    name: 'edit.float.amplitude',
    provenance: WpMotionProvenance.provisional,
    source: 'fitted from start-screen-interactions-02 resize_people_r01, '
        'resize_people_wide_r02, resize_people_medium_r03; per-tile phase '
        'invented (not a tracked pack)',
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

  /// Opacity of the tile being dragged, over black: accent (62, 101, 255)
  /// renders (53, 86, 216), 0.85 on each channel, from the first frame after
  /// the drag's first move to the last before release, and full again in
  /// the next frame, a step each way (`dwell_reorder_phone_to_people_r01`
  /// frames 8 and 57, `r03` frames 8 and 56; the frame at touch-down is
  /// still at full opacity). Whether the step comes at touch-down or at
  /// the first move is not resolved: they are one frame apart.
  static const editDraggedOpacity = WpMotionValue<double>(
    0.85,
    name: 'edit.dragged.opacity',
    provenance: WpMotionProvenance.provisional,
    source: 'measured in start-screen-interactions-02 '
        'dwell_reorder_phone_to_people_r01, r03 (not a tracked pack)',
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
    peopleTurnDuration,
    peopleTurnCurve,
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
    editExitDuration,
    editExitFadeDuration,
    editSelectDuration,
    editLiftedScale,
    editRecededScale,
    editRecededOpacity,
    editDraggedOpacity,
    editResizeDuration,
    editMakeRoomDuration,
    editMakeRoomHoverDelay,
    editMakeRoomHoverSlop,
    editLiftCurve,
    editPlaneScale,
    editPlanePivot,
    editLiftPop,
    editSelectPop,
    editFloatPeriod,
    editFloatAmplitude,
  ];
}
