import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

/// Authoritative 89×38 ToggleSwitch chrome from batch-04 grok-toggle-audit-01.
@visibleForTesting
class WpToggleSwitchGeometry {
  static const trackWidth = 89.0;
  static const trackHeight = 38.0;
  static const frameTop = 2.0;
  static const frameHeight = 34.0;
  static const strokeWidth = 3.0;
  static const thumbWhiteWidth = 20.0;
  static const thumbSideWidth = 4.0;
  static const thumbOffWhiteLeft = 0.0;
  static const thumbOnWhiteLeft = 69.0;
  static const fillLeft = 7.0;
  static const fillTop = 9.0;
  static const fillRight = 65.0;
  static const fillBottom = 29.0;
  static const gutterOffLeft = 20.0;
  static const gutterOffRight = 24.0;
  static const gutterOnLeft = 65.0;
  static const gutterOnRight = 69.0;

  /// Thumb travel from off to on (Toolkit checked translation).
  static const travel = thumbOnWhiteLeft - thumbOffWhiteLeft;

  /// Width of the template's Auto switch column: the 136 px SwitchRoot minus
  /// its -22/-24 horizontal margins.
  static const switchColumnWidth = 90.0;

  /// Distance from the control's right edge to the painted track (measured
  /// natively: track right edge at 445 in a 456 px control).
  static const trackRightInset = 11.0;
}

/// A controlled, Windows Phone Toolkit-inspired on/off control.
///
/// [value] remains the source of truth: callers must update it after
/// [onChanged] is invoked. The visual proportions and animation are
/// provisional until they are calibrated against an emulator capture.
class WpToggleSwitch extends StatefulWidget {
  const WpToggleSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    this.header,
    this.onLabel = 'On',
    this.offLabel = 'Off',
    this.accentColor,
    this.duration = const Duration(milliseconds: 50),
    this.autofocus = false,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final String? header;
  final String onLabel;
  final String offLabel;

  /// The active Metro color. Defaults to the historical Phone blue.
  final Color? accentColor;
  final Duration duration;

  /// When true, requests focus on mount. Defaults to false so lists of switches
  /// do not compete for initial focus.
  final bool autofocus;

  /// Key of the header [Text], for fidelity probes and tests.
  @visibleForTesting
  static const headerKey = ValueKey<String>('wp-toggle-header');

  /// Key of the On/Off label [Text], for fidelity probes and tests.
  @visibleForTesting
  static const labelKey = ValueKey<String>('wp-toggle-label');

  /// Key of the painted track ([CustomPaint] with a [ToggleTrackPainter]).
  @visibleForTesting
  static const trackKey = ValueKey<String>('wp-toggle-track');

  @override
  State<WpToggleSwitch> createState() => _WpToggleSwitchState();
}

@visibleForTesting
class ToggleTrackPainter extends CustomPainter {
  ToggleTrackPainter({
    required this.value,
    required this.enabled,
    required this.thumbPosition,
    required this.accentColor,
  });

  final bool value;
  final bool enabled;
  final double thumbPosition;
  final Color accentColor;

  double get thumbWhiteLeft =>
      WpToggleSwitchGeometry.thumbOffWhiteLeft +
      thumbPosition *
          (WpToggleSwitchGeometry.thumbOnWhiteLeft -
              WpToggleSwitchGeometry.thumbOffWhiteLeft);

  (double left, double right) get gutterRange {
    final center = thumbWhiteLeft + WpToggleSwitchGeometry.thumbWhiteWidth / 2;
    if (center < WpToggleSwitchGeometry.trackWidth / 2) {
      return (
        thumbWhiteLeft + WpToggleSwitchGeometry.thumbWhiteWidth,
        thumbWhiteLeft +
            WpToggleSwitchGeometry.thumbWhiteWidth +
            WpToggleSwitchGeometry.thumbSideWidth,
      );
    }
    return (
      thumbWhiteLeft - WpToggleSwitchGeometry.thumbSideWidth,
      thumbWhiteLeft,
    );
  }

  // Painted geometry and colours. paint() draws from these getters, and the
  // wpfidelity probe reads them, so the probe always reports what is drawn.

  /// Colour of the frame strokes and the thumb.
  Color get chromeColor => Colors.white;

