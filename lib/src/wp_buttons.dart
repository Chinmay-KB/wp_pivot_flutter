import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'wp_phone_theme.dart';
import 'wp_tilt_effect.dart';
import 'wp_view_pixels.dart';

// Geometry, colours and visual states of Button, ToggleButton, CheckBox,
// RadioButton and HyperlinkButton come from the WP8.1 SDK default styles
// (`Windows Phone Kits\8.1\Include\abi\Xaml\Design\generic.xaml` and
// `themeresources.xaml`). The SDK gives view pixels; each constant below
// names its SDK value and is that value x [wpViewPixelScale] (1.2 on WVGA),
// rounded to whole pixels as XAML layout rounding does. The scale is
// provisional until a capture of a WinRT control confirms it.
//
// The WP8.1 Silverlight templates (`System.Windows.xaml`), which the package's
// other controls and the current fixtures use, differ: a 12 px overhang on
// every side, 10,5,10,6 padding and no minimum size for Button, underlined
// HyperlinkButton text that turns accent when pressed, and #66 disabled
// colours. Button, ToggleButton and HyperlinkButton follow the WinRT
// templates.
//
// CheckBox and RadioButton follow the Silverlight templates instead
// (`Microsoft SDKs\Windows Phone\v8.1\Design\System.Windows.xaml` and
// `ThemeResources.xaml`, Dark and Light). Their values are already in
// 480-wide pixels, so no scale is involved, and they are the check box the
// Toolkit's MultiselectList lays out against, which paints its check boxes
// with [WpCheckBoxPainter].

/// SDK geometry for the WP8.1 button family, in 480-wide pixels.
abstract final class WpButtonGeometry {
  /// `PhoneBorderThickness` 2.5 and `PhoneStrokeThickness` 2.5.
  static const borderThickness = 3.0;

  /// `PhoneTouchTargetOverhang` 0,9.5: transparent hit area above and below
  /// the Button and ToggleButton border (11.4 px, rounded).
  static const touchOverhang = 11.0;

  /// `PhoneButtonContentPadding` 9.5,0,9.5,3.5.
  static const contentPadding = EdgeInsets.fromLTRB(11, 0, 11, 4);

  /// `PhoneButtonMinWidth` 109 (130.8 px).
  static const minWidth = 131.0;

  /// `PhoneButtonMinHeight` 57.5, including the overhang.
  static const minHeight = 69.0;

  /// `TextStyleLargeFontSize` 18.14 (Button, CheckBox, RadioButton).
  static const fontSize = 18.14 * wpViewPixelScale;

  /// ToggleButton `CheckedDisabled`: `EnabledBackground` Opacity 0.4.
  static const checkedDisabledOpacity = 0.4;

  /// Silverlight `PhoneTouchTargetLargeOverhang` 12,20 (CheckBox,
  /// RadioButton): the template's inner Grid margin.
  static const largeOverhang =
      EdgeInsets.symmetric(horizontal: 12, vertical: 20);

  /// Silverlight CheckBox `CheckBackground` Border and RadioButton
  /// `CheckBackground` Ellipse: 32 x 32, in a 32-wide first column.
  static const boxSize = 32.0;

  /// Silverlight CheckBox `CheckMark`: a Fill-stretched path, 23 x 21.
  static const glyphSize = Size(23, 21);

  /// Silverlight CheckBox `IndeterminateMark` Rectangle: 16 x 16.
  static const indeterminateSize = 16.0;

  /// Silverlight RadioButton `CheckMark` Ellipse: 16 x 16.
  static const radioMarkSize = 16.0;

  /// Silverlight `ContentContainer` margin: CheckBox 12,1,0,0, RadioButton
  /// 12,0,0,0.
  static const labelGap = 12.0;
  static const checkLabelTop = 1.0;

  /// Silverlight `PhoneRadioButtonCheckBoxBase` FontSize:
  /// `PhoneFontSizeMedium` 22.667 (CheckBox, RadioButton).
  static const checkFontSize = 22.667;

  /// HyperlinkButton Padding 0,3,0,4.
  static const hyperlinkPadding = EdgeInsets.fromLTRB(0, 4, 0, 5);

  /// HyperlinkButton `TextStyleExtraLargePlusFontSize` 29.86, SemiLight.
  static const hyperlinkFontSize = 29.86 * wpViewPixelScale;

