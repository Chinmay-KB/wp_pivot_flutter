import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'silverlight_easing.dart';
import 'wp_phone_theme.dart';
import 'wp_reference_scale.dart';

// Sources, in the order they decide a value:
// - SDK: the WP8.1 SDK's default templates (generic.xaml `LoopingSelector`,
//   `LoopingSelectorItem`; themeresources.xaml). Its values are 8.1 view
//   pixels; a WVGA screen is 400 view pixels wide, so every SDK value here is
//   multiplied by 1.2 to give 480-wide pixels (2.5 -> 3, 5 -> 6, 45 -> 54).
// - TK: Windows Phone Toolkit `LoopingSelector`, `LoopingSelectorItem` and
//   `PhysicsConstants` (WP8 build), Copyright (c) Microsoft Corporation,
//   distributed under the Microsoft Public License (MS-PL). See
//   licenses/MS-PL.txt in the package source distribution. Its values are
//   480-wide pixels. The 8.1 control is native code (a snapping
//   ScrollViewer) whose physics are not published; the Toolkit's are used,
//   and are marked "from the Toolkit" until a capture confirms them.
//
// Where the SDK and the Toolkit both give a value they agree after the 1.2
// conversion (border 2.5 -> 3 / TK 3, inset 5 -> 6 / TK 6, digits 45 -> 54
// / TK 54), which is why the item size the SDK leaves to native code is
// taken from the Toolkit.

/// Geometry of [WpLoopingSelector], in 480-unit reference pixels.
@visibleForTesting
abstract final class WpLoopingSelectorGeometry {
  /// Distance between item centres, and an item's slot width. From the
  /// Toolkit (`ItemSize="148,148"` on the date and time pages); the SDK
  /// leaves it to native code.
  static const itemExtent = 148.0;

  /// Gap between an item's slot and its visible box on every side. SDK
  /// `LoopingSelectorItem` root `Margin="5"` (6); TK `ItemMargin="6"`.
  static const itemInset = 6.0;

  /// The visible box's border. SDK `BorderThickness="2.5"` (3); TK 3.
  static const borderWidth = 3.0;

  /// Width of one wheel: one item slot.
  static const width = itemExtent;

  /// The default item template's text block, inside the border: SDK
  /// `StackPanel Margin="5,5,0,5"`, bottom-left.
  static const contentPadding = EdgeInsets.fromLTRB(6, 6, 0, 6);

  /// SDK primary text: `FontSize="45" FontWeight="SemiBold"`.
  static const primaryFontSize = 54.0;

  /// SDK primary text `CharacterSpacing="-24"` (thousandths of an em).
  static const primaryLetterSpacing = -0.024 * primaryFontSize;

  /// SDK primary and secondary text left margin: `0.8`.
  static const textLeft = 0.96;

  /// SDK primary text `Margin="0.8,-6.5"`: the line box loses 7.8 above
  /// and below.
  static const primaryVerticalMargin = -7.8;

  /// SDK secondary text: `FontSize="17" FontWeight="SemiBold"`.
  static const secondaryFontSize = 20.4;

  /// SDK secondary text `Margin="0.8,-0.8"`.
  static const secondaryVerticalMargin = -0.96;

  /// Segoe WP's line box is 1.33 times the font size (measured for the
  /// ToggleSwitch, research/components/toggle-switch/native-source.md).
  static const lineHeight = 1.33;
}

/// Motion of [WpLoopingSelector]. All from the Toolkit.
@visibleForTesting
abstract final class WpLoopingSelectorMotion {
  /// TK `DragSensitivity`: finger travel before a touch becomes a drag; a
  /// horizontal travel past it first rules the drag out until the finger
  /// lifts.
  static const dragSlop = 12.0;

  /// TK `_panDuration`: while dragging, each move animates the wheel to the
  /// finger's target over 100 ms, so the wheel trails the finger slightly.
  static const pan = Duration(milliseconds: 100);

  /// TK `_panEase`: Silverlight `ExponentialEase` with its defaults
  /// (exponent 2, EaseOut).
  static const Curve panCurve = SilverlightEasing.exponential();

  /// TK `_selectDuration`: the snap to a selected item.
  static const select = Duration(milliseconds: 500);

  /// TK `_selectEase`: `ExponentialEase`, exponent 2, EaseInOut.
  static const Curve selectCurve =
      SilverlightEasing.exponential(mode: SilverlightEasingMode.easeInOut);

  /// Items other than the selected one fade in when the wheel expands and
  /// out when it collapses: SDK and TK `VisualTransition` between `Normal`
  /// and `Expanded`, `GeneratedDuration="0:0:0.33"`, no easing (linear).
  static const fade = Duration(milliseconds: 330);
}

