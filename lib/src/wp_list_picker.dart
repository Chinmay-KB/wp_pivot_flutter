import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'silverlight_easing.dart';
import 'wp_phone_theme.dart';
import 'wp_reference_scale.dart';
import 'wp_view_pixels.dart';

// Sources, in the order they decide a value:
// - SDK: the WP8.1 SDK's default templates (generic.xaml `ComboBox`,
//   `ComboBoxItem`, `ListPickerFlyoutPresenter`; themeresources.xaml
//   `ListPickerFlyoutPresenterItemStyle` and the ComboBox resources). View
//   pixels x [wpViewPixelScale], rounded to whole pixels as XAML layout
//   rounding does (as the button family, `wp_buttons.dart`, does). Font
//   sizes are not rounded.
// - TK: Windows Phone Toolkit `ListPicker` and `ListPickerPage` (WP8 build),
//   Copyright (c) Microsoft Corporation, distributed under the Microsoft
//   Public License (MS-PL). See licenses/MS-PL.txt in the package source
//   distribution. 480-wide pixels.
// - Provisional: not in either source; to be confirmed by a capture.

/// Geometry of [WpListPicker] on the page, in 480-wide pixels. From the SDK
/// `ComboBox` template unless noted.
@visibleForTesting
abstract final class WpListPickerGeometry {
  /// `HeaderContentPresenterStyle`: `TextStyleMediumFontSize` (16).
  static const headerFontSize = 16 * wpViewPixelScale;

  /// Segoe WP's line box: 1.33 times the font size.
  static const lineHeight = 1.33;

  /// The header's line box, rounded to a whole pixel as XAML layout
  /// rounding does.
  static const headerHeight = 26.0;

  /// `PhoneTouchTargetOverhang` (`0,9.5`) above and below the border.
  static const overhang = 11.0;

  /// The header's `Margin="0,0,0,-4.5"` against the overhang: the border
  /// starts 9.5 - 4.5 view pixels below the header's line box.
  static const headerGap = 6.0;

  /// `ComboBoxBorderThemeThickness` (2.5).
  static const borderWidth = 3.0;

  /// The box's inner height while closed: `ComboBoxItemMinHeightThemeSize`
  /// (33.5), the `ItemsPresenterHost` canvas's `MinHeight`. With the border
  /// that is 38.5 view pixels, the same as the full-mode `FlyoutButton`
  /// (and `PhoneButtonMinHeight` less its overhang). Provisional: the SDK
  /// takes the closed height from the native
  /// `TemplateSettings.DropDownClosedHeight`.
  static const closedHeight = 40.0;

  /// `ItemsPresenter` and the `FlyoutButton` `ContentPresenter`:
  /// `Margin="0,0.8,0,0"`.
  static const itemsTop = 1.0;

  /// `ComboBoxItem` `Padding="6.5,8.5,0,16"`.
  static const itemPadding = EdgeInsets.fromLTRB(8, 10, 0, 19);

  /// `ContentControlFontSize` (20.26), Normal weight: the ComboBox's items
  /// and the `FlyoutButton`'s text.
  static const fontSize = 20.26 * wpViewPixelScale;

  /// One `ComboBoxItem`: its padding and a line of text.
  static const itemHeight = 29 + fontSize * lineHeight;

  /// `FlyoutButton` `Padding="6.5,0,0,0"` and the inline placeholder's
  /// `ComboBoxPlaceholderTextThemeMargin` (`6.5,0.8`).
  static const contentLeft = 8.0;

  /// Height of the closed control's border box (both modes).
  static const boxHeight = closedHeight + 2 * borderWidth;

  /// Inner height of the open box with [count] items.
  static double openHeight(int count) => itemsTop + count * itemHeight;

  /// The vertical offset of the items while closed, which puts the
  /// [selected] item's text where the `FlyoutButton` and the placeholder put
  /// theirs ([itemsTop] below the border). Provisional: the SDK's
  /// `TemplateSettings.DropDownOffset` is native. The Toolkit instead
  /// offsets by the slot top plus 4 pixels (`NormalModeOffset`), which with
  /// the SDK's 8.5 top padding would push the text into the bottom border.
  static double closedOffset(int selected) =>
      selected < 0 ? 0 : -(selected * itemHeight + itemPadding.top);
}

