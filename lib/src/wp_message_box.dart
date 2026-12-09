import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'wp_phone_theme.dart';
import 'wp_swivel_transition.dart';
import 'wp_tilt_effect.dart';

// Sources, in the order they decide a value:
// - SDK: the WP8.1 SDK's default `ContentDialog` and `Button` styles
//   (Include/abi/Xaml/Design/generic.xaml and themeresources.xaml). Their
//   values are 8.1 view pixels; a WVGA phone shows 400 of them across its
//   480 pixels, so each is multiplied by 1.2 here (19 → 22.8).
// - TK: Windows Phone Toolkit `CustomMessageBox` (CustomMessageBox.cs and
//   Themes/Generic.xaml; WP8 build 4.2013.8.16) and its `SwivelTransition`,
//   Copyright (c) Microsoft Corporation, distributed under the Microsoft
//   Public License (MS-PL). See licenses/MS-PL.txt in the package source
//   distribution. The 8.1 dialog's own swivel is built into the platform
//   and not in the SDK's XAML, so the motion is the Toolkit's.
// - Provisional: anything no source pins down. No WP8.1 capture of a
//   dialog has been made yet.

/// The 8.1 view-pixel to 480-pixel factor for WVGA (480 / 400).
const double _sdk = 1.2;

/// Geometry of [WpMessageBox], in 480-unit reference pixels.
@visibleForTesting
abstract final class WpMessageBoxGeometry {
  /// SDK `ContentDialogTitleMargin` (19, 33.5, 19, 0).
  static const titlePadding =
      EdgeInsets.fromLTRB(19 * _sdk, 33.5 * _sdk, 19 * _sdk, 0);

  /// SDK `ContentDialogTitleMinHeight` (19). With no title the row is its
  /// top margin (an empty `ContentControl` keeps its margin).
  static const titleMinHeight = 19 * _sdk;

  /// SDK `TextStyleExtraLargeFontSize` (25.5), `SemiBold`.
  static const titleFontSize = 25.5 * _sdk;
  static const titleFontWeight = FontWeight.w600;

  /// SDK `ContentDialogContentMargin` (19, 16.5, 19, 0).
  static const contentPadding =
      EdgeInsets.fromLTRB(19 * _sdk, 16.5 * _sdk, 19 * _sdk, 0);

  /// SDK `ContentDialogContentMinHeight` (35).
  static const contentMinHeight = 35 * _sdk;

  /// SDK `TextStyleLargeFontSize` (18.14), `PhoneFontFamilyNormal`.
  static const contentFontSize = 18.14 * _sdk;
  static const contentFontWeight = FontWeight.w400;

  /// SDK `ContentDialogButtonsMinHeight` (45).
  static const buttonsMinHeight = 45 * _sdk;

  /// SDK `ContentDialogButton1HostPadding` (19, 24, 9.5, 9.5): the primary
  /// button, in the left column.
  static const primaryHostPadding =
      EdgeInsets.fromLTRB(19 * _sdk, 24 * _sdk, 9.5 * _sdk, 9.5 * _sdk);

  /// SDK `ContentDialogButton2HostPadding` (9.5, 24, 19, 9.5): the
  /// secondary button, in the right column.
  static const secondaryHostPadding =
      EdgeInsets.fromLTRB(9.5 * _sdk, 24 * _sdk, 19 * _sdk, 9.5 * _sdk);

  /// SDK `PhoneButtonMinHeight` (57.5), including the touch overhang.
  static const buttonMinHeight = 57.5 * _sdk;

  /// SDK `PhoneTouchTargetOverhang` (0, 9.5): the button's border sits this
  /// far inside its touch target, above and below.
  static const buttonOverhang = 9.5 * _sdk;

  /// SDK `PhoneBorderThickness` (2.5).
  static const buttonBorder = 2.5 * _sdk;

  /// SDK `PhoneButtonContentPadding` (9.5, 0, 9.5, 3.5).
  static const buttonContentPadding =
      EdgeInsets.fromLTRB(9.5 * _sdk, 0, 9.5 * _sdk, 3.5 * _sdk);

  /// SDK `Button`: `TextStyleLargeFontSize` (18.14), `PhoneButtonFontWeight`
  /// (`Semibold`).
  static const buttonFontSize = 18.14 * _sdk;
  static const buttonFontWeight = FontWeight.w600;
}

