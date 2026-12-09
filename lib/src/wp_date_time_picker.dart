import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'silverlight_easing.dart';
import 'wp_application_bar.dart';
import 'wp_looping_selector.dart';
import 'wp_phone_theme.dart';
import 'wp_reference_scale.dart';

// Sources, in the order they decide a value:
// - SDK: the WP8.1 SDK's default templates (generic.xaml `DatePicker`,
//   `TimePicker`, `Button`, `DatePickerFlyoutPresenter`,
//   `TimePickerFlyoutPresenter`; themeresources.xaml). 8.1 view pixels,
//   multiplied by 1.2 to give 480-wide pixels.
// - TK: Windows Phone Toolkit `DatePicker`, `TimePicker`,
//   `DatePickerPage.xaml`, `DateTimePickerPageBase` and `DataSource` (WP8
//   build), Copyright (c) Microsoft Corporation, distributed under the
//   Microsoft Public License (MS-PL). See licenses/MS-PL.txt in the package
//   source distribution. 480-wide pixels.
// - Provisional: not in either source; to be confirmed by a capture.

/// Geometry of [WpDatePicker] and [WpTimePicker]'s field, in 480-unit
/// reference pixels. From the SDK.
@visibleForTesting
abstract final class WpPickerFieldGeometry {
  /// `HeaderContentPresenterStyle`: `TextStyleMediumFontSize` (16).
  static const headerFontSize = 19.2;

  /// Segoe WP's line box: 1.33 times the font size.
  static const lineHeight = 1.33;

  /// The header's `Margin="0,0,0,-3"` and the button's
  /// `PhoneTouchTargetOverhang` (`0,9.5`): the border starts 9.5 - 3 view
  /// pixels below the header's line box.
  static const headerGap = 7.8;

  /// `PhoneTouchTargetOverhang` below the border (9.5).
  static const bottomOverhang = 11.4;

  /// `PhoneButtonMinHeight` (57.5) less the two overhangs: the border box.
  static const borderBoxHeight = 46.2;

  /// `BorderThickness="2.5"`.
  static const borderWidth = 3.0;

  /// The flyout button's `Padding="6.5,0,0,3"`.
  static const contentPadding = EdgeInsets.fromLTRB(7.8, 0, 0, 3.6);

  /// The button's `TextStyleLargeFontSize` (18.14), SemiBold
  /// (`PhoneButtonFontWeight`). The picker's own `ContentControlFontSize`
  /// does not reach the text: the button's style sets its own size.
  static const valueFontSize = 21.768;
}

/// Geometry of the date and time flyouts, in 480-unit reference pixels.
@visibleForTesting
abstract final class WpPickerFlyoutGeometry {
  /// SDK `DateTimeFlyoutContentPanelPortraitThemeMargin` (`0,37,0,0`).
  static const contentTop = 44.4;

  /// SDK `DateTimeFlyoutTitleThemeMargin` (`19,0,19,17.5`).
  static const titlePadding = EdgeInsets.fromLTRB(22.8, 0, 22.8, 21);

  /// SDK `TitleTextBlockStyle`: `TextStyleLargeFontSize` (18.14), SemiBold.
  static const titleFontSize = 21.768;

  /// SDK `BaseTextBlockStyle` `LineHeight="21.5"`.
  static const titleLineHeight = 25.8;
}

/// Motion of the date and time flyouts. From the Toolkit
/// (`DatePickerPage.xaml` `VisibilityStates`); provisional for WP8.1, whose
/// flyout transition is native code.
@visibleForTesting
abstract final class WpPickerFlyoutMotion {
  /// `Open`: the page's `PlaneProjection.RotationX` -50 -> 0 over 0.2 s,
  /// no easing.
  static const open = Duration(milliseconds: 200);
  static const openFromDegrees = -50.0;

  /// `Closed`: `RotationX` -> 90 over 0.2 s, `ExponentialEase` EaseIn.
  static const close = Duration(milliseconds: 200);
  static const closeToDegrees = 90.0;
  static const Curve closeCurve =
      SilverlightEasing.exponential(mode: SilverlightEasingMode.easeIn);

  /// Perspective of the projection, per 480-unit pixel. Provisional:
  /// Silverlight's `PlaneProjection` camera is not documented.
  static const perspective = 0.001;
}