  /// Colour of the "on" fill inside the frame.
  /// The Toolkit's Disabled state paints the fill in PhoneForegroundColor;
  /// the widget dims the whole switch to 0.3 opacity.
  Color get fillColor => enabled ? accentColor : Colors.white;

  /// Colour behind the track and of the gutter beside the thumb.
  Color get backgroundColor => Colors.black;

  /// The stroked frame (native `SwitchBottom`), in painter coordinates.
  Rect get frameRect => const Rect.fromLTWH(
        0,
        WpToggleSwitchGeometry.frameTop,
        WpToggleSwitchGeometry.trackWidth,
        WpToggleSwitchGeometry.frameHeight,
      );

  /// The accent fill, or null when off.
  Rect? get fillRect => value
      ? const Rect.fromLTRB(
          WpToggleSwitchGeometry.fillLeft,
          WpToggleSwitchGeometry.fillTop,
          WpToggleSwitchGeometry.fillRight,
          WpToggleSwitchGeometry.fillBottom,
        )
      : null;

  /// The thumb's chrome-coloured body (native `ThumbCenter`).
  Rect get thumbRect => Rect.fromLTWH(
        thumbWhiteLeft,
        0,
        WpToggleSwitchGeometry.thumbWhiteWidth,
        WpToggleSwitchGeometry.trackHeight,
      );

  /// The thumb including its background-coloured sides (native
  /// `SwitchThumb`). Only the side facing the track interior is painted
  /// ([gutterRange]); the outer side falls outside the frame.
  Rect get thumbOuterRect => Rect.fromLTRB(
        thumbRect.left - WpToggleSwitchGeometry.thumbSideWidth,
        thumbRect.top,
        thumbRect.right + WpToggleSwitchGeometry.thumbSideWidth,
        thumbRect.bottom,
      );

  @override
  void paint(Canvas canvas, Size size) {
    final black = Paint()..color = backgroundColor;
    final chrome = Paint()..color = chromeColor;
    canvas.drawRect(
      Rect.fromLTWH(
        0,
        0,
        WpToggleSwitchGeometry.trackWidth,
        WpToggleSwitchGeometry.trackHeight,
      ),
      black,
    );

    final (gutterLeft, gutterRight) = gutterRange;
    final frame = frameRect;
    final frameBottom = frame.bottom;

    void rect(
      Paint paint,
      double left,
      double top,
      double right,
      double bottom,
    ) {
      if (right > left && bottom > top) {
        canvas.drawRect(Rect.fromLTRB(left, top, right, bottom), paint);
      }
    }

    for (final yRange in <(double, double)>[
      (frame.top, frame.top + WpToggleSwitchGeometry.strokeWidth),
      (frameBottom - WpToggleSwitchGeometry.strokeWidth, frameBottom),
    ]) {
      rect(chrome, 0, yRange.$1, gutterLeft, yRange.$2);
      rect(
        chrome,
        gutterRight,
        yRange.$1,
        WpToggleSwitchGeometry.trackWidth,
        yRange.$2,
      );
    }

    rect(
      chrome,
      0,
      WpToggleSwitchGeometry.frameTop,
      WpToggleSwitchGeometry.strokeWidth,
      frameBottom,
    );
    rect(
      chrome,
      WpToggleSwitchGeometry.trackWidth - WpToggleSwitchGeometry.strokeWidth,
      WpToggleSwitchGeometry.frameTop,
      WpToggleSwitchGeometry.trackWidth,
      frameBottom,
    );

    final fill = fillRect;
    if (fill != null) {
      rect(
        Paint()..color = fillColor,
        fill.left,
        fill.top,
        fill.right,
        fill.bottom,
      );
    }

    rect(black, gutterLeft, 0, gutterRight, WpToggleSwitchGeometry.trackHeight);
    final thumb = thumbRect;
    rect(chrome, thumb.left, thumb.top, thumb.right, thumb.bottom);
  }

  @override
  bool shouldRepaint(covariant ToggleTrackPainter oldDelegate) =>
      oldDelegate.value != value ||
      oldDelegate.enabled != enabled ||
      oldDelegate.thumbPosition != thumbPosition ||
      oldDelegate.accentColor != accentColor;
}

class _WpToggleSwitchState extends State<WpToggleSwitch> {
  static const _tapSlop = 18.0;

