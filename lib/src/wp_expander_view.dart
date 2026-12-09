import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'silverlight_easing.dart';
import 'wp_phone_theme.dart';
import 'wp_tilt_effect.dart';

// Source: Windows Phone Toolkit `ExpanderView` (ExpanderView.cs,
// Themes/Generic.xaml; WP8 build 4.2013.8.16), Copyright (c) Microsoft
// Corporation, distributed under the Microsoft Public License (MS-PL). See
// licenses/MS-PL.txt in the package source distribution. Values are
// 480-wide pixels, "from the Toolkit" until a capture confirms them. The
// line's colour is the SDK's `PhoneSubtleBrush` (v8.1 ThemeResources.xaml).

/// Geometry of [WpExpanderView], in 480-unit pixels.
@visibleForTesting
abstract final class WpExpanderViewGeometry {
  /// TK: the template's first column, `Width="41"`.
  static const gutter = 41.0;

  /// TK `Line`: `StrokeThickness="3"`, at the start of the second column,
  /// from the top of the expander row to the bottom of the items.
  static const lineWidth = 3.0;

  /// TK `Expander` and `ItemsCanvas`: `Margin="11,0,0,0"` in the second
  /// column, so the expander and the items start 52 pixels in.
  static const contentStart = gutter + 11;
}

/// Motion of [WpExpanderView].
@visibleForTesting
abstract final class WpExpanderViewMotion {
  /// TK `Collapsed` to `Expanded`: the items' canvas grows from 0 to the
  /// items' height over 0.15 s (`QuadraticEase` EaseOut) at full opacity.
  static const grow = Duration(milliseconds: 150);
  static const Curve growCurve = SilverlightEasing.quadratic();

  /// TK `Expanded` to `Collapsed`: the canvas shrinks to 0, fades to 0 and
  /// moves up 35 pixels over 0.15 s (`QuadraticEase` EaseInOut).
  static const shrink = Duration(milliseconds: 150);
  static const Curve shrinkCurve =
      SilverlightEasing.quadratic(mode: SilverlightEasingMode.easeInOut);
  static const shrinkLift = -35.0;

  /// TK `AnimateContainerDropDown`: on expanding, item `i` falls from -150
  /// to 0 by `225 + 35 i` ms and fades in from `75 + 35 i` ms to
  /// `250 + 35 i` ms (`QuadraticEase` EaseOut on each key frame).
  static const dropFrom = -150.0;
  static const dropLanded = 225;
  static const fadeEnd = 250;
  static const fadeLength = 175;
  static const step = 35;
  static const Curve dropCurve = SilverlightEasing.quadratic();

  /// Item [index]'s offset at [ms] after the expansion starts.
  static double dropOffset(int index, double ms) {
    final landed = dropLanded + step * index;
    if (ms >= landed) return 0;
    if (ms <= 0) return dropFrom;
    return dropFrom - dropFrom * dropCurve.transform(ms / landed);
  }

  /// Item [index]'s opacity at [ms] after the expansion starts.
  static double dropOpacity(int index, double ms) {
    final end = fadeEnd + step * index;
    final start = end - fadeLength;
    if (ms <= start) return 0;
    if (ms >= end) return 1;
    return dropCurve.transform((ms - start) / fadeLength);
  }

  /// The whole expansion, until item [count] - 1 has faded in.
  static Duration expand(int count) => Duration(
        milliseconds: math.max(
            grow.inMilliseconds, fadeEnd + step * math.max(0, count - 1)),
      );
}

/// A Windows Phone Toolkit `ExpanderView`: a header that opens to show a
/// list of items, as in the WP8 Mail and Messaging threads.
///
/// The layout is the Toolkit template's: [header] across the top, then
/// [expander] (usually a summary line) and, once expanded, [items], both
/// 52 pixels in. A 3-pixel subtle line runs down the 41-pixel gutter from
/// the expander to the last item. Tapping the header or the expander
/// toggles it, with the Toolkit's tilt; so do Space and Enter when it has
/// focus.
///
/// Expanding, the items area grows over 150 ms while each item falls 150
/// pixels into place and fades in, 35 ms after the one above it (the last
/// lands at 225 + 35 (n - 1) ms). Collapsing, the area shrinks, fades and
/// lifts 35 pixels over 150 ms. As in the Toolkit the items are not clipped
/// while the area changes size. Reduced motion jumps to the end.
///
/// [nonExpandable] shows [nonExpandableHeader] in place of the header,
/// expander and line, and keeps the view collapsed (TK `IsNonExpandable`).
///
/// [expanded] makes the expansion controlled: the view shows it and reports
/// taps through [onExpansionChanged]. Without it the view keeps its own
/// state, starting from [initiallyExpanded].
class WpExpanderView extends StatefulWidget {
  const WpExpanderView({
    super.key,
    required this.header,
    this.expander,
    this.items = const <Widget>[],
    this.expanded,
    this.initiallyExpanded = false,
    this.onExpansionChanged,
    this.nonExpandable = false,
    this.nonExpandableHeader,
    this.semanticLabel,
    this.enabled = true,
  });

