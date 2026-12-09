import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'wp_phone_theme.dart';

// Geometry and storyboard from the WP8.1 SDK `ProgressRing` default style
// (`Windows Phone Kits\8.1\Include\abi\Xaml\Design\generic.xaml`) and its
// theme resources (`themeresources.xaml`). View pixels are converted with
// `wpViewPx` (x1.2 on WVGA, provisional).

/// One `SplineDoubleKeyFrame` of a dot's `RotateTransform.Angle`.
///
/// [spline] is the KeySpline of this key frame: it shapes the interpolation
/// from the previous key frame to this one. Null is linear.
@visibleForTesting
@immutable
class WpRingKeyFrame {
  const WpRingKeyFrame(this.time, this.angle, [this.spline]);

  final Duration time;
  final double angle;
  final Cubic? spline;
}

/// The SDK ProgressRing's geometry and `Active` storyboard.
@visibleForTesting
abstract final class WpProgressRingMotion {
  /// `ProgressRingThemeSize` 57.5 (69 px): the ring, and the control's
  /// minimum width and height.
  static const ringSize = 69.0;

  /// `ProgressRingElipseThemeSize` 6.5 (7.8 px, layout-rounded to 8).
  static const dotSize = 8.0;

  /// `ProgressRingElipseThemeMargin` 7.5 (9 px): each dot sits at this
  /// margin in the top-left corner of its rotating canvas.
  static const dotMargin = 9.0;

  /// `ProgressRingActiveBackgroundOpacity`: the `BackgroundOverlay` while
  /// active.
  static const overlayOpacity = 0.8;

  /// Width from which the `Large` size state shows the sixth dot. The SDK
  /// sets the state from code, not XAML: 60 view pixels is the WinRT
  /// ProgressRing's threshold. Provisional.
  static const largeThreshold = 72.0;

  /// Dot `n` starts 167 ms after dot `n - 1` (E1..E6 `BeginTime`).
  static const beginTimes = <Duration>[
    Duration.zero,
    Duration(milliseconds: 167),
    Duration(milliseconds: 334),
    Duration(milliseconds: 501),
    Duration(milliseconds: 668),
    Duration(milliseconds: 835),
  ];

  /// Each dot shows (opacity 1) from its begin time until 3.22 s later.
  static const visibleFor = Duration(milliseconds: 3220);

  /// One storyboard iteration: the last dot's begin time plus its opacity
  /// animation (3.47 s). `RepeatBehavior="Forever"` restarts it.
  static const period = Duration(milliseconds: 835 + 3470);

  /// E1R's key times and splines; every dot shares them. Only the angles
  /// differ ([angles]).
  static const _e1 = <WpRingKeyFrame>[
    WpRingKeyFrame(Duration.zero, -110),
    WpRingKeyFrame(
      Duration(milliseconds: 433),
      10,
      Cubic(0.02, 0.33, 0.38, 0.77),
    ),
    WpRingKeyFrame(Duration(milliseconds: 1200), 93),
    WpRingKeyFrame(
      Duration(milliseconds: 1617),
      205,
      Cubic(0.57, 0.17, 0.95, 0.75),
    ),
    WpRingKeyFrame(
      Duration(milliseconds: 2017),
      357,
      Cubic(0, 0.19, 0.07, 0.72),
    ),
    WpRingKeyFrame(Duration(milliseconds: 2783), 439),
    WpRingKeyFrame(
      Duration(milliseconds: 3217),
      585,
      Cubic(0, 0, 0.95, 0.37),
    ),
  ];

  /// The SDK's angles per dot (E1R..E6R), at the [_e1] key times. Each dot
  /// is 6 degrees behind the previous one, except at 2.017 s, where the SDK
  /// gives E5R 331 and E6R 325 (8 behind).
  static const angles = <List<double>>[
    [-110, 10, 93, 205, 357, 439, 585],
    [-116, 4, 87, 199, 351, 433, 579],
    [-122, -2, 81, 193, 345, 427, 573],
    [-128, -8, 75, 187, 339, 421, 567],
    [-134, -14, 69, 181, 331, 415, 561],
    [-140, -20, 63, 175, 325, 409, 555],
  ];