/// The Toolkit's flick physics (`PhysicsConstants`, `MotionParameters`).
///
/// Speeds are 480-unit pixels per second, distances 480-unit pixels.
@visibleForTesting
abstract final class WpLoopingSelectorPhysics {
  /// TK `MotionParameters.MaximumSpeed`.
  static const maximumSpeed = 4000.0;

  /// TK `MotionParameters.ParkingSpeed`: the flick ends at this speed.
  static const parkingSpeed = 80.0;

  /// TK `MotionParameters.Friction`: the speed is multiplied by this every
  /// second (v = v0 * friction^t).
  static const friction = 0.2;

  /// Seconds until a flick at [velocity] slows to [parkingSpeed].
  static double stopTime(double velocity) {
    final speed = math.min(velocity.abs(), maximumSpeed);
    if (parkingSpeed >= speed) return 0;
    return math.log(parkingSpeed / speed) / math.log(friction);
  }

  /// How far a flick at [velocity] travels before it stops (signed).
  static double stopDistance(double velocity) {
    final capped = velocity.clamp(-maximumSpeed, maximumSpeed).toDouble();
    final coefficient =
        (math.pow(friction, stopTime(capped)) - 1) / math.log(friction);
    return capped * coefficient;
  }

  /// The flick's position curve: `ExponentialEase` EaseIn with exponent
  /// `stopTime * ln(friction)` (negative), which is exactly the friction
  /// law's normalised position.
  static Curve flickCurve(double stopTime) => SilverlightEasing.exponential(
        exponent: stopTime * math.log(friction),
        mode: SilverlightEasingMode.easeIn,
      );

  /// Where a flick from [pan] at [velocity] ends, rounded to an item, and
  /// how long it takes.
  ///
  /// As in TK `OnManipulationCompleted`, the end point is rounded to a
  /// multiple of [itemExtent] (Math.Round: halves to even) and the stop time
  /// is scaled by `rounded / end` (absolute offsets, not distances
  /// travelled, so the scaling depends on where the wheel's origin is).
  static ({double target, Duration duration}) flick({
    required double pan,
    required double velocity,
    required double itemExtent,
  }) {
    var seconds = stopTime(velocity);
    final end = pan + stopDistance(velocity);
    final target = roundHalfToEven(end / itemExtent) * itemExtent;
    if (end == 0) {
      seconds = 0;
    } else {
      seconds *= target / end;
    }
    // TimeSpan.FromSeconds rounds to the millisecond.
    return (
      target: target,
      duration: Duration(milliseconds: math.max(0, (seconds * 1000).round())),
    );
  }

  /// TK `AnimatePanel` and `Brake` shorten an animation by a [factor] of
  /// `Duration.TimeSpan.Milliseconds`, the 0-999 millisecond *component* of
  /// the duration, not its total. A 2.4 s flick braked at the last year
  /// keeps 400 ms, not 2400. Ported as is.
  static Duration scaledDuration(Duration duration, double factor) {
    final milliseconds = duration.inMilliseconds % 1000;
    return Duration(microseconds: (milliseconds * factor * 1000).round());
  }

  /// .NET `Math.Round(double)`: halves round to the even neighbour.
  static double roundHalfToEven(double x) {
    final floor = x.floorToDouble();
    final diff = x - floor;
    if (diff < 0.5) return floor;
    if (diff > 0.5) return floor + 1;
    return floor % 2 == 0 ? floor : floor + 1;
  }
}

/// Supplies the values of a [WpLoopingSelector], one neighbour at a time.
///
/// Like the Toolkit's `ILoopingSelectorDataSource`: the wheel asks for the
/// value before or after one it already has. Return null at an end (a wheel
/// of years stops at its first and last year); a looping source never
/// returns null.
abstract class WpLoopingSelectorDataSource<T> {
  const WpLoopingSelectorDataSource();

  /// The value after [value], or null if [value] is the last.
  T? next(T value);

  /// The value before [value], or null if [value] is the first.
  T? previous(T value);
}

/// A [WpLoopingSelectorDataSource] over a list. Values are found with ==.
class WpLoopingSelectorListSource<T> extends WpLoopingSelectorDataSource<T> {
  const WpLoopingSelectorListSource(this.items, {this.loop = true});

  final List<T> items;

  /// When true the last item is followed by the first (if there are at
  /// least two).
  final bool loop;

  @override
  T? next(T value) {
    final i = items.indexOf(value);
    if (i < 0) return null;
    if (i + 1 < items.length) return items[i + 1];
    return loop && items.length > 1 ? items.first : null;
  }

  @override
  T? previous(T value) {
    final i = items.indexOf(value);
    if (i < 0) return null;
    if (i > 0) return items[i - 1];
    return loop && items.length > 1 ? items.last : null;
  }

