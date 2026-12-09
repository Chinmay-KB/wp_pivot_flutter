import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'wp_buttons.dart';
import 'wp_phone_theme.dart';
import 'wp_swivel_transition.dart';
import 'wp_view_pixels.dart';

// Sources, in the order they decide a value:
// - SDK: the WP8.1 SDK's default `ContentDialog` and `Button` styles
//   (Include/abi/Xaml/Design/generic.xaml and themeresources.xaml). Their
//   values are 8.1 view pixels: lengths are `wpViewPx` (× 1.2, the WVGA
//   scale, rounded to whole pixels as XAML layout rounding does: 19 → 23),
//   font sizes `wpViewPxExact`. The buttons are [WpButton], the SDK
//   `Button` template.
// - TK: Windows Phone Toolkit `CustomMessageBox` (CustomMessageBox.cs and
//   Themes/Generic.xaml; WP8 build 4.2013.8.16) and its `SwivelTransition`,
//   Copyright (c) Microsoft Corporation, distributed under the Microsoft
//   Public License (MS-PL). See licenses/MS-PL.txt in the package source
//   distribution. The 8.1 dialog's own swivel is built into the platform
//   and not in the SDK's XAML, so the motion is the Toolkit's.
// - Provisional: anything no source pins down. No WP8.1 capture of a
//   dialog has been made yet.

/// Geometry of [WpMessageBox], in 480-wide pixels.
@visibleForTesting
abstract final class WpMessageBoxGeometry {
  /// SDK `ContentDialogTitleMargin` (19, 33.5, 19, 0).
  static final titlePadding =
      EdgeInsets.fromLTRB(wpViewPx(19), wpViewPx(33.5), wpViewPx(19), 0);

  /// SDK `ContentDialogTitleMinHeight` (19). With no title the row is its
  /// top margin (an empty `ContentControl` keeps its margin).
  static final titleMinHeight = wpViewPx(19);

  /// SDK `TextStyleExtraLargeFontSize` (25.5), `SemiBold`.
  static final titleFontSize = wpViewPxExact(25.5);
  static const titleFontWeight = FontWeight.w600;

  /// SDK `ContentDialogContentMargin` (19, 16.5, 19, 0).
  static final contentPadding =
      EdgeInsets.fromLTRB(wpViewPx(19), wpViewPx(16.5), wpViewPx(19), 0);

  /// SDK `ContentDialogContentMinHeight` (35).
  static final contentMinHeight = wpViewPx(35);

  /// SDK `TextStyleLargeFontSize` (18.14), `PhoneFontFamilyNormal`.
  static final contentFontSize = wpViewPxExact(18.14);
  static const contentFontWeight = FontWeight.w400;

  /// SDK `ContentDialogButtonsMinHeight` (45).
  static final buttonsMinHeight = wpViewPx(45);

  /// SDK `ContentDialogButton1HostPadding` (19, 24, 9.5, 9.5): the primary
  /// button, in the left column.
  static final primaryHostPadding = EdgeInsets.fromLTRB(
      wpViewPx(19), wpViewPx(24), wpViewPx(9.5), wpViewPx(9.5));

  /// SDK `ContentDialogButton2HostPadding` (9.5, 24, 19, 9.5): the
  /// secondary button, in the right column.
  static final secondaryHostPadding = EdgeInsets.fromLTRB(
      wpViewPx(9.5), wpViewPx(24), wpViewPx(19), wpViewPx(9.5));
}

/// Colours of [WpMessageBox] (SDK theme resources). The buttons take
/// theirs from [WpButton].
@visibleForTesting
abstract final class WpMessageBoxColors {
  /// SDK `ContentDialogBackgroundThemeBrush` = `PhoneChromeColor`.
  static const darkBackground = Color(0xff1f1f1f);
  static const lightBackground = Color(0xffdddddd);

  /// SDK `ContentDialogDimmingColor` (#99000000 dark, #99FFFFFF light); TK
  /// builds the same layer from `PhoneBackgroundColor` at 0x99.
  static const dimAlpha = 0x99;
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
/// and up to two [WpButton]s sharing the width, the primary on the left
/// (the SDK's `ContentDialog` template in 480-wide pixels). A button alone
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

  /// Keys of the two [WpButton]s.
  static const primaryButtonKey = ValueKey<String>('wp-message-box-primary');
  static const secondaryButtonKey =
      ValueKey<String>('wp-message-box-secondary');

  @override
  Widget build(BuildContext context) {
    final theme = WpPhoneTheme.of(context);
    final media = MediaQuery.maybeOf(context);
    final light = ThemeData.estimateBrightnessForColor(theme.backgroundColor) ==
        Brightness.light;
    final foreground = theme.foregroundColor;
    final textScaler = media?.textScaler ?? TextScaler.noScaling;

    final titleRow = title == null
        ? SizedBox(
            height: math.max(WpMessageBoxGeometry.titleMinHeight,
                WpMessageBoxGeometry.titlePadding.top))
        : ConstrainedBox(
            constraints:
                BoxConstraints(minHeight: WpMessageBoxGeometry.titleMinHeight),
            child: Padding(
              padding: WpMessageBoxGeometry.titlePadding,
              child: Semantics(
                header: true,
                child: Text(
                  title!,
                  key: titleKey,
                  textScaler: textScaler,
                  style: TextStyle(
                    fontFamily: theme.fontFamily,
                    fontSize: WpMessageBoxGeometry.titleFontSize,
                    fontWeight: WpMessageBoxGeometry.titleFontWeight,
                    color: foreground,
                  ),
                ),
              ),
            ),
          );

    final contentRow = ConstrainedBox(
      constraints:
          BoxConstraints(minHeight: WpMessageBoxGeometry.contentMinHeight),
      child: content == null
          ? const SizedBox(width: double.infinity)
          : Padding(
              padding: WpMessageBoxGeometry.contentPadding,
              child: DefaultTextStyle.merge(
                style: TextStyle(
                  fontFamily: theme.fontFamily,
                  fontSize: WpMessageBoxGeometry.contentFontSize,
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
      Key key,
    ) {
      if (text == null) {
        // An empty host is just its padding.
        return SizedBox(height: padding.vertical);
      }
      final action = isEnabled ? onPressed : null;
      return Padding(
        padding: padding,
        // WpButton's semantics have no tap action (#187), so a screen
        // reader could not press it; this merges one into its node.
        child: Semantics(
          onTap: action,
          child: WpButton(
            key: key,
            onPressed: action,
            child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        ),
      );
    }

    final buttonsRow = ConstrainedBox(
      constraints:
          BoxConstraints(minHeight: WpMessageBoxGeometry.buttonsMinHeight),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(
            child: host(
              WpMessageBoxGeometry.primaryHostPadding,
              primaryButtonText,
              onPrimaryButtonPressed,
              isPrimaryButtonEnabled,
              primaryButtonKey,
            ),
          ),
          Expanded(
            child: host(
              WpMessageBoxGeometry.secondaryHostPadding,
              secondaryButtonText,
              onSecondaryButtonPressed,
              isSecondaryButtonEnabled,
              secondaryButtonKey,
            ),
          ),
        ],
      ),
    );

    Widget panel = Semantics(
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
    if (accentColor != null) {
      panel = WpPhoneTheme(
        data: theme.copyWith(accentColor: accentColor),
        child: panel,
      );
    }
    return panel;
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