  /// Key frames of dot [index] (0..5).
  static List<WpRingKeyFrame> keyFrames(int index) => <WpRingKeyFrame>[
        for (var i = 0; i < _e1.length; i++)
          WpRingKeyFrame(_e1[i].time, angles[index][i], _e1[i].spline),
      ];

  static Duration _local(int index, Duration elapsed) {
    final t = elapsed.inMicroseconds % period.inMicroseconds;
    return Duration(microseconds: t) - beginTimes[index];
  }

  /// Opacity of dot [index] at [elapsed] since the ring became active.
  /// Before its begin time a dot has its style's opacity, 0.
  static double opacityAt(int index, Duration elapsed) {
    final local = _local(index, elapsed);
    return local >= Duration.zero && local < visibleFor ? 1 : 0;
  }

  /// Clockwise rotation of dot [index], in degrees, at [elapsed]. After its
  /// last key frame the angle holds (`FillBehavior.HoldEnd`); before its
  /// begin time it is the base value, 0 (and the dot is hidden).
  static double angleAt(int index, Duration elapsed) {
    final local = _local(index, elapsed);
    if (local < Duration.zero) return 0;
    final frames = keyFrames(index);
    for (var i = 1; i < frames.length; i++) {
      final to = frames[i];
      if (local <= to.time) {
        final from = frames[i - 1];
        final span = (to.time - from.time).inMicroseconds;
        final p = (local - from.time).inMicroseconds / span;
        final eased = to.spline?.transform(p) ?? p;
        return from.angle + (to.angle - from.angle) * eased;
      }
    }
    return frames.last.angle;
  }

  /// Centre of a dot at rotation 0, relative to the ring's centre: the dot's
  /// box is at ([dotMargin], [dotMargin]) in the ring's top-left corner.
  static Offset get restOffset {
    const c = dotMargin + dotSize / 2 - ringSize / 2;
    return const Offset(c, c);
  }

  /// Centre of dot [index] at [elapsed], relative to the ring's centre.
  static Offset dotCenter(int index, Duration elapsed) {
    final a = angleAt(index, elapsed) * math.pi / 180;
    final o = restOffset;
    // Clockwise on screen (y down).
    return Offset(
      o.dx * math.cos(a) - o.dy * math.sin(a),
      o.dx * math.sin(a) + o.dy * math.cos(a),
    );
  }
}

/// The WP8.1 `ProgressRing`: accent dots that chase each other round a
/// 69 px ring while [isActive].
///
/// Each dot follows the SDK storyboard: it starts 167 ms after the previous
/// one, sweeps from about -110° to 585° through six KeySpline segments, and
/// hides after 3.22 s; the loop repeats every 4.305 s. Five dots show when
/// the control is under 72 px wide, six from 72 px (the `Small` and `Large`
/// size states; the threshold is provisional).
///
/// As in the template, the control stretches to fill its slot and, while
/// active, covers it with [backgroundColor] (default `PhoneBackgroundBrush`)
/// at 0.8 opacity: the template's full-screen `BackgroundOverlay`. Pass a
/// transparent [backgroundColor] to keep what is behind visible. Inactive,
/// it paints nothing. With reduced motion the dots stand still at their
/// positions 1 s into the loop.
class WpProgressRing extends StatefulWidget {
  const WpProgressRing({
    super.key,
    this.isActive = true,
    this.color,
    this.backgroundColor,
    this.semanticLabel,
  });

  final bool isActive;

  /// The dots' colour (`ProgressBarIndeterminateForegroundThemeBrush`, the
  /// accent). Defaults to the [WpPhoneTheme] accent.
  final Color? color;

  /// The overlay colour. Defaults to the [WpPhoneTheme] background.
  final Color? backgroundColor;
  final String? semanticLabel;

  /// Key of the [CustomPaint] with a [WpProgressRingPainter].
  @visibleForTesting
  static const paintKey = ValueKey<String>('wp-progress-ring');

  /// Pose shown when animations are disabled.
  @visibleForTesting
  static const reducedMotionPose = Duration(seconds: 1);