  // Equal sources keep the wheel as it is across rebuilds.
  @override
  bool operator ==(Object other) =>
      other is WpLoopingSelectorListSource<T> &&
      other.loop == loop &&
      listEquals(other.items, items);

  @override
  int get hashCode => Object.hash(loop, Object.hashAll(items));
}

/// Builds the content of one [WpLoopingSelector] item.
///
/// The text style's colour is already set for the item's state (dimmed, or
/// the colour over the accent when selected); see [WpLoopingSelectorItem]
/// for the SDK's default template.
typedef WpLoopingSelectorItemBuilder<T> = Widget Function(
    BuildContext context, T value);

/// The colours a [WpLoopingSelector] draws with.
@immutable
class _Colors {
  const _Colors({
    required this.foreground,
    required this.selectedBackground,
    required this.selectedForeground,
  });

  /// From the SDK's dark and light themes: `LoopingSelectorForegroundThemeBrush`
  /// (#73FFFFFF / #40000000) for items and their borders,
  /// `LoopingSelectorSelectionBackgroundThemeBrush` (the accent) and
  /// `LoopingSelectorSelectionForegroundThemeBrush` (`PhoneTextOverAccentColor`,
  /// white in both themes) for the selected item.
  ///
  /// The theme is read from [WpPhoneThemeData.backgroundColor]: a light
  /// background picks the light values.
  factory _Colors.of(BuildContext context, {Color? accentColor}) {
    final theme = WpPhoneTheme.of(context);
    final light = wpIsLightBackground(theme.backgroundColor);
    return _Colors(
      foreground: light ? const Color(0x40000000) : const Color(0x73ffffff),
      selectedBackground: accentColor ?? theme.accentColor,
      selectedForeground: const Color(0xffffffff),
    );
  }

  final Color foreground;
  final Color selectedBackground;
  final Color selectedForeground;
}

/// A Windows Phone looping selector: the wheel of the date and time pickers.
///
/// Each value is a 136-pixel square in a 148-pixel slot, its number at the
/// bottom left. Collapsed, the wheel shows only the selected value, filled
/// with the accent colour. Tapped or dragged, it expands: its neighbours
/// fade in (330 ms) as bordered, dimmed squares. The wheel follows the
/// finger (trailing it by a 100 ms ease), flicks with the Toolkit's friction
/// (the speed falls to a fifth every second, capped at 4000 pixels a
/// second), and snaps to the nearest value over 500 ms. Tapping a
/// neighbour selects it; tapping the selected value collapses the wheel.
///
/// The selection is controlled: [onChanged] reports the value the wheel is
/// snapping to (as the snap starts), and the caller passes it back as
/// [value]. A [value] that is one of the wheel's items is scrolled to; any
/// other value rebuilds the wheel around it.
///
/// [expanded] may be controlled too (the date picker expands one wheel at a
/// time); leave it null to let the wheel manage it.
///
/// Keyboard: up and down select the previous and next value, Enter and
/// Space expand or collapse. Honours [MediaQueryData.disableAnimations].
///
/// Geometry is from the WP8.1 SDK template and the Toolkit; the motion is
/// the Toolkit's (WP8) and is provisional for WP8.1, whose native wheel's
/// physics are not published.
class WpLoopingSelector<T extends Object> extends StatefulWidget {
  const WpLoopingSelector({
    super.key,
    required this.dataSource,
    required this.value,
    required this.onChanged,
    required this.itemBuilder,
    this.expanded,
    this.onExpandedChanged,
    this.width = WpLoopingSelectorGeometry.width,
    this.itemExtent = WpLoopingSelectorGeometry.itemExtent,
    this.accentColor,
    this.semanticValue,
    this.semanticLabel,
    this.focusNode,
    this.autofocus = false,
  });

  /// The values. A source that is not == to the previous one rebuilds the
  /// wheel around [value].
  final WpLoopingSelectorDataSource<T> dataSource;

  /// The selected value.
  final T value;

  /// Called with the value the wheel selects. Null disables the wheel.
  final ValueChanged<T>? onChanged;

  final WpLoopingSelectorItemBuilder<T> itemBuilder;

  /// Whether the wheel is expanded. Null: the wheel keeps its own state.
  final bool? expanded;

  /// Called when the wheel asks to expand or collapse.
  final ValueChanged<bool>? onExpandedChanged;

  /// Width of the wheel, in 480-unit pixels.
  final double width;

  /// Item slot size, in 480-unit pixels.
  final double itemExtent;

  /// The selected item's fill; defaults to [WpPhoneThemeData.accentColor].
  final Color? accentColor;

  /// The value read out by screen readers; defaults to `toString()`.
  final String Function(T value)? semanticValue;
  final String? semanticLabel;
  final FocusNode? focusNode;
  final bool autofocus;

