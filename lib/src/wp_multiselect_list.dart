import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart' show kTouchSlop;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'silverlight_easing.dart';
import 'wp_phone_theme.dart';

// Sources:
// - TK: Windows Phone Toolkit `MultiselectList` and `MultiselectItem`
//   (MultiselectList.cs, MultiselectItem.cs, Themes/Generic.xaml; WP8 build
//   4.2013.8.16), Copyright (c) Microsoft Corporation, distributed under the
//   Microsoft Public License (MS-PL). See licenses/MS-PL.txt in the package
//   source distribution. 480-wide pixels, "from the Toolkit" until a
//   capture confirms them.
// - SDK: the WP8.1 Silverlight `CheckBox` template (v8.1/Design/
//   System.Windows.xaml) that `MultiselectItem` puts in its `SelectBox`, and
//   its brushes (ThemeResources.xaml). This is the Silverlight check box the
//   Toolkit lays out against, not WpCheckBox (the Windows Runtime one).

/// Geometry of [WpMultiselectList] items, in 480-unit pixels.
@visibleForTesting
abstract final class WpMultiselectGeometry {
  /// TK `MultiselectItem` root `Grid MinHeight="52"`.
  static const minItemHeight = 52.0;

  /// TK `Presenter` `TranslateX`: 24 while closed, 86 while selecting. The
  /// content is clipped to its column.
  static const contentClosed = 24.0;
  static const contentOpened = 86.0;

  /// TK `OutterHintPanel`/`InnerHintPanel`: 24 wide. The outer one is
  /// accent-filled at the start edge; the inner one is transparent, over
  /// the content's first 24 pixels.
  static const hintWidth = 24.0;

  /// TK `OutterCover`: 86 wide while selecting; a tap toggles the item.
  static const coverWidth = 86.0;

  /// TK `SelectBox` `TranslateX`: -58 while closed, 0 while selecting.
  static const checkClosed = -58.0;

  /// TK `SelectBox` `Margin="12,-20,5,0"` around the SDK `CheckBox`, whose
  /// 32-pixel `CheckBackground` sits inside `PhoneTouchTargetLargeOverhang`
  /// (12,20): the square's top-left is at (24, 0) in the item.
  static const checkLeft = 24.0;
  static const checkTop = 0.0;

  /// SDK `CheckBackground`: 32 x 32, `PhoneBorderThickness` (3).
  static const checkSize = 32.0;
  static const checkBorder = 3.0;

  /// SDK `CheckMark`: a Fill-stretched path, 23 x 21, centred.
  static const markSize = Size(23, 21);
}

/// Motion of [WpMultiselectList] items.
@visibleForTesting
abstract final class WpMultiselectMotion {
  /// TK `ClosedToOpened`/`OpenedToClosed`/`ExposedToOpened`: the check box
  /// slides -58 → 0 and the content 24 → 86 (and back) over 0.15 s,
  /// `ExponentialEase` EaseIn, exponent 8.
  static const slide = Duration(milliseconds: 150);
  static const Curve slideCurve = SilverlightEasing.exponential(
    exponent: 8,
    mode: SilverlightEasingMode.easeIn,
  );

  /// TK `ClosedToExposed`/`ExposedToClosed`/`ExposedToOpened`: the accent
  /// hint fades in or out over 0.3 s, `QuadraticEase` EaseOut.
  static const hint = Duration(milliseconds: 300);
  static const Curve hintCurve = SilverlightEasing.quadratic();
}

/// The selection of a [WpMultiselectList]: whether it is in selection mode
/// (TK `IsSelectionEnabled`) and which items are selected.
///
/// As in the Toolkit, selecting the first item turns selection mode on,
/// unselecting the last turns it off, and turning it off unselects all.
class WpMultiselectController<T> extends ChangeNotifier {
  WpMultiselectController({bool selectionEnabled = false})
      : _selectionEnabled = selectionEnabled;

  bool _selectionEnabled;
  final Set<T> _selected = <T>{};

  bool get selectionEnabled => _selectionEnabled;

  /// TK `IsSelectionEnabled`. Turning it off clears the selection.
  set selectionEnabled(bool value) {
    if (value == _selectionEnabled) return;
    _selectionEnabled = value;
    if (!value) _selected.clear();
    notifyListeners();
  }