/// The columns of a [WpDatePicker]'s flyout.
enum WpDatePart { year, month, day }

/// The colours of the pickers, from the SDK's dark and light themes.
@immutable
class _PickerColors {
  const _PickerColors._({
    required this.foreground,
    required this.header,
    required this.disabled,
    required this.chrome,
    required this.accent,
  });

  factory _PickerColors.of(BuildContext context, Color? accent) {
    final theme = WpPhoneTheme.of(context);
    final light = wpIsLightBackground(theme.backgroundColor);
    return _PickerColors._(
      foreground: theme.foregroundColor,
      // PhoneMidBrush: PhoneBaseMidColor.
      header: light ? const Color(0x73000000) : const Color(0x99ffffff),
      // ButtonDisabled*ThemeBrush: PhoneBaseLowColor.
      disabled: light ? const Color(0x40000000) : const Color(0x73ffffff),
      // FlyoutBackgroundThemeBrush: PhoneChromeColor.
      chrome: light ? const Color(0xffdddddd) : const Color(0xff1f1f1f),
      accent: accent ?? theme.accentColor,
    );
  }

  final Color foreground;
  final Color header;
  final Color disabled;
  final Color chrome;
  final Color accent;
}

/// English month names as WP8.1 shows them in the date wheel (lower case).
/// Provisional: the case is from memory of the device, not a capture.
const wpEnglishMonthNames = <String>[
  'january', 'february', 'march', 'april', 'may', 'june', 'july', //
  'august', 'september', 'october', 'november', 'december',
];

/// English day names, Monday first ([DateTime.weekday] - 1).
const wpEnglishDayNames = <String>[
  'monday',
  'tuesday',
  'wednesday',
  'thursday',
  'friday',
  'saturday',
  'sunday',
];

String _two(int n) => n.toString().padLeft(2, '0');

/// en-US short date (`M/d/yyyy`).
String wpShortDate(DateTime date) => '${date.month}/${date.day}/${date.year}';

/// en-US short time: `h:mm AM`, or `H:mm` on a 24-hour clock.
String wpShortTime(TimeOfDay time, {bool use24HourFormat = false}) {
  if (use24HourFormat) return '${time.hour}:${_two(time.minute)}';
  final hour = time.hourOfPeriod == 0 ? 12 : time.hourOfPeriod;
  return '$hour:${_two(time.minute)} ${time.period == DayPeriod.am ? 'AM' : 'PM'}';
}

int _daysIn(int year, int month) => DateTime(year, month + 1, 0).day;

// ---- Data sources (TK DataSource.cs) ---------------------------------------

/// TK `YearDataSource`, between [first] and [last]. The day is clamped to
/// the new month's length.
class _YearSource extends WpLoopingSelectorDataSource<DateTime> {
  const _YearSource(this.first, this.last);
  final int first;
  final int last;

  DateTime? _move(DateTime d, int delta) {
    final year = d.year + delta;
    if (year < first || year > last) return null;
    return DateTime(year, d.month, math.min(d.day, _daysIn(year, d.month)));
  }

  @override
  DateTime? next(DateTime value) => _move(value, 1);
  @override
  DateTime? previous(DateTime value) => _move(value, -1);

  @override
  bool operator ==(Object other) =>
      other is _YearSource && other.first == first && other.last == last;
  @override
  int get hashCode => Object.hash(first, last);
}

/// TK `MonthDataSource`: loops; the day is clamped.
class _MonthSource extends WpLoopingSelectorDataSource<DateTime> {
  const _MonthSource();

  DateTime _move(DateTime d, int delta) {
    final month = (12 + d.month - 1 + delta) % 12 + 1;
    return DateTime(d.year, month, math.min(d.day, _daysIn(d.year, month)));
  }

  @override
  DateTime next(DateTime value) => _move(value, 1);
  @override
  DateTime previous(DateTime value) => _move(value, -1);
}

/// TK `DayDataSource`: loops within the month.
class _DaySource extends WpLoopingSelectorDataSource<DateTime> {
  const _DaySource();

  DateTime _move(DateTime d, int delta) {
    final days = _daysIn(d.year, d.month);
    return DateTime(d.year, d.month, (days + d.day - 1 + delta) % days + 1);
  }

