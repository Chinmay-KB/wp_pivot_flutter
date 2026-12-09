import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'silverlight_easing.dart';
import 'wp_phone_theme.dart';
import 'wp_storyboard.dart';

// Source: Windows Phone Toolkit transitions (Transitions.cs and
// Transitions/Storyboards/*.xaml; WP8 build 4.2013.8.16), Copyright (c)
// Microsoft Corporation, distributed under the Microsoft Public License
// (MS-PL). See licenses/MS-PL.txt in the package source distribution. The
// storyboards are copied in research/components/page-transitions/. Their
// pixel values (slides of 200) are already 480-wide pixels. No WP8.1
// capture confirms them yet.

/// A Toolkit transition storyboard: keyframe tracks on an element's
/// `PlaneProjection` rotations (degrees), its `TranslateTransform` (480-wide
/// pixels) and its opacity.
///
/// The element turns about [centerOfRotation] (fractions of its size, the
/// projection's `CenterOfRotationX`/`Y`); the perspective is about its
/// centre, as `PlaneProjection`'s is.
@immutable
class WpToolkitStoryboard {
  const WpToolkitStoryboard({
    required this.name,
    this.rotationX,
    this.rotationY,
    this.rotationZ,
    this.translateX,
    this.translateY,
    this.opacity,
    this.centerOfRotation = const Offset(0.5, 0.5),
    this.leaves = false,
  });

  /// The Toolkit's name for it, such as `TurnstileForwardIn`.
  final String name;
  final WpKeyframeTrack? rotationX;
  final WpKeyframeTrack? rotationY;
  final WpKeyframeTrack? rotationZ;
  final WpKeyframeTrack? translateX;
  final WpKeyframeTrack? translateY;
  final WpKeyframeTrack? opacity;
  final Offset centerOfRotation;

  /// Whether it takes the element away (an "out" storyboard). With reduced
  /// motion such a storyboard hides the element at once instead of playing.
  final bool leaves;

  Iterable<WpKeyframeTrack> get _tracks => <WpKeyframeTrack?>[
        rotationX,
        rotationY,
        rotationZ,
        translateX,
        translateY,
        opacity,
      ].whereType<WpKeyframeTrack>();

  /// The time of the last keyframe on any track.
  Duration get duration => _tracks.fold(
        Duration.zero,
        (longest, track) => track.duration > longest ? track.duration : longest,
      );

  /// The pose [elapsed] after the storyboard starts.
  WpStoryboardPose poseAt(Duration elapsed) => WpStoryboardPose(
        rotationX: rotationX?.valueAt(elapsed) ?? 0,
        rotationY: rotationY?.valueAt(elapsed) ?? 0,
        rotationZ: rotationZ?.valueAt(elapsed) ?? 0,
        translateX: translateX?.valueAt(elapsed) ?? 0,
        translateY: translateY?.valueAt(elapsed) ?? 0,
        opacity: opacity?.valueAt(elapsed) ?? 1,
      );

  @override
  String toString() => 'WpToolkitStoryboard($name)';
}

/// One frame of a [WpToolkitStoryboard].
@immutable
class WpStoryboardPose {
  const WpStoryboardPose({
    this.rotationX = 0,
    this.rotationY = 0,
    this.rotationZ = 0,
    this.translateX = 0,
    this.translateY = 0,
    this.opacity = 1,
  });

  /// `PlaneProjection` rotations, in degrees, with Silverlight's signs.
  final double rotationX;
  final double rotationY;
  final double rotationZ;

  /// `TranslateTransform`, in logical pixels.
  final double translateX;
  final double translateY;
  final double opacity;

  static const rest = WpStoryboardPose();

  @override
  bool operator ==(Object other) =>
      other is WpStoryboardPose &&
      rotationX == other.rotationX &&
      rotationY == other.rotationY &&
      rotationZ == other.rotationZ &&
      translateX == other.translateX &&
      translateY == other.translateY &&
      opacity == other.opacity;

  @override
  int get hashCode => Object.hash(
      rotationX, rotationY, rotationZ, translateX, translateY, opacity);

  bool get isRest =>
      rotationX == 0 &&
      rotationY == 0 &&
      rotationZ == 0 &&
      translateX == 0 &&
      translateY == 0;