/// Colours of [WpMessageBox] (SDK theme resources).
@visibleForTesting
abstract final class WpMessageBoxColors {
  /// SDK `ContentDialogBackgroundThemeBrush` = `PhoneChromeColor`.
  static const darkBackground = Color(0xff1f1f1f);
  static const lightBackground = Color(0xffdddddd);

  /// SDK `ContentDialogDimmingColor` (#99000000 dark, #99FFFFFF light); TK
  /// builds the same layer from `PhoneBackgroundColor` at 0x99.
  static const dimAlpha = 0x99;

  /// SDK `ButtonDisabledForegroundThemeBrush` and `…BorderThemeBrush` =
  /// `PhoneBaseLowColor`.
  static const darkDisabled = Color(0x73ffffff);
  static const lightDisabled = Color(0x40000000);

  /// SDK `ButtonPressedForegroundThemeBrush` = `PhoneTextOverAccentColor`
  /// (white in both themes); the pressed background is the accent.
  static const pressedForeground = Color(0xffffffff);
}

/// Motion of [showWpMessageBox].
@visibleForTesting
abstract final class WpMessageBoxMotion {
  /// TK `CustomMessageBox.Show`: `SwivelTransitionMode.BackwardIn`, 350 ms.
  static const entrance = WpSwivelMode.backwardIn;

  /// TK `CustomMessageBox.Dismiss`: `SwivelTransitionMode.BackwardOut`,
  /// 250 ms. The popup (and the dim layer with it) closes when it ends.
  static const exit = WpSwivelMode.backwardOut;
}

/// How a [showWpMessageBox] closed, as WP8.1's `ContentDialogResult`.
enum WpMessageBoxResult {
  /// Back, Escape, or a navigation closed it.
  none,

  /// The primary (left) button.
  primary,

  /// The secondary (right) button.
  secondary,
}

/// The panel of a Windows Phone 8.1 message box (`ContentDialog`).
///
/// A full-width panel in the phone's chrome colour (#1F1F1F dark, #DDDDDD
/// light): a semibold 30.6-pixel [title], the [content] in 21.8-pixel text,
/// and up to two buttons sharing the width, the primary on the left (the
/// SDK's `ContentDialog` template, scaled to 480 pixels). A button alone
/// keeps its half of the width, as in the template.
///
/// [showWpMessageBox] shows it over the page with WP8.1's dim and swivel.
/// Used directly it is just the panel. Under a top inset (a status bar,
/// [MediaQuery.padding]) the panel's colour reaches the top edge and its
/// content starts below the inset, as the Toolkit colours the system tray
/// to match.
///
/// A button with no callback, or whose `is…Enabled` is false, is drawn
/// disabled. Buttons tilt when pressed and fill with the accent colour.
class WpMessageBox extends StatelessWidget {
  const WpMessageBox({
    super.key,
    this.title,
    this.content,
    this.primaryButtonText,
    this.secondaryButtonText,
    this.onPrimaryButtonPressed,
    this.onSecondaryButtonPressed,
    this.isPrimaryButtonEnabled = true,
    this.isSecondaryButtonEnabled = true,
    this.backgroundColor,
    this.accentColor,
  });

  final String? title;

  /// Shown in the content text style (wrapping); often a [Text].
  final Widget? content;

  /// The left button's text; null hides it.
  final String? primaryButtonText;

  /// The right button's text; null hides it.
  final String? secondaryButtonText;
  final VoidCallback? onPrimaryButtonPressed;
  final VoidCallback? onSecondaryButtonPressed;
  final bool isPrimaryButtonEnabled;
  final bool isSecondaryButtonEnabled;

  /// Defaults to the theme's chrome colour.
  final Color? backgroundColor;

  /// The pressed buttons' fill. Defaults to [WpPhoneThemeData.accentColor].
  final Color? accentColor;

  /// Keys for tests and measurement.
  static const panelKey = ValueKey<String>('wp-message-box-panel');
  static const titleKey = ValueKey<String>('wp-message-box-title');
  static const contentKey = ValueKey<String>('wp-message-box-content');
  static const primaryButtonKey = ValueKey<String>('wp-message-box-primary');
  static const secondaryButtonKey =
      ValueKey<String>('wp-message-box-secondary');