  /// The Toolkit's Disabled state sets Opacity 0.3. Silverlight composites it
  /// by truncation (white at 0.3 over black is #4C4C4C in emulator stills),
  /// where Flutter rounds 0.3 x 255 to 77; 76/255 reproduces the native pixel.
  static const _disabledOpacity = 76 / 255;

  bool _dragging = false;
  double _dragValue = 0;
  double _dragStartX = 0;
  double _dragLatestX = 0;
  bool _pointerMoved = false;
  bool _pointerCancelled = false;
  late final FocusNode _focusNode;
  bool _showFocusHighlight = false;
  bool _keyboardInteraction = false;
  bool _suppressKeyboardFocusHighlight = false;

  bool get _enabled => widget.onChanged != null;

  @override
  void initState() {
    super.initState();
    _focusNode = FocusNode(debugLabel: 'WpToggleSwitch');
  }

  @override
  void didUpdateWidget(covariant WpToggleSwitch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.onChanged == null || oldWidget.value != widget.value) {
      _dragging = false;
      _dragValue = widget.value ? 1 : 0;
      _pointerMoved = false;
      _pointerCancelled = false;
    }
  }

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  void _request(bool next) {
    if (!_enabled || next == widget.value) return;
    widget.onChanged!(next);
  }

  void _dragStart(DragStartDetails details, TextDirection direction) {
    if (!_enabled) return;
    setState(() {
      _dragging = true;
      _dragValue = widget.value ? 1 : 0;
    });
  }

  double _valueAtX(double x, TextDirection direction) {
    final sign = direction == TextDirection.rtl ? -1.0 : 1.0;
    final startValue = widget.value ? 1.0 : 0.0;
    // The Toolkit moves the thumb 1:1 with the finger over its travel.
    return (startValue +
            (x - _dragStartX) * sign / WpToggleSwitchGeometry.travel)
        .clamp(0.0, 1.0);
  }

  void _dragUpdate(DragUpdateDetails details, TextDirection direction) {
    if (!_enabled || !_dragging) return;
    setState(() {
      _dragLatestX = details.globalPosition.dx;
      _dragValue = _valueAtX(_dragLatestX, direction);
    });
  }

  void _dragEnd(TextDirection direction, {bool cancelled = false}) {
    if (!_dragging) return;
    // Toolkit ToggleSwitchButton.OnManipulationCompleted: a drag that leaves
    // the thumb anywhere but its starting edge toggles; no midpoint rule.
    final start = widget.value ? 1.0 : 0.0;
    final moved = (_valueAtX(_dragLatestX, direction) - start).abs() > 1e-9;
    setState(() => _dragging = false);
    if (!cancelled && !_pointerCancelled && moved) _request(!widget.value);
  }

  Widget _buildTrack({
    required double thumbPosition,
    required Color accentColor,
  }) {
    final painter = ToggleTrackPainter(
      value: widget.value,
      enabled: _enabled,
      thumbPosition: thumbPosition,
      accentColor: accentColor,
    );
    return CustomPaint(
      key: WpToggleSwitch.trackKey,
      size: const Size(
        WpToggleSwitchGeometry.trackWidth,
        WpToggleSwitchGeometry.trackHeight,
      ),
      painter: painter,
    );
  }

  @override
  Widget build(BuildContext context) {
    final direction = Directionality.of(context);
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final activeColor = widget.accentColor ?? const Color(0xff3b5fff);
    final thumbPosition = _dragging ? _dragValue : (widget.value ? 1.0 : 0.0);
    // While dragging the thumb follows the finger instantly; on release the
    // same builder animates from the dragged position to the target, as the
    // Toolkit's generated visual transition does (50 ms, linear: #69, #75).
    final duration =
        reducedMotion || _dragging ? Duration.zero : widget.duration;
    final label = widget.value ? widget.onLabel : widget.offLabel;
    // Toolkit Generic.xaml: Header is PhoneFontFamilyNormal (Segoe WP)
    // PhoneFontSizeNormal (20) in PhoneSubtleBrush (#99FFFFFF); Content
    // inherits PhoneFontFamilyLight (Segoe WP Light) PhoneFontSizeLarge (32)
    // in PhoneForegroundBrush. Segoe WP lines are 1.33 x the font size with
    // the baseline where the font puts it (native TextBlocks: 26.6 px at 20,
    // 42.56 px at 32), and Silverlight applies no letter spacing. Built from
    // the ambient family, not a Material text style, whose height and letter
    // spacing would leak in.
    final family = DefaultTextStyle.of(context).style;
    TextStyle text(double size, FontWeight weight, Color color) => TextStyle(
          fontFamily: family.fontFamily,
          fontFamilyFallback: family.fontFamilyFallback,
          fontSize: size,
          fontWeight: weight,
          color: color,
          height: 1.33,
          leadingDistribution: TextLeadingDistribution.even,
          letterSpacing: 0,
          wordSpacing: 0,
        );
    final headerStyle = text(20, FontWeight.w400, const Color(0x99ffffff));
    final valueStyle = text(32, FontWeight.w300, Colors.white);

    Widget switchVisual = TweenAnimationBuilder<double>(
      tween: Tween<double>(end: thumbPosition),
      duration: duration,
      curve: Curves.linear,
      builder: (context, position, child) =>
          _buildTrack(thumbPosition: position, accentColor: activeColor),
    );

    switchVisual = SizedBox(
      width: WpToggleSwitchGeometry.trackWidth,
      height: WpToggleSwitchGeometry.trackHeight,
      child: Stack(
        clipBehavior: Clip.hardEdge,
        children: <Widget>[
          switchVisual,
          if (_showFocusHighlight && _keyboardInteraction)
            const Positioned.fill(
              child: IgnorePointer(
                child: SizedBox(
                  key: ValueKey('wp-toggle-focus-ring'),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border.fromBorderSide(
                        BorderSide(color: Colors.white, width: 1),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );

    // Native template (ToggleSwitch): Border > Grid Margin="12,5,12,42" with
    // the Header (margin -1,0,0,0) and Content (margin -1,1,0,-7) in a start
    // column, and the switch in an Auto end column (90 px wide), bottom
    // aligned. The painted track sits 11 px from the control's end edge.
    // The Disabled visual state sets opacity 0.3 on all three. Everything is
    // directional, so right-to-left layouts mirror.
    final texts = Padding(
      padding: const EdgeInsetsDirectional.only(
        end: WpToggleSwitchGeometry.switchColumnWidth,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (widget.header != null)
            _XamlMargin(
              start: -1,
              child: Text(
                widget.header!,
                key: WpToggleSwitch.headerKey,
                style: headerStyle,
              ),
            ),
          _XamlMargin(
            start: -1,
            top: 1,
            bottom: -7,
            child: Text(
              label,
              key: WpToggleSwitch.labelKey,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: valueStyle,
            ),
          ),
        ],
      ),
    );

    final content = Padding(
      padding: const EdgeInsets.fromLTRB(12, 5, 12, 42),
      child: Stack(
        clipBehavior: Clip.none,
        fit: StackFit.passthrough,
        children: <Widget>[
          _enabled ? texts : Opacity(opacity: _disabledOpacity, child: texts),
          PositionedDirectional(
            end: WpToggleSwitchGeometry.trackRightInset - 12,
            bottom: 0,
            child: _enabled
                ? switchVisual
                : Opacity(opacity: _disabledOpacity, child: switchVisual),
          ),
        ],
      ),
    );

    return FocusableActionDetector(
      focusNode: _focusNode,
      enabled: _enabled,
      autofocus: widget.autofocus,
      onFocusChange: (focused) {
        if (!focused) {
          if (_showFocusHighlight || _keyboardInteraction) {
            setState(() {
              _keyboardInteraction = false;
              _showFocusHighlight = false;
            });
          }
          return;
        }
        if (_suppressKeyboardFocusHighlight) return;
        if (FocusManager.instance.highlightMode ==
            FocusHighlightMode.traditional) {
          setState(() {
            _keyboardInteraction = true;
            _showFocusHighlight = _focusNode.hasFocus;
          });
        }
      },
      onShowFocusHighlight: (show) {
        final visible = show && _keyboardInteraction;
        if (_showFocusHighlight != visible) {
          setState(() => _showFocusHighlight = visible);
        }
      },
      shortcuts: const <ShortcutActivator, Intent>{
        SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
      },
      actions: <Type, Action<Intent>>{
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            if (!_keyboardInteraction) {
              setState(() {
                _keyboardInteraction = true;
                _showFocusHighlight = _focusNode.hasFocus;
              });
            }
            _request(!widget.value);
            return null;
          },
        ),
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _enabled
            ? () {
                if (!_pointerMoved) _request(!widget.value);
              }
            : null,
        onHorizontalDragStart:
            _enabled ? (details) => _dragStart(details, direction) : null,
        onHorizontalDragUpdate:
            _enabled ? (details) => _dragUpdate(details, direction) : null,
        onHorizontalDragEnd: _enabled ? (_) => _dragEnd(direction) : null,
        onHorizontalDragCancel:
            _enabled ? () => _dragEnd(direction, cancelled: true) : null,
        child: Listener(
          // Opaque: the whole control (including the gap between the text
          // and the switch) takes focus on pointer down, like the tap does.
          behavior: HitTestBehavior.opaque,
          onPointerDown: _enabled
              ? (event) {
                  _suppressKeyboardFocusHighlight = true;
                  _keyboardInteraction = false;
                  if (_showFocusHighlight) {
                    setState(() => _showFocusHighlight = false);
                  }
                  _focusNode.requestFocus();
                  _dragStartX = event.position.dx;
                  _dragLatestX = _dragStartX;
                  _pointerMoved = false;
                  _pointerCancelled = false;
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    _suppressKeyboardFocusHighlight = false;
                  });
                }
              : null,
          onPointerCancel: _enabled ? (_) => _pointerCancelled = true : null,
          onPointerMove: _enabled
              ? (event) {
                  _dragLatestX = event.position.dx;
                  _pointerMoved = _pointerMoved ||
                      (_dragLatestX - _dragStartX).abs() > _tapSlop;
                }
              : null,
          child: Semantics(
            container: true,
            toggled: widget.value,
            enabled: _enabled,
            label: widget.header == null ? label : '${widget.header}, $label',
            onTap: _enabled ? () => _request(!widget.value) : null,
            child: ExcludeSemantics(child: content),
          ),
        ),
      ),
    );
  }
}