  @override
  DateTime next(DateTime value) => _move(value, 1);
  @override
  DateTime previous(DateTime value) => _move(value, -1);
}

/// TK `TwelveHourDataSource` / `TwentyFourHourDataSource`: loops; a
/// 12-hour wheel stays within the morning or the afternoon.
class _HourSource extends WpLoopingSelectorDataSource<TimeOfDay> {
  const _HourSource(this.twentyFour);
  final bool twentyFour;

  TimeOfDay _move(TimeOfDay t, int delta) {
    if (twentyFour) {
      return TimeOfDay(hour: (24 + t.hour + delta) % 24, minute: t.minute);
    }
    final hour = (12 + t.hour + delta) % 12 + (t.hour >= 12 ? 12 : 0);
    return TimeOfDay(hour: hour, minute: t.minute);
  }

  @override
  TimeOfDay next(TimeOfDay value) => _move(value, 1);
  @override
  TimeOfDay previous(TimeOfDay value) => _move(value, -1);

  @override
  bool operator ==(Object other) =>
      other is _HourSource && other.twentyFour == twentyFour;
  @override
  int get hashCode => twentyFour.hashCode;
}

/// TK `MinuteDataSource`, in steps of [increment] (SDK `MinuteIncrement`).
class _MinuteSource extends WpLoopingSelectorDataSource<TimeOfDay> {
  const _MinuteSource(this.increment);
  final int increment;

  @override
  TimeOfDay next(TimeOfDay value) => TimeOfDay(
      hour: value.hour,
      minute: ((value.minute ~/ increment + 1) * increment) % 60);

  @override
  TimeOfDay previous(TimeOfDay value) {
    final m = value.minute;
    final minute = m % increment != 0
        ? (m ~/ increment) * increment
        : (m - increment + 60) % 60;
    return TimeOfDay(hour: value.hour, minute: minute);
  }

  @override
  bool operator ==(Object other) =>
      other is _MinuteSource && other.increment == increment;
  @override
  int get hashCode => increment.hashCode;
}

/// TK `AmPmDataSource`: two items, no loop.
class _PeriodSource extends WpLoopingSelectorDataSource<TimeOfDay> {
  const _PeriodSource();

  @override
  TimeOfDay? next(TimeOfDay value) => value.hour < 12
      ? TimeOfDay(hour: value.hour + 12, minute: value.minute)
      : null;

  @override
  TimeOfDay? previous(TimeOfDay value) => value.hour >= 12
      ? TimeOfDay(hour: value.hour - 12, minute: value.minute)
      : null;
}

// ---- Field --------------------------------------------------------------------

/// The field both pickers show on the page: an optional header and a
/// bordered button with the value (SDK `DatePicker`/`TimePicker` template).
class _PickerField extends StatefulWidget {
  const _PickerField({
    required this.header,
    required this.valueText,
    required this.onPressed,
    required this.accentColor,
    required this.semanticHint,
    required this.autofocus,
  });

  final String? header;
  final String valueText;
  final VoidCallback? onPressed;
  final Color? accentColor;
  final String semanticHint;
  final bool autofocus;

  @override
  State<_PickerField> createState() => _PickerFieldState();
}