/// Geometry of the full-mode list ([WpListPicker] with more than
/// [WpListPicker.itemCountThreshold] items), in 480-wide pixels. From the
/// SDK `ListPickerFlyoutPresenter` and `ListPickerFlyoutPresenterItemStyle`.
@visibleForTesting
abstract final class WpListPickerFlyoutGeometry {
  /// `PickerFlyoutContentPanelPortraitThemeMargin` (`19,37,19,0`).
  static const padding = EdgeInsets.fromLTRB(23, 44, 23, 0);

  /// `FlyoutPickerTitleTextBlockStyle`: `TextStyleLargeFontSize` (18.14),
  /// SemiBold.
  static const titleFontSize = 18.14 * wpViewPixelScale;

  /// `CharacterSpacing="15"`: 15/1000 em.
  static const titleLetterSpacing = 0.015 * titleFontSize;

  /// `BaseTextBlockStyle` `LineHeight="21.5"`.
  static const titleLineHeight = 26.0;

  /// `PickerFlyoutTitleThemeMargin` (`0,0,0,32.5`).
  static const titleBottom = 39.0;

  /// `FlyoutPickerListViewItemContentPresenterStyle`:
  /// `TextStyleExtraLargeFontSize` (25.5), SemiLight.
  static const itemFontSize = 25.5 * wpViewPixelScale;

  /// `ListPickerFlyoutPresenterItemMargin` (`0,0,0,19`).
  static const itemSpacing = 23.0;

  /// One item: a line of text and its bottom margin.
  static const itemExtent =
      itemFontSize * WpListPickerGeometry.lineHeight + itemSpacing;

  /// `ListPickerFlyoutFooterThemeHeight` (80): the list's footer.
  static const footer = 96.0;
}

/// Motion of [WpListPicker].
@visibleForTesting
abstract final class WpListPickerMotion {
  /// SDK `DropDownStates` `Opened`: the box's height and the items' offset
  /// over 0.25 s.
  static const open = Duration(milliseconds: 250);

  /// SDK `DropDownStates` `Closed`: the same over 0.2 s.
  static const close = Duration(milliseconds: 200);

  /// Both: `ExponentialEase` EaseInOut, `Exponent="6"`.
  static const Curve curve = SilverlightEasing.exponential(
    exponent: 6,
    mode: SilverlightEasingMode.easeInOut,
  );

  /// TK `ListPickerPage.AnimationForElement`: the title and then each item
  /// in view starts 30 ms after the one before.
  static const stagger = Duration(milliseconds: 30);

  /// TK: opening turns each element's `RotationX` from -45 to 0 degrees
  /// over 350 ms (`ExponentialEase` EaseOut, exponent 5). Until its start
  /// an element waits at -90 degrees, edge on.
  static const flyoutOpen = Duration(milliseconds: 350);
  static const flyoutOpenFromDegrees = -45.0;
  static const flyoutWaitDegrees = -90.0;
  static const Curve flyoutOpenCurve = SilverlightEasing.exponential(
    exponent: 5,
  );

  /// TK: closing turns each element from 0 to 90 degrees over 250 ms
  /// (`ExponentialEase` EaseIn, exponent 5).
  static const flyoutClose = Duration(milliseconds: 250);
  static const flyoutCloseToDegrees = 90.0;
  static const Curve flyoutCloseCurve = SilverlightEasing.exponential(
    exponent: 5,
    mode: SilverlightEasingMode.easeIn,
  );

  /// `Matrix4` perspective entry (3, 2), as the swivel transition's.
  /// Provisional.
  static const perspective = -0.001;

  /// The full-mode element [index] (0 is the title, then the items in view)
  /// at [elapsed] into the opening or [closing] storyboard: its `RotationX`
  /// in degrees.
  static double flyoutRotation(
    Duration elapsed,
    int index, {
    required bool closing,
  }) {
    final local = elapsed - stagger * index;
    if (closing) {
      if (local <= Duration.zero) return 0;
      final t =
          math.min(1.0, local.inMicroseconds / flyoutClose.inMicroseconds);
      return flyoutCloseToDegrees * flyoutCloseCurve.transform(t);
    }
    if (local < Duration.zero) return flyoutWaitDegrees;
    final t = math.min(1.0, local.inMicroseconds / flyoutOpen.inMicroseconds);
    return flyoutOpenFromDegrees * (1 - flyoutOpenCurve.transform(t));
  }