  /// The pose as a matrix for an element of [size], in its own
  /// coordinates: translated, then turned about [centerOfRotation] (a
  /// fraction of [size]), then seen in perspective from its centre.
  ///
  /// [unit] is logical pixels per 480-wide pixel: translations are
  /// multiplied by it and the perspective depth divided, so a page looks
  /// the same at any width.
  ///
  /// Signs follow `WpTiltEffect`, whose mapping of the Toolkit tilt was
  /// checked against WP8.1 captures: RotationX is [Matrix4.rotateX],
  /// RotationY is the opposite of [Matrix4.rotateY], both with perspective
  /// entry (3, 2) = [perspective]. RotationZ is the opposite of
  /// [Matrix4.rotateZ] (positive is anticlockwise on screen: the Toolkit's
  /// `RotateIn90Clockwise` runs from 90 to 0).
  Matrix4 matrix(
    Size size, {
    Offset centerOfRotation = const Offset(0.5, 0.5),
    double perspective = WpToolkitStoryboards.perspective,
    double unit = 1,
  }) {
    const toRadians = math.pi / 180;
    final cx = size.width / 2, cy = size.height / 2;
    final hx = centerOfRotation.dx * size.width;
    final hy = centerOfRotation.dy * size.height;
    final rotation = Matrix4.identity()
      ..rotateX(rotationX * toRadians)
      ..rotateY(-rotationY * toRadians)
      ..rotateZ(-rotationZ * toRadians);
    return Matrix4.translationValues(cx, cy, 0)
      ..multiply(Matrix4.identity()..setEntry(3, 2, perspective / unit))
      ..multiply(Matrix4.translationValues(hx - cx, hy - cy, 0))
      ..multiply(rotation)
      ..multiply(Matrix4.translationValues(-hx, -hy, 0))
      ..multiply(
          Matrix4.translationValues(translateX * unit, translateY * unit, 0));
  }
}

/// The Toolkit's transition storyboards.
abstract final class WpToolkitStoryboards {
  /// `Matrix4` perspective entry (3, 2): `WpTiltEffect`'s value. Provisional:
  /// no transition capture has measured the depth.
  static const perspective = -0.001;

  static const _easeOut6 = SilverlightEasing.exponential(exponent: 6);
  static const _easeIn6 = SilverlightEasing.exponential(
    exponent: 6,
    mode: SilverlightEasingMode.easeIn,
  );
  static const _easeIn15 = SilverlightEasing.exponential(
    exponent: 15,
    mode: SilverlightEasingMode.easeIn,
  );
  static const _easeOut1 = SilverlightEasing.exponential(exponent: 1);
  static const _easeIn1 = SilverlightEasing.exponential(
    exponent: 1,
    mode: SilverlightEasingMode.easeIn,
  );
  static const _sineOut = SilverlightEasing.sine();

  /// 1, then 0 over 240-250 ms: every Turnstile and Swivel "out".
  static const _vanish = WpKeyframeTrack(<WpKeyframe>[
    WpKeyframe(0, 1),
    WpKeyframe(240, 1),
    WpKeyframe(250, 0),
  ]);

  /// 0, then 1 by 10 ms.
  static const _appear = WpKeyframeTrack(<WpKeyframe>[
    WpKeyframe(0, 0),
    WpKeyframe(10, 1),
  ]);

  static const _opaque = WpKeyframeTrack(<WpKeyframe>[WpKeyframe(0, 1)]);

  // Turnstile: RotationY about the left edge (`CenterOfRotationX = 0`).

  static const turnstileForwardIn = WpToolkitStoryboard(
    name: 'TurnstileForwardIn',
    rotationY: WpKeyframeTrack(<WpKeyframe>[
      WpKeyframe(0, -80),
      WpKeyframe(350, 0, _easeOut6),
    ]),
    opacity: _appear,
    centerOfRotation: Offset(0, 0.5),
  );
  static const turnstileForwardOut = WpToolkitStoryboard(
    name: 'TurnstileForwardOut',
    rotationY: WpKeyframeTrack(<WpKeyframe>[
      WpKeyframe(0, 0),
      WpKeyframe(250, 50, _easeIn6),
    ]),
    opacity: _vanish,
    centerOfRotation: Offset(0, 0.5),
    leaves: true,
  );
  static const turnstileBackwardIn = WpToolkitStoryboard(
    name: 'TurnstileBackwardIn',
    rotationY: WpKeyframeTrack(<WpKeyframe>[
      WpKeyframe(0, 50),
      WpKeyframe(350, 0, _easeOut6),
    ]),
    opacity: _appear,
    centerOfRotation: Offset(0, 0.5),
  );
  static const turnstileBackwardOut = WpToolkitStoryboard(
    name: 'TurnstileBackwardOut',
    rotationY: WpKeyframeTrack(<WpKeyframe>[
      WpKeyframe(0, 0),
      WpKeyframe(250, -80, _easeIn6),
    ]),
    opacity: _vanish,
    centerOfRotation: Offset(0, 0.5),
    leaves: true,
  );