  /// CheckBox `CheckGlyph` path data (SDK `Data` attribute).
  static const glyphPoints = <Offset>[
    Offset(0, 123),
    Offset(39, 93),
    Offset(124, 164),
    Offset(256, 18),
    Offset(295, 49),
    Offset(124, 240),
  ];
}

/// Theme brushes of the button family, resolved from [WpPhoneTheme].
@immutable
class WpButtonPalette {
  const WpButtonPalette({
    required this.foreground,
    required this.background,
    required this.accent,
    required this.baseLow,
    required this.disabled,
    required this.checkDisabled,
    required this.textOverAccent,
  });

  /// Derives the SDK brushes from the theme's foreground, background and
  /// accent. A light background selects the SDK's Light dictionary.
  factory WpButtonPalette.of(BuildContext context) {
    final theme = WpPhoneTheme.of(context);
    final light = ThemeData.estimateBrightnessForColor(theme.backgroundColor) ==
        Brightness.light;
    return WpButtonPalette(
      foreground: theme.foregroundColor,
      background: theme.backgroundColor,
      accent: theme.accentColor,
      // PhoneBaseLowColor: #73FFFFFF dark, #40000000 light.
      baseLow: theme.foregroundColor.withAlpha(light ? 0x40 : 0x73),
      // PhoneDisabledColor: #66FFFFFF dark, #66000000 light.
      disabled: theme.foregroundColor.withAlpha(0x66),
      // Silverlight PhoneDisabledColor: #66FFFFFF dark, #4D000000 light.
      checkDisabled: theme.foregroundColor.withAlpha(light ? 0x4d : 0x66),
      // PhoneTextOverAccentColor: #FFFFFFFF in both.
      textOverAccent: const Color(0xffffffff),
    );
  }

  /// `PhoneForegroundBrush`.
  final Color foreground;

  /// `PhoneBackgroundBrush`.
  final Color background;

  /// `PhoneAccentBrush` / `SystemColorControlAccentColor`.
  final Color accent;

  /// `PhoneBaseLowColor`: the `ButtonDisabled*` brushes.
  final Color baseLow;

  /// `PhoneDisabledColor`: `HyperlinkDisabledThemeBrush`.
  final Color disabled;

  /// Silverlight `PhoneDisabledBrush`: the disabled CheckBox and
  /// RadioButton border, mark and label.
  final Color checkDisabled;

  /// `PhoneTextOverAccentColor`: `ButtonPressedForegroundThemeBrush`, and
  /// the Silverlight `PhoneButtonBasePressedForegroundBrush` (white).
  final Color textOverAccent;

  /// This palette with [accent] in place of the theme's.
  WpButtonPalette withAccent(Color accent) => WpButtonPalette(
        foreground: foreground,
        background: background,
        accent: accent,
        baseLow: baseLow,
        disabled: disabled,
        checkDisabled: checkDisabled,
        textOverAccent: textOverAccent,
      );
}

TextStyle _textStyle(
  BuildContext context, {
  required double size,
  required FontWeight weight,
  required Color color,
}) {
  // Segoe WP lines are 1.33 x the font size (see WpToggleSwitch). Built from
  // the theme family, not a Material text style, whose height and letter
  // spacing would leak in. Selawik stands in for Segoe WP.
  return TextStyle(
    fontFamily: WpPhoneTheme.of(context).fontFamily,
    fontSize: size,
    fontWeight: weight,
    color: color,
    height: 1.33,
    leadingDistribution: TextLeadingDistribution.even,
    letterSpacing: 0,
    wordSpacing: 0,
    decoration: TextDecoration.none,
  );
}

/// Pointer, keyboard and semantics plumbing shared by the button family.
///
/// The pressed visual state follows the pointer as XAML's does: it starts on
/// pointer down, ends when the captured pointer leaves the control, returns
/// when it comes back, and ends on release. Activation is a tap (release
/// over the control, the SDK's default `ClickMode.Release`), or Enter or
/// Space while focused.
class _WpPressable extends StatefulWidget {
  const _WpPressable({
    required this.enabled,
    required this.onActivate,
    required this.autofocus,
    required this.focusNode,
    required this.semantics,
    required this.builder,
  });