  /// How long the storyboard for [elements] elements (the title and the
  /// items in view) lasts.
  static Duration flyoutDuration(int elements, {required bool closing}) =>
      stagger * math.max(0, elements - 1) +
      (closing ? flyoutClose : flyoutOpen);
}

/// The colours of [WpListPicker], from the SDK's dark and light themes.
@immutable
class _Colors {
  const _Colors._({
    required this.foreground,
    required this.header,
    required this.disabled,
    required this.placeholder,
    required this.chrome,
    required this.accent,
  });

  factory _Colors.of(BuildContext context, Color? accent) {
    final theme = WpPhoneTheme.of(context);
    final light = wpIsLightBackground(theme.backgroundColor);
    return _Colors._(
      // ComboBoxForegroundThemeBrush, ComboBoxBorderThemeBrush:
      // PhoneForegroundColor.
      foreground: theme.foregroundColor,
      // PhoneMidBrush: PhoneBaseMidColor.
      header: light ? const Color(0x73000000) : const Color(0x99ffffff),
      // ComboBoxDisabled*ThemeBrush: PhoneBaseLowColor.
      disabled: light ? const Color(0x40000000) : const Color(0x73ffffff),
      // ComboBoxInlinePlaceholderTextForegroundThemeBrush: PhoneTextMidColor.
      placeholder: light ? const Color(0x73000000) : const Color(0x99ffffff),
      // FlyoutBackgroundThemeBrush: PhoneChromeColor.
      chrome: light ? const Color(0xffdddddd) : const Color(0xff1f1f1f),
      accent: accent ?? theme.accentColor,
    );
  }

  final Color foreground;
  final Color header;
  final Color disabled;
  final Color placeholder;
  final Color chrome;
  final Color accent;

  /// `ComboBoxHighlightedBackgroundThemeBrush`: white in both themes.
  static const openBackground = Color(0xffffffff);

  /// `ComboBoxHighlightedForegroundThemeBrush`: black in both themes.
  static const openForeground = Color(0xff000000);

  /// `ComboBoxPressedForegroundThemeBrush`: `PhoneTextOverAccentColor`.
  static const textOverAccent = Color(0xffffffff);

  /// `ComboBoxFlyoutListPlaceholderTextOpacity`: the full-mode placeholder.
  static double flyoutPlaceholderOpacity(BuildContext context) =>
      wpIsLightBackground(WpPhoneTheme.of(context).backgroundColor)
          ? 0.45
          : 0.6;
}

TextStyle _text(
  BuildContext context, {
  required double size,
  required Color color,
  FontWeight weight = FontWeight.w400,
  double letterSpacing = 0,
  double height = WpListPickerGeometry.lineHeight,
}) {
  return TextStyle(
    fontFamily: WpPhoneTheme.of(context).fontFamily,
    fontSize: size,
    fontWeight: weight,
    color: color,
    height: height,
    leadingDistribution: TextLeadingDistribution.even,
    letterSpacing: letterSpacing,
    wordSpacing: 0,
    decoration: TextDecoration.none,
  );
}

/// The WP8.1 `ComboBox` (the Toolkit's `ListPicker`): a field that shows the
/// selected item and lets the user pick another.
///
/// With [itemCountThreshold] (5) items or fewer it expands in place: the
/// box turns white with an accent border and grows to list every item,
/// pushing the content below it down (SDK `DropDownStates`: 250 ms to open,
/// 200 ms to close, `ExponentialEase` EaseInOut, exponent 6). Tapping an
/// item selects it and collapses the box; tapping anywhere else, or Back,
/// collapses it without a change (TK `OnFrameManipulationStarted`,
/// `OnPageBackKeyPress`).
///
/// With more items, tapping the field opens a full-screen list (SDK
/// `ListPickerFlyoutPresenter`): an upper-case title, the items in 30.6 px
/// SemiLight text with the selected one in the accent colour. Tapping an
/// item selects it and closes the list; Back or Escape closes it without a
/// change. The title and items turn in and out one after another as the
/// Toolkit's `ListPickerPage` does.
///
/// [value] is the selected item, or null for none, which shows
/// [placeholderText]. Items are compared with `==`. The control is disabled
/// when [onChanged] is null or there are no items.
///
/// Keyboard: Enter or Space opens it; while it is expanded in place, the
/// arrow keys move the selection and Enter, Space or Escape collapse it.
/// In the full-screen list, Tab moves between items and Enter or Space picks
/// one. Under reduced motion ([MediaQuery.disableAnimations]) nothing
/// animates.
///
/// Sizes are fixed 480-wide pixels, as the button family's are.
class WpListPicker<T extends Object> extends StatefulWidget {
  const WpListPicker({
    super.key,
    required this.items,
    required this.value,
    required this.onChanged,
    this.itemLabel,
    this.header,
    this.placeholderText,
    this.fullModeHeader,
    this.accentColor,
    this.focusNode,
    this.autofocus = false,
  });

