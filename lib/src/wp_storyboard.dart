import 'package:flutter/animation.dart';

// Evaluates Silverlight `DoubleAnimationUsingKeyFrames` tracks, as the
// Windows Phone Toolkit's transition storyboards declare them.

/// One `EasingDoubleKeyFrame`: [value] at [milliseconds] (Toolkit
/// `KeyTime`s are whole milliseconds).
///
/// [curve] eases the segment that ends at this keyframe (Silverlight puts
/// a keyframe's `EasingFunction` on the interpolation into it); null is
/// linear. The first keyframe's curve is never used.
class WpKeyframe {
  const WpKeyframe(this.milliseconds, this.value, [this.curve]);

  final int milliseconds;
  final double value;
  final Curve? curve;

  Duration get time => Duration(milliseconds: milliseconds);
}

/// A `DoubleAnimationUsingKeyFrames`: one or more keyframes in time order.
///
/// Before the first keyframe the value is the first keyframe's; after the
/// last it holds the last one's (Silverlight's `HoldEnd` fill).
class WpKeyframeTrack {
  const WpKeyframeTrack(this.keyframes);

  final List<WpKeyframe> keyframes;

  /// The time of the last keyframe.
  Duration get duration => keyframes.last.time;

  /// The value [elapsed] after the storyboard starts.
  double valueAt(Duration elapsed) {
    final t = elapsed.inMicroseconds;
    if (t <= keyframes.first.time.inMicroseconds) return keyframes.first.value;
    for (var i = 1; i < keyframes.length; i++) {
      final to = keyframes[i];
      final end = to.time.inMicroseconds;
      if (t > end) continue;
      final from = keyframes[i - 1];
      final start = from.time.inMicroseconds;
      if (end <= start) return to.value;
      final linear = (t - start) / (end - start);
      final eased = to.curve?.transform(linear) ?? linear;
      return from.value + (to.value - from.value) * eased;
    }
    return keyframes.last.value;
  }
}
