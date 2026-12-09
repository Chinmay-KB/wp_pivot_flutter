import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'silverlight_easing.dart';
import 'wp_phone_theme.dart';
import 'wp_storyboard.dart';

// Source: Windows Phone Toolkit `SwivelTransition` (Transitions.cs and
// Transitions/Storyboards/Swivel*.xaml; WP8 build 4.2013.8.16), Copyright (c)
// Microsoft Corporation, distributed under the Microsoft Public License
// (MS-PL). See licenses/MS-PL.txt in the package source distribution.
// Values are from the Toolkit; no WP8.1 capture confirms them yet.

/// The six Toolkit `SwivelTransitionMode`s.
enum WpSwivelMode {
  /// A page arriving after a forward navigation.
  forwardIn,

  /// A page leaving on a forward navigation.
  forwardOut,

  /// A page or popup arriving after a backward navigation; the Toolkit
  /// `CustomMessageBox` opens with it.
  backwardIn,

  /// A page or popup leaving on a backward navigation; the Toolkit
  /// `CustomMessageBox` closes with it.
  backwardOut,

  /// A full-screen element arriving.
  fullScreenIn,

  /// A full-screen element leaving.
  fullScreenOut,
}

/// The Toolkit swivel storyboards.
///
/// Each mode animates the element's `PlaneProjection.RotationX` (degrees)
/// and `Opacity`. The projection has the default centre, so the element
/// turns about its horizontal centre line.
abstract final class WpSwivelMotion {
  static const _easeOut6 = SilverlightEasing.exponential(exponent: 6);
  static const _easeIn6 = SilverlightEasing.exponential(
    exponent: 6,
    mode: SilverlightEasingMode.easeIn,
  );
  static const _easeIn15 = SilverlightEasing.exponential(
    exponent: 15,
    mode: SilverlightEasingMode.easeIn,
  );
  static const _easeIn1 = SilverlightEasing.exponential(
    exponent: 1,
    mode: SilverlightEasingMode.easeIn,
  );

  /// The opacity of every "out" mode: 1, then 0 over the last 10 ms.
  static const _outOpacity = WpKeyframeTrack(<WpKeyframe>[
    WpKeyframe(0, 1),
    WpKeyframe(240, 1),
    WpKeyframe(250, 0),
  ]);

  static const _opaque = WpKeyframeTrack(<WpKeyframe>[
    WpKeyframe(0, 1),
  ]);

  /// `RotationX` keyframes of [mode].
  static WpKeyframeTrack rotation(WpSwivelMode mode) {
    switch (mode) {
      case WpSwivelMode.forwardIn:
        return const WpKeyframeTrack(<WpKeyframe>[
          WpKeyframe(0, -45),
          WpKeyframe(350, 0, _easeOut6),
        ]);
      case WpSwivelMode.forwardOut:
        return const WpKeyframeTrack(<WpKeyframe>[
          WpKeyframe(0, 0),
          WpKeyframe(250, 90, _easeIn15),
        ]);
      case WpSwivelMode.backwardIn:
        // Hidden while it turns -45 → -30 (linear), then shown as it
        // settles.
        return const WpKeyframeTrack(<WpKeyframe>[
          WpKeyframe(0, -45),
          WpKeyframe(200, -30),
          WpKeyframe(350, 0, _easeOut6),
        ]);
      case WpSwivelMode.backwardOut:
        return const WpKeyframeTrack(<WpKeyframe>[
          WpKeyframe(0, 0),
          WpKeyframe(250, 60, _easeIn6),
        ]);
      case WpSwivelMode.fullScreenIn:
        return const WpKeyframeTrack(<WpKeyframe>[
          WpKeyframe(0, -30),
          WpKeyframe(350, 0, _easeOut6),
        ]);
      case WpSwivelMode.fullScreenOut:
        return const WpKeyframeTrack(<WpKeyframe>[
          WpKeyframe(0, 0),
          WpKeyframe(250, 30, _easeIn1),
        ]);
    }
  }

