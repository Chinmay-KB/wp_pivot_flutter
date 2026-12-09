import 'package:flutter/widgets.dart';

import 'wp_phone_theme.dart';

// Helpers shared by the pickers. Not exported.

/// Whether [background] is a light Windows Phone theme's background.
///
/// Until `WpPhoneThemeData` says which theme it is, components tell the
/// SDK's light theme (`PhoneBackgroundColor` #FFFFFFFF) from the dark one
/// (#FF000000) by the background's luminance.
bool wpIsLightBackground(Color background) =>
    background.computeLuminance() > 0.5;

/// Sets the 480-unit scale for its subtree: one reference pixel in logical
/// pixels. A full-screen surface (the picker flyout) sets it from its own
/// laid-out width, as `WpAlphabetGrid` and `WpAppListView` do.
class WpReferenceScale extends InheritedWidget {
  const WpReferenceScale({super.key, required this.unit, required super.child});

  final double unit;

  @override
  bool updateShouldNotify(WpReferenceScale oldWidget) => unit != oldWidget.unit;
}

/// The 480-unit scale: the nearest [WpReferenceScale], else the screen's
/// width over [WpPhoneThemeData.referenceWidth] (a control inside a page
/// cannot see the page's width).
double wpReferenceUnit(BuildContext context) =>
    context.dependOnInheritedWidgetOfExactType<WpReferenceScale>()?.unit ??
    MediaQuery.sizeOf(context).width / WpPhoneTheme.of(context).referenceWidth;