  /// TK `SelectedItems`, unmodifiable.
  Set<T> get selected => Set<T>.unmodifiable(_selected);

  bool isSelected(T item) => _selected.contains(item);

  /// Selects or unselects [item], with TK `OnSelectionChanged`'s rules.
  void setSelected(T item, bool selected) {
    final changed = selected ? _selected.add(item) : _selected.remove(item);
    if (!changed) return;
    if (_selected.isEmpty) {
      _selectionEnabled = false;
    } else if (_selected.length == 1 && selected) {
      _selectionEnabled = true;
    }
    notifyListeners();
  }

  void toggle(T item) => setSelected(item, !isSelected(item));

  /// Drops selected items no longer in [items] (TK `OnItemsChanged`).
  void retainAll(Iterable<T> items) {
    final keep = items.toSet();
    final before = _selected.length;
    _selected.removeWhere((item) => !keep.contains(item));
    if (_selected.length == before) return;
    if (_selected.isEmpty) _selectionEnabled = false;
    notifyListeners();
  }
}

/// A Windows Phone Toolkit `MultiselectList`, as in the WP8 Mail inbox.
///
/// Each item's content starts 24 pixels in. Touching the strip along the
/// start edge (or the content's first 24 pixels) shows a 24-pixel accent
/// hint (fading in over 0.3 s). Lifting without moving selects the item,
/// which turns selection mode on for the whole list; moving hides the hint
/// again. In selection mode a check box slides in from the start edge as
/// the content moves to 86 pixels (0.15 s, exponential ease-in), and a tap
/// anywhere on an item toggles it. Unselecting the last item, or turning
/// [WpMultiselectController.selectionEnabled] off (an app bar "select"
/// button usually does both ways), slides them back.
///
/// [itemInfoBuilder] adds TK `ContentInfo` at the item's end (the Mail
/// sample's time stamp); it does not move.
///
/// Outside selection mode a tap on the content calls [onItemTap]. In
/// selection mode a tap on the content toggles the item: the Toolkit leaves
/// that to the app (its sample does it in the item template), and toggles
/// only through the 86-pixel cover and the check box.
///
/// Items take focus. Space or Enter toggles a focused item in selection
/// mode and is the item tap otherwise.
///
/// Provisional: the Toolkit closes the hint on any movement of the touch;
/// this uses Flutter's touch slop. Items are laid out lazily, like the
/// Toolkit's virtualizing panel, and only visible items animate.
class WpMultiselectList<T> extends StatefulWidget {
  const WpMultiselectList({
    super.key,
    required this.items,
    required this.itemBuilder,
    this.itemInfoBuilder,
    this.controller,
    this.onItemTap,
    this.onSelectionChanged,
    this.hintPanelHeight,
    this.padding,
    this.scrollController,
    this.shrinkWrap = false,
    this.physics,
    this.enabled = true,
    this.accentColor,
  });

  final List<T> items;
  final Widget Function(BuildContext context, T item) itemBuilder;
  final Widget Function(BuildContext context, T item)? itemInfoBuilder;
  final WpMultiselectController<T>? controller;
  final ValueChanged<T>? onItemTap;

  /// Called with the selection after each change.
  final ValueChanged<Set<T>>? onSelectionChanged;

  /// TK `HintPanelHeight`: the hint's height from the item's top; null
  /// stretches it over the item.
  final double? hintPanelHeight;

  final EdgeInsetsGeometry? padding;
  final ScrollController? scrollController;
  final bool shrinkWrap;
  final ScrollPhysics? physics;

  /// When false, items take no touches or keys and the check boxes take
  /// `PhoneDisabledBrush` (SDK CheckBox `Disabled` state).
  final bool enabled;

  /// Overrides the theme's accent for the hint and the pressed check box.
  final Color? accentColor;

  /// Key of item [index]'s root.
  @visibleForTesting
  static ValueKey<String> itemKey(int index) =>
      ValueKey<String>('wp-multiselect-item-$index');

  /// Key of item [index]'s check box ([CustomPaint]).
  @visibleForTesting
  static ValueKey<String> checkKey(int index) =>
      ValueKey<String>('wp-multiselect-check-$index');

