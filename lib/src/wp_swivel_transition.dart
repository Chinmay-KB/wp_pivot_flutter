import 'package:flutter/widgets.dart';

import 'wp_storyboard.dart';
import 'wp_toolkit_transitions.dart';

// Source: Windows Phone Toolkit `SwivelTransition` (Transitions.cs and
// Transitions/Storyboards/Swivel*.xaml; WP8 build 4.2013.8.16), Copyright (c)
// Microsoft Corporation, distributed under the Microsoft Public License
// (MS-PL). See licenses/MS-PL.txt in the package source distribution.
// Values are from the Toolkit; no WP8.1 capture confirms them yet. The
// storyboards themselves are in [WpToolkitStoryboards].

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
  /// The storyboard of [mode].
  static WpToolkitStoryboard storyboard(WpSwivelMode mode) {
    switch (mode) {
      case WpSwivelMode.forwardIn:
        return WpToolkitStoryboards.swivelForwardIn;
      case WpSwivelMode.forwardOut:
        return WpToolkitStoryboards.swivelForwardOut;
      case WpSwivelMode.backwardIn:
        return WpToolkitStoryboards.swivelBackwardIn;
      case WpSwivelMode.backwardOut:
        return WpToolkitStoryboards.swivelBackwardOut;
      case WpSwivelMode.fullScreenIn:
        return WpToolkitStoryboards.swivelFullScreenIn;
      case WpSwivelMode.fullScreenOut:
        return WpToolkitStoryboards.swivelFullScreenOut;
    }
  }

  /// `RotationX` keyframes of [mode].
  static WpKeyframeTrack rotation(WpSwivelMode mode) =>
      storyboard(mode).rotationX!;

  /// `Opacity` keyframes of [mode].
  static WpKeyframeTrack opacity(WpSwivelMode mode) =>
      storyboard(mode).opacity!;

  /// Length of [mode]'s storyboard: 350 ms in, 250 ms out.
  static Duration duration(WpSwivelMode mode) => storyboard(mode).duration;

  /// `RotationX` in degrees and opacity, [elapsed] into [mode].
  static ({double rotationX, double opacity}) pose(
    WpSwivelMode mode,
    Duration elapsed,
  ) {
    final pose = storyboard(mode).poseAt(elapsed);
    return (rotationX: pose.rotationX, opacity: pose.opacity);
  }

  /// `Matrix4` perspective entry (3, 2), with `PlaneProjection.RotationX`
  /// mapped to [Matrix4.rotateX] as `WpTiltEffect` maps the Toolkit tilt's
  /// (checked against WP8.1 captures). Provisional: no swivel capture has
  /// measured the depth.
  static const perspective = WpToolkitStoryboards.perspective;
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

  /// Key of the transform's render object
  /// ([WpRenderStoryboardTransform]), for tests and measurement.
  static const transformKey = ValueKey<String>('wp-swivel-transform');

  @override
  Widget build(BuildContext context) {
    return WpStoryboardTransition(
      animation: animation,
      storyboard: WpSwivelMotion.storyboard(mode),
      transformKey: transformKey,
      child: child,
    );
  }
}