class _PickerFieldState extends State<_PickerField> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed != value) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final unit = wpReferenceUnit(context);
    final theme = WpPhoneTheme.of(context);
    final colors = _PickerColors.of(context, widget.accentColor);
    final enabled = widget.onPressed != null;
    final pressed = enabled && _pressed;
    // SDK Button: Pressed fills with the accent and the text turns
    // PhoneTextOverAccentColor; Disabled draws border and text in
    // PhoneBaseLowColor.
    final border = enabled ? colors.foreground : colors.disabled;
    final text = !enabled
        ? colors.disabled
        : pressed
            ? const Color(0xffffffff)
            : colors.foreground;
    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.header,
      value: widget.valueText,
      hint: widget.semanticHint,
      onTap: widget.onPressed,
      excludeSemantics: true,
      child: Focus(
        autofocus: widget.autofocus,
        canRequestFocus: enabled,
        onKeyEvent: (node, event) {
          if (enabled &&
              event is KeyDownEvent &&
              (event.logicalKey == LogicalKeyboardKey.enter ||
                  event.logicalKey == LogicalKeyboardKey.space)) {
            widget.onPressed!();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.header != null)
              Text(
                widget.header!,
                key: WpDatePicker.headerKey,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: theme.fontFamily,
                  fontSize: WpPickerFieldGeometry.headerFontSize * unit,
                  height: WpPickerFieldGeometry.lineHeight,
                  color: colors.header,
                ),
              ),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: enabled ? (_) => _setPressed(true) : null,
              onTapUp: enabled ? (_) => _setPressed(false) : null,
              onTapCancel: enabled ? () => _setPressed(false) : null,
              onTap: widget.onPressed,
              child: Padding(
                padding: EdgeInsets.only(
                  top: (widget.header == null
                          ? WpPickerFieldGeometry.bottomOverhang
                          : WpPickerFieldGeometry.headerGap) *
                      unit,
                  bottom: WpPickerFieldGeometry.bottomOverhang * unit,
                ),
                child: Container(
                  key: WpDatePicker.buttonKey,
                  height: WpPickerFieldGeometry.borderBoxHeight * unit,
                  decoration: BoxDecoration(
                    color: pressed ? colors.accent : null,
                    border: Border.all(
                        color: border,
                        width: WpPickerFieldGeometry.borderWidth * unit),
                  ),
                  padding: WpPickerFieldGeometry.contentPadding * unit,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    widget.valueText,
                    key: WpDatePicker.valueKey,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: theme.fontFamily,
                      fontWeight: FontWeight.w600,
                      fontSize: WpPickerFieldGeometry.valueFontSize * unit,
                      height: WpPickerFieldGeometry.lineHeight,
                      color: text,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---- Flyout -------------------------------------------------------------------

class _Column<V extends Object> {
  const _Column({
    required this.source,
    required this.item,
    required this.describe,
    required this.label,
  });

  final WpLoopingSelectorDataSource<V> source;
  final Widget Function(V value) item;
  final String Function(V value) describe;
  final String label;
}

/// The full-screen flyout: a title, a row of wheels (one expanded at a
/// time, as in TK `DateTimePickerPageBase`), and done/cancel commands.
class _PickerPage<V extends Object> extends StatefulWidget {
  const _PickerPage({
    required this.title,
    required this.initialValue,
    required this.columns,
    required this.accentColor,
    required this.doneLabel,
    required this.cancelLabel,
  });

  final String title;
  final V initialValue;
  final List<_Column<V>> columns;
  final Color? accentColor;
  final String doneLabel;
  final String cancelLabel;

  @override
  State<_PickerPage<V>> createState() => _PickerPageState<V>();
}

class _PickerPageState<V extends Object> extends State<_PickerPage<V>> {
  late V _value = widget.initialValue;
  int? _expanded;

  @override
  Widget build(BuildContext context) {
    final unit = wpReferenceUnit(context);
    final theme = WpPhoneTheme.of(context);
    final colors = _PickerColors.of(context, widget.accentColor);
    return Material(
      key: WpDatePicker.flyoutKey,
      color: colors.chrome,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(height: WpPickerFlyoutGeometry.contentTop * unit),
          Padding(
            padding: WpPickerFlyoutGeometry.titlePadding * unit,
            // The SDK's BaselineToBaseline line height fixes the box.
            child: SizedBox(
              height: WpPickerFlyoutGeometry.titleLineHeight * unit,
              child: Text(
                widget.title,
                key: WpDatePicker.titleKey,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.clip,
                style: TextStyle(
                  fontFamily: theme.fontFamily,
                  fontWeight: FontWeight.w600,
                  fontSize: WpPickerFlyoutGeometry.titleFontSize * unit,
                  height: WpPickerFlyoutGeometry.titleLineHeight /
                      WpPickerFlyoutGeometry.titleFontSize,
                  color: colors.foreground,
                ),
              ),
            ),
          ),
          Expanded(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < widget.columns.length; i++)
                  WpLoopingSelector<V>(
                    key: WpDatePicker.wheelKey(i),
                    dataSource: widget.columns[i].source,
                    value: _value,
                    accentColor: widget.accentColor,
                    semanticLabel: widget.columns[i].label,
                    semanticValue: widget.columns[i].describe,
                    expanded: _expanded == i,
                    onExpandedChanged: (expanded) => setState(() {
                      if (expanded) {
                        _expanded = i;
                      } else if (_expanded == i) {
                        _expanded = null;
                      }
                    }),
                    onChanged: (value) => setState(() => _value = value),
                    itemBuilder: (context, value) =>
                        widget.columns[i].item(value),
                  ),
              ],
            ),
          ),
          WpApplicationBar(
            backgroundColor: colors.chrome,
            foregroundColor: colors.foreground,
            disabledColor: colors.disabled,
            actions: [
              WpApplicationBarAction(
                icon: const Icon(Icons.check),
                label: widget.doneLabel,
                onPressed: () => Navigator.of(context).pop(_value),
              ),
              WpApplicationBarAction(
                icon: const Icon(Icons.close),
                label: widget.cancelLabel,
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Opens a picker flyout over the page as the Toolkit does: the page
/// swings in (`RotationX` -50 -> 0, 200 ms, linear) and out (-> 90, 200 ms,
/// accelerating). Back cancels.
Future<V?> _showPicker<V extends Object>(
    BuildContext context, _PickerPage<V> page) {
  final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
  final theme = WpPhoneTheme.of(context);
  return Navigator.of(context).push<V>(PageRouteBuilder<V>(
    opaque: true,
    transitionDuration: reduced ? Duration.zero : WpPickerFlyoutMotion.open,
    reverseTransitionDuration:
        reduced ? Duration.zero : WpPickerFlyoutMotion.close,
    // The flyout fills the navigator: scale it by its own width.
    pageBuilder: (context, _, __) => WpPhoneTheme(
      data: theme,
      child: LayoutBuilder(
        builder: (context, constraints) => WpReferenceScale(
          unit: constraints.maxWidth / theme.referenceWidth,
          child: page,
        ),
      ),
    ),
    transitionsBuilder: (context, animation, _, child) => AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, child) {
        final degrees = wpPickerFlyoutRotation(
            animation.value, animation.status == AnimationStatus.reverse);
        final unit = MediaQuery.sizeOf(context).width / theme.referenceWidth;
        return Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..setEntry(3, 2, WpPickerFlyoutMotion.perspective / unit)
            ..rotateX(degrees * math.pi / 180),
          child: child,
        );
      },
    ),
  ));
}

/// The flyout's `RotationX` in degrees for a route animation [value] (1 is
/// open), opening or [closing].
@visibleForTesting
double wpPickerFlyoutRotation(double value, bool closing) {
  if (closing) {
    return WpPickerFlyoutMotion.closeToDegrees *
        WpPickerFlyoutMotion.closeCurve.transform(1 - value);
  }
  return WpPickerFlyoutMotion.openFromDegrees * (1 - value);
}

// ---- Date picker -------------------------------------------------------------

/// Shows the date flyout and returns the chosen date, or null if cancelled.
///
/// See [WpDatePicker] for the arguments.
Future<DateTime?> showWpDatePicker({
  required BuildContext context,
  required DateTime initialDate,
  int? firstYear,
  int? lastYear,
  String title = 'CHOOSE A DATE',
  List<WpDatePart> order = const [
    WpDatePart.month,
    WpDatePart.day,
    WpDatePart.year,
  ],
  List<String> monthNames = wpEnglishMonthNames,
  List<String> dayNames = wpEnglishDayNames,
  String doneLabel = 'done',
  String cancelLabel = 'cancel',
  Color? accentColor,
}) async {
  assert(monthNames.length == 12 && dayNames.length == 7);
  final now = DateTime.now();
  final first = firstYear ?? now.year - 100;
  final last = lastYear ?? now.year + 100;
  assert(first <= last);
  final year = initialDate.year.clamp(first, last);
  final start = DateTime(year, initialDate.month,
      math.min(initialDate.day, _daysIn(year, initialDate.month)));
  _Column<DateTime> column(WpDatePart part) => switch (part) {
        WpDatePart.year => _Column(
            source: _YearSource(first, last),
            // TK: a blank second line keeps the year level with the others.
            item: (d) =>
                WpLoopingSelectorItem(primary: '${d.year}', secondary: ' '),
            describe: (d) => '${d.year}',
            label: 'year',
          ),
        WpDatePart.month => _Column(
            source: const _MonthSource(),
            item: (d) => WpLoopingSelectorItem(
                primary: _two(d.month), secondary: monthNames[d.month - 1]),
            describe: (d) => monthNames[d.month - 1],
            label: 'month',
          ),
        WpDatePart.day => _Column(
            source: const _DaySource(),
            item: (d) => WpLoopingSelectorItem(
                primary: _two(d.day), secondary: dayNames[d.weekday - 1]),
            describe: (d) => '${d.day} ${dayNames[d.weekday - 1]}',
            label: 'day',
          ),
      };
  final chosen = await _showPicker<DateTime>(
    context,
    _PickerPage<DateTime>(
      title: title,
      initialValue: start,
      columns: [for (final part in order) column(part)],
      accentColor: accentColor,
      doneLabel: doneLabel,
      cancelLabel: cancelLabel,
    ),
  );
  if (chosen == null) return null;
  // Keep the time of day, as TK's data sources do.
  return DateTime(chosen.year, chosen.month, chosen.day, initialDate.hour,
      initialDate.minute, initialDate.second);
}

/// A Windows Phone date picker.
///
/// Shows the date in a bordered field under an optional [header] (WP8.1
/// SDK `DatePicker` template). Tapping it opens a full-screen flyout with a
/// [WpLoopingSelector] wheel for each of month, day and year ([order]):
/// the wheels show the selected values filled with the accent colour, and
/// the one touched expands. "done" commits through [onChanged]; "cancel"
/// and back discard.
///
/// Years run from [firstYear] to [lastYear] (by default a hundred years
/// either side of today, as the 8.1 `DatePicker`'s `MinYear`/`MaxYear`);
/// months and days loop. Changing the month or year clamps the day (31
/// January -> February gives the 28th or 29th).
///
/// Field geometry and colours are from the SDK; the flyout's layout and
/// item template from the SDK's `DatePickerFlyoutPresenter`, its item size,
/// wheel physics, one-wheel-at-a-time expansion and swing transition from
/// the Toolkit. Provisional: the title text, lower-case names and the
/// transition's perspective.
class WpDatePicker extends StatelessWidget {
  const WpDatePicker({
    super.key,
    required this.value,
    required this.onChanged,
    this.header,
    this.firstYear,
    this.lastYear,
    this.title = 'CHOOSE A DATE',
    this.order = const [WpDatePart.month, WpDatePart.day, WpDatePart.year],
    this.monthNames = wpEnglishMonthNames,
    this.dayNames = wpEnglishDayNames,
    this.formatValue = wpShortDate,
    this.accentColor,
    this.autofocus = false,
  });

  final DateTime value;

  /// Called with the chosen date. Null disables the picker.
  final ValueChanged<DateTime>? onChanged;
  final String? header;
  final int? firstYear;
  final int? lastYear;

  /// The flyout's title.
  final String title;

  /// The flyout's wheels, left to right (en-US: month, day, year).
  final List<WpDatePart> order;

  /// Twelve month names, January first, shown under the month numbers.
  final List<String> monthNames;

  /// Seven day names, Monday first, shown under the day numbers.
  final List<String> dayNames;

  /// The text in the field (en-US short date by default).
  final String Function(DateTime value) formatValue;
  final Color? accentColor;
  final bool autofocus;

  /// Keys for tests and measurement (shared with [WpTimePicker]).
  static const headerKey = ValueKey<String>('wp-picker-header');
  static const buttonKey = ValueKey<String>('wp-picker-button');
  static const valueKey = ValueKey<String>('wp-picker-value');
  static const flyoutKey = ValueKey<String>('wp-picker-flyout');
  static const titleKey = ValueKey<String>('wp-picker-flyout-title');
  static ValueKey<String> wheelKey(int index) =>
      ValueKey<String>('wp-picker-wheel-$index');

  Future<void> _open(BuildContext context) async {
    final chosen = await showWpDatePicker(
      context: context,
      initialDate: value,
      firstYear: firstYear,
      lastYear: lastYear,
      title: title,
      order: order,
      monthNames: monthNames,
      dayNames: dayNames,
      accentColor: accentColor,
    );
    if (chosen != null) onChanged?.call(chosen);
  }

  @override
  Widget build(BuildContext context) => _PickerField(
        header: header,
        valueText: formatValue(value),
        onPressed: onChanged == null ? null : () => _open(context),
        accentColor: accentColor,
        semanticHint: 'choose a date',
        autofocus: autofocus,
      );
}

// ---- Time picker -------------------------------------------------------------

/// Shows the time flyout and returns the chosen time, or null if cancelled.
///
/// See [WpTimePicker] for the arguments.
Future<TimeOfDay?> showWpTimePicker({
  required BuildContext context,
  required TimeOfDay initialTime,
  bool? use24HourFormat,
  int minuteIncrement = 1,
  String title = 'CHOOSE A TIME',
  String doneLabel = 'done',
  String cancelLabel = 'cancel',
  Color? accentColor,
}) {
  assert(minuteIncrement > 0 && 60 % minuteIncrement == 0);
  final twentyFour =
      use24HourFormat ?? MediaQuery.alwaysUse24HourFormatOf(context);
  String hour(TimeOfDay t) =>
      twentyFour ? '${t.hour}' : '${t.hourOfPeriod == 0 ? 12 : t.hourOfPeriod}';
  String period(TimeOfDay t) => t.period == DayPeriod.am ? 'AM' : 'PM';
  return _showPicker<TimeOfDay>(
    context,
    _PickerPage<TimeOfDay>(
      title: title,
      initialValue: initialTime,
      columns: [
        _Column(
          source: _HourSource(twentyFour),
          item: (t) => WpLoopingSelectorItem.time(primary: hour(t)),
          describe: hour,
          label: 'hour',
        ),
        _Column(
          source: _MinuteSource(minuteIncrement),
          item: (t) => WpLoopingSelectorItem.time(primary: _two(t.minute)),
          describe: (t) => _two(t.minute),
          label: 'minute',
        ),
        if (!twentyFour)
          _Column(
            source: const _PeriodSource(),
            item: (t) => WpLoopingSelectorItem.time(primary: period(t)),
            describe: period,
            label: 'AM or PM',
          ),
      ],
      accentColor: accentColor,
      doneLabel: doneLabel,
      cancelLabel: cancelLabel,
    ),
  );
}

/// A Windows Phone time picker.
///
/// The field of [WpDatePicker] with a time; its flyout has hour and minute
/// wheels, and an AM/PM wheel on a 12-hour clock ([use24HourFormat], by
/// default the platform's setting). Hours and minutes loop; a 12-hour
/// wheel stays within the morning or afternoon, and AM/PM does not loop
/// (TK data sources). [minuteIncrement] steps the minutes (SDK
/// `MinuteIncrement`).
///
/// Items use the SDK `TimePickerFlyoutPresenter` template: one SemiBold
/// line of 51.6 pixels. Everything else as [WpDatePicker].
class WpTimePicker extends StatelessWidget {
  const WpTimePicker({
    super.key,
    required this.value,
    required this.onChanged,
    this.header,
    this.use24HourFormat,
    this.minuteIncrement = 1,
    this.title = 'CHOOSE A TIME',
    this.formatValue,
    this.accentColor,
    this.autofocus = false,
  }) : assert(minuteIncrement > 0 && 60 % minuteIncrement == 0);

  final TimeOfDay value;

  /// Called with the chosen time. Null disables the picker.
  final ValueChanged<TimeOfDay>? onChanged;
  final String? header;
  final bool? use24HourFormat;
  final int minuteIncrement;
  final String title;

  /// The text in the field (en-US short time by default).
  final String Function(TimeOfDay value)? formatValue;
  final Color? accentColor;
  final bool autofocus;

  Future<void> _open(BuildContext context) async {
    final chosen = await showWpTimePicker(
      context: context,
      initialTime: value,
      use24HourFormat: use24HourFormat,
      minuteIncrement: minuteIncrement,
      title: title,
      accentColor: accentColor,
    );
    if (chosen != null) onChanged?.call(chosen);
  }

  @override
  Widget build(BuildContext context) {
    final twentyFour =
        use24HourFormat ?? MediaQuery.alwaysUse24HourFormatOf(context);
    return _PickerField(
      header: header,
      valueText: formatValue?.call(value) ??
          wpShortTime(value, use24HourFormat: twentyFour),
      onPressed: onChanged == null ? null : () => _open(context),
      accentColor: accentColor,
      semanticHint: 'choose a time',
      autofocus: autofocus,
    );
  }
}