  /// `Opacity` keyframes of [mode].
  static WpKeyframeTrack opacity(WpSwivelMode mode) {
    switch (mode) {
      case WpSwivelMode.forwardIn:
      case WpSwivelMode.fullScreenIn:
        return _opaque;
      case WpSwivelMode.backwardIn:
        return const WpKeyframeTrack(<WpKeyframe>[
          WpKeyframe(0, 0),
          WpKeyframe(200, 0),
          WpKeyframe(210, 1),
        ]);
      case WpSwivelMode.forwardOut:
      case WpSwivelMode.backwardOut:
      case WpSwivelMode.fullScreenOut:
        return _outOpacity;
    }
  }

  /// Length of [mode]'s storyboard: 350 ms in, 250 ms out.
  static Duration duration(WpSwivelMode mode) {
    final r = rotation(mode).duration;
    final o = opacity(mode).duration;
    return r > o ? r : o;
  }

  /// `RotationX` in degrees and opacity, [elapsed] into [mode].
  static ({double rotationX, double opacity}) pose(
    WpSwivelMode mode,
    Duration elapsed,
  ) {
    return (
      rotationX: rotation(mode).valueAt(elapsed),
      opacity: opacity(mode).valueAt(elapsed),
    );
  }

  /// `Matrix4` perspective entry (3, 2) at the 480-pixel reference width,
  /// with `PlaneProjection.RotationX` mapped to [Matrix4.rotateX] as
  /// `WpTiltEffect` maps the Toolkit tilt's (checked against WP8.1
  /// captures). Provisional: no swivel capture has measured the depth.
  static const perspective = -0.001;
}

/// Plays a Windows Phone Toolkit swivel on [child].
///
/// [animation] runs from 0 to 1 through [mode]'s storyboard, linearly in
/// time: drive it with a linear controller lasting
/// [WpSwivelMotion.duration]. The element turns about its horizontal centre
/// line, in perspective about its centre.
///
/// With reduced motion ([MediaQuery.disableAnimations]) there is no turn:
/// "in" modes show [child] at once and "out" modes hide it at once.
///
/// While [child] is hidden it ignores pointers and is hidden from
/// semantics.
class WpSwivelTransition extends StatelessWidget {
  const WpSwivelTransition({
    super.key,
    required this.animation,
    required this.mode,
    required this.child,
  });

  final Animation<double> animation;
  final WpSwivelMode mode;
  final Widget child;

  /// Key of the [Transform], for tests and measurement.
  static const transformKey = ValueKey<String>('wp-swivel-transform');

  bool get _isOut =>
      mode == WpSwivelMode.forwardOut ||
      mode == WpSwivelMode.backwardOut ||
      mode == WpSwivelMode.fullScreenOut;

  @override
  Widget build(BuildContext context) {
    final reduceMotion =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final width = MediaQuery.maybeOf(context)?.size.width;
    final referenceWidth = WpPhoneTheme.of(context).referenceWidth;
    final unit = width == null || width <= 0 ? 1.0 : width / referenceWidth;
    final total = WpSwivelMotion.duration(mode);
    return AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, child) {
        final progress = animation.value.clamp(0.0, 1.0);
        double rotationX;
        double opacity;
        if (reduceMotion) {
          rotationX = 0;
          opacity = _isOut && progress > 0 ? 0 : 1;
        } else {
          final pose = WpSwivelMotion.pose(mode, total * progress);
          rotationX = pose.rotationX;
          opacity = pose.opacity;
        }
        final matrix = Matrix4.identity();
        if (rotationX != 0) {
          matrix
            ..setEntry(3, 2, WpSwivelMotion.perspective / unit)
            ..rotateX(rotationX * math.pi / 180);
        }
        final hidden = opacity <= 0;
        return IgnorePointer(
          ignoring: hidden,
          child: ExcludeSemantics(
            excluding: hidden,
            child: Opacity(
              opacity: opacity,
              child: Transform(
                key: transformKey,
                alignment: Alignment.center,
                transform: matrix,
                child: child,
              ),
            ),
          ),
        );
      },
    );
  }
}
