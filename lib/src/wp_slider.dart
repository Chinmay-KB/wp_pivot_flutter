import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Geometry from the WP8 dark-theme `PhoneSlider` control template.
@visibleForTesting
abstract final class WpSliderGeometry {
  static const height = 84.0;
  static const horizontalMargin = 12.0;
  static const trackTop = 22.0;
  static const trackHeight = 12.0;
  static const thumbTop = 16.0;
  static const thumbWidth = 12.0;
  static const thumbHeight = 24.0;

  /// Distance from the press point a move must reach before the thumb
  /// follows the finger. Measured on the native control: a move to 21 px never
  /// starts a drag and one to 22 px always does, and the thumb follows from
  /// the move after that one.
  static const dragThreshold = 22.0;

  /// While dragging, the native thumb ignores a move that is less than this
  /// far from the last position it followed (measured: it moves in 2 px
  /// steps behind a finger moving 1 px at a time).
  static const dragStep = 2.0;
}

/// A controlled slider using the Windows Phone 8 track and thumb anatomy.
class WpSlider extends StatefulWidget {
  const WpSlider({
    super.key,
    required this.value,
    required this.onChanged,
    this.min = 0,
    this.max = 10,
    this.divisions,
    this.accentColor = const Color(0xff3e65ff),
    this.trackColor = const Color(0xff1f1f1f),
    this.thumbColor = Colors.white,
    this.semanticLabel,
    this.autofocus = false,
  })  : assert(max > min),
        assert(value >= min && value <= max),
        assert(divisions == null || divisions > 0);

  final double value;
  final double min;
  final double max;
  final int? divisions;
  final ValueChanged<double>? onChanged;
  final Color accentColor;
  final Color trackColor;
  final Color thumbColor;
  final String? semanticLabel;
  final bool autofocus;

  /// Key of the [CustomPaint] that draws the track, fill and thumb.
  @visibleForTesting
  static const trackKey = ValueKey<String>('wp-slider-track');

  @override
  State<WpSlider> createState() => _WpSliderState();
}

class _WpSliderState extends State<WpSlider> {
  late final FocusNode _focusNode;

  bool get _enabled => widget.onChanged != null;
  double get _range => widget.max - widget.min;
  double get _normalized => (widget.value - widget.min) / _range;

  @override
  void initState() {
    super.initState();
    _focusNode = FocusNode(debugLabel: 'WpSlider');
  }

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  double _quantize(double value) {
    final clamped = value.clamp(widget.min, widget.max).toDouble();
    final divisions = widget.divisions;
    if (divisions == null) return clamped;
    final step = _range / divisions;
    return widget.min + ((clamped - widget.min) / step).round() * step;
  }

  void _setFromX(double x, double width, TextDirection direction) {
    if (!_enabled) return;
    final firstCenter =
        WpSliderGeometry.horizontalMargin + WpSliderGeometry.thumbWidth / 2;
    final usable = math.max(
      1.0,
      width -
          WpSliderGeometry.horizontalMargin * 2 -
          WpSliderGeometry.thumbWidth,
    );
    var t = ((x - firstCenter) / usable).clamp(0.0, 1.0);
    if (direction == TextDirection.rtl) t = 1 - t;
    final next = _quantize(widget.min + t * _range);
    if (next != widget.value) widget.onChanged!(next);
  }

  void _step(double direction) {
    if (!_enabled) return;
    final amount = _range / (widget.divisions ?? 10);
    final next = _quantize(widget.value + amount * direction);
    if (next != widget.value) widget.onChanged!(next);
  }