  // Swivel: RotationX about the centre (a default `PlaneProjection`).

  static const swivelForwardIn = WpToolkitStoryboard(
    name: 'SwivelForwardIn',
    rotationX: WpKeyframeTrack(<WpKeyframe>[
      WpKeyframe(0, -45),
      WpKeyframe(350, 0, _easeOut6),
    ]),
    opacity: _opaque,
  );
  static const swivelForwardOut = WpToolkitStoryboard(
    name: 'SwivelForwardOut',
    rotationX: WpKeyframeTrack(<WpKeyframe>[
      WpKeyframe(0, 0),
      WpKeyframe(250, 90, _easeIn15),
    ]),
    opacity: _vanish,
    leaves: true,
  );

  /// Hidden while it turns -45 → -30 (linear), then shown as it settles.
  static const swivelBackwardIn = WpToolkitStoryboard(
    name: 'SwivelBackwardIn',
    rotationX: WpKeyframeTrack(<WpKeyframe>[
      WpKeyframe(0, -45),
      WpKeyframe(200, -30),
      WpKeyframe(350, 0, _easeOut6),
    ]),
    opacity: WpKeyframeTrack(<WpKeyframe>[
      WpKeyframe(0, 0),
      WpKeyframe(200, 0),
      WpKeyframe(210, 1),
    ]),
  );
  static const swivelBackwardOut = WpToolkitStoryboard(
    name: 'SwivelBackwardOut',
    rotationX: WpKeyframeTrack(<WpKeyframe>[
      WpKeyframe(0, 0),
      WpKeyframe(250, 60, _easeIn6),
    ]),
    opacity: _vanish,
    leaves: true,
  );
  static const swivelFullScreenIn = WpToolkitStoryboard(
    name: 'SwivelFullScreenIn',
    rotationX: WpKeyframeTrack(<WpKeyframe>[
      WpKeyframe(0, -30),
      WpKeyframe(350, 0, _easeOut6),
    ]),
    opacity: _opaque,
  );
  static const swivelFullScreenOut = WpToolkitStoryboard(
    name: 'SwivelFullScreenOut',
    rotationX: WpKeyframeTrack(<WpKeyframe>[
      WpKeyframe(0, 0),
      WpKeyframe(250, 30, _easeIn1),
    ]),
    opacity: _vanish,
    leaves: true,
  );

  // Slide: a `TranslateTransform` of 200 pixels, fading with the same
  // exponential-6 ease out.

  static WpKeyframeTrack _move(double from, double to, int ms) =>
      WpKeyframeTrack(<WpKeyframe>[
        WpKeyframe(0, from),
        WpKeyframe(ms, to, _easeOut6),
      ]);

  static WpKeyframeTrack _fade(double from, double to, int ms) =>
      WpKeyframeTrack(<WpKeyframe>[
        WpKeyframe(0, from),
        WpKeyframe(ms, to, _easeOut6),
      ]);

  static final slideUpFadeIn = WpToolkitStoryboard(
    name: 'SlideUpFadeIn',
    translateY: _move(200, 0, 350),
    opacity: _fade(0, 1, 350),
  );
  static final slideUpFadeOut = WpToolkitStoryboard(
    name: 'SlideUpFadeOut',
    translateY: _move(0, -200, 250),
    opacity: _fade(1, 0, 250),
    leaves: true,
  );
  static final slideDownFadeIn = WpToolkitStoryboard(
    name: 'SlideDownFadeIn',
    translateY: _move(-200, 0, 350),
    opacity: _fade(0, 1, 350),
  );
  static final slideDownFadeOut = WpToolkitStoryboard(
    name: 'SlideDownFadeOut',
    translateY: _move(0, 200, 250),
    opacity: _fade(1, 0, 250),
    leaves: true,
  );
  static final slideLeftFadeIn = WpToolkitStoryboard(
    name: 'SlideLeftFadeIn',
    translateX: _move(200, 0, 500),
    opacity: _fade(0, 1, 500),
  );
  static final slideLeftFadeOut = WpToolkitStoryboard(
    name: 'SlideLeftFadeOut',
    translateX: _move(0, -200, 300),
    opacity: _fade(1, 0, 300),
    leaves: true,
  );
  static final slideRightFadeIn = WpToolkitStoryboard(
    name: 'SlideRightFadeIn',
    translateX: _move(-200, 0, 500),
    opacity: _fade(0, 1, 500),
  );
  static final slideRightFadeOut = WpToolkitStoryboard(
    name: 'SlideRightFadeOut',
    translateX: _move(0, 200, 300),
    opacity: _fade(1, 0, 300),
    leaves: true,
  );