  final bool enabled;
  final VoidCallback onActivate;
  final bool autofocus;
  final FocusNode? focusNode;
  final Widget Function(Widget child) semantics;
  final Widget Function(BuildContext context, bool pressed) builder;

  @override
  State<_WpPressable> createState() => _WpPressableState();
}

class _WpPressableState extends State<_WpPressable> {
  int? _pointer;
  bool _inside = false;

  bool get _pressed => widget.enabled && _pointer != null && _inside;

  @override
  void didUpdateWidget(covariant _WpPressable oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled) {
      _pointer = null;
      _inside = false;
    }
  }

  void _down(PointerDownEvent event) {
    if (!widget.enabled || _pointer != null) return;
    setState(() {
      _pointer = event.pointer;
      _inside = true;
    });
  }

  void _move(PointerMoveEvent event) {
    if (event.pointer != _pointer) return;
    final box = context.findRenderObject() as RenderBox?;
    final inside = box != null &&
        box.hasSize &&
        box.size.contains(box.globalToLocal(event.position));
    if (inside != _inside) setState(() => _inside = inside);
  }

  void _end(PointerEvent event) {
    if (event.pointer != _pointer) return;
    setState(() {
      _pointer = null;
      _inside = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.enabled;
    // The GestureDetector is excluded from semantics (the widget supplies
    // its own node), so the tap action screen readers press is added here.
    return widget.semantics(
      Semantics(
        onTap: enabled ? widget.onActivate : null,
        child: FocusableActionDetector(
          enabled: enabled,
          autofocus: widget.autofocus,
          focusNode: widget.focusNode,
          mouseCursor:
              enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
          shortcuts: const <ShortcutActivator, Intent>{
            SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
            SingleActivator(LogicalKeyboardKey.numpadEnter): ActivateIntent(),
            SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
          },
          actions: <Type, Action<Intent>>{
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) {
                if (widget.enabled) widget.onActivate();
                return null;
              },
            ),
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: enabled ? widget.onActivate : null,
            excludeFromSemantics: true,
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: _down,
              onPointerMove: _move,
              onPointerUp: _end,
              onPointerCancel: _end,
              child: widget.builder(context, _pressed),
            ),
          ),
        ),
      ),
    );
  }
}

/// Applies the SDK foreground to text and icons in a content slot.
Widget _content(BuildContext context, TextStyle style, Widget child) {
  return DefaultTextStyle(
    style: style,
    child: IconTheme.merge(
      data: IconThemeData(color: style.color),
      child: child,
    ),
  );
}

/// The WP8.1 `Button`: a bordered, transparent command button.
///
/// Pressed, the border fills with the accent colour and the content turns
/// `PhoneTextOverAccentColor`; the template's `PointerDownThemeAnimation`
/// tilts the whole control (overhang included), reproduced with
/// [WpTiltEffect] when [tiltEnabled]. The tilt's angle, depth and return
/// timing are the Toolkit's (see [WpTiltEffect]): the theme animation's
/// values are not in the SDK XAML, so they are provisional.
///
/// The button sizes to its content, at least 131 x 69 px including 11 px of
/// transparent touch overhang above and below the border. Given a tight
/// width it stretches and centres its content, as XAML's
/// `HorizontalAlignment="Stretch"` does.
class WpButton extends StatelessWidget {
  const WpButton({
    super.key,
    required this.child,
    required this.onPressed,
    this.tiltEnabled = true,
    this.autofocus = false,
    this.focusNode,
    this.semanticLabel,
  });

  /// Usually a [Text]. It inherits the SDK's 21.8 px semibold style.
  final Widget child;

  /// Called on a tap or Enter/Space. Null disables the button.
  final VoidCallback? onPressed;

  /// Whether pressing tilts the button (the template's
  /// `PointerDownThemeAnimation`). Reduced motion turns the tilt off.
  final bool tiltEnabled;

  final bool autofocus;
  final FocusNode? focusNode;

  /// Overrides the label read by screen readers.
  final String? semanticLabel;