/// A XAML-style margin: may be negative (the child overflows its slot), and
/// the child's size is rounded up to whole pixels as Silverlight's layout
/// rounding does (a 26.6 px text line occupies 27 px). [start] follows the
/// ambient text direction.
class _XamlMargin extends SingleChildRenderObjectWidget {
  const _XamlMargin({
    this.start = 0,
    this.top = 0,
    this.bottom = 0,
    required Widget super.child,
  });

  final double start;
  final double top;
  final double bottom;

  (double, double) _horizontal(BuildContext context) =>
      Directionality.of(context) == TextDirection.rtl ? (0, start) : (start, 0);

  @override
  RenderObject createRenderObject(BuildContext context) {
    final (left, right) = _horizontal(context);
    return _RenderXamlMargin(left, top, right, bottom);
  }

  @override
  void updateRenderObject(
      BuildContext context, _RenderXamlMargin renderObject) {
    final (left, right) = _horizontal(context);
    renderObject
      ..left = left
      ..top = top
      ..right = right
      ..bottom = bottom;
  }
}

class _RenderXamlMargin extends RenderShiftedBox {
  _RenderXamlMargin(this._left, this._top, this._right, this._bottom)
      : super(null);

  double _left, _top, _right, _bottom;
  set left(double v) => _update(() => _left = v);
  set top(double v) => _update(() => _top = v);
  set right(double v) => _update(() => _right = v);
  set bottom(double v) => _update(() => _bottom = v);
  void _update(VoidCallback change) {
    change();
    markNeedsLayout();
  }

  static double _ceil(double v) => (v - 1e-6).ceilToDouble();

  @override
  void performLayout() {
    final child = this.child;
    if (child == null) {
      size = constraints.smallest;
      return;
    }
    final horizontal = _left + _right;
    final vertical = _top + _bottom;
    final maxWidth = constraints.hasBoundedWidth
        ? (constraints.maxWidth - horizontal).clamp(0.0, double.infinity)
        : double.infinity;
    final maxHeight = constraints.hasBoundedHeight
        ? (constraints.maxHeight - vertical).clamp(0.0, double.infinity)
        : double.infinity;
    child.layout(
      BoxConstraints(maxWidth: maxWidth, maxHeight: maxHeight),
      parentUsesSize: true,
    );
    (child.parentData! as BoxParentData).offset = Offset(_left, _top);
    size = constraints.constrain(
      Size(
        (_ceil(child.size.width) + horizontal).clamp(0.0, double.infinity),
        (_ceil(child.size.height) + vertical).clamp(0.0, double.infinity),
      ),
    );
  }
}