  /// The items to choose from.
  final List<T> items;

  /// The selected item, or null.
  final T? value;

  /// Called with the item the user picks. Not called when the user picks the
  /// item already selected. Null disables the control.
  final ValueChanged<T>? onChanged;

  /// The text shown for an item. Defaults to `toString()`.
  final String Function(T item)? itemLabel;

  /// The header above the field (SDK `Header`), in `PhoneMidBrush`.
  final String? header;

  /// The text shown while nothing is selected (SDK `PlaceholderText`).
  final String? placeholderText;

  /// The full-screen list's title (TK `FullModeHeader`). Defaults to
  /// [header]. Shown in upper case.
  final String? fullModeHeader;

  /// Overrides the theme's accent colour.
  final Color? accentColor;

  final FocusNode? focusNode;
  final bool autofocus;

  /// The most items that expand in place: SDK and TK both switch to the
  /// full-screen list above 5 (TK `ItemCountThreshold` default 5; the SDK
  /// template's "#items is <= 5").
  static const itemCountThreshold = 5;

  /// The header text.
  static const headerKey = ValueKey<String>('wp-list-picker-header');

  /// The bordered box, in both modes.
  static const boxKey = ValueKey<String>('wp-list-picker-box');

  /// The full-mode field's text (the selection or the placeholder).
  static const valueKey = ValueKey<String>('wp-list-picker-value');

  /// The in-place placeholder text.
  static const placeholderKey = ValueKey<String>('wp-list-picker-placeholder');

  /// The full-screen list's page.
  static const flyoutKey = ValueKey<String>('wp-list-picker-flyout');

  /// The full-screen list's title.
  static const flyoutTitleKey = ValueKey<String>('wp-list-picker-flyout-title');

  /// Item [index] of the in-place list.
  static Key itemKey(int index) =>
      ValueKey<String>('wp-list-picker-item-$index');

  /// Item [index] of the full-screen list.
  static Key flyoutItemKey(int index) =>
      ValueKey<String>('wp-list-picker-flyout-item-$index');

  @override
  State<WpListPicker<T>> createState() => _WpListPickerState<T>();
}

/// The WP8.1 SDK's name for [WpListPicker].
typedef WpComboBox<T extends Object> = WpListPicker<T>;

