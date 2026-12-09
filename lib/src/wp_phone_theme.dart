import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import 'wp_pivot_view.dart' show wpPivotFontFamily;

/// Shared visual tokens for Windows Phone inspired components.
///
/// The default values are grounded in the Windows Phone 8.1 WVGA Start-screen
/// study. They describe component presentation only; applications remain
/// responsible for navigation, persistence, and launcher state.
///
/// It is also a [ThemeExtension]: put it in `ThemeData.extensions` and every
/// Windows Phone control below the app's [Theme] uses it, animating with the
/// Material theme. A [WpPhoneTheme] widget still wins over the extension.
///
/// The SDK's theme brushes (`PhoneTextHighColor`, `PhoneChromeColor`, ...)
/// are derived from [brightness]: see [textHighColor] and the getters after
/// it. [WpPhoneThemeData.light] is the SDK's light theme.
@immutable
class WpPhoneThemeData extends ThemeExtension<WpPhoneThemeData> {
  const WpPhoneThemeData({
    this.backgroundColor = const Color(0xff000000),
    this.foregroundColor = const Color(0xffffffff),
    this.accentColor = const Color(0xff3e65ff),
    this.disabledColor = const Color(0xff202020),
    this.referenceWidth = 480,
    this.fontFamily = wpPivotFontFamily,
  }) : assert(referenceWidth > 0);

  /// The dark Windows Phone palette observed in the reference study.
  const WpPhoneThemeData.dark({
    this.backgroundColor = const Color(0xff000000),
    this.foregroundColor = const Color(0xffffffff),
    this.accentColor = const Color(0xff3e65ff),
    this.disabledColor = const Color(0xff202020),
    this.referenceWidth = 480,
    this.fontFamily = wpPivotFontFamily,
  }) : assert(referenceWidth > 0);

  /// The Windows Phone 8.1 light theme: `PhoneBackgroundColor` #FFFFFFFF and
  /// `PhoneForegroundColor` #FF000000 (SDK 8.1 themeresources.xaml, `Light`
  /// dictionary).
  ///
  /// [disabledColor] is the light `JumpListDefaultDisabledBackground`
  /// (#DEDEDE), whose dark value (#1F1F1F) is the nearest SDK brush to the
  /// measured dark default.
  const WpPhoneThemeData.light({
    this.backgroundColor = const Color(0xffffffff),
    this.foregroundColor = const Color(0xff000000),
    this.accentColor = const Color(0xff3e65ff),
    this.disabledColor = const Color(0xffdedede),
    this.referenceWidth = 480,
    this.fontFamily = wpPivotFontFamily,
  }) : assert(referenceWidth > 0);

  final Color backgroundColor;
  final Color foregroundColor;
  final Color accentColor;
  final Color disabledColor;

  /// Width of the coordinate space used by measured WVGA geometry.
  final double referenceWidth;

  /// Package-qualified OFL Selawik font family.
  final String fontFamily;

  /// Which SDK theme dictionary this palette follows, from
  /// [backgroundColor]: a light background is the `Light` theme.
  Brightness get brightness =>
      ThemeData.estimateBrightnessForColor(backgroundColor);

  bool get _light => brightness == Brightness.light;

  Color _alpha(int dark, int light) =>
      foregroundColor.withAlpha(_light ? light : dark);

  /// `PhoneTextHighColor`: #FFFFFFFF dark, #DE000000 light, as
  /// [foregroundColor] at that alpha.
  Color get textHighColor => _alpha(0xff, 0xde);

  /// `PhoneTextMidColor` / `PhoneBaseMidColor`: #99FFFFFF
  /// dark, #73000000 light.
  Color get textMidColor => _alpha(0x99, 0x73);

  /// `PhoneTextLowColor` / `PhoneBaseLowColor`: #73FFFFFF
  /// dark, #40000000 light.
  Color get textLowColor => _alpha(0x73, 0x40);

  /// `PhoneBaseMediumHighColor`: #CCFFFFFF dark, #BF000000 light.
  Color get baseMediumHighColor => _alpha(0xcc, 0xbf);

  /// `PhoneBaseMediumMidColor`: #80FFFFFF dark, #80000000 light.
  Color get baseMediumMidColor => _alpha(0x80, 0x80);

  /// `PhoneDisabledColor` / `PhoneControlDisabledColor`: #66FFFFFF dark,
  /// #66000000 light.
  Color get controlDisabledColor => _alpha(0x66, 0x66);

  /// `PhoneChromeColor`: #1F1F1F dark, #DDDDDD light.
  Color get chromeColor =>
      _light ? const Color(0xffdddddd) : const Color(0xff1f1f1f);

  /// `PhoneBaseLowSolidColor`: #747474 dark, #BFBFBF light.
  Color get baseLowSolidColor =>
      _light ? const Color(0xffbfbfbf) : const Color(0xff747474);

  /// `PhoneBaseMediumMidSolidColor`: #666666 dark, #CCCCCC light.
  Color get baseMediumMidSolidColor =>
      _light ? const Color(0xffcccccc) : const Color(0xff666666);