  // Rotate: RotationZ about the centre, 250 ms, with a sine fade.

  static WpToolkitStoryboard _rotateIn(String name, double from) =>
      WpToolkitStoryboard(
        name: name,
        rotationZ: WpKeyframeTrack(<WpKeyframe>[
          WpKeyframe(0, from),
          WpKeyframe(250, 0, _easeOut1),
        ]),
        opacity: const WpKeyframeTrack(<WpKeyframe>[
          WpKeyframe(0, 0),
          WpKeyframe(250, 1, _sineOut),
        ]),
      );

  static WpToolkitStoryboard _rotateOut(String name, double to) =>
      WpToolkitStoryboard(
        name: name,
        rotationZ: WpKeyframeTrack(<WpKeyframe>[
          const WpKeyframe(0, 0),
          WpKeyframe(250, to, _easeIn1),
        ]),
        opacity: const WpKeyframeTrack(<WpKeyframe>[
          WpKeyframe(0, 1),
          WpKeyframe(250, 0, _sineOut),
        ]),
        leaves: true,
      );

  static final rotateIn90Clockwise = _rotateIn('RotateIn90Clockwise', 90);
  static final rotateIn90Counterclockwise =
      _rotateIn('RotateIn90Counterclockwise', -90);
  static final rotateIn180Clockwise = _rotateIn('RotateIn180Clockwise', 180);
  static final rotateIn180Counterclockwise =
      _rotateIn('RotateIn180Counterclockwise', -180);
  static final rotateOut90Clockwise = _rotateOut('RotateOut90Clockwise', -90);
  static final rotateOut90Counterclockwise =
      _rotateOut('RotateOut90Counterclockwise', 90);
  static final rotateOut180Clockwise =
      _rotateOut('RotateOut180Clockwise', -180);
  static final rotateOut180Counterclockwise =
      _rotateOut('RotateOut180Counterclockwise', 180);

  /// Roll: RotationZ 0 → 45 over 300 ms (exponential 6 out), then on to 90
  /// by 600 ms (linear), about the centre. It has no opacity track and ends
  /// turned, so it only takes an element away.
  static const roll = WpToolkitStoryboard(
    name: 'Roll',
    rotationZ: WpKeyframeTrack(<WpKeyframe>[
      WpKeyframe(0, 0),
      WpKeyframe(300, 45, _easeOut6),
      WpKeyframe(600, 90),
    ]),
    leaves: true,
  );
}

/// Plays a [WpToolkitStoryboard] on [child].
///
/// [animation] runs from 0 to 1 through the storyboard, linearly in time.
/// With reduced motion ([MediaQuery.disableAnimations]) nothing moves: a
/// storyboard that [WpToolkitStoryboard.leaves] hides [child] once
/// [animation] has started, and any other shows it.
///
/// While [child] is hidden it ignores pointers and is hidden from
/// semantics.
class WpStoryboardTransition extends StatelessWidget {
  const WpStoryboardTransition({
    super.key,
    required this.animation,
    required this.storyboard,
    required this.child,
    this.transformKey,
  });

  final Animation<double> animation;
  final WpToolkitStoryboard storyboard;
  final Widget child;

  /// Key for the transform's render object
  /// ([WpRenderStoryboardTransform]), for tests and measurement.
  final Key? transformKey;