  @override
  State<WpProgressRing> createState() => _WpProgressRingState();
}

class _WpProgressRingState extends State<WpProgressRing>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: WpProgressRingMotion.period,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(covariant WpProgressRing oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isActive && !oldWidget.isActive) _controller.value = 0;
    _sync();
  }

  void _sync() {
    final animate = widget.isActive && !MediaQuery.disableAnimationsOf(context);
    if (animate && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!animate && _controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = WpPhoneTheme.of(context);
    final reduced = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      container: true,
      label: widget.semanticLabel,
      value: widget.isActive ? 'In progress' : null,
      // Stretch to the slot, as the template's HorizontalAlignment and
      // VerticalAlignment do; unbounded, take the 69 px minimum.
      child: LayoutBuilder(
        builder: (context, constraints) => AnimatedBuilder(
          animation: _controller,
          builder: (context, _) => CustomPaint(
            key: WpProgressRing.paintKey,
            size: constraints.constrain(
              Size(
                constraints.hasBoundedWidth
                    ? math.max(
                        constraints.maxWidth,
                        WpProgressRingMotion.ringSize,
                      )
                    : WpProgressRingMotion.ringSize,
                constraints.hasBoundedHeight
                    ? math.max(
                        constraints.maxHeight,
                        WpProgressRingMotion.ringSize,
                      )
                    : WpProgressRingMotion.ringSize,
              ),
            ),
            painter: WpProgressRingPainter(
              isActive: widget.isActive,
              elapsed: reduced
                  ? WpProgressRing.reducedMotionPose
                  : WpProgressRingMotion.period * _controller.value,
              color: widget.color ?? theme.accentColor,
              backgroundColor: widget.backgroundColor ?? theme.backgroundColor,
            ),
          ),
        ),
      ),
    );
  }
}

/// Paints the ProgressRing overlay and dots. The getters are what [paint]
/// draws.
@visibleForTesting
class WpProgressRingPainter extends CustomPainter {
  WpProgressRingPainter({
    required this.isActive,
    required this.elapsed,
    required this.color,
    required this.backgroundColor,
  });

  final bool isActive;
  final Duration elapsed;
  final Color color;
  final Color backgroundColor;

  /// Number of dots for a control [width] px wide.
  static int dotCount(double width) =>
      width >= WpProgressRingMotion.largeThreshold ? 6 : 5;

  /// The ring's box, centred in [size] (`Ring`, `Grid.Row="1"`, centred).
  static Rect ringRect(Size size) => Rect.fromCenter(
        center: size.center(Offset.zero),
        width: WpProgressRingMotion.ringSize,
        height: WpProgressRingMotion.ringSize,
      );

  /// Visible dots as (centre, opacity) for a control of [size].
  List<(Offset, double)> dots(Size size) {
    if (!isActive) return const [];
    final centre = ringRect(size).center;
    return <(Offset, double)>[
      for (var i = 0; i < dotCount(size.width); i++)
        if (WpProgressRingMotion.opacityAt(i, elapsed) > 0)
          (
            centre + WpProgressRingMotion.dotCenter(i, elapsed),
            WpProgressRingMotion.opacityAt(i, elapsed),
          ),
    ];
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (!isActive) return;
    // BackgroundOverlay: the Background brush at the active opacity.
    canvas.saveLayer(
      Offset.zero & size,
      Paint()
        ..color = const Color(0xff000000).withAlpha(
          (255 * WpProgressRingMotion.overlayOpacity).round(),
        ),
    );
    canvas.drawRect(Offset.zero & size, Paint()..color = backgroundColor);
    canvas.restore();
    final paint = Paint()..color = color;
    for (final (centre, _) in dots(size)) {
      canvas.drawCircle(centre, WpProgressRingMotion.dotSize / 2, paint);
    }
  }

  @override
  bool shouldRepaint(covariant WpProgressRingPainter oldDelegate) =>
      oldDelegate.isActive != isActive ||
      oldDelegate.elapsed != elapsed ||
      oldDelegate.color != color ||
      oldDelegate.backgroundColor != backgroundColor;
}