  final Widget header;
  final Widget? expander;
  final List<Widget> items;
  final bool? expanded;
  final bool initiallyExpanded;
  final ValueChanged<bool>? onExpansionChanged;
  final bool nonExpandable;
  final Widget? nonExpandableHeader;
  final String? semanticLabel;

  /// When false, taps and keys do not toggle the view (TK `IsEnabled`; the
  /// template has no disabled look).
  final bool enabled;

  @visibleForTesting
  static const lineKey = ValueKey<String>('wp-expander-view-line');
  @visibleForTesting
  static const itemsKey = ValueKey<String>('wp-expander-view-items');
  @visibleForTesting
  static const headerKey = ValueKey<String>('wp-expander-view-header');

  /// Key of item [index]'s transform.
  @visibleForTesting
  static ValueKey<String> itemKey(int index) =>
      ValueKey<String>('wp-expander-view-item-$index');

  @override
  State<WpExpanderView> createState() => _WpExpanderViewState();
}

class _WpExpanderViewState extends State<WpExpanderView>
    with SingleTickerProviderStateMixin {
  late final AnimationController _motion = AnimationController(vsync: this);
  late bool _ownExpanded = widget.initiallyExpanded;

  /// The direction of the motion in [_motion]; null when at rest.
  bool? _expanding;

  final _HeightHolder _headerHeight = _HeightHolder();

  bool get _expanded =>
      !widget.nonExpandable && (widget.expanded ?? _ownExpanded);

  @override
  void initState() {
    super.initState();
    _motion.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        setState(() => _expanding = null);
      }
    });
  }

  @override
  void didUpdateWidget(covariant WpExpanderView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final was =
        !oldWidget.nonExpandable && (oldWidget.expanded ?? _ownExpanded);
    if (was != _expanded) _animate(_expanded);
  }

  @override
  void dispose() {
    _headerHeight.dispose();
    _motion.dispose();
    super.dispose();
  }

  void _animate(bool expanding) {
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _motion.stop();
      _expanding = null;
      return;
    }
    _expanding = expanding;
    _motion.duration = expanding
        ? WpExpanderViewMotion.expand(widget.items.length)
        : WpExpanderViewMotion.shrink;
    _motion.forward(from: 0);
  }

  void _toggle() {
    if (widget.nonExpandable || !widget.enabled) return;
    final next = !_expanded;
    if (widget.expanded == null) {
      setState(() => _ownExpanded = next);
      _animate(next);
    }
    widget.onExpansionChanged?.call(next);
  }

  @override
  Widget build(BuildContext context) {
    final theme = WpPhoneTheme.of(context);
    final subtle = theme.backgroundColor.computeLuminance() > 0.5
        ? const Color(0x66000000) // Light PhoneSubtleColor
        : const Color(0x99ffffff); // PhoneSubtleColor

    if (widget.nonExpandable) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (widget.nonExpandableHeader != null) widget.nonExpandableHeader!,
        ],
      );
    }

    final group = FocusableActionDetector(
      enabled: widget.enabled,
      shortcuts: const <ShortcutActivator, Intent>{
        SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
      },
      actions: <Type, Action<Intent>>{
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            _toggle();
            return null;
          },
        ),
      },
      child: Semantics(
        container: true,
        button: true,
        enabled: widget.enabled,
        expanded: _expanded,
        label: widget.semanticLabel,
        onTap: widget.enabled ? _toggle : null,
        child: WpTiltEffect(
          enabled: widget.enabled,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTap: _toggle,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                _ReportHeight(
                  holder: _headerHeight,
                  child: KeyedSubtree(
                    key: WpExpanderView.headerKey,
                    child: widget.header,
                  ),
                ),
                if (widget.expander != null)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(
                      start: WpExpanderViewGeometry.contentStart,
                    ),
                    child: widget.expander,
                  ),
              ],
            ),
          ),
        ),
      ),
    );

    final items = AnimatedBuilder(
      animation: _motion,
      builder: (context, _) {
        final expanding = _expanding;
        final elapsed =
            _motion.value * (_motion.duration?.inMicroseconds ?? 0) / 1000;
        double fraction;
        var opacity = 1.0;
        var lift = 0.0;
        if (expanding == true) {
          final p =
              math.min(1.0, elapsed / WpExpanderViewMotion.grow.inMilliseconds);
          fraction = WpExpanderViewMotion.growCurve.transform(p);
        } else if (expanding == false) {
          final e = WpExpanderViewMotion.shrinkCurve.transform(_motion.value);
          fraction = 1 - e;
          opacity = 1 - e;
          lift = WpExpanderViewMotion.shrinkLift * e;
        } else {
          fraction = _expanded ? 1 : 0;
          opacity = _expanded ? 1 : 0;
        }
        return Padding(
          padding: const EdgeInsetsDirectional.only(
            start: WpExpanderViewGeometry.contentStart,
          ),
          child: IgnorePointer(
            ignoring: !_expanded,
            child: ExcludeSemantics(
              excluding: !_expanded,
              child: Opacity(
                opacity: opacity,
                child: _ItemsCanvas(
                  key: WpExpanderView.itemsKey,
                  fraction: fraction,
                  offset: lift,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      for (var i = 0; i < widget.items.length; i++)
                        Opacity(
                          opacity: expanding == true
                              ? WpExpanderViewMotion.dropOpacity(i, elapsed)
                              : 1,
                          child: Transform.translate(
                            key: WpExpanderView.itemKey(i),
                            offset: Offset(
                              0,
                              expanding == true
                                  ? WpExpanderViewMotion.dropOffset(i, elapsed)
                                  : 0,
                            ),
                            child: widget.items[i],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );

    return Stack(
      children: <Widget>[
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[group, items],
        ),
        Positioned.fill(
          child: IgnorePointer(
            child: CustomPaint(
              key: WpExpanderView.lineKey,
              painter: WpExpanderLinePainter(
                header: _headerHeight,
                color: subtle,
                direction: Directionality.of(context),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Holds the header's height, set during layout and read when painting.
class _HeightHolder extends ChangeNotifier implements ValueListenable<double> {
  double _value = 0;
  @override
  double get value => _value;
  set value(double v) {
    if (v == _value) return;
    _value = v;
    notifyListeners();
  }
}

/// Records its child's height during layout, so the line can start below
/// the header.
class _ReportHeight extends SingleChildRenderObjectWidget {
  const _ReportHeight({required this.holder, required super.child});

  final _HeightHolder holder;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderReportHeight(holder);

  @override
  void updateRenderObject(
      BuildContext context, _RenderReportHeight renderObject) {
    renderObject.holder = holder;
  }
}

class _RenderReportHeight extends RenderProxyBox {
  _RenderReportHeight(this.holder);

  _HeightHolder holder;

  @override
  void performLayout() {
    super.performLayout();
    holder.value = size.height;
  }
}

/// Paints the Toolkit's `Line`: 3 pixels wide at the start of the second
/// column, from the top of the expander row to the bottom of the items.
@visibleForTesting
class WpExpanderLinePainter extends CustomPainter {
  WpExpanderLinePainter({
    required ValueListenable<double> header,
    required this.color,
    required this.direction,
  })  : _header = header,
        super(repaint: header);

  /// The header's height (the line starts there).
  final ValueListenable<double> _header;
  final Color color;
  final TextDirection direction;

  /// The line in the view's coordinates, for a view of [size].
  Rect lineRect(Size size) {
    final left = direction == TextDirection.rtl
        ? size.width -
            WpExpanderViewGeometry.gutter -
            WpExpanderViewGeometry.lineWidth
        : WpExpanderViewGeometry.gutter;
    final top = math.min(_header.value, size.height);
    return Rect.fromLTRB(
      left,
      top,
      left + WpExpanderViewGeometry.lineWidth,
      size.height,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(lineRect(size), Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant WpExpanderLinePainter oldDelegate) =>
      oldDelegate._header != _header ||
      oldDelegate.color != color ||
      oldDelegate.direction != direction;
}

/// The Toolkit's `ItemsCanvas`: as tall as [fraction] of its child, which
/// it lays out at its natural height and paints unclipped, moved down by
/// [offset].
class _ItemsCanvas extends SingleChildRenderObjectWidget {
  const _ItemsCanvas({
    super.key,
    required this.fraction,
    required this.offset,
    required super.child,
  });

  final double fraction;
  final double offset;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderItemsCanvas(fraction, offset);

  @override
  void updateRenderObject(
      BuildContext context, _RenderItemsCanvas renderObject) {
    renderObject
      ..fraction = fraction
      ..offset = offset;
  }
}

class _RenderItemsCanvas extends RenderShiftedBox {
  _RenderItemsCanvas(this._fraction, this._offset) : super(null);

  double _fraction;
  double _offset;

  set fraction(double v) {
    if (v == _fraction) return;
    _fraction = v;
    markNeedsLayout();
  }

  set offset(double v) {
    if (v == _offset) return;
    _offset = v;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    final child = this.child;
    if (child == null) {
      size = constraints.smallest;
      return;
    }
    child.layout(
      BoxConstraints(
        minWidth: constraints.maxWidth,
        maxWidth: constraints.maxWidth,
      ),
      parentUsesSize: true,
    );
    (child.parentData! as BoxParentData).offset = Offset(0, _offset);
    size = constraints.constrain(
      Size(constraints.maxWidth, child.size.height * _fraction),
    );
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    // Only what is inside the canvas takes touches.
    if (position.dy < 0 || position.dy >= size.height) return false;
    return super.hitTestChildren(result, position: position);
  }
}