class _WpListPickerState<T extends Object> extends State<WpListPicker<T>>
    with SingleTickerProviderStateMixin {
  // Created eagerly: a lazy controller would first be created in dispose()
  // when the full-mode field never animates.
  late final AnimationController _expand;
  bool _open = false;
  bool _pressed = false;
  bool _flyoutShowing = false;
  FocusNode? _ownFocusNode;

  FocusNode get _focusNode =>
      widget.focusNode ?? (_ownFocusNode ??= FocusNode());

  bool get _enabled => widget.onChanged != null && widget.items.isNotEmpty;

  bool get _fullMode => widget.items.length > WpListPicker.itemCountThreshold;

  int get _selected =>
      widget.value == null ? -1 : widget.items.indexOf(widget.value!);

  String _label(T item) => widget.itemLabel?.call(item) ?? item.toString();

  bool get _reduceMotion =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  @override
  void initState() {
    super.initState();
    _expand = AnimationController(
      vsync: this,
      duration: WpListPickerMotion.open,
      reverseDuration: WpListPickerMotion.close,
    );
  }

  @override
  void didUpdateWidget(covariant WpListPicker<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_open && (!_enabled || _fullMode)) _collapse(animate: false);
    if (!_enabled) _pressed = false;
  }

  @override
  void dispose() {
    _expand.dispose();
    _ownFocusNode?.dispose();
    super.dispose();
  }

  void _setPressed(bool value) {
    if (_pressed != value) setState(() => _pressed = value);
  }

  void _activate() {
    if (!_enabled || _open || _flyoutShowing) return;
    _focusNode.requestFocus();
    if (_fullMode) {
      _showFlyout();
    } else {
      setState(() {
        _open = true;
        _pressed = false;
      });
      if (_reduceMotion) {
        _expand.value = 1;
      } else {
        _expand.forward();
      }
    }
  }

  void _collapse({bool animate = true}) {
    if (!_open) return;
    setState(() => _open = false);
    if (!animate || _reduceMotion) {
      _expand.value = 0;
    } else {
      _expand.reverse();
    }
  }

  void _pick(int index) {
    final item = widget.items[index];
    if (index != _selected) widget.onChanged?.call(item);
  }

  void _pickAndCollapse(int index) {
    _pick(index);
    _collapse();
  }

  Future<void> _showFlyout() async {
    _flyoutShowing = true;
    final result = await Navigator.of(context).push<int>(
      PageRouteBuilder<int>(
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
        pageBuilder: (_, __, ___) => WpPhoneTheme(
          data: WpPhoneTheme.of(context),
          child: _ListPickerFlyout(
            title: (widget.fullModeHeader ?? widget.header ?? '').toUpperCase(),
            labels: [for (final item in widget.items) _label(item)],
            selected: _selected,
            accentColor: widget.accentColor,
          ),
        ),
      ),
    );
    if (!mounted) return;
    _flyoutShowing = false;
    if (result != null && result < widget.items.length && _enabled) {
      _pick(result);
    }
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (!_enabled || event is KeyUpEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final activate = key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter ||
        key == LogicalKeyboardKey.space;
    if (!_open) {
      if (activate && event is KeyDownEvent) {
        _activate();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }
    if (activate || key == LogicalKeyboardKey.escape) {
      if (event is KeyDownEvent) _collapse();
      return KeyEventResult.handled;
    }
    final step = key == LogicalKeyboardKey.arrowDown
        ? 1
        : key == LogicalKeyboardKey.arrowUp
            ? -1
            : 0;
    if (step == 0) return KeyEventResult.ignored;
    final next = _selected < 0
        ? 0
        : (_selected + step).clamp(0, widget.items.length - 1);
    _pick(next);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final colors = _Colors.of(context, widget.accentColor);
    final enabled = _enabled;
    final selected = _selected;
    final valueText = selected < 0 ? null : _label(widget.items[selected]);
    final header = widget.header;

    Widget field = _fullMode
        ? _buildButton(context, colors, valueText)
        : _buildInline(context, colors, selected);

    field = GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTapDown: enabled && !_open ? (_) => _setPressed(true) : null,
      onTapUp: enabled && !_open ? (_) => _setPressed(false) : null,
      onTapCancel: enabled && !_open ? () => _setPressed(false) : null,
      onTap: enabled && !_open ? _activate : null,
      child: Padding(
        padding: EdgeInsets.only(
          top: header == null
              ? WpListPickerGeometry.overhang
              : WpListPickerGeometry.headerGap,
          bottom: WpListPickerGeometry.overhang,
        ),
        child: field,
      ),
    );

    if (!_fullMode) {
      field = TapRegion(
        onTapOutside: _open ? (_) => _collapse() : null,
        child: field,
      );
    }

    final column = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (header != null)
          SizedBox(
            // The line box after layout rounding (25.536 -> 26).
            height: WpListPickerGeometry.headerHeight,
            child: Text(
              header,
              key: WpListPicker.headerKey,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _text(
                context,
                size: WpListPickerGeometry.headerFontSize,
                // SDK Disabled: ComboBoxDisabledForegroundThemeBrush on the
                // header too.
                color: enabled ? colors.header : colors.disabled,
              ),
            ),
          ),
        field,
      ],
    );

    return PopScope(
      canPop: !_open,
      // onPopInvokedWithResult needs Flutter 3.24; the package supports 3.22.
      // ignore: deprecated_member_use
      onPopInvoked: (didPop) {
        if (!didPop) _collapse();
      },
      child: Semantics(
        container: true,
        button: !_open,
        enabled: enabled,
        expanded: _fullMode ? null : _open,
        label: header,
        value: _open ? null : (valueText ?? widget.placeholderText),
        onTap: enabled && !_open ? _activate : null,
        excludeSemantics: !_open,
        child: Focus(
          focusNode: _focusNode,
          autofocus: widget.autofocus,
          canRequestFocus: enabled,
          onKeyEvent: _onKey,
          child: column,
        ),
      ),
    );
  }

  /// The full-mode field: the SDK `FlyoutButton`.
  Widget _buildButton(BuildContext context, _Colors colors, String? value) {
    final enabled = _enabled;
    final pressed = enabled && _pressed;
    // SDK ComboBox Pressed: ComboBoxPressedBackground (accent),
    // ComboBoxPressedForeground (PhoneTextOverAccent); Disabled:
    // ComboBoxDisabled* (PhoneBaseLow).
    final border = enabled ? colors.foreground : colors.disabled;
    var text = !enabled
        ? colors.disabled
        : pressed
            ? _Colors.textOverAccent
            : colors.foreground;
    var opacity = 1.0;
    if (value == null && enabled) {
      // The placeholder: `ComboBoxFlyoutListPlaceholderTextOpacity`.
      opacity = _Colors.flyoutPlaceholderOpacity(context);
    }
    if (value == null && !enabled) text = colors.disabled;
    return Container(
      key: WpListPicker.boxKey,
      height: WpListPickerGeometry.boxHeight,
      decoration: BoxDecoration(
        color: pressed ? colors.accent : null,
        border: Border.all(
          color: border,
          width: WpListPickerGeometry.borderWidth,
        ),
      ),
      padding: const EdgeInsets.only(
        left: WpListPickerGeometry.contentLeft,
        top: WpListPickerGeometry.itemsTop,
      ),
      alignment: Alignment.topLeft,
      child: Opacity(
        opacity: opacity,
        child: Text(
          value ?? widget.placeholderText ?? '',
          key: WpListPicker.valueKey,
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.clip,
          style: _text(
            context,
            size: WpListPickerGeometry.fontSize,
            color: text,
          ),
        ),
      ),
    );
  }

  /// The in-place box: the SDK `ShortListOuterBorder`.
  Widget _buildInline(BuildContext context, _Colors colors, int selected) {
    final enabled = _enabled;
    final pressed = enabled && _pressed && !_open;
    final count = widget.items.length;
    return AnimatedBuilder(
      animation: _expand,
      builder: (context, _) {
        final t = WpListPickerMotion.curve.transform(_expand.value);
        final closedOffset = WpListPickerGeometry.closedOffset(selected);
        final height = WpListPickerGeometry.closedHeight +
            (WpListPickerGeometry.openHeight(count) -
                    WpListPickerGeometry.closedHeight) *
                t;
        final offset = closedOffset * (1 - t);
        // SDK states: Opened and Highlighted (white box, black text, accent
        // border) while open; Pressed (accent box, white text) and Disabled
        // while closed. Provisional: which of Opened/Highlighted supplies the
        // accent border.
        final Color background;
        final Color border;
        final Color text;
        if (!enabled) {
          background = const Color(0x00000000);
          border = colors.disabled;
          text = colors.disabled;
        } else if (_open) {
          background = _Colors.openBackground;
          border = colors.accent;
          text = _Colors.openForeground;
        } else if (pressed) {
          background = colors.accent;
          border = colors.foreground;
          text = _Colors.textOverAccent;
        } else {
          background = const Color(0x00000000);
          border = colors.foreground;
          text = colors.foreground;
        }
        final showPlaceholder = selected < 0 && !_open && _expand.value == 0;
        return Container(
          key: WpListPicker.boxKey,
          decoration: BoxDecoration(
            color: background,
            border: Border.all(
              color: border,
              width: WpListPickerGeometry.borderWidth,
            ),
          ),
          child: ClipRect(
            child: SizedBox(
              height: height,
              child: Stack(
                children: [
                  if (showPlaceholder)
                    Positioned(
                      left: WpListPickerGeometry.contentLeft,
                      top: WpListPickerGeometry.itemsTop,
                      right: 0,
                      child: Text(
                        widget.placeholderText ?? '',
                        key: WpListPicker.placeholderKey,
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.clip,
                        style: _text(
                          context,
                          size: WpListPickerGeometry.fontSize,
                          color: enabled ? colors.placeholder : colors.disabled,
                        ),
                      ),
                    ),
                  Positioned(
                    left: 0,
                    right: 0,
                    top: WpListPickerGeometry.itemsTop + offset,
                    child: IgnorePointer(
                      ignoring: !_open,
                      child: Opacity(
                        // SDK InlinePlaceholder: ItemsPresenter Opacity 0.
                        opacity: showPlaceholder ? 0 : 1,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (var i = 0; i < count; i++)
                              _inlineItem(
                                context,
                                i,
                                // SDK Selected: accent (in the open box).
                                // TK SizeForNormalMode clears the selection
                                // highlight while closed. Provisional.
                                _open && i == selected ? colors.accent : text,
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _inlineItem(BuildContext context, int index, Color color) {
    final label = _label(widget.items[index]);
    return Semantics(
      button: true,
      selected: index == _selected,
      label: label,
      onTap: _open ? () => _pickAndCollapse(index) : null,
      excludeSemantics: true,
      child: GestureDetector(
        key: WpListPicker.itemKey(index),
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: () => _pickAndCollapse(index),
        child: SizedBox(
          height: WpListPickerGeometry.itemHeight,
          child: Padding(
            padding: WpListPickerGeometry.itemPadding,
            child: Text(
              label,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.clip,
              style: _text(
                context,
                size: WpListPickerGeometry.fontSize,
                color: color,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ---- Full-screen list ---------------------------------------------------------

class _ListPickerFlyout extends StatefulWidget {
  const _ListPickerFlyout({
    required this.title,
    required this.labels,
    required this.selected,
    required this.accentColor,
  });

  final String title;
  final List<String> labels;
  final int selected;
  final Color? accentColor;

  @override
  State<_ListPickerFlyout> createState() => _ListPickerFlyoutState();
}

class _ListPickerFlyoutState extends State<_ListPickerFlyout>
    with SingleTickerProviderStateMixin {
  late final AnimationController _clock;
  ScrollController? _scroll;
  bool _started = false;
  bool _closing = false;
  bool _done = false;
  int? _result;

  /// The first item in view and how many items are in view when the current
  /// storyboard started: TK animates only those (`GetItemsInViewPort`).
  int _first = 0;
  int _inView = 0;
  double _viewport = 0;

  bool get _reduceMotion =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  @override
  void initState() {
    super.initState();
    _clock = AnimationController(vsync: this);
  }

  @override
  void dispose() {
    _clock.dispose();
    _scroll?.dispose();
    super.dispose();
  }

  void _measure() {
    final offset = _scroll != null && _scroll!.hasClients
        ? _scroll!.offset
        : _scroll?.initialScrollOffset ?? 0;
    const extent = WpListPickerFlyoutGeometry.itemExtent;
    final count = widget.labels.length;
    _first = math.min(count, math.max(0, (offset / extent).floor()));
    final last = math.min(count, ((offset + _viewport) / extent).ceil());
    _inView = math.max(0, last - _first);
  }

  void _start({required bool closing}) {
    setState(() {
      _measure();
      _started = true;
    });
    final total =
        WpListPickerMotion.flyoutDuration(_inView + 1, closing: closing);
    if (_reduceMotion) {
      _clock.duration = Duration.zero;
      _clock.value = 1;
      if (closing) _finish();
      return;
    }
    _clock.duration = total;
    _clock.forward(from: 0).whenCompleteOrCancel(() {
      if (closing && mounted) _finish();
    });
  }

  void _close(int? result) {
    if (_closing) return;
    setState(() {
      _closing = true;
      _result = result;
    });
    _start(closing: true);
  }

  void _finish() {
    if (_done) return;
    _done = true;
    setState(() {});
    Navigator.of(context).pop(_result);
  }

  /// The `RotationX` of [element] (0 the title, then the items in view;
  /// -1 an item that does not turn).
  double _rotation(int element) {
    if (_reduceMotion) return 0;
    // TK: every element waits edge on until the storyboard begins.
    if (!_started) return WpListPickerMotion.flyoutWaitDegrees;
    if (element < 0) return 0;
    final total = _clock.duration ?? Duration.zero;
    final elapsed = total * _clock.value;
    return WpListPickerMotion.flyoutRotation(
      elapsed,
      element,
      closing: _closing,
    );
  }

  Widget _turn(int element, Widget child) {
    return AnimatedBuilder(
      animation: _clock,
      child: child,
      builder: (context, child) {
        final degrees = _rotation(element);
        if (degrees.abs() >= 90) {
          return Opacity(opacity: 0, child: child);
        }
        if (degrees == 0) return child!;
        return Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..setEntry(3, 2, WpListPickerMotion.perspective)
            ..rotateX(degrees * math.pi / 180),
          child: child,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = _Colors.of(context, widget.accentColor);
    return PopScope(
      canPop: _done,
      // onPopInvokedWithResult needs Flutter 3.24; the package supports 3.22.
      // ignore: deprecated_member_use
      onPopInvoked: (didPop) {
        if (!didPop) _close(null);
      },
      child: CallbackShortcuts(
        bindings: <ShortcutActivator, VoidCallback>{
          const SingleActivator(LogicalKeyboardKey.escape): () => _close(null),
        },
        child: Focus(
          // The selected item takes focus itself; otherwise the page does,
          // so Escape reaches the shortcut.
          autofocus: widget.selected < 0,
          child: Material(
            key: WpListPicker.flyoutKey,
            color: colors.chrome,
            child: Padding(
              padding: WpListPickerFlyoutGeometry.padding,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _turn(
                    0,
                    SizedBox(
                      height: WpListPickerFlyoutGeometry.titleLineHeight,
                      child: Text(
                        widget.title,
                        key: WpListPicker.flyoutTitleKey,
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.clip,
                        style: _text(
                          context,
                          size: WpListPickerFlyoutGeometry.titleFontSize,
                          weight: FontWeight.w600,
                          letterSpacing:
                              WpListPickerFlyoutGeometry.titleLetterSpacing,
                          height: WpListPickerFlyoutGeometry.titleLineHeight /
                              WpListPickerFlyoutGeometry.titleFontSize,
                          color: colors.foreground,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(
                      height: WpListPickerFlyoutGeometry.titleBottom),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        if (_scroll == null) {
                          _viewport = constraints.maxHeight;
                          final content = widget.labels.length *
                                  WpListPickerFlyoutGeometry.itemExtent +
                              WpListPickerFlyoutGeometry.footer;
                          final max =
                              math.max(0.0, content - constraints.maxHeight);
                          // TK: the list scrolls the selected item into view.
                          // Provisional: where in view it lands.
                          final initial = widget.selected < 0
                              ? 0.0
                              : math.min(
                                  max,
                                  widget.selected *
                                      WpListPickerFlyoutGeometry.itemExtent);
                          _scroll =
                              ScrollController(initialScrollOffset: initial);
                          WidgetsBinding.instance.addPostFrameCallback((_) {
                            if (mounted && !_closing) _start(closing: false);
                          });
                        }
                        _viewport = constraints.maxHeight;
                        return ListView.builder(
                          controller: _scroll,
                          padding: const EdgeInsets.only(
                              bottom: WpListPickerFlyoutGeometry.footer),
                          itemExtent: WpListPickerFlyoutGeometry.itemExtent,
                          itemCount: widget.labels.length,
                          itemBuilder: (context, i) =>
                              _item(context, colors, i),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _item(BuildContext context, _Colors colors, int index) {
    final selected = index == widget.selected;
    final k = index - _first + 1;
    final element = k >= 1 && k <= _inView ? k : -1;
    final child = Align(
      alignment: Alignment.topLeft,
      child: Text(
        widget.labels[index],
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.clip,
        style: _text(
          context,
          size: WpListPickerFlyoutGeometry.itemFontSize,
          weight: FontWeight.w300,
          // SDK Selected: ListPickerFlyoutPresenterSelectedItemForeground
          // (the accent).
          color: selected ? colors.accent : colors.foreground,
        ),
      ),
    );
    return Semantics(
      button: true,
      selected: selected,
      label: widget.labels[index],
      onTap: () => _close(index),
      excludeSemantics: true,
      child: Focus(
        autofocus: selected,
        onKeyEvent: (node, event) {
          if (event is KeyDownEvent &&
              (event.logicalKey == LogicalKeyboardKey.enter ||
                  event.logicalKey == LogicalKeyboardKey.numpadEnter ||
                  event.logicalKey == LogicalKeyboardKey.space)) {
            _close(index);
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: GestureDetector(
          key: WpListPicker.flyoutItemKey(index),
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTap: () => _close(index),
          child: _turn(element, child),
        ),
      ),
    );
  }
}