  /// Key of the bordered box (`Border` in the template).
  @visibleForTesting
  static const borderKey = ValueKey<String>('wp-button-border');

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    return _WpPressable(
      enabled: enabled,
      onActivate: () => onPressed?.call(),
      autofocus: autofocus,
      focusNode: focusNode,
      semantics: (child) => Semantics(
        button: true,
        enabled: enabled,
        label: semanticLabel,
        child: child,
      ),
      builder: (context, pressed) {
        final palette = WpButtonPalette.of(context);
        final Color foreground;
        final Color border;
        final Color fill;
        if (!enabled) {
          foreground = palette.baseLow;
          border = palette.baseLow;
          fill = const Color(0x00000000);
        } else if (pressed) {
          foreground = palette.textOverAccent;
          border = palette.foreground;
          fill = palette.accent;
        } else {
          foreground = palette.foreground;
          border = palette.foreground;
          fill = const Color(0x00000000);
        }
        return WpTiltEffect(
          enabled: enabled && tiltEnabled,
          child: _ButtonFrame(
            borderKey: borderKey,
            border: border,
            fill: fill,
            child: _content(
              context,
              _textStyle(
                context,
                size: WpButtonGeometry.fontSize,
                weight: FontWeight.w600,
                color: foreground,
              ),
              child,
            ),
          ),
        );
      },
    );
  }
}

/// Button/ToggleButton layout: Grid (min size) > Border (overhang margin,
/// border) > ContentPresenter (padding, centred).
class _ButtonFrame extends StatelessWidget {
  const _ButtonFrame({
    required this.borderKey,
    required this.border,
    required this.fill,
    required this.child,
  });

  final Key borderKey;
  final Color border;
  final Color fill;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(
        minWidth: WpButtonGeometry.minWidth,
        minHeight: WpButtonGeometry.minHeight,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          vertical: WpButtonGeometry.touchOverhang,
        ),
        child: DecoratedBox(
          key: borderKey,
          decoration: BoxDecoration(
            color: fill,
            border: Border.all(
              color: border,
              width: WpButtonGeometry.borderThickness,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(WpButtonGeometry.borderThickness) +
                WpButtonGeometry.contentPadding,
            child: Align(widthFactor: 1, heightFactor: 1, child: child),
          ),
        ),
      ),
    );
  }
}

/// The WP8.1 `ToggleButton`: a [WpButton]-shaped control that stays filled
/// with the accent colour while [value] is true.
///
/// [value] is the source of truth: update it from [onChanged]. As in the SDK
/// template, the `Pressed` and `CheckedPressed` states are empty: pressing
/// changes no colour and does not tilt. [tiltEnabled] adds the
/// [WpTiltEffect] tilt for apps that want it. Disabled and checked, the
/// accent box is drawn at 0.4 opacity.
class WpToggleButton extends StatelessWidget {
  const WpToggleButton({
    super.key,
    required this.value,
    required this.onChanged,
    required this.child,
    this.tiltEnabled = false,
    this.autofocus = false,
    this.focusNode,
    this.semanticLabel,
  });

  final bool value;

  /// Called with the requested value. Null disables the button.
  final ValueChanged<bool>? onChanged;
  final Widget child;

  /// Off by default: the SDK ToggleButton template has no press animation.
  final bool tiltEnabled;
  final bool autofocus;
  final FocusNode? focusNode;
  final String? semanticLabel;

  /// Key of the bordered box (`EnabledBackground`/`DisabledBackground`).
  @visibleForTesting
  static const borderKey = ValueKey<String>('wp-toggle-button-border');

  @override
  Widget build(BuildContext context) {
    final enabled = onChanged != null;
    return _WpPressable(
      enabled: enabled,
      onActivate: () => onChanged?.call(!value),
      autofocus: autofocus,
      focusNode: focusNode,
      semantics: (child) => Semantics(
        button: true,
        toggled: value,
        enabled: enabled,
        label: semanticLabel,
        child: child,
      ),
      builder: (context, pressed) {
        final palette = WpButtonPalette.of(context);
        final Color foreground;
        final Color border;
        final Color fill;
        var opacity = 1.0;
        if (enabled) {
          // Normal / Checked. EnabledBackground keeps its foreground border.
          foreground = value ? palette.textOverAccent : palette.foreground;
          border = palette.foreground;
          fill = value ? palette.accent : const Color(0x00000000);
        } else if (value) {
          // CheckedDisabled: EnabledBackground stays, accent, at 0.4.
          foreground = palette.textOverAccent;
          border = palette.foreground;
          fill = palette.accent;
          opacity = WpButtonGeometry.checkedDisabledOpacity;
        } else {
          // Disabled: DisabledBackground, ButtonDisabled* brushes.
          foreground = palette.baseLow;
          border = palette.baseLow;
          fill = const Color(0x00000000);
        }
        Widget frame = _ButtonFrame(
          borderKey: borderKey,
          border: border,
          fill: fill,
          child: _content(
            context,
            _textStyle(
              context,
              size: WpButtonGeometry.fontSize,
              weight: FontWeight.w600,
              color: foreground,
            ),
            child,
          ),
        );
        if (opacity != 1) {
          // The overhang is transparent, so the whole frame can take it.
          frame = Opacity(opacity: opacity, child: frame);
        }
        return WpTiltEffect(enabled: enabled && tiltEnabled, child: frame);
      },
    );
  }
}