  @override
  Widget build(BuildContext context) {
    final reduceMotion =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final total = storyboard.duration;
    return AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, child) {
        final progress = animation.value.clamp(0.0, 1.0);
        final WpStoryboardPose pose;
        if (reduceMotion) {
          pose = storyboard.leaves && progress > 0
              ? const WpStoryboardPose(opacity: 0)
              : WpStoryboardPose.rest;
        } else {
          pose = storyboard.poseAt(total * progress);
        }
        return WpStoryboardPoseView(
          pose: pose,
          centerOfRotation: storyboard.centerOfRotation,
          transformKey: transformKey,
          child: child!,
        );
      },
    );
  }
}

/// Shows [child] in [pose]: opacity, then the projection, scaled to the
/// screen width by [WpPhoneThemeData.referenceWidth].
class WpStoryboardPoseView extends StatelessWidget {
  const WpStoryboardPoseView({
    super.key,
    required this.pose,
    required this.child,
    this.centerOfRotation = const Offset(0.5, 0.5),
    this.transformKey,
  });

  final WpStoryboardPose pose;
  final Offset centerOfRotation;
  final Key? transformKey;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final hidden = pose.opacity <= 0;
    final width = MediaQuery.maybeOf(context)?.size.width;
    final referenceWidth = WpPhoneTheme.of(context).referenceWidth;
    final unit = width == null || width <= 0 ? 1.0 : width / referenceWidth;
    return IgnorePointer(
      ignoring: hidden,
      child: ExcludeSemantics(
        excluding: hidden,
        child: Opacity(
          opacity: pose.opacity.clamp(0.0, 1.0),
          child: _StoryboardTransform(
            key: transformKey,
            pose: pose,
            centerOfRotation: centerOfRotation,
            unit: unit,
            child: child,
          ),
        ),
      ),
    );
  }
}

class _StoryboardTransform extends SingleChildRenderObjectWidget {
  const _StoryboardTransform({
    super.key,
    required this.pose,
    required this.centerOfRotation,
    required this.unit,
    super.child,
  });

  final WpStoryboardPose pose;
  final Offset centerOfRotation;
  final double unit;

  @override
  WpRenderStoryboardTransform createRenderObject(BuildContext context) =>
      WpRenderStoryboardTransform(
        pose: pose,
        centerOfRotation: centerOfRotation,
        unit: unit,
      );

  @override
  void updateRenderObject(
    BuildContext context,
    WpRenderStoryboardTransform renderObject,
  ) {
    renderObject
      ..pose = pose
      ..centerOfRotation = centerOfRotation
      ..unit = unit;
  }
}

/// Paints its child in a [WpStoryboardPose], sized by its own layout.
class WpRenderStoryboardTransform extends RenderProxyBox {
  WpRenderStoryboardTransform({
    required WpStoryboardPose pose,
    required Offset centerOfRotation,
    double unit = 1,
  })  : _pose = pose,
        _centerOfRotation = centerOfRotation,
        _unit = unit;

  WpStoryboardPose get pose => _pose;
  WpStoryboardPose _pose;
  set pose(WpStoryboardPose value) {
    if (value == _pose) return;
    _pose = value;
    markNeedsPaint();
    markNeedsSemanticsUpdate();
  }

  Offset get centerOfRotation => _centerOfRotation;
  Offset _centerOfRotation;
  set centerOfRotation(Offset value) {
    if (value == _centerOfRotation) return;
    _centerOfRotation = value;
    markNeedsPaint();
  }

  /// Logical pixels per 480-wide pixel; see [WpStoryboardPose.matrix].
  double get unit => _unit;
  double _unit;
  set unit(double value) {
    if (value == _unit) return;
    _unit = value;
    markNeedsPaint();
  }

  /// The matrix the child is painted with (identity at rest).
  Matrix4 get effectiveTransform => _pose.isRest
      ? Matrix4.identity()
      : _pose.matrix(size, centerOfRotation: _centerOfRotation, unit: _unit);

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) =>
      hitTestChildren(result, position: position);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    return result.addWithPaintTransform(
      transform: effectiveTransform,
      position: position,
      hitTest: (result, position) =>
          super.hitTestChildren(result, position: position),
    );
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (child == null) return;
    if (_pose.isRest) {
      layer = null;
      context.paintChild(child!, offset);
      return;
    }
    layer = context.pushTransform(
      needsCompositing,
      offset,
      effectiveTransform,
      super.paint,
      oldLayer: layer is TransformLayer ? layer as TransformLayer? : null,
    );
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    transform.multiply(effectiveTransform);
  }
}