  /// Key of item [index]'s accent hint.
  @visibleForTesting
  static ValueKey<String> hintKey(int index) =>
      ValueKey<String>('wp-multiselect-hint-$index');

  /// Key of item [index]'s content.
  @visibleForTesting
  static ValueKey<String> contentKey(int index) =>
      ValueKey<String>('wp-multiselect-content-$index');

  @override
  State<WpMultiselectList<T>> createState() => _WpMultiselectListState<T>();
}

class _WpMultiselectListState<T> extends State<WpMultiselectList<T>> {
  WpMultiselectController<T>? _own;
  WpMultiselectController<T> get _controller =>
      widget.controller ?? (_own ??= WpMultiselectController<T>());

  @override
  void initState() {
    super.initState();
    _controller.addListener(_changed);
    _lastReported = _controller.selected;
  }

  @override
  void didUpdateWidget(covariant WpMultiselectList<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      (oldWidget.controller ?? _own)?.removeListener(_changed);
      if (widget.controller != null) {
        _own?.dispose();
        _own = null;
      }
      _controller.addListener(_changed);
      _lastReported = _controller.selected;
    }
    if (!identical(oldWidget.items, widget.items)) {
      _controller.retainAll(widget.items);
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_changed);
    _own?.dispose();
    super.dispose();
  }

  /// The selection last reported, so turning selection mode on or off
  /// with nothing selected reports nothing.
  late Set<T> _lastReported;

  void _changed() {
    final selected = _controller.selected;
    if (!setEquals(_lastReported, selected)) {
      _lastReported = selected;
      widget.onSelectionChanged?.call(selected);
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final enabled = _controller.selectionEnabled;
    return ListView.builder(
      controller: widget.scrollController,
      padding: widget.padding ?? EdgeInsets.zero,
      shrinkWrap: widget.shrinkWrap,
      physics: widget.physics,
      itemCount: widget.items.length,
      itemBuilder: (context, index) {
        final item = widget.items[index];
        return _WpMultiselectItem(
          key: WpMultiselectList.itemKey(index),
          index: index,
          selectionEnabled: enabled,
          selected: _controller.isSelected(item),
          hintPanelHeight: widget.hintPanelHeight,
          enabled: widget.enabled,
          accentColor: widget.accentColor,
          onSelected: (value) => _controller.setSelected(item, value),
          onContentTap:
              widget.onItemTap == null ? null : () => widget.onItemTap!(item),
          info: widget.itemInfoBuilder?.call(context, item),
          child: widget.itemBuilder(context, item),
        );
      },
    );
  }
}

/// TK `SelectionEnabledState`.
enum _ItemState { closed, exposed, opened }

class _WpMultiselectItem extends StatefulWidget {
  const _WpMultiselectItem({
    super.key,
    required this.index,
    required this.selectionEnabled,
    required this.selected,
    required this.hintPanelHeight,
    required this.enabled,
    required this.accentColor,
    required this.onSelected,
    required this.onContentTap,
    required this.info,
    required this.child,
  });

  final int index;
  final bool selectionEnabled;
  final bool selected;
  final double? hintPanelHeight;
  final bool enabled;
  final Color? accentColor;
  final ValueChanged<bool> onSelected;
  final VoidCallback? onContentTap;
  final Widget? info;
  final Widget child;

  @override
  State<_WpMultiselectItem> createState() => _WpMultiselectItemState();
}