  /// `PhoneImagePlaceholderColor`: #3D3D3D dark, #CCCCCC light.
  Color get imagePlaceholderColor =>
      _light ? const Color(0xffcccccc) : const Color(0xff3d3d3d);

  /// `ContentDialogDimmingThemeBrush`: #99000000 dark, #99FFFFFF light.
  Color get dimmingColor =>
      _light ? const Color(0x99ffffff) : const Color(0x99000000);

  /// `PhoneTextOverAccentColor`: white in both themes.
  Color get textOverAccentColor => const Color(0xffffffff);

  /// A copy with [accent]'s colour as [accentColor].
  WpPhoneThemeData withAccent(WpAccentColor accent) =>
      copyWith(accentColor: accent.color);

  @override
  WpPhoneThemeData copyWith({
    Color? backgroundColor,
    Color? foregroundColor,
    Color? accentColor,
    Color? disabledColor,
    double? referenceWidth,
    String? fontFamily,
  }) {
    return WpPhoneThemeData(
      backgroundColor: backgroundColor ?? this.backgroundColor,
      foregroundColor: foregroundColor ?? this.foregroundColor,
      accentColor: accentColor ?? this.accentColor,
      disabledColor: disabledColor ?? this.disabledColor,
      referenceWidth: referenceWidth ?? this.referenceWidth,
      fontFamily: fontFamily ?? this.fontFamily,
    );
  }

  @override
  WpPhoneThemeData lerp(
      covariant ThemeExtension<WpPhoneThemeData>? other, double t) {
    if (other is! WpPhoneThemeData) return this;
    return WpPhoneThemeData(
      backgroundColor: Color.lerp(backgroundColor, other.backgroundColor, t)!,
      foregroundColor: Color.lerp(foregroundColor, other.foregroundColor, t)!,
      accentColor: Color.lerp(accentColor, other.accentColor, t)!,
      disabledColor: Color.lerp(disabledColor, other.disabledColor, t)!,
      referenceWidth: lerpDouble(referenceWidth, other.referenceWidth, t)!,
      fontFamily: t < 0.5 ? fontFamily : other.fontFamily,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is WpPhoneThemeData &&
            backgroundColor == other.backgroundColor &&
            foregroundColor == other.foregroundColor &&
            accentColor == other.accentColor &&
            disabledColor == other.disabledColor &&
            referenceWidth == other.referenceWidth &&
            fontFamily == other.fontFamily;
  }

  @override
  int get hashCode => Object.hash(
        backgroundColor,
        foregroundColor,
        accentColor,
        disabledColor,
        referenceWidth,
        fontFamily,
      );
}

/// The twenty Windows Phone 8 accent colours, in the order the phone's
/// settings list them.
///
/// Values are the SDK 8.0 `Design/AccentColors` resources. Windows Phone 8.1
/// changed one: its cobalt is #0B6CF8 (8.0: #0050EF).
enum WpAccentColor {
  lime(Color(0xffa4c400)),
  green(Color(0xff60a917)),
  emerald(Color(0xff008a00)),
  teal(Color(0xff00aba9)),
  cyan(Color(0xff1ba1e2)),
  cobalt(Color(0xff0050ef)),
  indigo(Color(0xff6a00ff)),
  violet(Color(0xffaa00ff)),
  pink(Color(0xfff472d0)),
  magenta(Color(0xffd80073)),
  crimson(Color(0xffa20025)),
  red(Color(0xffe51400)),
  orange(Color(0xfffa6800)),
  amber(Color(0xfff0a30a)),
  yellow(Color(0xffe3c800)),
  brown(Color(0xff825a2c)),
  olive(Color(0xff6d8764)),
  steel(Color(0xff647687)),
  mauve(Color(0xff76608a)),
  taupe(Color(0xff87794e));

  const WpAccentColor(this.color);

  /// The accent's opaque colour.
  final Color color;
}

/// Supplies [WpPhoneThemeData] to descendant Windows Phone components.
///
/// Lookup order: the nearest [WpPhoneTheme], then the [WpPhoneThemeData]
/// extension of the ambient Material [Theme], then [WpPhoneThemeData.dark].
class WpPhoneTheme extends InheritedTheme {
  const WpPhoneTheme({
    super.key,
    required this.data,
    required super.child,
  });

  final WpPhoneThemeData data;

  /// Returns the nearest theme (widget, then Material extension), or the
  /// measured dark defaults.
  static WpPhoneThemeData of(BuildContext context) {
    return maybeOf(context) ?? const WpPhoneThemeData.dark();
  }

  /// Returns the nearest [WpPhoneTheme]'s data, else the ambient Material
  /// theme's [WpPhoneThemeData] extension, if either exists.
  static WpPhoneThemeData? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<WpPhoneTheme>()?.data ??
        Theme.of(context).extension<WpPhoneThemeData>();
  }

  @override
  bool updateShouldNotify(WpPhoneTheme oldWidget) => data != oldWidget.data;

  @override
  Widget wrap(BuildContext context, Widget child) {
    return WpPhoneTheme(data: data, child: child);
  }
}