/// Layout shared by CheckBox and RadioButton, from the Silverlight
/// templates: Grid > Grid (margin `PhoneTouchTargetLargeOverhang`, the tilt
/// target) > [32-wide box column | label].
///
/// CheckBox: the box column is top-aligned and the label sits 1 px down
/// (`VerticalAlignment="Top"`, margin 12,1,0,0). RadioButton: the ring and
/// the label are centred on the row (`VerticalAlignment="Center"`, margin
/// 12,0,0,0).
class _CheckFrame extends StatelessWidget {
  const _CheckFrame({
    required this.enabled,
    required this.tiltEnabled,
    required this.box,
    required this.label,
    required this.centered,
  });

  final bool enabled;
  final bool tiltEnabled;
  final Widget box;
  final Widget? label;
  final bool centered;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: WpButtonGeometry.largeOverhang,
      child: WpTiltEffect(
        enabled: enabled && tiltEnabled,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment:
              centered ? CrossAxisAlignment.center : CrossAxisAlignment.start,
          children: <Widget>[
            box,
            // Without content the ContentContainer keeps its 12 px margin.
            if (label == null)
              const SizedBox(width: WpButtonGeometry.labelGap)
            else
              Flexible(
                child: Padding(
                  padding: EdgeInsetsDirectional.only(
                    start: WpButtonGeometry.labelGap,
                    top: centered ? 0 : WpButtonGeometry.checkLabelTop,
                  ),
                  child: label,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The WP8.1 `CheckBox`: a 32 px square with a check mark and a label, from
/// the Silverlight template.
///
/// [value] is the source of truth. With [tristate], null is indeterminate
/// (a 16 px square in the foreground colour) and a tap cycles
/// false → true → null → false, as XAML's `IsThreeState` does. Pressed, the
/// square fills with the accent colour, the mark turns white, and the
/// control tilts inside its 12,20 overhang ([tiltEnabled]).
class WpCheckBox extends StatelessWidget {
  const WpCheckBox({
    super.key,
    required this.value,
    required this.onChanged,
    this.label,
    this.tristate = false,
    this.tiltEnabled = true,
    this.autofocus = false,
    this.focusNode,
    this.semanticLabel,
  }) : assert(tristate || value != null);

  final bool? value;

  /// Called with the requested value. Null disables the check box.
  final ValueChanged<bool?>? onChanged;

  /// Usually a [Text]; it inherits the SDK's 21.8 px normal style.
  final Widget? label;
  final bool tristate;
  final bool tiltEnabled;
  final bool autofocus;
  final FocusNode? focusNode;
  final String? semanticLabel;

  /// Key of the painted square ([CustomPaint] with a [WpCheckBoxPainter]).
  @visibleForTesting
  static const boxKey = ValueKey<String>('wp-check-box-box');

  bool? get _next {
    if (value == false) return true;
    if (value == true) return tristate ? null : false;
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final enabled = onChanged != null;
    return _WpPressable(
      enabled: enabled,
      onActivate: () => onChanged?.call(_next),
      autofocus: autofocus,
      focusNode: focusNode,
      semantics: (child) => Semantics(
        checked: value ?? false,
        mixed: tristate && value == null,
        enabled: enabled,
        label: semanticLabel,
        child: child,
      ),
      builder: (context, pressed) {
        final palette = WpButtonPalette.of(context);
        return _CheckFrame(
          centered: false,
          enabled: enabled,
          tiltEnabled: tiltEnabled,
          box: WpCheckBoxSquare(
            paintKey: boxKey,
            value: value,
            enabled: enabled,
            pressed: pressed,
            palette: palette,
          ),
          label: label == null
              ? null
              : _content(
                  context,
                  _textStyle(
                    context,
                    size: WpButtonGeometry.checkFontSize,
                    weight: FontWeight.w400,
                    color: enabled ? palette.foreground : palette.checkDisabled,
                  ),
                  label!,
                ),
        );
      },
    );
  }
}

/// The Silverlight CheckBox square on its own: 32 x 32, painted by
/// [WpCheckBoxPainter]. [WpCheckBox] and the MultiselectList's check boxes
/// both use it, so they cannot drift apart.
class WpCheckBoxSquare extends StatelessWidget {
  const WpCheckBoxSquare({
    super.key,
    this.paintKey,
    required this.value,
    required this.enabled,
    required this.pressed,
    required this.palette,
  });

  /// Key of the [CustomPaint], whose painter is a [WpCheckBoxPainter].
  final Key? paintKey;

  /// Checked (true), unchecked (false) or indeterminate (null).
  final bool? value;
  final bool enabled;
  final bool pressed;
  final WpButtonPalette palette;

  @override
  Widget build(BuildContext context) => CustomPaint(
        key: paintKey,
        size: const Size.square(WpButtonGeometry.boxSize),
        painter: WpCheckBoxPainter(
          value: value,
          enabled: enabled,
          pressed: pressed,
          palette: palette,
        ),
      );
}

/// Paints the Silverlight CheckBox square: `CheckBackground`,
/// `IndeterminateMark` and `CheckMark`. The getters are what [paint] draws.
///
/// Shared by [WpCheckBox] and the MultiselectList's check boxes.
class WpCheckBoxPainter extends CustomPainter {
  WpCheckBoxPainter({
    required this.value,
    required this.enabled,
    required this.pressed,
    required this.palette,
  });

  final bool? value;
  final bool enabled;
  final bool pressed;
  final WpButtonPalette palette;

  /// `CheckBackground` BorderBrush: `PhoneRadioCheckBoxBorderBrush`,
  /// `PhoneDisabledBrush` when disabled.
  Color get borderColor => enabled ? palette.foreground : palette.checkDisabled;

  /// `CheckBackground` Background: `PhoneRadioCheckBoxBrush` (transparent),
  /// `PhoneRadioCheckBoxPressedBrush` (accent) while pressed.
  Color get fillColor =>
      enabled && pressed ? palette.accent : const Color(0x00000000);

  /// `CheckMark` and `IndeterminateMark` Fill:
  /// `PhoneRadioCheckBoxCheckBrush`, `PhoneButtonBasePressedForegroundBrush`
  /// (white) while pressed, `PhoneDisabledBrush` when disabled.
  Color get glyphColor {
    if (!enabled) return palette.checkDisabled;
    return pressed ? palette.textOverAccent : palette.foreground;
  }

  /// `IndeterminateMark` Fill: the same brushes as the check mark.
  Color get indeterminateColor => glyphColor;

  Rect get boxRect => const Rect.fromLTWH(
        0,
        0,
        WpButtonGeometry.boxSize,
        WpButtonGeometry.boxSize,
      );

  /// The centre line of the 3 px `CheckBackground` border stroke.
  Rect get borderStrokeRect =>
      boxRect.deflate(WpButtonGeometry.borderThickness / 2);

  /// The check glyph's box, or null when unchecked or indeterminate.
  Rect? get glyphRect => value == true
      ? Rect.fromCenter(
          center: boxRect.center,
          width: WpButtonGeometry.glyphSize.width,
          height: WpButtonGeometry.glyphSize.height,
        )
      : null;

  /// The indeterminate square, or null unless [value] is null.
  Rect? get indeterminateRect => value == null
      ? Rect.fromCenter(
          center: boxRect.center,
          width: WpButtonGeometry.indeterminateSize,
          height: WpButtonGeometry.indeterminateSize,
        )
      : null;

  /// The SDK path, stretched (`Stretch="Fill"`) into [rect].
  static Path glyphPath(Rect rect) {
    const points = WpButtonGeometry.glyphPoints;
    var minX = double.infinity, minY = double.infinity;
    var maxX = -double.infinity, maxY = -double.infinity;
    for (final p in points) {
      if (p.dx < minX) minX = p.dx;
      if (p.dy < minY) minY = p.dy;
      if (p.dx > maxX) maxX = p.dx;
      if (p.dy > maxY) maxY = p.dy;
    }
    Offset map(Offset p) => Offset(
          rect.left + (p.dx - minX) / (maxX - minX) * rect.width,
          rect.top + (p.dy - minY) / (maxY - minY) * rect.height,
        );
    final path = Path()..moveTo(map(points.first).dx, map(points.first).dy);
    for (final p in points.skip(1)) {
      final m = map(p);
      path.lineTo(m.dx, m.dy);
    }
    return path..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(boxRect, Paint()..color = fillColor);
    canvas.drawRect(
      borderStrokeRect,
      Paint()
        ..color = borderColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = WpButtonGeometry.borderThickness,
    );
    final indeterminate = indeterminateRect;
    if (indeterminate != null) {
      canvas.drawRect(indeterminate, Paint()..color = indeterminateColor);
    }
    final glyph = glyphRect;
    if (glyph != null) {
      canvas.drawPath(glyphPath(glyph), Paint()..color = glyphColor);
    }
  }

  @override
  bool shouldRepaint(covariant WpCheckBoxPainter oldDelegate) =>
      oldDelegate.value != value ||
      oldDelegate.enabled != enabled ||
      oldDelegate.pressed != pressed ||
      oldDelegate.palette.foreground != palette.foreground ||
      oldDelegate.palette.accent != palette.accent ||
      oldDelegate.palette.checkDisabled != palette.checkDisabled ||
      oldDelegate.palette.textOverAccent != palette.textOverAccent;
}

/// The WP8.1 `RadioButton`: a 32 px ring, a 16 px dot when selected, from
/// the Silverlight template.
///
/// The button is selected when [value] equals [groupValue]; a tap calls
/// [onChanged] with [value]. Like XAML, tapping the selected button does not
/// clear it. Pressed, the ring fills with the accent colour, the dot turns
/// white, and the control tilts inside its 12,20 overhang ([tiltEnabled]).
class WpRadioButton<T> extends StatelessWidget {
  const WpRadioButton({
    super.key,
    required this.value,
    required this.groupValue,
    required this.onChanged,
    this.label,
    this.tiltEnabled = true,
    this.autofocus = false,
    this.focusNode,
    this.semanticLabel,
  });

  final T value;
  final T? groupValue;

  /// Called with [value] when an unselected button is activated. Null
  /// disables the button.
  final ValueChanged<T>? onChanged;
  final Widget? label;
  final bool tiltEnabled;
  final bool autofocus;
  final FocusNode? focusNode;
  final String? semanticLabel;

  /// Key of the painted ring ([CustomPaint] with a [WpRadioButtonPainter]).
  @visibleForTesting
  static const boxKey = ValueKey<String>('wp-radio-button-box');

  bool get _selected => value == groupValue;

  @override
  Widget build(BuildContext context) {
    final enabled = onChanged != null;
    return _WpPressable(
      enabled: enabled,
      onActivate: () {
        if (!_selected) onChanged?.call(value);
      },
      autofocus: autofocus,
      focusNode: focusNode,
      semantics: (child) => Semantics(
        checked: _selected,
        inMutuallyExclusiveGroup: true,
        enabled: enabled,
        label: semanticLabel,
        child: child,
      ),
      builder: (context, pressed) {
        final palette = WpButtonPalette.of(context);
        return _CheckFrame(
          centered: true,
          enabled: enabled,
          tiltEnabled: tiltEnabled,
          box: CustomPaint(
            key: boxKey,
            size: const Size.square(WpButtonGeometry.boxSize),
            painter: WpRadioButtonPainter(
              selected: _selected,
              enabled: enabled,
              pressed: pressed,
              palette: palette,
            ),
          ),
          label: label == null
              ? null
              : _content(
                  context,
                  _textStyle(
                    context,
                    size: WpButtonGeometry.checkFontSize,
                    weight: FontWeight.w400,
                    color: enabled ? palette.foreground : palette.checkDisabled,
                  ),
                  label!,
                ),
        );
      },
    );
  }
}

/// Paints the Silverlight RadioButton `CheckBackground` and `CheckMark`
/// ellipses.
@visibleForTesting
class WpRadioButtonPainter extends CustomPainter {
  WpRadioButtonPainter({
    required this.selected,
    required this.enabled,
    required this.pressed,
    required this.palette,
  });

  final bool selected;
  final bool enabled;
  final bool pressed;
  final WpButtonPalette palette;

  /// `CheckBackground` Stroke: `PhoneRadioCheckBoxBorderBrush`,
  /// `PhoneDisabledBrush` when disabled. `PhoneStrokeThickness` 3.
  Color get ringColor => enabled ? palette.foreground : palette.checkDisabled;

  /// `CheckBackground` fill: `PhoneRadioCheckBoxBrush` (transparent),
  /// accent while pressed.
  Color get fillColor =>
      enabled && pressed ? palette.accent : const Color(0x00000000);

  /// `CheckMark` Fill: `PhoneRadioCheckBoxCheckBrush`, white while pressed,
  /// `PhoneDisabledBrush` when disabled.
  Color get markColor {
    if (!enabled) return palette.checkDisabled;
    return pressed ? palette.textOverAccent : palette.foreground;
  }

  Rect get ringRect => const Rect.fromLTWH(
        0,
        0,
        WpButtonGeometry.boxSize,
        WpButtonGeometry.boxSize,
      );

  /// The dot, or null when not selected.
  Rect? get markRect => selected
      ? Rect.fromCenter(
          center: ringRect.center,
          width: WpButtonGeometry.radioMarkSize,
          height: WpButtonGeometry.radioMarkSize,
        )
      : null;

  @override
  void paint(Canvas canvas, Size size) {
    const t = WpButtonGeometry.borderThickness;
    final ring = ringRect;
    canvas.drawOval(ring, Paint()..color = fillColor);
    // XAML shapes draw their stroke inside their bounds.
    canvas.drawOval(
      ring.deflate(t / 2),
      Paint()
        ..color = ringColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = t,
    );
    final mark = markRect;
    if (mark != null) canvas.drawOval(mark, Paint()..color = markColor);
  }

  @override
  bool shouldRepaint(covariant WpRadioButtonPainter oldDelegate) =>
      oldDelegate.selected != selected ||
      oldDelegate.enabled != enabled ||
      oldDelegate.pressed != pressed ||
      oldDelegate.palette.foreground != palette.foreground ||
      oldDelegate.palette.accent != palette.accent ||
      oldDelegate.palette.checkDisabled != palette.checkDisabled ||
      oldDelegate.palette.textOverAccent != palette.textOverAccent;
}

/// The WP8.1 `HyperlinkButton`: borderless 35.8 px SemiLight text.
///
/// The WP8.1 template has no underline and no pressed colour: pressing only
/// tilts the text (`PointerDownThemeAnimation` on the ContentPresenter),
/// reproduced with [WpTiltEffect] when [tiltEnabled]. Disabled text is
/// `PhoneDisabledColor`.
class WpHyperlinkButton extends StatelessWidget {
  const WpHyperlinkButton({
    super.key,
    required this.child,
    required this.onPressed,
    this.tiltEnabled = true,
    this.autofocus = false,
    this.focusNode,
    this.semanticLabel,
  });

  final Widget child;
  final VoidCallback? onPressed;
  final bool tiltEnabled;
  final bool autofocus;
  final FocusNode? focusNode;
  final String? semanticLabel;

  /// Key of the content (`ContentPresenter`), the tilt target.
  @visibleForTesting
  static const contentKey = ValueKey<String>('wp-hyperlink-content');

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    return _WpPressable(
      enabled: enabled,
      onActivate: () => onPressed?.call(),
      autofocus: autofocus,
      focusNode: focusNode,
      semantics: (child) => Semantics(
        link: true,
        enabled: enabled,
        label: semanticLabel,
        child: child,
      ),
      builder: (context, pressed) {
        final palette = WpButtonPalette.of(context);
        // Padding is the ContentPresenter's margin, so it stays still.
        return Padding(
          padding: WpButtonGeometry.hyperlinkPadding,
          child: WpTiltEffect(
            enabled: enabled && tiltEnabled,
            child: KeyedSubtree(
              key: contentKey,
              child: _content(
                context,
                _textStyle(
                  context,
                  size: WpButtonGeometry.hyperlinkFontSize,
                  weight: FontWeight.w300,
                  color: enabled ? palette.foreground : palette.disabled,
                ),
                child,
              ),
            ),
          ),
        );
      },
    );
  }
}