  /// Key of a button's bordered box (inside its touch overhang).
  static ValueKey<String> buttonBorderKey(WpMessageBoxResult button) =>
      ValueKey<String>('wp-message-box-border-${button.name}');

  @override
  Widget build(BuildContext context) {
    final theme = WpPhoneTheme.of(context);
    final media = MediaQuery.maybeOf(context);
    final width = media?.size.width ?? theme.referenceWidth;
    final u = width / theme.referenceWidth;
    final light = _isLight(theme);
    final foreground = theme.foregroundColor;
    final disabled = light
        ? WpMessageBoxColors.lightDisabled
        : WpMessageBoxColors.darkDisabled;
    final textScaler = media?.textScaler ?? TextScaler.noScaling;

    Widget scaledPadding(EdgeInsets padding, Widget child) =>
        Padding(padding: padding * u, child: child);

    final titleRow = title == null
        ? SizedBox(
            height: math.max(WpMessageBoxGeometry.titleMinHeight,
                    WpMessageBoxGeometry.titlePadding.top) *
                u)
        : ConstrainedBox(
            constraints: BoxConstraints(
                minHeight: WpMessageBoxGeometry.titleMinHeight * u),
            child: scaledPadding(
              WpMessageBoxGeometry.titlePadding,
              Semantics(
                header: true,
                child: Text(
                  title!,
                  key: titleKey,
                  textScaler: textScaler,
                  style: TextStyle(
                    fontFamily: theme.fontFamily,
                    fontSize: WpMessageBoxGeometry.titleFontSize * u,
                    fontWeight: WpMessageBoxGeometry.titleFontWeight,
                    color: foreground,
                  ),
                ),
              ),
            ),
          );

    final contentRow = ConstrainedBox(
      constraints:
          BoxConstraints(minHeight: WpMessageBoxGeometry.contentMinHeight * u),
      child: content == null
          ? const SizedBox(width: double.infinity)
          : scaledPadding(
              WpMessageBoxGeometry.contentPadding,
              DefaultTextStyle.merge(
                style: TextStyle(
                  fontFamily: theme.fontFamily,
                  fontSize: WpMessageBoxGeometry.contentFontSize * u,
                  fontWeight: WpMessageBoxGeometry.contentFontWeight,
                  color: foreground,
                ),
                child: KeyedSubtree(key: contentKey, child: content!),
              ),
            ),
    );

    Widget host(
      EdgeInsets padding,
      String? text,
      VoidCallback? onPressed,
      bool isEnabled,
      WpMessageBoxResult which,
      Key key,
    ) {
      if (text == null) {
        // An empty host is just its padding.
        return SizedBox(height: (padding.top + padding.bottom) * u);
      }
      return scaledPadding(
        padding,
        _WpMessageBoxButton(
          key: key,
          borderKey: buttonBorderKey(which),
          text: text,
          onPressed: isEnabled ? onPressed : null,
          unit: u,
          fontFamily: theme.fontFamily,
          foreground: foreground,
          disabled: disabled,
          accent: accentColor ?? theme.accentColor,
          textScaler: textScaler,
        ),
      );
    }

    final buttonsRow = ConstrainedBox(
      constraints:
          BoxConstraints(minHeight: WpMessageBoxGeometry.buttonsMinHeight * u),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(
            child: host(
              WpMessageBoxGeometry.primaryHostPadding,
              primaryButtonText,
              onPrimaryButtonPressed,
              isPrimaryButtonEnabled,
              WpMessageBoxResult.primary,
              primaryButtonKey,
            ),
          ),
          Expanded(
            child: host(
              WpMessageBoxGeometry.secondaryHostPadding,
              secondaryButtonText,
              onSecondaryButtonPressed,
              isSecondaryButtonEnabled,
              WpMessageBoxResult.secondary,
              secondaryButtonKey,
            ),
          ),
        ],
      ),
    );

    return Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: title,
      child: ColoredBox(
        key: panelKey,
        color: backgroundColor ??
            (light
                ? WpMessageBoxColors.lightBackground
                : WpMessageBoxColors.darkBackground),
        child: Padding(
          padding: EdgeInsets.only(top: media?.padding.top ?? 0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[titleRow, contentRow, buttonsRow],
          ),
        ),
      ),
    );
  }
}