class _WpMultiselectItemState extends State<_WpMultiselectItem>
    with TickerProviderStateMixin {
  late _ItemState _state =
      widget.selectionEnabled ? _ItemState.opened : _ItemState.closed;

  /// The running transition's progress (see [_slideT]).
  late final AnimationController _slide = AnimationController(
    vsync: this,
    duration: WpMultiselectMotion.slide,
    value: 1,
  );

  /// The running hint transition's progress (see [_hintOpacity]).
  late final AnimationController _hint = AnimationController(
    vsync: this,
    duration: WpMultiselectMotion.hint,
    value: 1,
  );

  bool _pressed = false;

  // Each transition runs its controller forward from 0; these say which
  // way. TK key frames ease the transition's own progress, so a closing
  // slide is not the opening one played backwards.
  late bool _slideOpening = widget.selectionEnabled;
  bool _hintShowing = false;

  /// 0: closed (check at -58, content at 24); 1: opened.
  double get _slideT {
    final eased = WpMultiselectMotion.slideCurve.transform(_slide.value);
    return _slideOpening ? eased : 1 - eased;
  }

  double get _hintOpacity {
    final eased = WpMultiselectMotion.hintCurve.transform(_hint.value);
    return _hintShowing ? eased : 1 - eased;
  }

  void _runSlide(bool opening) {
    _slideOpening = opening;
    if (_reduced) {
      _slide.value = 1;
    } else {
      _slide.forward(from: 0);
    }
  }

  void _runHint(bool showing, {bool animate = true}) {
    _hintShowing = showing;
    if (_reduced || !animate) {
      _hint.value = 1;
    } else {
      _hint.forward(from: 0);
    }
  }

  bool get _reduced => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  @override
  void didUpdateWidget(covariant _WpMultiselectItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selectionEnabled && _state != _ItemState.opened) {
      _go(_ItemState.opened);
    } else if (!widget.selectionEnabled && _state == _ItemState.opened) {
      _go(_ItemState.closed);
    }
  }

  @override
  void dispose() {
    _slide.dispose();
    _hint.dispose();
    super.dispose();
  }

  // TK visual transitions. Silverlight key frames start from their own
  // first value, not from where the property is.
  void _go(_ItemState next) {
    final from = _state;
    _state = next;
    switch ((from, next)) {
      case (_ItemState.closed, _ItemState.exposed):
        _runHint(true);
      case (_ItemState.exposed, _ItemState.closed):
        _runHint(false);
      case (_ItemState.exposed, _ItemState.opened):
        _runHint(false);
        _runSlide(true);
      case (_ItemState.closed, _ItemState.opened):
        _runHint(false, animate: false);
        _runSlide(true);
      case (_ItemState.opened, _ItemState.closed):
        _runHint(false, animate: false);
        _runSlide(false);
      default:
        break;
    }
    setState(() {});
  }

  // TK HintPanel_ManipulationStarted / Delta / Completed: the hint shows
  // as soon as the finger is down, any movement closes it, and lifting
  // without moving selects the item.
  Offset? _hintStart;

  void _hintDown(PointerDownEvent event) {
    if (_state != _ItemState.closed || _hintStart != null) return;
    _hintStart = event.position;
    _go(_ItemState.exposed);
  }

  void _hintMove(PointerMoveEvent event) {
    final start = _hintStart;
    if (start == null) return;
    if ((event.position - start).distance > kTouchSlop) _hintCancel(null);
  }

  void _hintCancel(PointerEvent? event) {
    if (_hintStart == null) return;
    _hintStart = null;
    if (_state == _ItemState.exposed) _go(_ItemState.closed);
  }

  void _hintUp(PointerUpEvent event) {
    if (_hintStart == null) return;
    _hintStart = null;
    if (_state == _ItemState.exposed) widget.onSelected(true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = WpPhoneTheme.of(context);
    final accent = widget.accentColor ?? theme.accentColor;
    final light = theme.backgroundColor.computeLuminance() > 0.5;
    // SDK PhoneRadioCheckBoxBorderBrush / CheckBrush (PhoneForegroundBrush),
    // PhoneDisabledBrush when disabled.
    final foreground = widget.enabled
        ? (light ? const Color(0xde000000) : const Color(0xffffffff))
        : (light ? const Color(0x4d000000) : const Color(0x66ffffff));
    final opened = _state == _ItemState.opened;
    final direction = Directionality.of(context);
    final rtl = direction == TextDirection.rtl;

    Widget hintStrip({required Widget child}) => Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _hintDown,
          onPointerMove: _hintMove,
          onPointerUp: _hintUp,
          onPointerCancel: _hintCancel,
          child: child,
        );

    final hintHeight = widget.hintPanelHeight;

    void activate() => widget.selectionEnabled
        ? widget.onSelected(!widget.selected)
        : widget.onContentTap?.call();

    final item = Semantics(
      container: true,
      selected: widget.selected,
      enabled: widget.enabled,
      onTap: widget.enabled ? activate : null,
      onLongPress: widget.enabled && !widget.selectionEnabled
          ? () => widget.onSelected(true)
          : null,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: WpMultiselectGeometry.minItemHeight,
        ),
        child: AnimatedBuilder(
          animation: Listenable.merge(<Listenable>[_slide, _hint]),
          builder: (context, _) {
            final t = _slideT;
            final contentX = WpMultiselectGeometry.contentClosed +
                (WpMultiselectGeometry.contentOpened -
                        WpMultiselectGeometry.contentClosed) *
                    t;
            final checkX = WpMultiselectGeometry.checkClosed * (1 - t);
            final hintOpacity = _hintOpacity;
            // TK: SelectBox is visible while opening, opened and closing.
            final checkVisible = opened || _slide.isAnimating;
            return Stack(
              clipBehavior: Clip.none,
              children: <Widget>[
                // Content (clipped to its column) and ContentInfo.
                Row(
                  key: const ValueKey<String>('content'),
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Expanded(
                      child: ClipRect(
                        child: _Shift(
                          dx: rtl ? -contentX : contentX,
                          child: GestureDetector(
                            key: WpMultiselectList.contentKey(widget.index),
                            behavior: HitTestBehavior.opaque,
                            excludeFromSemantics: true,
                            onTap: widget.selectionEnabled
                                ? () => widget.onSelected(!widget.selected)
                                : widget.onContentTap,
                            child: widget.child,
                          ),
                        ),
                      ),
                    ),
                    if (widget.info != null) widget.info!,
                  ],
                ),
                // InnerHintPanel: transparent, over the content's first 24.
                if (!opened)
                  PositionedDirectional(
                    key: const ValueKey<String>('inner-hint'),
                    start: WpMultiselectGeometry.contentClosed,
                    top: 0,
                    bottom: hintHeight == null ? 0 : null,
                    height: hintHeight,
                    width: WpMultiselectGeometry.hintWidth,
                    child: hintStrip(child: const SizedBox.expand()),
                  ),
                // OutterHintPanel: accent, at the start edge.
                PositionedDirectional(
                  key: const ValueKey<String>('outer-hint'),
                  start: 0,
                  top: 0,
                  bottom: hintHeight == null ? 0 : null,
                  height: hintHeight,
                  width: WpMultiselectGeometry.hintWidth,
                  child: IgnorePointer(
                    ignoring: opened,
                    child: hintStrip(
                      child: Opacity(
                        key: WpMultiselectList.hintKey(widget.index),
                        opacity: hintOpacity,
                        child: ColoredBox(color: accent),
                      ),
                    ),
                  ),
                ),
                // OutterCover: while selecting, a tap toggles the item.
                if (opened)
                  PositionedDirectional(
                    key: const ValueKey<String>('cover'),
                    start: 0,
                    top: 0,
                    bottom: 0,
                    width: WpMultiselectGeometry.coverWidth,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      excludeFromSemantics: true,
                      onTap: () => widget.onSelected(!widget.selected),
                    ),
                  ),
                // SelectBox.
                if (checkVisible)
                  PositionedDirectional(
                    key: const ValueKey<String>('select-box'),
                    start: WpMultiselectGeometry.checkLeft,
                    top: WpMultiselectGeometry.checkTop,
                    width: WpMultiselectGeometry.checkSize,
                    height: WpMultiselectGeometry.checkSize,
                    child: IgnorePointer(
                      ignoring: !opened,
                      child: _Shift(
                        dx: rtl ? -checkX : checkX,
                        // The SDK CheckBox: pressed, its square fills with
                        // the accent; a tap toggles IsChecked (bound to
                        // IsSelected).
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          excludeFromSemantics: true,
                          onTapDown: (_) => setState(() => _pressed = true),
                          onTapUp: (_) => setState(() => _pressed = false),
                          onTapCancel: () => setState(() => _pressed = false),
                          onTap: () => widget.onSelected(!widget.selected),
                          child: CustomPaint(
                            key: WpMultiselectList.checkKey(widget.index),
                            painter: WpMultiselectCheckPainter(
                              checked: widget.selected,
                              pressed: _pressed,
                              foreground: foreground,
                              accent: accent,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );

    return ExcludeFocus(
      excluding: !widget.enabled,
      child: IgnorePointer(
        ignoring: !widget.enabled,
        child: FocusableActionDetector(
          enabled: widget.enabled,
          shortcuts: const <ShortcutActivator, Intent>{
            SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
            SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          },
          actions: <Type, Action<Intent>>{
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) {
                activate();
                return null;
              },
            ),
          },
          child: item,
        ),
      ),
    );
  }
}

/// Moves its child by [dx] at paint and hit-test time, without changing
/// layout (a `RenderTransform` `TranslateX`).
class _Shift extends SingleChildRenderObjectWidget {
  const _Shift({required this.dx, required super.child});

  final double dx;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderShift(dx);

  @override
  void updateRenderObject(BuildContext context, _RenderShift renderObject) {
    renderObject.dx = dx;
  }
}

class _RenderShift extends RenderProxyBox {
  _RenderShift(this._dx);

  double _dx;
  set dx(double v) {
    if (v == _dx) return;
    _dx = v;
    markNeedsPaint();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    super.paint(context, offset + Offset(_dx, 0));
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    return result.addWithPaintOffset(
      offset: Offset(_dx, 0),
      position: position,
      hitTest: (result, position) =>
          super.hitTestChildren(result, position: position),
    );
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    transform.multiply(Matrix4.translationValues(_dx, 0, 0));
  }
}

/// Paints the SDK Silverlight `CheckBox` square: `CheckBackground` (a
/// 3-pixel border in the foreground colour, transparent, accent while
/// pressed) and `CheckMark`.
@visibleForTesting
class WpMultiselectCheckPainter extends CustomPainter {
  WpMultiselectCheckPainter({
    required this.checked,
    required this.pressed,
    required this.foreground,
    required this.accent,
  });

  final bool checked;
  final bool pressed;
  final Color foreground;
  final Color accent;

  /// SDK `CheckMark` path data, before the Fill stretch.
  static const _mark = <Offset>[
    Offset(0, 123),
    Offset(39, 93),
    Offset(124, 164),
    Offset(256, 18),
    Offset(295, 49),
    Offset(124, 240),
  ];

  /// `PhoneRadioCheckBoxPressedBrush` while pressed, else transparent.
  Color get fillColor => pressed ? accent : const Color(0x00000000);

  /// `PhoneRadioCheckBoxBorderBrush`.
  Color get borderColor => foreground;

  /// `PhoneRadioCheckBoxCheckBrush`; `PhoneButtonBasePressedForegroundBrush`
  /// (white) while pressed.
  Color get markColor => pressed ? const Color(0xffffffff) : foreground;

  Rect get markRect => Rect.fromCenter(
        center: const Offset(
          WpMultiselectGeometry.checkSize / 2,
          WpMultiselectGeometry.checkSize / 2,
        ),
        width: WpMultiselectGeometry.markSize.width,
        height: WpMultiselectGeometry.markSize.height,
      );

  static const _box = Rect.fromLTWH(
    0,
    0,
    WpMultiselectGeometry.checkSize,
    WpMultiselectGeometry.checkSize,
  );

  /// The centre line of the 3-pixel border stroke.
  Rect get borderStrokeRect =>
      _box.deflate(WpMultiselectGeometry.checkBorder / 2);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(_box, Paint()..color = fillColor);
    canvas.drawRect(
      borderStrokeRect,
      Paint()
        ..color = borderColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = WpMultiselectGeometry.checkBorder,
    );
    if (!checked) return;
    // Stretch="Fill": the path's bounds (0..295 x 18..240) fill markRect.
    final r = markRect;
    const minY = 18.0, w = 295.0, h = 240.0 - 18.0;
    final path = Path();
    for (var i = 0; i < _mark.length; i++) {
      final p = Offset(
        r.left + _mark[i].dx / w * r.width,
        r.top + (_mark[i].dy - minY) / h * r.height,
      );
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    path.close();
    canvas.drawPath(path, Paint()..color = markColor);
  }

  @override
  bool shouldRepaint(covariant WpMultiselectCheckPainter oldDelegate) =>
      oldDelegate.checked != checked ||
      oldDelegate.pressed != pressed ||
      oldDelegate.foreground != foreground ||
      oldDelegate.accent != accent;
}