  @override
  Widget build(BuildContext context) {
    final direction = Directionality.of(context);
    final visualValue =
        direction == TextDirection.rtl ? 1 - _normalized : _normalized;
    final valueText = widget.value.toStringAsFixed(
      widget.value == widget.value.roundToDouble() ? 0 : 2,
    );
    return Semantics(
      container: true,
      slider: true,
      enabled: _enabled,
      label: widget.semanticLabel,
      value: valueText,
      increasedValue: _quantize(
        widget.value + _range / (widget.divisions ?? 10),
      ).toString(),
      decreasedValue: _quantize(
        widget.value - _range / (widget.divisions ?? 10),
      ).toString(),
      onIncrease: _enabled ? () => _step(1) : null,
      onDecrease: _enabled ? () => _step(-1) : null,
      child: FocusableActionDetector(
        focusNode: _focusNode,
        autofocus: widget.autofocus,
        enabled: _enabled,
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.arrowRight):
              DirectionalFocusIntent(TraversalDirection.right),
          SingleActivator(LogicalKeyboardKey.arrowLeft): DirectionalFocusIntent(
            TraversalDirection.left,
          ),
        },
        actions: <Type, Action<Intent>>{
          DirectionalFocusIntent: CallbackAction<DirectionalFocusIntent>(
            onInvoke: (intent) {
              final visualDirection =
                  intent.direction == TraversalDirection.right ? 1.0 : -1.0;
              _step(direction == TextDirection.rtl
                  ? -visualDirection
                  : visualDirection);
              return null;
            },
          ),
        },
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width =
                constraints.hasBoundedWidth ? constraints.maxWidth : 480.0;
            return RawGestureDetector(
              behavior: HitTestBehavior.opaque,
              gestures: <Type, GestureRecognizerFactory>{
                if (_enabled)
                  _PressDragRecognizer: GestureRecognizerFactoryWithHandlers<
                      _PressDragRecognizer>(
                    () => _PressDragRecognizer(debugOwner: this),
                    (recognizer) => recognizer.onPosition =
                        (position) => _setFromX(position.dx, width, direction),
                  ),
              },
              child: CustomPaint(
                key: WpSlider.trackKey,
                size: Size(width, WpSliderGeometry.height),
                painter: WpSliderPainter(
                  normalizedValue: visualValue,
                  enabled: _enabled,
                  textDirection: direction,
                  accentColor: widget.accentColor,
                  trackColor: widget.trackColor,
                  thumbColor: widget.thumbColor,
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// The native WP8 Slider takes the pointer on press: the thumb jumps to the
/// finger at once, and the page under it does not scroll. It stays there
/// until a move reaches [WpSliderGeometry.dragThreshold] from the press
/// point; from the next move on, it follows the finger. This recognizer
/// does the same by claiming the pointer as soon as it lands.
class _PressDragRecognizer extends OneSequenceGestureRecognizer {
  _PressDragRecognizer({super.debugOwner});

  ValueChanged<Offset>? onPosition;
  Offset? _down;
  Offset? _followed;
  bool _dragging = false;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    resolve(GestureDisposition.accepted);
    _down = _followed = event.localPosition;
    _dragging = false;
    onPosition?.call(event.localPosition);
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event is PointerMoveEvent) {
      final position = event.localPosition;
      if (!_dragging) {
        // The move that reaches the threshold starts the drag but does not
        // move the thumb; the next one does.
        _dragging =
            (position - _down!).distance >= WpSliderGeometry.dragThreshold;
      } else if ((position.dx - _followed!.dx).abs() >=
          WpSliderGeometry.dragStep) {
        _followed = position;
        onPosition?.call(position);
      }
    } else if (event is PointerUpEvent || event is PointerCancelEvent) {
      stopTrackingPointer(event.pointer);
    }
  }

  @override
  void didStopTrackingLastPointer(int pointer) {}

  @override
  String get debugDescription => 'WpSlider press-drag';
}

@visibleForTesting
class WpSliderPainter extends CustomPainter {
  const WpSliderPainter({
    required this.normalizedValue,
    required this.enabled,
    this.textDirection = TextDirection.ltr,
    required this.accentColor,
    required this.trackColor,
    required this.thumbColor,
  });

  final double normalizedValue;
  final bool enabled;
  final TextDirection textDirection;
  final Color accentColor;
  final Color trackColor;
  final Color thumbColor;

  /// `PhoneDisabledBrush`: the fill colour while disabled.
  static const disabledFillColor = Color(0x66ffffff);

  /// The template's Disabled state sets the track's opacity to 0.1.
  static const disabledTrackOpacity = 0.1;

  /// `HorizontalTrack`: the full-width bar inside the template margins.
  Rect trackRect(Size size) => Rect.fromLTWH(
        WpSliderGeometry.horizontalMargin,
        WpSliderGeometry.trackTop,
        math.max(0.0, size.width - WpSliderGeometry.horizontalMargin * 2),
        WpSliderGeometry.trackHeight,
      );

  /// `HorizontalCenterElement`: the thumb, moved along the track by value.
  Rect thumbRect(Size size) {
    final track = trackRect(size);
    final travel = math.max(0.0, track.width - WpSliderGeometry.thumbWidth);
    return Rect.fromLTWH(
      track.left + travel * normalizedValue.clamp(0.0, 1.0),
      WpSliderGeometry.thumbTop,
      WpSliderGeometry.thumbWidth,
      WpSliderGeometry.thumbHeight,
    );
  }

  /// The visible part of `HorizontalFill`, from the track's start edge to
  /// the thumb's centre.
  Rect fillRect(Size size) {
    final track = trackRect(size);
    final center = thumbRect(size).center.dx;
    return textDirection == TextDirection.ltr
        ? Rect.fromLTRB(track.left, track.top, center, track.bottom)
        : Rect.fromLTRB(center, track.top, track.right, track.bottom);
  }

  double get trackOpacity => enabled ? 1.0 : disabledTrackOpacity;

  Color get fillColor => enabled ? accentColor : disabledFillColor;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      trackRect(size),
      Paint()
        // `alpha` is deprecated in newer Flutter but is the only accessor on
        // the package's minimum SDK (3.22).
        // ignore: deprecated_member_use
        ..color = trackColor.withAlpha((trackColor.alpha * trackOpacity).round()),
    );
    canvas.drawRect(fillRect(size), Paint()..color = fillColor);
    canvas.drawRect(thumbRect(size), Paint()..color = thumbColor);
  }

  @override
  bool shouldRepaint(covariant WpSliderPainter oldDelegate) =>
      oldDelegate.normalizedValue != normalizedValue ||
      oldDelegate.enabled != enabled ||
      oldDelegate.textDirection != textDirection ||
      oldDelegate.accentColor != accentColor ||
      oldDelegate.trackColor != trackColor ||
      oldDelegate.thumbColor != thumbColor;
}