bool _isLight(WpPhoneThemeData theme) =>
    ThemeData.estimateBrightnessForColor(theme.backgroundColor) ==
    Brightness.light;

/// The SDK `Button` template as the dialog uses it, stretched across its
/// column.
class _WpMessageBoxButton extends StatefulWidget {
  const _WpMessageBoxButton({
    super.key,
    required this.borderKey,
    required this.text,
    required this.onPressed,
    required this.unit,
    required this.fontFamily,
    required this.foreground,
    required this.disabled,
    required this.accent,
    required this.textScaler,
  });

  final Key borderKey;
  final String text;
  final VoidCallback? onPressed;
  final double unit;
  final String fontFamily;
  final Color foreground;
  final Color disabled;
  final Color accent;
  final TextScaler textScaler;

  @override
  State<_WpMessageBoxButton> createState() => _WpMessageBoxButtonState();
}

class _WpMessageBoxButtonState extends State<_WpMessageBoxButton> {
  bool _pressed = false;
  bool _focused = false;

  void _setPressed(bool pressed) {
    if (pressed != _pressed) setState(() => _pressed = pressed);
  }

  @override
  void didUpdateWidget(_WpMessageBoxButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.onPressed == null) _pressed = false;
  }

  @override
  Widget build(BuildContext context) {
    final u = widget.unit;
    final enabled = widget.onPressed != null;
    final pressed = enabled && _pressed;
    final textColor = !enabled
        ? widget.disabled
        : pressed
            ? WpMessageBoxColors.pressedForeground
            : widget.foreground;
    final borderColor = enabled ? widget.foreground : widget.disabled;
    return Semantics(
      container: true,
      button: true,
      enabled: enabled,
      label: widget.text,
      onTap: widget.onPressed,
      child: FocusableActionDetector(
        enabled: enabled,
        onShowFocusHighlight: (focused) => setState(() => _focused = focused),
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) => widget.onPressed?.call(),
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: enabled ? (_) => _setPressed(true) : null,
          onTapUp: enabled ? (_) => _setPressed(false) : null,
          onTapCancel: enabled ? () => _setPressed(false) : null,
          onTap: widget.onPressed,
          child: WpTiltEffect(
            enabled: enabled,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: WpMessageBoxGeometry.buttonMinHeight * u,
              ),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  vertical: WpMessageBoxGeometry.buttonOverhang * u,
                ),
                child: DecoratedBox(
                  key: widget.borderKey,
                  decoration: BoxDecoration(
                    color: pressed ? widget.accent : null,
                    border: Border.all(
                      color: borderColor,
                      width: WpMessageBoxGeometry.buttonBorder * u,
                    ),
                  ),
                  position: DecorationPosition.background,
                  child: Container(
                    // The border's width is inside the box, as in XAML.
                    padding: EdgeInsets.all(
                          WpMessageBoxGeometry.buttonBorder * u,
                        ) +
                        WpMessageBoxGeometry.buttonContentPadding * u,
                    alignment: Alignment.center,
                    foregroundDecoration: _focused
                        ? BoxDecoration(
                            border: Border.all(
                              color: widget.accent,
                              width: WpMessageBoxGeometry.buttonBorder * u,
                            ),
                          )
                        : null,
                    child: ExcludeSemantics(
                      child: Text(
                        widget.text,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textScaler: widget.textScaler,
                        style: TextStyle(
                          fontFamily: widget.fontFamily,
                          fontSize: WpMessageBoxGeometry.buttonFontSize * u,
                          fontWeight: WpMessageBoxGeometry.buttonFontWeight,
                          color: textColor,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Shows a Windows Phone 8.1 message box over the page and returns how it
/// closed.
///
/// The page behind is covered at once by a layer of the page's background
/// colour at 0x99 (60%; SDK `ContentDialogDimmingColor`, TK the same). The
/// panel ([WpMessageBox]) sits at the top and swivels in as the Toolkit's
/// `CustomMessageBox` does ([WpSwivelMode.backwardIn]: hidden for 200 ms,
/// then turning from -30° to flat over 150 ms). A button, back or Escape
/// closes it with a [WpSwivelMode.backwardOut] swivel (250 ms); the layer
/// goes when the swivel ends. A tap on the layer does nothing, as in the
/// Toolkit and on WP8.1.
///
/// Returns [WpMessageBoxResult.primary] or [WpMessageBoxResult.secondary]
/// for a button, and [WpMessageBoxResult.none] otherwise.
///
/// Provisional (from the Toolkit; no WP8.1 dialog capture yet): the swivel
/// timings and curves, its perspective depth, and its direction (mapped as
/// `WpTiltEffect` maps the Toolkit tilt).
Future<WpMessageBoxResult> showWpMessageBox({
  required BuildContext context,
  String? title,
  Widget? content,
  String? primaryButtonText,
  String? secondaryButtonText,
  bool isPrimaryButtonEnabled = true,
  bool isSecondaryButtonEnabled = true,
  Color? backgroundColor,
  Color? accentColor,
  bool useRootNavigator = true,
}) async {
  final navigator = Navigator.of(context, rootNavigator: useRootNavigator);
  final themes = InheritedTheme.capture(from: context, to: navigator.context);
  final result = await navigator.push<WpMessageBoxResult>(
    _WpMessageBoxRoute(
      builder: (context) => themes.wrap(
        WpMessageBox(
          title: title,
          content: content,
          primaryButtonText: primaryButtonText,
          secondaryButtonText: secondaryButtonText,
          isPrimaryButtonEnabled: isPrimaryButtonEnabled,
          isSecondaryButtonEnabled: isSecondaryButtonEnabled,
          onPrimaryButtonPressed: () =>
              Navigator.of(context).pop(WpMessageBoxResult.primary),
          onSecondaryButtonPressed: () =>
              Navigator.of(context).pop(WpMessageBoxResult.secondary),
          backgroundColor: backgroundColor,
          accentColor: accentColor,
        ),
      ),
      themes: themes,
    ),
  );
  return result ?? WpMessageBoxResult.none;
}

/// Key of the dim layer [showWpMessageBox] puts over the page.
@visibleForTesting
const wpMessageBoxDimKey = ValueKey<String>('wp-message-box-dim');

class _WpMessageBoxRoute extends PopupRoute<WpMessageBoxResult> {
  _WpMessageBoxRoute({required this.builder, required this.themes});

  final WidgetBuilder builder;
  final CapturedThemes themes;

  // The dim is painted in [buildTransitions], unfaded: Flutter's barrier
  // colour would fade with the route.
  @override
  Color? get barrierColor => null;

  @override
  bool get barrierDismissible => false;

  @override
  String? get barrierLabel => null;

  @override
  Duration get transitionDuration =>
      WpSwivelMotion.duration(WpMessageBoxMotion.entrance);

  @override
  Duration get reverseTransitionDuration =>
      WpSwivelMotion.duration(WpMessageBoxMotion.exit);

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            Navigator.of(context).maybePop(),
      },
      child: Focus(autofocus: true, child: Builder(builder: builder)),
    );
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return _WpMessageBoxStage(
      animation: animation,
      themes: themes,
      child: child,
    );
  }
}

/// The dim layer and the swivelling panel.
class _WpMessageBoxStage extends StatelessWidget {
  const _WpMessageBoxStage({
    required this.animation,
    required this.themes,
    required this.child,
  });

  final Animation<double> animation;
  final CapturedThemes themes;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return themes.wrap(
      Builder(builder: (context) {
        final theme = WpPhoneTheme.of(context);
        return AnimatedBuilder(
          animation: animation,
          child: child,
          builder: (context, child) {
            final status = animation.status;
            final leaving = status == AnimationStatus.reverse ||
                status == AnimationStatus.dismissed;
            return Stack(
              fit: StackFit.expand,
              children: <Widget>[
                // TK: the overlay opens and closes with the popup, unfaded.
                ColoredBox(
                  key: wpMessageBoxDimKey,
                  color: theme.backgroundColor
                      .withAlpha(WpMessageBoxColors.dimAlpha),
                ),
                Align(
                  alignment: Alignment.topCenter,
                  child: WpSwivelTransition(
                    animation:
                        leaving ? ReverseAnimation(animation) : animation,
                    mode: leaving
                        ? WpMessageBoxMotion.exit
                        : WpMessageBoxMotion.entrance,
                    child: child!,
                  ),
                ),
              ],
            );
          },
        );
      }),
    );
  }
}