  /// Keys for tests and measurement.
  static ValueKey<String> itemKey(int index) =>
      ValueKey<String>('wp-looping-selector-item-$index');

  @override
  State<WpLoopingSelector<T>> createState() => _WpLoopingSelectorState<T>();
}

enum _State { normal, expanded, dragging, flicking }

class _WpLoopingSelectorState<T extends Object>
    extends State<WpLoopingSelector<T>> with TickerProviderStateMixin {
  // Items are numbered from the anchor (0); item k's centre sits k items
  // below the anchor's. _pan is TK PanningTransform.Y: item k is centred
  // when _pan == -k * itemExtent. All in 480-unit pixels.
  final Map<int, T> _items = {};
  int _lo = 0;
  int _hi = 0;
  int? _first;
  int? _last;
  double _pan = 0;

  /// TK `_selectedItem`.
  int? _selected;

  /// The item in the Selected visual state (accent fill).
  int? _highlightedItem;
  int? get _highlighted => _highlightedItem;
  set _highlighted(int? k) {
    // SDK/TK: Selected -> Expanded has no transition, so an item losing the
    // accent while the wheel is expanded shows at full opacity at once,
    // even while the others are still fading in.
    final old = _highlightedItem;
    if (old != null && old != k && _expanded) _instant.add(old);
    _highlightedItem = k;
  }

  /// Items in the Expanded state reached without a fade.
  final Set<int> _instant = {};
  _State _state = _State.normal;
  late bool _expanded = widget.expanded ?? false;

  late final AnimationController _fade = AnimationController(
    vsync: this,
    duration: WpLoopingSelectorMotion.fade,
    value: _expanded ? 1 : 0,
  );

  // The panel animation (TK `_panelStoryboard`).
  late final Ticker _ticker = createTicker(_tick);
  bool _isAnimating = false;
  double _from = 0;
  double _to = 0;
  Duration _duration = Duration.zero;
  Curve _curve = Curves.linear;
  bool _changeStateAfterAnimation = false;

  // Touch state.
  bool _isDragging = false;
  bool _allowVertical = true;
  double _dragTarget = 0;
  bool _downStoppedAnimation = false;
  Offset _downPosition = Offset.zero;

  /// The value last reported through onChanged, so its echo is ignored.
  T? _reported;
  double _viewportHeight = 0;

  bool get _reducedMotion =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;
  bool get _enabled => widget.onChanged != null;
  double get _extent => widget.itemExtent;

  @override
  void initState() {
    super.initState();
    _reset(widget.value);
  }

  @override
  void didUpdateWidget(WpLoopingSelector<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.dataSource != oldWidget.dataSource) {
      _reset(widget.value);
    } else if (widget.value != oldWidget.value) {
      if (widget.value == _reported) {
        // The echo of our own selection (TK `_isSelecting`).
        _reported = null;
      } else {
        // TK OnDataSourceSelectionChanged: snap to the item showing the new
        // value, or rebuild the wheel around it.
        final k = _indexOf(widget.value);
        if (k != null) {
          _selectAndSnapTo(k);
        } else {
          _reset(widget.value);
        }
      }
    }
    final expanded = widget.expanded;
    if (expanded != null && expanded != _expanded) _onExpandedChanged(expanded);
  }

  @override
  void dispose() {
    _ticker.dispose();
    _fade.dispose();
    super.dispose();
  }

  // ---- Items -------------------------------------------------------------

  /// TK `UpdateData`: a fresh wheel with [value] selected and centred.
  void _reset(T value) {
    _stopAnimation();
    _items
      ..clear()
      ..[0] = value;
    _lo = _hi = 0;
    _first = _last = null;
    _pan = 0;
    _selected = 0;
    _instant.clear();
    _highlightedItem = 0;
  }

  /// The value of item [k], or null past an end.
  T? _valueAt(int k) {
    while (k > _hi) {
      if (_last != null) return null;
      final next = widget.dataSource.next(_items[_hi] as T);
      if (next == null) {
        _last = _hi;
        return null;
      }
      _items[++_hi] = next;
    }
    while (k < _lo) {
      if (_first != null) return null;
      final previous = widget.dataSource.previous(_items[_lo] as T);
      if (previous == null) {
        _first = _lo;
        return null;
      }
      _items[--_lo] = previous;
    }
    return _items[k];
  }

  int? _indexOf(T value) {
    // TK searches its panel: the items within Balance's reach of the
    // middle, or only the selected one if the wheel never expanded.
    final middle = (-_pan / _extent).round();
    final reach = _additional + 1;
    for (var k = math.max(_lo, middle - reach);
        k <= math.min(_hi, middle + reach);
        k++) {
      if (_items[k] == value) return k;
    }
    return null;
  }

  /// TK `_additionalItemsCount`: items kept on each side of the middle.
  int get _additional => math.max(1, (_viewportHeight * 1.5 / _extent).round());

  /// TK `Balance`: create items around the middle; meeting an end fixes the
  /// scroll limit, and brakes an animation running past it.
  void _balance() {
    if (!_expanded) return;
    final middle = _closest();
    for (var i = 1; i <= _additional; i++) {
      _valueAt(middle - i);
      _valueAt(middle + i);
    }
    if (_isAnimating) {
      final max = _maxPan;
      final min = _minPan;
      if (_to > max) {
        _brake(max);
      } else if (_to < min) {
        _brake(min);
      }
    }
  }

  /// TK `_maximumPanelScroll`: the first item centred (once it is known).
  double get _maxPan => _first == null ? double.infinity : -_first! * _extent;

  /// TK `_minimumPanelScroll`: the last item centred.
  double get _minPan =>
      _last == null ? double.negativeInfinity : -_last! * _extent;

  /// TK `GetClosestItem`: the existing item nearest the middle.
  int _closest() {
    var k = (-_pan / _extent).round();
    for (var pass = 0; pass < 2; pass++) {
      if (_first != null && k < _first!) k = _first!;
      if (_last != null && k > _last!) k = _last!;
      // Reading the item may find an end; then clamp again.
      if (_valueAt(k) != null) break;
    }
    return k;
  }

  // ---- Panel animation ---------------------------------------------------

  /// TK `AnimatePanel`.
  void _animatePanel(Duration duration, Curve curve, double to) {
    final clamped = math.max(_minPan, math.min(_maxPan, to));
    if (clamped != to) {
      final original = (_pan - to).abs();
      final modified = (_pan - clamped).abs();
      final factor = original == 0 ? 0.0 : modified / original;
      duration = WpLoopingSelectorPhysics.scaledDuration(duration, factor);
      to = clamped;
    }
    final from = _pan;
    _stopAnimation();
    _from = from;
    _to = to;
    _duration = _reducedMotion ? Duration.zero : duration;
    _curve = curve;
    _isAnimating = true;
    if (_duration == Duration.zero) {
      // A zero-length storyboard completes at once.
      _pan = to;
      scheduleMicrotask(_completeIfStill(to));
      return;
    }
    _ticker.start();
  }

  VoidCallback _completeIfStill(double to) => () {
        if (mounted &&
            _isAnimating &&
            _to == to &&
            _duration == Duration.zero) {
          _onAnimationCompleted();
        }
      };

  void _stopAnimation() {
    _isAnimating = false;
    if (_ticker.isActive) _ticker.stop();
  }

  /// TK `Brake`: stop at [stop] instead, scaling the duration by the share
  /// of the original distance that remains (component milliseconds).
  void _brake(double stop) {
    final original = _to - _from;
    final remaining = stop - _pan;
    final factor = original == 0 ? 0.0 : (remaining / original).abs();
    _animatePanel(
      WpLoopingSelectorPhysics.scaledDuration(_duration, factor),
      _curve,
      stop,
    );
    _changeStateAfterAnimation = false;
  }

  void _tick(Duration elapsed) {
    if (!_isAnimating) return;
    final t = _duration == Duration.zero
        ? 1.0
        : (elapsed.inMicroseconds / _duration.inMicroseconds).clamp(0.0, 1.0);
    setState(() {
      _pan = _from + (_to - _from) * _curve.transform(t);
      _balance();
    });
    if (t >= 1 && _isAnimating) {
      _stopAnimation();
      _onAnimationCompleted();
    }
  }

  /// TK `PanelStoryboardCompleted`.
  void _onAnimationCompleted() {
    if (!mounted) return;
    setState(() {
      _isAnimating = false;
      if (_state != _State.dragging) {
        if (_changeStateAfterAnimation) _highlighted = _selected;
        _selectAndSnapToClosest();
      }
    });
  }

  // ---- Selection ---------------------------------------------------------

  /// TK `SelectAndSnapTo` (WP8 build).
  void _selectAndSnapTo(int k) {
    final value = _valueAt(k);
    if (value == null) return;
    if (_selected != null && _selected != k && _highlighted == _selected) {
      _highlighted = null;
    }
    if (_selected != k) {
      _selected = k;
      // TK sets DataSource.SelectedItem asynchronously, "so that
      // animations have a chance to start".
      scheduleMicrotask(() {
        // TK's SelectedItem setter ignores an equal value: a wheel nudged
        // back to where it was reports nothing.
        if (!mounted || widget.onChanged == null || value == widget.value) {
          return;
        }
        _reported = value;
        widget.onChanged!(value);
      });
    }
    final target = -k * _extent;
    if (_pan != target) {
      _animatePanel(WpLoopingSelectorMotion.select,
          WpLoopingSelectorMotion.selectCurve, target);
      _changeStateAfterAnimation = true;
    } else {
      _highlighted = k;
    }
  }

  void _selectAndSnapToClosest() => _selectAndSnapTo(_closest());

  /// TK `UpdateItemState`.
  void _updateItemState() => _highlighted = _selected;

  // ---- Expansion ---------------------------------------------------------

  /// TK sets `IsExpanded` and its handler runs at once; a controlled
  /// wheel does the same and tells its owner, who passes the value back
  /// (or another, which then wins).
  void _setExpanded(bool value) {
    if (value == _expanded) return;
    _onExpandedChanged(value);
    widget.onExpandedChanged?.call(value);
  }

  /// TK `OnIsExpandedChanged`.
  void _onExpandedChanged(bool value) {
    _expanded = value;
    if (!value) _instant.clear();
    if (value) {
      _balance();
    } else {
      _selectAndSnapToClosest();
    }
    _updateItemState();
    if (_state == _State.normal || _state == _State.expanded) {
      _state = value ? _State.expanded : _State.normal;
    }
    if (_reducedMotion) {
      _fade.value = value ? 1 : 0;
    } else if (value) {
      _fade.forward();
    } else {
      _fade.reverse();
    }
  }

  // ---- Input -------------------------------------------------------------

  /// TK `LoopingSelector_MouseLeftButtonDown` (handled events too).
  void _onPointerDown(PointerDownEvent event) {
    _downPosition = event.localPosition;
    _allowVertical = true;
    _isDragging = false;
    _downStoppedAnimation = false;
    if (!_enabled) return;
    if (_isAnimating) {
      _stopAnimation();
      _state = _State.dragging;
      _downStoppedAnimation = true;
      setState(() {});
    }
  }

  void _onPointerMove(PointerMoveEvent event) {
    if (_isDragging) return;
    final unit = wpReferenceUnit(context);
    final dx = (event.localPosition.dx - _downPosition.dx) / unit;
    if (dx.abs() > WpLoopingSelectorMotion.dragSlop) _allowVertical = false;
  }

  /// TK `LoopingSelector_MouseLeftButtonUp`.
  void _onPointerUp(PointerUpEvent event) {
    if (!_enabled) return;
    if (_state == _State.dragging && !_isAnimating && !_isDragging) {
      setState(() {
        _selectAndSnapToClosest();
        _state = _State.expanded;
      });
    }
  }

  void _onDragStart(DragStartDetails details) {
    if (!_enabled || !_allowVertical) return;
    // TK OnManipulationDelta, the move that crosses DragSensitivity.
    setState(() {
      _isDragging = true;
      _state = _State.dragging;
      _selected = null;
      if (!_expanded) _setExpanded(true);
      _dragTarget = _pan;
      _updateItemState();
    });
  }

  void _onDragUpdate(DragUpdateDetails details) {
    if (!_isDragging) return;
    final dy = details.delta.dy / wpReferenceUnit(context);
    _dragTarget += dy;
    _animatePanel(WpLoopingSelectorMotion.pan, WpLoopingSelectorMotion.panCurve,
        _dragTarget);
    _changeStateAfterAnimation = false;
  }

  /// TK `OnManipulationCompleted`.
  void _onDragEnd(DragEndDetails details) {
    if (!_isDragging) return;
    _isDragging = false;
    final velocity = (details.primaryVelocity ?? 0) / wpReferenceUnit(context);
    setState(() {
      if (velocity != 0) {
        _state = _State.flicking;
        _selected = null;
        if (!_expanded) _setExpanded(true);
        final flick = WpLoopingSelectorPhysics.flick(
            pan: _pan, velocity: velocity, itemExtent: _extent);
        // TK takes the ease from the stop time before it is scaled.
        _animatePanel(
          flick.duration,
          WpLoopingSelectorPhysics.flickCurve(
              WpLoopingSelectorPhysics.stopTime(velocity)),
          flick.target,
        );
        _changeStateAfterAnimation = false;
        _selected = null;
        _updateItemState();
      }
      if (_state == _State.dragging) _selectAndSnapToClosest();
      _state = _State.expanded;
    });
  }

  void _onDragCancel() {
    if (!_isDragging) return;
    _isDragging = false;
    setState(() {
      _selectAndSnapToClosest();
      _state = _State.expanded;
    });
  }

  /// The item under [local], if any.
  int? _itemAt(Offset local) {
    final unit = wpReferenceUnit(context);
    final y = local.dy / unit - (_viewportHeight / 2).roundToDouble() - _pan;
    final k = (y / _extent).round();
    if ((y - k * _extent).abs() > _extent / 2) return null;
    final left = (widget.width - _extent) / 2;
    final x = local.dx / unit;
    if (x < left || x > left + _extent) return null;
    return _valueAt(k) == null ? null : k;
  }

  void _onTapUp(TapUpDetails details) {
    if (!_enabled) return;
    setState(() {
      if (_downStoppedAnimation) {
        // TK: the item's click sees the Dragging state and does nothing;
        // the touch-up already snapped to the closest item.
        _downStoppedAnimation = false;
        return;
      }
      final k = _itemAt(details.localPosition);
      if (k == null) {
        // TK OnTap, outside any item.
        if (_expanded) {
          _selectAndSnapToClosest();
        } else {
          _setExpanded(true);
        }
        return;
      }
      _onItemClick(k);
    });
  }

  /// TK `OnWrapperClick`.
  void _onItemClick(int k) {
    if (_state == _State.normal) {
      _state = _State.expanded;
      _setExpanded(true);
    } else if (_state == _State.expanded) {
      if (!_isAnimating && k == _selected) {
        _state = _State.normal;
        _setExpanded(false);
      } else if (k != _selected && !_isAnimating) {
        _selectAndSnapTo(k);
        _highlighted = _selected;
      }
    }
  }

  void _step(int delta) {
    if (!_enabled) return;
    final from = _selected ?? _closest();
    if (_valueAt(from + delta) == null) return;
    setState(() {
      _selectAndSnapTo(from + delta);
      _highlighted = _selected;
    });
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (!_enabled || event is KeyUpEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowUp) {
      _step(-1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowDown) {
      _step(1);
      return KeyEventResult.handled;
    }
    if (event is KeyDownEvent &&
        (key == LogicalKeyboardKey.enter || key == LogicalKeyboardKey.space)) {
      setState(() => _setExpanded(!_expanded));
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  // ---- Build -------------------------------------------------------------

  String _describe(T value) =>
      widget.semanticValue?.call(value) ?? value.toString();

  @override
  Widget build(BuildContext context) {
    final unit = wpReferenceUnit(context);
    final colors = _Colors.of(context, accentColor: widget.accentColor);
    final current = _valueAt(_selected ?? _closest()) ?? widget.value;
    final next = _valueAt((_selected ?? _closest()) + 1);
    final previous = _valueAt((_selected ?? _closest()) - 1);

    return Semantics(
      label: widget.semanticLabel,
      value: _describe(current),
      increasedValue: next == null ? null : _describe(next),
      decreasedValue: previous == null ? null : _describe(previous),
      onIncrease: _enabled && next != null ? () => _step(1) : null,
      onDecrease: _enabled && previous != null ? () => _step(-1) : null,
      expanded: _expanded,
      enabled: _enabled,
      child: Focus(
        focusNode: widget.focusNode,
        autofocus: widget.autofocus,
        canRequestFocus: _enabled,
        onKeyEvent: _onKey,
        child: Listener(
          onPointerDown: _onPointerDown,
          onPointerMove: _onPointerMove,
          onPointerUp: _onPointerUp,
          child: RawGestureDetector(
            behavior: HitTestBehavior.opaque,
            gestures: {
              VerticalDragGestureRecognizer:
                  GestureRecognizerFactoryWithHandlers<
                      VerticalDragGestureRecognizer>(
                () => VerticalDragGestureRecognizer(),
                (r) => r
                  ..gestureSettings = DeviceGestureSettings(
                      touchSlop: WpLoopingSelectorMotion.dragSlop * unit)
                  ..dragStartBehavior = DragStartBehavior.start
                  ..onStart = _onDragStart
                  ..onUpdate = _onDragUpdate
                  ..onEnd = _onDragEnd
                  ..onCancel = _onDragCancel,
              ),
              TapGestureRecognizer:
                  GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(
                () => TapGestureRecognizer(),
                (r) => r.onTapUp = _onTapUp,
              ),
            },
            child: SizedBox(
              width: widget.width * unit,
              child: ClipRect(
                child: LayoutBuilder(builder: (context, constraints) {
                  // Without a bounded height, show three items.
                  final height = constraints.hasBoundedHeight
                      ? constraints.maxHeight
                      : 3 * _extent * unit;
                  _viewportHeight = height / unit;
                  return SizedBox(
                    height: height,
                    child: AnimatedBuilder(
                      animation: _fade,
                      builder: (context, _) =>
                          _buildItems(context, unit, colors),
                    ),
                  );
                }),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildItems(BuildContext context, double unit, _Colors colors) {
    final centre = (_viewportHeight / 2).roundToDouble();
    final half = _viewportHeight / 2 + _extent;
    final lo = ((-half - _pan) / _extent).floor();
    final hi = ((half - _pan) / _extent).ceil();
    final left = (widget.width - _extent) / 2;
    final children = <Widget>[];
    for (var k = lo; k <= hi; k++) {
      final selected = k == _highlighted;
      final opacity = selected || _instant.contains(k) ? 1.0 : _fade.value;
      // TK creates neighbours only while expanded (Balance).
      if (opacity == 0) continue;
      final value = _valueAt(k);
      if (value == null) continue;
      final top = centre + _pan + k * _extent - _extent / 2;
      children.add(Positioned(
        key: WpLoopingSelector.itemKey(k),
        left: left * unit,
        top: top * unit,
        width: _extent * unit,
        height: _extent * unit,
        child: _Item(
          unit: unit,
          opacity: opacity,
          selected: selected,
          colors: colors,
          child: widget.itemBuilder(context, value),
        ),
      ));
    }
    return Stack(clipBehavior: Clip.none, children: children);
  }
}

class _Item extends StatelessWidget {
  const _Item({
    required this.unit,
    required this.opacity,
    required this.selected,
    required this.colors,
    required this.child,
  });

  final double unit;
  final double opacity;
  final bool selected;
  final _Colors colors;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final foreground = selected ? colors.selectedForeground : colors.foreground;
    return Padding(
      padding: EdgeInsets.all(WpLoopingSelectorGeometry.itemInset * unit),
      child: Opacity(
        opacity: opacity,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: selected ? colors.selectedBackground : null,
            // SDK Selected state: the border turns transparent; it still
            // takes its 3 pixels.
            border: Border.all(
              color: selected ? const Color(0x00000000) : colors.foreground,
              width: WpLoopingSelectorGeometry.borderWidth * unit,
            ),
          ),
          child: Padding(
            padding:
                EdgeInsets.all(WpLoopingSelectorGeometry.borderWidth * unit),
            child: DefaultTextStyle.merge(
              style: TextStyle(color: foreground),
              child: Align(alignment: Alignment.bottomLeft, child: child),
            ),
          ),
        ),
      ),
    );
  }
}

/// The SDK's default [WpLoopingSelector] item: a large number with an
/// optional line under it, at the bottom left.
///
/// The date picker's wheels use it with the day or month name as
/// [secondary]. Text is SemiBold: [primary] 54 pixels with -0.024 em
/// spacing, [secondary] 20.4 (SDK 45 and 17 view pixels).
class WpLoopingSelectorItem extends StatelessWidget {
  const WpLoopingSelectorItem({
    super.key,
    required this.primary,
    this.secondary,
    this.primaryFontSize = WpLoopingSelectorGeometry.primaryFontSize,
    this.primaryLetterSpacing = WpLoopingSelectorGeometry.primaryLetterSpacing,
    this.primaryVerticalMargin =
        WpLoopingSelectorGeometry.primaryVerticalMargin,
    this.padding = WpLoopingSelectorGeometry.contentPadding,
  });

  /// The time picker's item: SDK `TimePickerFlyoutPresenter` template, one
  /// line of 43 view pixels (51.6), margin -5 (-6), no letter spacing.
  const WpLoopingSelectorItem.time({super.key, required this.primary})
      : secondary = null,
        primaryFontSize = 51.6,
        primaryLetterSpacing = 0,
        primaryVerticalMargin = -6,
        padding = const EdgeInsets.all(6);

  final String primary;
  final String? secondary;
  final double primaryFontSize;
  final double primaryLetterSpacing;
  final double primaryVerticalMargin;

  /// The text block's margin inside the border, in 480-unit pixels.
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final unit = wpReferenceUnit(context);
    final family = WpPhoneTheme.of(context).fontFamily;
    Widget line(String text, double size, double spacing, double margin) {
      const ratio = WpLoopingSelectorGeometry.lineHeight;
      return Padding(
        padding:
            EdgeInsets.only(left: WpLoopingSelectorGeometry.textLeft * unit),
        child: SizedBox(
          // A negative margin shrinks the line box on both sides.
          height: (size * ratio + 2 * margin) * unit,
          child: OverflowBox(
            maxHeight: double.infinity,
            alignment: Alignment.center,
            child: Text(
              text,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.visible,
              style: TextStyle(
                fontFamily: family,
                fontWeight: FontWeight.w600,
                fontSize: size * unit,
                letterSpacing: spacing * unit,
                height: ratio,
              ),
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: padding * unit,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          line(primary, primaryFontSize, primaryLetterSpacing,
              primaryVerticalMargin),
          if (secondary != null)
            line(secondary!, WpLoopingSelectorGeometry.secondaryFontSize, 0,
                WpLoopingSelectorGeometry.secondaryVerticalMargin),
        ],
      ),
    );
  }
}
